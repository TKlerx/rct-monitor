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
      for (var i = 1; i <= DiagnosticLog.defaultLimit; i++) {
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
      expect(restored.count, DiagnosticLog.defaultLimit);
      final entries =
          jsonDecode(await restored.exportJson())['entries'] as List;
      expect(entries, hasLength(DiagnosticLog.defaultLimit));
      expect(entries.first['index'], 2);
      expect(entries.last['background'], isTrue);
      expect(await archive.createBackup(), isNot(contains('startedUtc')));
      await log.clear();
      expect(log.count, 0);
      expect(log.sizeBytes, 0);
      expect(log.oldest, isNull);
      expect(log.recording, isTrue);
      expect(await archive.count(), 1);
    },
  );

  test(
    'resize keeps newest entries and workers use the persisted limit',
    () async {
      final log = archive.diagnostics;
      final worker = DiagnosticLog(() async => db);
      await worker.restore();
      final epoch = DateTime.utc(2026, 1, 1);
      final batch = db.batch();
      for (var i = 0; i < 1002; i++) {
        batch.insert('diagnostic_log', {
          'entry': jsonEncode({
            'startedUtc': epoch.add(Duration(minutes: i)).toIso8601String(),
            'index': i,
          }),
        });
      }
      await batch.commit(noResult: true);
      await log.restore();
      expect(log.limit, 3000);
      await expectLater(log.setLimit(2), throwsArgumentError);
      await log.setLimit(1000);
      expect(log.count, 1000);
      expect(log.oldest, epoch.add(const Duration(minutes: 2)));
      await worker.begin(const InverterConnection(), background: true)!(
        reading,
        null,
      );
      await log.restore();
      expect(log.oldest, epoch.add(const Duration(minutes: 3)));
      final entries = jsonDecode(await log.exportJson())['entries'] as List;
      expect(entries, hasLength(1000));
      expect(entries.first['index'], 3);
      expect(entries.last['background'], isTrue);
      expect(
        log.sizeBytes,
        entries.fold<int>(
          0,
          (total, entry) => total + utf8.encode(jsonEncode(entry)).length,
        ),
      );
      for (final limit in [10000, 50000]) {
        await log.setLimit(limit);
        await worker.restore();
        expect(worker.limit, limit);
        expect(worker.count, 1000);
      }
      await worker.begin(const InverterConnection(), background: true)!(
        reading,
        null,
      );
      expect(worker.count, 1001);
    },
  );

  test(
    'version 3 migration measures existing rows and preserves pause',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'retention-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/archive.sqlite';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) => DiagnosticLog.create(db),
        ),
      );
      final entry = jsonEncode({
        'startedUtc': '2026-01-02T03:04:00Z',
        'note': 'ä',
      });
      await old.insert('diagnostic_log', {'entry': entry});
      await old.update('diagnostic_settings', {'enabled': 0});
      await old.close();
      final upgraded = await EnergyArchive.openAt(
        path,
        factory: databaseFactoryFfi,
      );
      final log = DiagnosticLog(() async => upgraded);
      await log.restore();
      expect(log.recording, isFalse);
      expect(log.count, 1);
      expect(log.limit, 3000);
      expect(log.sizeBytes, utf8.encode(entry).length);
      expect(log.oldest, DateTime.utc(2026, 1, 2, 3, 4));
      await log.setLimit(50000);
      await upgraded.close();
      final reopened = await EnergyArchive.openAt(
        path,
        factory: databaseFactoryFfi,
      );
      addTearDown(reopened.close);
      final restored = DiagnosticLog(() async => reopened);
      await restored.restore();
      expect(restored.limit, 50000);
      expect(restored.sizeBytes, log.sizeBytes);
    },
  );
}
