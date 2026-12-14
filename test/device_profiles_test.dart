import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/endpoint_neighbors.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/inverter_connection.dart';
import 'package:rct_monitor/monitor.dart';
import 'package:rct_monitor/wallbox_client.dart';
import 'package:rct_monitor/wallbox_monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Risks: migration or profile switching silently selects the wrong protocol;
  // failed reads must preserve the previous device and last successful sample.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // A refused Huawei port should guide the user to the device setting
  // and must not save an unverified profile.
  test(
    'reports a refused Huawei Modbus port without saving a profile',
    () async {
      final monitor = Monitor(
        (_) async => throw StateError('Unexpected RCT read'),
        huaweiRead:
            (
              _, {
              port = 502,
              unitId = 1,
              mode = HuaweiConnectionMode.automatic,
            }) async {
              throw const SocketException(
                'Synthetic refusal',
                osError: OSError('Synthetic refusal', 111),
              );
            },
      );
      addTearDown(monitor.dispose);
      await monitor.restoreSetup();

      expect(
        await monitor.connect(
          '192.168.10.3',
          connection: const InverterConnection.huawei(),
        ),
        isFalse,
      );
      expect(
        monitor.error,
        contains('Modbus-TCP-Port lehnt die Verbindung ab'),
      );
      expect(monitor.error, contains('FusionSolar'));
      expect(monitor.profiles, isEmpty);
    },
  );

  test(
    'legacy RCT profile and Huawei settings survive restart and switching',
    () async {
      SharedPreferences.setMockInitialValues({
        'inverter': ['192.168.10.2', 'RCT-TEST'],
      });
      final huaweiCalls = <(String, int, int)>[];
      Future<EnergyReading> rct(String host) async =>
          const EnergyReading(serial: 'RCT-TEST', inverterAcWatts: 0);
      Future<EnergyReading> huawei(
        String host, {
        int port = 502,
        int unitId = 1,
        HuaweiConnectionMode mode = HuaweiConnectionMode.automatic,
      }) async {
        huaweiCalls.add((host, port, unitId));
        return const EnergyReading(serial: 'HUAWEI-TEST', inverterAcWatts: 50);
      }

      final initial = Monitor(rct, huaweiRead: huawei);
      addTearDown(initial.dispose);
      await initial.restore();
      expect(initial.connection.isHuawei, isFalse);
      expect(
        await initial.connect(
          '192.168.10.3',
          connection: const InverterConnection.huawei(port: 6607, unitId: 0),
        ),
        isTrue,
      );
      final restarted = Monitor(rct, huaweiRead: huawei);
      addTearDown(restarted.dispose);
      await restarted.restore();
      expect(restarted.serial, 'HUAWEI-TEST');
      expect(restarted.connection.port, 6607);
      expect(restarted.connection.unitId, 0);
      expect(huaweiCalls, [
        ('192.168.10.3', 6607, 0),
        ('192.168.10.3', 6607, 0),
      ]);
      expect(
        await restarted.connectCandidate(
          restarted.profiles.firstWhere((p) => p.serial == 'RCT-TEST'),
        ),
        isTrue,
      );
      expect(restarted.serial, 'RCT-TEST');
      expect(restarted.connection.isHuawei, isFalse);
    },
  );

  test(
    'profile backup carries Huawei transport settings without connecting',
    () async {
      final source = Monitor(
        (_) async => throw StateError('Unexpected RCT read'),
        huaweiRead:
            (
              _, {
              port = 502,
              unitId = 1,
              mode = HuaweiConnectionMode.automatic,
            }) async =>
                const EnergyReading(serial: 'HW-TEST', inverterAcWatts: 0),
      );
      addTearDown(source.dispose);
      await source.restoreSetup();
      await source.connect(
        '192.168.10.3',
        connection: const InverterConnection.huawei(port: 6607, unitId: 4),
      );
      final data = source.profiles.map(source.exportProfile).toList();
      SharedPreferences.setMockInitialValues({});
      final target = Monitor(
        (_) async => throw StateError('Unexpected network request'),
      );
      addTearDown(target.dispose);
      await target.restoreSetup();
      await target.restoreProfiles(data);
      expect(target.address, isNull);
      expect(target.connectionFor('HW-TEST').port, 6607);
      expect(target.connectionFor('HW-TEST').unitId, 4);
      expect(target.connectionFor('HW-TEST').isHuawei, isTrue);
    },
  );

  test(
    'MAC recovery saves a gateway address only after verifying its serial',
    () async {
      const oldAddress = '192.168.10.3';
      const newAddress = '192.168.10.4';
      const mac = '02:11:22:33:44:55';
      const serial = 'EMMA-TEST';
      var readableAddress = oldAddress;
      var reportedSerial = serial;
      final neighbors = <EndpointNeighbor>{(address: oldAddress, mac: mac)};
      final calls = <String>[];

      Monitor createMonitor() => Monitor(
        (_) async => throw StateError('Unexpected RCT read'),
        readNeighbors: () async => neighbors,
        huaweiRead:
            (
              address, {
              port = 502,
              unitId = 1,
              mode = HuaweiConnectionMode.automatic,
            }) async {
              calls.add(address);
              expect(port, 6607);
              expect(unitId, 0);
              expect(mode, HuaweiConnectionMode.emma);
              if (address != readableAddress) {
                throw const SocketException('Synthetic outage');
              }
              return EnergyReading(serial: reportedSerial, inverterAcWatts: 10);
            },
      );

      final setup = createMonitor();
      addTearDown(setup.dispose);
      await setup.restoreSetup();
      expect(
        await setup.connect(
          oldAddress,
          connection: const InverterConnection.huawei(
            port: 6607,
            unitId: 0,
            huaweiMode: HuaweiConnectionMode.emma,
          ),
        ),
        isTrue,
      );
      expect(setup.connection.endpointMac, mac);

      final monitor = createMonitor();
      addTearDown(monitor.dispose);
      await monitor.restoreSetup();
      expect(monitor.connection.endpointMac, mac);
      expect(monitor.canRecover, isTrue);
      readableAddress = newAddress;
      neighbors.addAll([
        (address: newAddress, mac: mac),
        (address: '192.168.10.5', mac: mac),
      ]);
      calls.clear();
      await monitor.refresh();
      expect(calls, [oldAddress]);

      neighbors.remove((address: '192.168.10.5', mac: mac));
      calls.clear();
      reportedSerial = 'WRONG-GATEWAY';
      await monitor.refresh();
      expect(calls, [oldAddress, newAddress]);
      expect(monitor.address, oldAddress);
      expect(monitor.reading, isNull);

      reportedSerial = serial;
      await monitor.refresh();
      expect(monitor.address, newAddress);
      expect(monitor.reading?.energy.serial, serial);
      final restarted = createMonitor();
      addTearDown(restarted.dispose);
      await restarted.restoreSetup();
      expect(restarted.address, newAddress);
      expect(restarted.connection.endpointMac, mac);
      expect(restarted.connection.huaweiMode, HuaweiConnectionMode.emma);
    },
  );

  test(
    'a legacy profile learns its endpoint MAC after a successful read',
    () async {
      const address = '192.168.10.2';
      const mac = '02:11:22:33:44:55';
      SharedPreferences.setMockInitialValues({
        'inverter': [address, 'RCT-TEST'],
      });
      final monitor = Monitor(
        (_) async =>
            const EnergyReading(serial: 'RCT-TEST', inverterAcWatts: 0),
        readNeighbors: () async => {(address: address, mac: mac)},
      );
      addTearDown(monitor.dispose);
      await monitor.restore();
      expect(monitor.connection.endpointMac, mac);
      expect(
        monitor.exportProfile(monitor.profiles.single)['endpointMac'],
        mac,
      );
    },
  );

  test(
    'Huawei failure and wrong identity preserve the active RCT profile',
    () async {
      var failed = false;
      final monitor = Monitor(
        (_) async => const EnergyReading(serial: 'RCT', inverterAcWatts: 10),
        huaweiRead:
            (
              _, {
              port = 502,
              unitId = 1,
              mode = HuaweiConnectionMode.automatic,
            }) async {
              if (failed) throw TimeoutException('Synthetic timeout');
              return const EnergyReading(
                serial: 'DIFFERENT',
                inverterAcWatts: 0,
              );
            },
      );
      addTearDown(monitor.dispose);
      await monitor.restoreSetup();
      await monitor.connect('192.168.10.2');
      final previous = monitor.reading;
      expect(
        await monitor.connect(
          '192.168.10.3',
          expectedSerial: 'EXPECTED',
          connection: const InverterConnection.huawei(),
        ),
        isFalse,
      );
      failed = true;
      expect(
        await monitor.connect(
          '192.168.10.3',
          connection: const InverterConnection.huawei(),
        ),
        isFalse,
      );
      expect(monitor.serial, 'RCT');
      expect(monitor.connection.isHuawei, isFalse);
      expect(monitor.reading, same(previous));
      expect(monitor.profiles, hasLength(1));
    },
  );

  test(
    'invalid imported manufacturer is rejected before profile mutation',
    () async {
      final monitor = Monitor((_) async => throw StateError('Unexpected read'));
      addTearDown(monitor.dispose);
      await monitor.restoreSetup();
      await expectLater(
        monitor.restoreProfiles([
          {
            'address': '192.168.10.3',
            'serial': 'TEST',
            'manufacturer': 'unsupported',
          },
        ]),
        throwsFormatException,
      );
      expect(monitor.profiles, isEmpty);
    },
  );

  for (final malformed in [
    '[]',
    '{"active":17,"profiles":[]}',
    '{"active":null,"profiles":[{}]}',
  ]) {
    test('malformed stored profiles stay disconnected: $malformed', () async {
      SharedPreferences.setMockInitialValues({'inverterProfilesV2': malformed});
      final monitor = Monitor((_) async => throw StateError('Unexpected read'));
      addTearDown(monitor.dispose);
      await monitor.restore();
      expect(monitor.busy, isFalse);
      expect(monitor.address, isNull);
      expect(monitor.profiles, isEmpty);
      expect(monitor.error, isNotNull);
    });
  }
  test(
    'malformed wallbox profile reports an error without connecting',
    () async {
      SharedPreferences.setMockInitialValues({'wallboxConnectionV1': '[]'});
      final monitor = WallboxMonitor(
        read: (_, {port = 502, unitId = 0}) async =>
            throw StateError('Unexpected read'),
      );
      addTearDown(monitor.dispose);
      await monitor.restore();
      expect(monitor.connection, isNull);
      expect(monitor.error, isNotNull);
    },
  );

  const measurement = WallboxReading(
    watts: 11000,
    volts: [230, 230, 230],
    amps: [16, 16, 16],
  );
  test(
    'wallbox retries serialize, persist and retain stale readings on failure',
    () async {
      var fail = false;
      var calls = 0;
      final monitor = WallboxMonitor(
        read: (_, {port = 502, unitId = 0}) async {
          calls++;
          if (fail) throw TimeoutException('Synthetic timeout');
          return measurement;
        },
      );
      addTearDown(monitor.dispose);
      expect(
        await monitor.connect(
          const WallboxConnection(address: '192.168.10.4', unitId: 255),
        ),
        isTrue,
      );
      expect(monitor.reading, same(measurement));
      final time = monitor.lastSuccess;
      fail = true;
      await Future.wait([monitor.refresh(), monitor.refresh()]);
      expect(calls, 2);
      expect(monitor.reading, same(measurement));
      expect(monitor.lastSuccess, time);
      expect(monitor.error, isNotNull);
      final restored = WallboxMonitor(
        read: (_, {port = 502, unitId = 0}) async =>
            throw StateError('No automatic network request'),
      );
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.connection?.unitId, 255);
      expect(restored.connection?.address, '192.168.10.4');
      expect(restored.reading, isNull);
      await restored.disconnect();
      expect(restored.connection, isNull);
      expect(restored.reading, isNull);
    },
  );

  test('invalid wallbox address does not trigger a device request', () async {
    final monitor = WallboxMonitor(
      read: (_, {port = 502, unitId = 0}) async =>
          throw StateError('Unexpected network request'),
    );
    addTearDown(monitor.dispose);
    expect(
      await monitor.connect(const WallboxConnection(address: '203.0.113.1')),
      isFalse,
    );
    expect(
      await monitor.connect(
        const WallboxConnection(address: '192.168.10.4', unitId: 248),
      ),
      isFalse,
    );
    expect(monitor.connection, isNull);
  });
}
