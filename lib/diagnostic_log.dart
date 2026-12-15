import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'energy_reading.dart';
import 'inverter_connection.dart';

typedef FinishDiagnostic = Future<void> Function(EnergyReading?, String?);

/// Bounded local log, independent of the five-minute energy samples.
class DiagnosticLog {
  DiagnosticLog(this._open);

  static const limit = 3000;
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

  Future<void> restore() async {
    try {
      final db = await _open();
      final row = (await db.rawQuery(
        'SELECT enabled, generation, (SELECT COUNT(*) FROM diagnostic_log) AS total FROM diagnostic_settings',
      )).single;
      recording = row['enabled'] == 1;
      _generation = row['generation'] as int;
      count = row['total'] as int;
      unavailable = false;
    } on Exception {
      unavailable = true;
    }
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
          if (id > limit) {
            await txn.delete(
              'diagnostic_log',
              where: 'id <= ?',
              whereArgs: [id - limit],
            );
          }
          count = id > limit ? limit : id;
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
    final rows = await db.query('diagnostic_log', orderBy: 'id');
    return jsonEncode({
      'version': 1,
      'gridWattsPositive': 'import',
      'batteryWattsPositive': 'discharge',
      'entries': [for (final row in rows) jsonDecode(row['entry'] as String)],
    });
  }
}
