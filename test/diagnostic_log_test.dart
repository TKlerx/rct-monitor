import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/diagnostic_log.dart';
import 'package:rct_monitor/energy_archive.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/inverter_connection.dart';
import 'package:rct_monitor/monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database db;
  late EnergyArchive archive;
  setUp(() async {
    db = await EnergyArchive.openAt(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    archive = EnergyArchive(open: () async => db);
  });
  tearDown(() => db.close());
  const reading = EnergyReading(
    serial: 'PRIVATE-SERIAL',
    deviceName: 'PRIVATE-NAME',
    firmwareVersion: 'PRIVATE-VERSION',
    inverterAcWatts: 0,
    gridWatts: 1200,
    batteryWatts: -900,
    batteryCharge: .45,
    details: {'PRIVATE-KEY': 1},
  );

  test(
    'version 2 upgrade preserves samples, log and pause across reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'diagnostics-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/archive.sqlite';
      final previous = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, _) => db.execute(
            'CREATE TABLE samples (serial TEXT, bucket_ms INTEGER, observed_ms INTEGER, reading TEXT, PRIMARY KEY (serial, bucket_ms))',
          ),
        ),
      );
      await EnergyArchive(
        open: () async => previous,
      ).record((energy: reading, time: DateTime.utc(2026)));
      await previous.close();

      final upgraded = await EnergyArchive.openAt(
        path,
        factory: databaseFactoryFfi,
      );
      final log = DiagnosticLog(() async => upgraded);
      await log.restore();
      expect(log.recording, isTrue);
      await log.begin(const InverterConnection(), background: false)!(
        reading,
        null,
      );
      await log.setEnabled(false);
      await upgraded.close();

      final reopened = await EnergyArchive.openAt(
        path,
        factory: databaseFactoryFfi,
      );
      addTearDown(reopened.close);
      final restored = EnergyArchive(open: () async => reopened);
      await restored.diagnostics.restore();
      expect(restored.diagnostics.recording, isFalse);
      expect(restored.diagnostics.count, 1);
      expect(
        (await restored.latest(reading.serial))?.energy.gridWatts,
        reading.gridWatts,
      );
    },
  );

  test(
    'foreground log preserves signs and missing values without identifiers',
    () async {
      const host = '192.168.10.8';
      SharedPreferences.setMockInitialValues({});
      var offline = false;
      final monitor = Monitor((address) async {
        if (offline) throw TimeoutException('PRIVATE failure at $address');
        return reading;
      }, archive: archive);
      addTearDown(monitor.dispose);
      final log = archive.diagnostics;
      await monitor.restoreSetup();
      expect(log.recording, isTrue);
      expect(await monitor.connect(host), isTrue);
      expect(log.count, 1);
      offline = true;
      expect(await monitor.refresh(), isFalse);
      await log.setEnabled(false);
      await monitor.refresh();
      final json = await log.exportJson();
      expect(json, isNot(contains('PRIVATE')));
      expect(json, isNot(contains(host)));
      final entries = jsonDecode(json)['entries'] as List;
      expect(entries, hasLength(2));
      expect(entries.first['gridWatts'], 1200);
      expect(entries.first['batteryWatts'], -900);
      expect(entries.first['batteryChargeFraction'], .45);
      expect(entries.first['inverterAcWatts'], 0);
      expect(entries.first, containsPair('solarWatts', null));
      expect(entries.last['error'], 'timeout');
      expect(entries.last, isNot(contains('gridWatts')));
    },
  );

  test(
    'pause and clear invalidate a pending background read across sessions',
    () async {
      final log = archive.diagnostics;
      await log.restore();
      final worker = DiagnosticLog(() async => db);
      await worker.restore();
      const config = InverterConnection();
      final pending = worker.begin(config, background: true)!;
      await log.setEnabled(false);
      await worker.restore();
      expect(worker.recording, isFalse);
      await log.setEnabled(true);
      await pending(reading, null);
      await worker.restore();
      expect(worker.count, 0);
      final another = worker.begin(config, background: true)!;
      await log.clear();
      await another(reading, null);
      expect(jsonDecode(await log.exportJson())['entries'], isEmpty);
    },
  );

  test(
    'rotate the oldest read, preserve history and restore a snapshot',
    () async {
      final batch = db.batch();
      for (var i = 1; i <= DiagnosticLog.limit; i++) {
        batch.insert('diagnostic_log', {
          'entry': jsonEncode({'index': i}),
        });
      }
      await batch.commit(noResult: true);
      await archive.record((energy: reading, time: DateTime.utc(2026)));
      final log = archive.diagnostics;
      await log.restore();
      await log.begin(const InverterConnection(), background: true)!(
        reading,
        null,
      );
      final restored = DiagnosticLog(() async => db);
      await restored.restore();
      expect(restored.recording, isTrue);
      expect(restored.count, DiagnosticLog.limit);
      final entries =
          jsonDecode(await restored.exportJson())['entries'] as List;
      expect(entries, hasLength(DiagnosticLog.limit));
      expect(entries.first['index'], 2);
      expect(entries.last['background'], isTrue);
      expect(await archive.createBackup(), isNot(contains('startedUtc')));
      await log.clear();
      expect(log.count, 0);
      expect(log.recording, isTrue);
      expect(await archive.count(), 1);
    },
  );
}
