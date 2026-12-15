import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/energy_archive.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database database;
  late EnergyArchive archive;

  setUp(() async {
    database = await EnergyArchive.openAt(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    archive = EnergyArchive(open: () async => database);
  });
  tearDown(() => database.close());

  EnergySample sample(int minute, {String serial = 'TEST-1', double? solar}) =>
      (
        time: DateTime.utc(2026, 12, 12, 12, minute),
        energy: EnergyReading(
          serial: serial,
          inverterAcWatts: 10,
          solarWatts: solar,
        ),
      );

  test('keeps the newest sample per interval and device', () async {
    await archive.record(sample(4, solar: 0));
    await archive.record(sample(1, solar: 80));
    await archive.record(sample(5));
    await archive.record(sample(4, serial: 'TEST-2', solar: 42));
    expect(await archive.devices(), ['TEST-1', 'TEST-2']);
    expect(await archive.count(), 3);
    final samples = await archive.between(
      'TEST-1',
      from: sample(4).time,
      until: sample(5).time,
    );
    expect(samples.single.energy.solarWatts, 0);
    expect((await archive.latest('TEST-1'))!.energy.solarWatts, isNull);
  });

  test('background sampling skips an inverter during discovery', () async {
    const device = (address: '192.168.10.8', serial: 'TEST-1');
    const home = (name: 'Test Wi-Fi', accessPoint: '02:11:22:33:44:55');
    SharedPreferences.setMockInitialValues({
      'inverter': [device.address, device.serial],
    });
    final probing = Completer<void>();
    final release = Completer<void>();
    final foreground = Monitor(
      (_) async => sample(0).energy,
      discover: (_) async* {
        probing.complete();
        await release.future;
        yield device;
      },
    );
    addTearDown(foreground.dispose);
    await foreground.restoreSetup();
    expect(await foreground.setHomeWifi(device, {home}, enabled: true), isTrue);
    final reads = <String>[];
    final worker = Monitor((address) async {
      reads.add(address);
      return sample(0).energy;
    }, archive: archive);
    addTearDown(worker.dispose);
    await worker.restoreSetup();

    foreground.search();
    await probing.future;
    try {
      await worker.refreshInBackground(() async => home);
      expect(reads, isEmpty, reason: 'Discovery still has a probe in flight');
    } finally {
      release.complete();
      await foreground.cancelSearch();
    }
    await worker.refreshInBackground(() async => home);
    expect(reads, [device.address]);
  });

  test(
    'background reads require the opted-in access point and inverter',
    () async {
      const serial = 'TEST-1';
      const device = (address: '192.168.10.8', serial: serial);
      const home = (name: 'Test Wi-Fi', accessPoint: '02:11:22:33:44:55');
      SharedPreferences.setMockInitialValues({
        'inverter': [device.address, serial],
      });
      final setup = Monitor(
        (address) async => sample(
          0,
          serial: address == device.address ? serial : 'OTHER',
        ).energy,
      );
      addTearDown(setup.dispose);
      await setup.restoreSetup();
      var reads = 0;
      var reportedSerial = 'WRONG-DEVICE';
      final worker = Monitor(
        (_) async {
          reads++;
          return sample(0, serial: reportedSerial).energy;
        },
        archive: archive,
        readNeighbors: () async {
          fail("Background reads must not look up endpoint MAC addresses");
        },
      );
      addTearDown(worker.dispose);

      await worker.restoreSetup();
      await worker.refreshInBackground(() async => home);
      expect(reads, 0);

      expect(await setup.setHomeWifi(device, {home}, enabled: true), isTrue);
      expect(setup.exportProfile(device), isNot(contains('homeWifi')));
      await worker.restoreSetup();
      expect(worker.homeWifi, {home});
      await worker.refreshInBackground(() async => null);
      await worker.refreshInBackground(
        () async => (name: home.name, accessPoint: '02:11:22:33:44:56'),
      );
      await worker.refreshInBackground(
        () async => (name: 'Different Wi-Fi', accessPoint: home.accessPoint),
      );
      expect(reads, 0);

      expect(await setup.setHomeWifi(device, {home}, enabled: false), isTrue);
      expect(setup.homeWifi, {home});
      await worker.refreshInBackground(() async => home);
      expect(reads, 0);
      expect(await setup.setHomeWifi(device, {home}, enabled: true), isTrue);

      await worker.refreshInBackground(() async => home);
      expect(reads, 1);
      expect(await archive.count(), 0);
      reportedSerial = serial;
      await worker.refreshInBackground(() async => home);
      expect(reads, 2);
      expect(
        (await archive.latest(serial))?.energy.details['backgroundSample'],
        1,
      );

      expect(
        await setup.connect('192.168.10.9', expectedSerial: 'OTHER'),
        isTrue,
      );
      expect(setup.homeWifiFor(serial), {home});
      expect(await setup.setHomeWifi(device, {}, enabled: false), isTrue);
      expect(setup.homeWifiFor(serial), isEmpty);
      expect(setup.serial, 'OTHER');
      final nextWorker = Monitor((_) async {
        reads++;
        return sample(0).energy;
      }, archive: archive);
      addTearDown(nextWorker.dispose);
      await nextWorker.restoreSetup();
      await nextWorker.refreshInBackground(() async => home);
      expect(nextWorker.homeWifi, isEmpty);
      expect(reads, 2);
    },
  );

  test('revocation during the final Wi-Fi check prevents a read', () async {
    const device = (address: '192.168.10.8', serial: 'TEST-1');
    const current = (name: 'Mesh', accessPoint: '02:11:22:33:44:55');
    const other = (name: 'Mesh', accessPoint: '02:11:22:33:44:56');
    SharedPreferences.setMockInitialValues({
      'inverter': [device.address, device.serial],
    });
    final setup = Monitor((_) async => sample(0).energy);
    addTearDown(setup.dispose);
    await setup.restoreSetup();
    expect(
      await setup.setHomeWifi(device, {current, other}, enabled: true),
      isTrue,
    );

    var reads = 0;
    final worker = Monitor((_) async {
      reads++;
      return sample(0).energy;
    }, archive: archive);
    addTearDown(worker.dispose);
    await worker.restoreSetup();

    var checks = 0;
    await worker.refreshInBackground(() async {
      if (++checks == 2) {
        // The phone stays connected while the user removes this access point.
        expect(await setup.setHomeWifi(device, {other}, enabled: true), isTrue);
      }
      return current;
    });
    expect(setup.homeWifi, {other});
    expect(reads, 0);
    expect(await archive.count(), 0);
  });

  test(
    'mesh approval survives restart and revocation reaches a running worker',
    () async {
      const device = (address: '192.168.10.8', serial: 'TEST-1');
      const first = (name: 'Mesh', accessPoint: '02:11:22:33:44:55');
      const second = (name: 'Mesh', accessPoint: '02:11:22:33:44:56');
      SharedPreferences.setMockInitialValues({
        'inverterProfilesV2': jsonEncode({
          'active': device.serial,
          'profiles': [
            {
              'address': device.address,
              'serial': device.serial,
              'homeWifi': {
                'name': first.name,
                'accessPoint': first.accessPoint,
                'enabled': true,
              },
            },
          ],
        }),
      });
      final setup = Monitor((_) async => sample(0).energy);
      addTearDown(setup.dispose);
      await setup.restoreSetup();
      expect(setup.homeWifi, {first});
      expect(setup.backgroundSampling, isTrue);
      expect(
        await setup.setHomeWifi(device, {first, second}, enabled: true),
        isTrue,
      );
      var reads = 0;
      final worker = Monitor((_) async {
        reads++;
        return sample(0).energy;
      }, archive: archive);
      addTearDown(worker.dispose);
      await worker.restoreSetup();
      expect(worker.homeWifi, {first, second});
      await worker.refreshInBackground(
        () async => (name: 'Mesh', accessPoint: '02:11:22:33:44:57'),
      );
      expect(reads, 0);
      var checks = 0;
      await worker.refreshInBackground(
        () async => ++checks == 1 ? first : null,
      );
      expect(reads, 0);
      final firstWorker = Monitor(
        (_) async => sample(0).energy,
        archive: archive,
      );
      addTearDown(firstWorker.dispose);
      await firstWorker.restoreSetup();
      await firstWorker.refreshInBackground(() async => first);
      expect(await archive.count(), 1);
      await worker.refreshInBackground(() async {
        expect(
          await setup.setHomeWifi(device, {second}, enabled: true),
          isTrue,
        );
        return first;
      });
      expect(reads, 0);
      await worker.refreshInBackground(() async => second);
      expect(reads, 1);
      expect(
        (await archive.latest(
          device.serial,
        ))?.energy.details['backgroundSample'],
        1,
      );
    },
  );

  test('upgrades a version 1 database and retains existing samples', () async {
    final directory = await Directory.systemTemp.createTemp(
      'rct-archive-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final location = '${directory.path}/archive.sqlite';
    final legacy = await databaseFactoryFfi.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => db.execute('''
          CREATE TABLE samples (
            serial TEXT NOT NULL,
            bucket_ms INTEGER NOT NULL,
            observed_ms INTEGER NOT NULL,
            reading TEXT NOT NULL,
            PRIMARY KEY (serial, bucket_ms)
          )
        '''),
      ),
    );
    final saved = sample(0, solar: 0);
    final timestamp = saved.time.millisecondsSinceEpoch;
    await legacy.insert('samples', {
      'serial': saved.energy.serial,
      'bucket_ms': timestamp,
      'observed_ms': timestamp,
      'reading': jsonEncode(saved.energy.toJson()),
    });
    await legacy.close();

    final upgraded = await EnergyArchive.openAt(
      location,
      factory: databaseFactoryFfi,
    );
    addTearDown(upgraded.close);
    final migrated = EnergyArchive(open: () async => upgraded);
    expect(await upgraded.getVersion(), 4);
    final samples = await migrated.between('TEST-1', from: saved.time);
    expect(samples.single.energy.solarWatts, 0);
    expect(await migrated.sizeBytes(), greaterThan(0));
  });

  test(
    'backup restores other devices once and preserves existing data',
    () async {
      await archive.record(sample(4, solar: 42));
      final backup = await archive.createBackup(settings: {'language': 'en'});
      await archive.record(sample(4, solar: 0));
      final local = await archive.restoreBackup(backup);
      expect(local.added, 0);
      expect((await archive.latest('TEST-1'))!.energy.solarWatts, 0);
      await database.delete('samples');
      final fresh = await archive.restoreBackup(backup);
      expect(fresh.added, 1);
      expect(fresh.settings['language'], 'en');
      expect((await archive.latest('TEST-1'))!.energy.solarWatts, 42);
      expect((await archive.restoreBackup(backup)).added, 0);
    },
  );

  test('rejects a malformed document without committing valid rows', () async {
    final document = jsonEncode({
      'version': 1,
      'settings': {},
      'samples': [
        {
          'observed': sample(4).time.millisecondsSinceEpoch,
          'reading': sample(4).energy.toJson(),
        },
        {'observed': 9000000000000000, 'reading': sample(5).energy.toJson()},
      ],
    });
    await expectLater(archive.restoreBackup(document), throwsFormatException);
    expect(await archive.count(), 0);
  });

  test(
    'restores the latest archived reading when the device is offline',
    () async {
      SharedPreferences.setMockInitialValues({
        'inverter': ['192.168.10.3', 'TEST-1'],
      });
      final saved = sample(4, solar: 0);
      await archive.record(saved);
      final monitor = Monitor(
        (_) async => throw const SocketException('Test inverter is offline'),
        archive: archive,
      );
      addTearDown(monitor.dispose);

      await monitor.restore();

      expect(monitor.error, isNotNull);
      expect(monitor.reading?.time, saved.time);
      expect(monitor.reading?.energy.solarWatts, 0);
      expect(await archive.count(), 1);
    },
  );
}
