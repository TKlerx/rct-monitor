import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import 'diagnostic_log.dart';
import 'energy_reading.dart';

class EnergyArchive {
  EnergyArchive({Future<Database> Function()? open})
    : _open = open ?? _openDefault;

  static final shared = EnergyArchive();
  late final diagnostics = DiagnosticLog(() => _database);
  static const resolution = Duration(minutes: 5);
  static const _table = 'samples';

  final Future<Database> Function() _open;
  Future<Database>? _opening;

  Future<Database> get _database async {
    try {
      return await (_opening ??= _open());
    } on Exception {
      _opening = null;
      rethrow;
    }
  }

  static Future<Database> _openDefault() async {
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      final directory = await getApplicationSupportDirectory();
      return openAt(
        path.join(directory.path, 'rct-monitor.sqlite'),
        factory: databaseFactoryFfi,
      );
    }
    return openAt(path.join(await getDatabasesPath(), 'rct-monitor.sqlite'));
  }

  static Future<Database> openAt(String location, {DatabaseFactory? factory}) =>
      (factory ?? databaseFactory).openDatabase(
        location,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE samples (
                serial TEXT NOT NULL,
                bucket_ms INTEGER NOT NULL,
                observed_ms INTEGER NOT NULL,
                reading TEXT NOT NULL,
                PRIMARY KEY (serial, bucket_ms)
              )
            ''');
            await _indexObservedTime(db);
            await DiagnosticLog.create(db);
            await DiagnosticLog.addRetention(db);
          },
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) await _indexObservedTime(db);
            if (oldVersion < 3) await DiagnosticLog.create(db);
            if (oldVersion < 4) await DiagnosticLog.addRetention(db);
          },
        ),
      );

  static Future<void> _indexObservedTime(Database db) => db.execute(
    'CREATE INDEX samples_by_observed_time ON samples (serial, observed_ms)',
  );

  static Map<String, Object?> _row(
    EnergySample sample, {
    bool background = false,
  }) {
    final timestamp = sample.time.millisecondsSinceEpoch;
    final reading = sample.energy.toJson();
    if (background) {
      reading['details'] = {...sample.energy.details, 'backgroundSample': 1};
    }
    return {
      'serial': sample.energy.serial,
      'bucket_ms': timestamp - timestamp % resolution.inMilliseconds,
      'observed_ms': timestamp,
      'reading': jsonEncode(reading),
    };
  }

  static EnergySample _sample(Map<String, Object?> row) => (
    energy: EnergyReading.fromJson(
      jsonDecode(row['reading'] as String) as Map<String, Object?>,
    ),
    time: DateTime.fromMillisecondsSinceEpoch(
      row['observed_ms'] as int,
      isUtc: true,
    ),
  );

  Future<void> record(EnergySample sample, {bool background = false}) async {
    final db = await _database;
    final row = _row(sample, background: background);
    await db.transaction((transaction) async {
      final updated = await transaction.update(
        _table,
        row,
        where: 'serial = ? AND bucket_ms = ? AND observed_ms <= ?',
        whereArgs: [row['serial'], row['bucket_ms'], row['observed_ms']],
      );
      if (updated == 0) {
        await transaction.insert(
          _table,
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<EnergySample?> latest(String serial) async {
    final db = await _database;
    final result = await db.query(
      _table,
      where: 'serial = ?',
      whereArgs: [serial],
      orderBy: 'bucket_ms DESC',
      limit: 1,
    );
    return result.isEmpty ? null : _sample(result.single);
  }

  Future<List<String>> devices() async {
    final db = await _database;
    final rows = await db.query(
      _table,
      distinct: true,
      columns: ['serial'],
      orderBy: 'serial',
    );
    return rows.map((row) => row['serial'] as String).toList();
  }

  Future<List<EnergySample>> between(
    String serial, {
    DateTime? from,
    DateTime? until,
  }) async {
    final db = await _database;
    final where = [
      'serial = ?',
      if (from != null) 'observed_ms >= ?',
      if (until != null) 'observed_ms < ?',
    ].join(' AND ');
    final rows = await db.query(
      _table,
      where: where,
      whereArgs: [
        serial,
        if (from != null) from.millisecondsSinceEpoch,
        if (until != null) until.millisecondsSinceEpoch,
      ],
      orderBy: 'observed_ms',
    );
    return rows.map(_sample).toList();
  }

  Future<int> count() async {
    final db = await _database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM samples'),
        ) ??
        0;
  }

  Future<int> sizeBytes() async {
    final db = await _database;
    final stats = await Future.wait([
      File(db.path).stat(),
      File('${db.path}-wal').stat(),
    ]);
    return stats.fold<int>(
      0,
      (sum, stat) =>
          sum + (stat.type == FileSystemEntityType.file ? stat.size : 0),
    );
  }

  Future<String> createBackup({
    Map<String, Object?> settings = const {},
  }) async {
    final db = await _database;
    final rows = await db.query(_table, orderBy: 'serial, bucket_ms');
    return jsonEncode({
      'version': 1,
      'settings': settings,
      'samples': rows
          .map(
            (row) => {
              'observed': row['observed_ms'],
              'reading': jsonDecode(row['reading'] as String),
            },
          )
          .toList(),
    });
  }

  Future<({int added, Map<String, Object?> settings})> restoreBackup(
    String document,
  ) async {
    final data = jsonDecode(document);
    if (data is! Map<String, dynamic> ||
        data['version'] != 1 ||
        data['samples'] is! List ||
        data['settings'] is! Map<String, dynamic>) {
      throw const FormatException(
        'Dieses Sicherungsformat wird nicht unterstützt.',
      );
    }
    final rows = <Map<String, Object?>>[];
    for (final item in data['samples'] as List) {
      if (item is! Map<String, dynamic> ||
          item['observed'] is! int ||
          item['reading'] is! Map<String, dynamic> ||
          (item['observed'] as int).abs() > 8640000000000000) {
        throw const FormatException('Ungültige Messung in der Sicherung.');
      }
      rows.add(
        _row((
          energy: EnergyReading.fromJson(
            item['reading'] as Map<String, Object?>,
          ),
          time: DateTime.fromMillisecondsSinceEpoch(
            item['observed'] as int,
            isUtc: true,
          ),
        )),
      );
    }
    final db = await _database;
    final added = await db.transaction((transaction) async {
      final before = Sqflite.firstIntValue(
        await transaction.rawQuery('SELECT COUNT(*) FROM samples'),
      )!;
      final batch = transaction.batch();
      for (final row in rows) {
        batch.insert(_table, row, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
      final after = Sqflite.firstIntValue(
        await transaction.rawQuery('SELECT COUNT(*) FROM samples'),
      )!;
      return after - before;
    });
    return (added: added, settings: data['settings'] as Map<String, Object?>);
  }
}
