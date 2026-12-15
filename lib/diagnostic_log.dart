import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'energy_reading.dart';
import 'inverter_connection.dart';

typedef FinishDiagnostic = Future<void> Function(EnergyReading?, String?);

/// Bounded local log, independent of the five-minute energy samples.
class DiagnosticLog {
  DiagnosticLog(this._open);

  static const presets = [1000, 3000, 10000, 50000];
  static const defaultLimit = 3000;
  int limit = defaultLimit;
  int sizeBytes = 0;
  DateTime? oldest;
  final Future<Database> Function() _open;
  final _devices = <String, int>{};
  final _session = DateTime.now().toUtc().toIso8601String();
  int? _generation;
  bool recording = false;
  bool unavailable = false;
  int count = 0;

  static Future<void> create(Database db) async {
    await db.execute(
      'CREATE TABLE diagnostic_log (id INTEGER PRIMARY KEY, entry TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE diagnostic_settings (enabled INTEGER NOT NULL, generation INTEGER NOT NULL)',
    );
    await db.execute('INSERT INTO diagnostic_settings VALUES (1, 0)');
  }

  static Future<void> addRetention(Database db) async {
    await db.execute(
      'ALTER TABLE diagnostic_settings ADD COLUMN max_entries INTEGER NOT NULL DEFAULT $defaultLimit',
    );
    await db.execute(
      'ALTER TABLE diagnostic_settings ADD COLUMN total INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE diagnostic_settings ADD COLUMN bytes INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('''
      UPDATE diagnostic_settings SET total = (SELECT COUNT(*) FROM diagnostic_log),
        bytes = (SELECT COALESCE(SUM(length(CAST(entry AS BLOB))), 0) FROM diagnostic_log)
    ''');
    // Keep counters in the writer's transaction, including background workers.
    // Scanning up to 50,000 JSON entries for each refresh would be expensive.
    for (final (event, sign, row) in const [
      ('INSERT', '+', 'NEW'),
      ('DELETE', '-', 'OLD'),
    ]) {
      await db.execute('''
        CREATE TRIGGER diagnostic_$event AFTER $event ON diagnostic_log BEGIN
          UPDATE diagnostic_settings SET total = total $sign 1,
            bytes = bytes $sign length(CAST($row.entry AS BLOB));
        END
      ''');
    }
  }

  Future<void> _load(DatabaseExecutor db) async {
    final row = (await db.rawQuery('''
      SELECT *, (SELECT entry FROM diagnostic_log ORDER BY id LIMIT 1) AS first_entry
      FROM diagnostic_settings
    ''')).single;
    recording = row['enabled'] == 1;
    _generation = row['generation'] as int;
    count = row['total'] as int;
    limit = row['max_entries'] as int;
    sizeBytes = row['bytes'] as int;
    final first = row['first_entry'] as String?;
    oldest = first == null
        ? null
        : DateTime.tryParse(jsonDecode(first)['startedUtc'] ?? '');
  }

  Future<void> restore() async {
    try {
      await _load(await _open());
      unavailable = false;
    } on Exception {
      unavailable = true;
    }
  }

  Future<void> setLimit(int value) async {
    if (!presets.contains(value)) throw ArgumentError.value(value, 'value');
    final db = await _open();
    await db.transaction((txn) async {
      await txn.update('diagnostic_settings', {'max_entries': value});
      await txn.rawDelete(
        '''
        DELETE FROM diagnostic_log WHERE id <= (
          SELECT id FROM diagnostic_log ORDER BY id DESC LIMIT 1 OFFSET ?
        )
      ''',
        [value],
      );
    });
    await restore();
  }

  Future<void> setEnabled(bool value) async {
    final db = await _open();
    await db.rawUpdate(
      'UPDATE diagnostic_settings SET enabled = ?, generation = generation + 1',
      [value ? 1 : 0],
    );
    await restore();
  }

  Future<void> clear() async {
    final db = await _open();
    await db.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE diagnostic_settings SET generation = generation + 1',
      );
      await txn.delete('diagnostic_log');
    });
    _devices.clear();
    await restore();
  }

  FinishDiagnostic? begin(
    InverterConnection config, {
    required bool background,
  }) {
    final generation = _generation;
    if (!recording || generation == null) return null;
    final start = DateTime.now().toUtc();
    return (reading, failure) async {
      try {
        final entry = jsonEncode({
          'startedUtc': start.toIso8601String(),
          'finishedUtc': DateTime.now().toUtc().toIso8601String(),
          'background': background,
          'manufacturer': config.manufacturer.name,
          'error': ?failure,
          if (reading != null) ...{
            'session': _session,
            'device': _devices.putIfAbsent(
              reading.serial,
              () => _devices.length + 1,
            ),
            'inverterAcWatts': reading.inverterAcWatts,
            'solarWatts': reading.solarWatts,
            'solarInputAWatts': reading.details['solarInputAWatts'],
            'solarInputBWatts': reading.details['solarInputBWatts'],
            'homeWatts': reading.homeWatts,
            'gridWatts': reading.gridWatts,
            'batteryWatts': reading.batteryWatts,
            'batteryChargeFraction': reading.batteryCharge,
            'batteryVoltage': reading.details['batteryVoltage'],
            'batteryCurrent': reading.details['batteryCurrent'],
          },
        });
        final db = await _open();
        await db.transaction((txn) async {
          // A different isolate may have paused or cleared the log mid-read.
          final state = (await txn.query('diagnostic_settings')).single;
          if (state['enabled'] != 1 || state['generation'] != generation) {
            return;
          }
          final id = await txn.insert('diagnostic_log', {'entry': entry});
          final maximum = state['max_entries'] as int;
          if (id > maximum) {
            await txn.delete(
              'diagnostic_log',
              where: 'id <= ?',
              whereArgs: [id - maximum],
            );
          }
          await _load(txn);
        });
        unavailable = false;
      } on Exception {
        // Diagnostic storage must never turn a valid inverter read into an error.
        unavailable = true;
      }
    };
  }

  Future<String> exportJson() async {
    final db = await _open();
    // Copy the stored JSON in batches instead of decoding every reading at once.
    final output = StringBuffer(
      '{"version":1,"gridWattsPositive":"import","batteryWattsPositive":"discharge","entries":[',
    );
    await db.transaction((txn) async {
      var lastId = 0;
      while (true) {
        final rows = await txn.query(
          'diagnostic_log',
          where: 'id > ?',
          whereArgs: [lastId],
          orderBy: 'id',
          limit: 500,
        );
        if (rows.isEmpty) break;
        for (final row in rows) {
          if (lastId != 0) output.write(',');
          output.write(row['entry']);
          lastId = row['id'] as int;
        }
      }
    });
    return (output..write(']}')).toString();
  }
}
