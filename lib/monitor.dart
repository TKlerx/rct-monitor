import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diagnostic_log.dart';
import 'energy_reading.dart';
import 'energy_archive.dart';
import 'endpoint_neighbors.dart';
import 'inverter_discovery.dart';
import 'inverter_connection.dart';
import 'huawei_client.dart';
import 'home_wifi.dart';

typedef InverterReader = Future<EnergyReading> Function(String address);
typedef _WifiSampling = ({Set<HomeWifi> points, bool enabled});

class Monitor extends ChangeNotifier {
  Monitor(
    this._read, {
    InverterDiscovery? discover,
    EnergyInverterDiscovery? discoverEnergy,
    this._huaweiRead = readHuaweiEnergyFlow,
    this.readNeighbors,
    this.archive,
  }) : _discover = discover ?? discoverInverters,
       _discoverEnergy =
           discoverEnergy ??
           (discover == null ? discoverEnergyInverters : null);

  static const _preference = 'inverter';
  static const _profilesPreference = 'inverterProfilesV2';
  static const _readingLockName = 'rct_monitor.energy_read';
  final HuaweiReader _huaweiRead;
  final Map<String, InverterConnection> _connections = {};
  final Map<String, _WifiSampling> _homeNetworks = {};
  final InverterReader _read;
  final InverterDiscovery _discover;
  final EnergyInverterDiscovery? _discoverEnergy;
  final EndpointNeighborReader? readNeighbors;
  final EnergyArchive? archive;
  InverterCandidate? _device;
  final Map<String, InverterCandidate> _profiles = {};
  StreamSubscription<DiscoveredInverter>? _search;
  final _discovered = <InverterCandidate, DiscoveredInverter>{};
  final _macChecks = <InverterCandidate>{};
  Completer<void>? _connectionFinished;
  bool _cancelled = false;
  bool _checkingEndpoint = false;
  bool searching = false;
  String? searchMessage;
  List<InverterCandidate> candidates = [];
  EnergySample? reading;
  bool _readInSession = false;
  String? archiveError;
  String? error;
  bool busy = true;
  bool _disposed = false;

  String? get address => _device?.address;
  String? get serial => _device?.serial;
  List<InverterCandidate> get profiles => List.unmodifiable(_profiles.values);
  Set<HomeWifi> homeWifiFor(String? serial) =>
      _homeNetworks[serial]?.points ?? const {};
  Set<HomeWifi> get homeWifi => homeWifiFor(serial);
  bool samplingFor(String? serial) => _homeNetworks[serial]?.enabled ?? false;
  bool get backgroundSampling => samplingFor(serial);
  bool get hasBackgroundSampling =>
      _homeNetworks.values.any((entry) => entry.enabled);

  InverterConnection connectionFor(String? serial) =>
      _connections[serial] ?? const InverterConnection();
  InverterConnection get connection => connectionFor(serial);
  bool get canRecover =>
      !connection.isHuawei ||
      (readNeighbors != null && connection.endpointMac != null);
  bool get live => _readInSession && error == null;
  String discoveredModel(InverterCandidate device) =>
      _discovered[device]?.model ?? 'RCT Power';

  Map<String, Object> exportProfile(InverterCandidate profile) => {
    'address': profile.address,
    'serial': profile.serial,
    ...connectionFor(profile.serial).toJson(),
  };

  Future<void> restore() async {
    await restoreSetup();
    await refresh();
  }

  Future<void> restoreSetup() async {
    await archive?.diagnostics.restore();
    try {
      final settings = await SharedPreferences.getInstance();
      if (_disposed) return;
      final stored = settings.getString(_profilesPreference);
      if (stored != null) {
        final data = jsonDecode(stored);
        if (data is! Map ||
            data['profiles'] is! List ||
            (data['active'] != null && data['active'] is! String)) {
          throw const FormatException('Invalid saved profiles');
        }
        final restored = <String, InverterCandidate>{};
        final connections = <String, InverterConnection>{};
        final homeNetworks = <String, _WifiSampling>{};
        for (final item in data['profiles'] as List) {
          if (item is! Map) {
            throw const FormatException('Invalid saved profile');
          }
          final candidate = _profile(item['address'], item['serial']);
          if (candidate == null) {
            throw const FormatException('Invalid saved profile');
          }
          restored[candidate.serial] = candidate;
          connections[candidate.serial] = InverterConnection.fromJson(item);
          if (_storedHomeWifi(item) case final wifi?) {
            homeNetworks[candidate.serial] = wifi;
          }
        }
        if (data['active'] != null && !restored.containsKey(data['active'])) {
          throw const FormatException('Missing active profile');
        }
        _profiles
          ..clear()
          ..addAll(restored);
        _connections
          ..clear()
          ..addAll(connections);
        _homeNetworks
          ..clear()
          ..addAll(homeNetworks);
        _device = _profiles[data['active']];
      }
      final saved = stored == null ? settings.getStringList(_preference) : null;
      if (saved != null) {
        for (var index = 0; index + 1 < saved.length; index += 2) {
          final candidate = _profile(saved[index], saved[index + 1]);
          if (candidate == null) continue;
          if (index == 0) _device = candidate;
          _profiles.putIfAbsent(candidate.serial, () => candidate);
        }
      }
      if (_device case final device?) {
        try {
          final previous = await archive?.latest(device.serial);
          if (_disposed) return;
          reading = previous;
        } on Exception {
          archiveError =
              'Der letzte gespeicherte Messwert konnte nicht geladen werden.';
        }
      }
    } on Exception {
      error = 'Die gespeicherte Einrichtung konnte nicht geladen werden.';
    }
    busy = false;
    _notify();
  }

  Future<bool> connect(
    String address, {
    String? expectedSerial,
    InverterConnection? connection,
  }) => _update(
    address,
    save: true,
    expectedSerial: expectedSerial,
    config: connection ?? connectionFor(expectedSerial),
  );

  static InverterCandidate? _profile(Object? address, Object? serial) =>
      address is String &&
          isLocalAddress(address) &&
          serial is String &&
          serial.isNotEmpty
      ? (address: address, serial: serial)
      : null;

  Future<bool> _saveProfiles(
    InverterCandidate? active,
    Map<String, InverterCandidate> profiles,
    Map<String, InverterConnection> connections, {
    Map<String, _WifiSampling>? homeNetworks,
  }) async {
    final settings = await SharedPreferences.getInstance();
    if (_disposed) return false;
    if (!await settings.setString(
      _profilesPreference,
      jsonEncode({
        'active': active?.serial,
        'profiles': [
          for (final profile in profiles.values)
            {
              'address': profile.address,
              'serial': profile.serial,
              ...(connections[profile.serial] ?? const InverterConnection())
                  .toJson(),
              if ((homeNetworks ?? _homeNetworks)[profile.serial]
                  case final entry?)
                'homeWifi': {
                  'points': [
                    for (final wifi in entry.points)
                      {'name': wifi.name, 'accessPoint': wifi.accessPoint},
                  ],
                  'enabled': entry.enabled,
                },
            },
        ],
      }),
    )) {
      return false;
    }
    if (_disposed) return false;
    _connections
      ..clear()
      ..addAll(connections);
    _device = active;
    _profiles
      ..clear()
      ..addAll(profiles);
    if (homeNetworks != null) {
      _homeNetworks
        ..clear()
        ..addAll(homeNetworks);
    }
    return true;
  }

  Future<bool> setHomeWifi(
    InverterCandidate device,
    Set<HomeWifi> points, {
    required bool enabled,
  }) async {
    if (busy ||
        searching ||
        _disposed ||
        _profiles[device.serial] != device ||
        (_device != device &&
            (!homeWifiFor(device.serial).containsAll(points) ||
                (enabled && !samplingFor(device.serial))))) {
      return false;
    }
    final networks = {..._homeNetworks};
    if (points.isEmpty) {
      networks.remove(device.serial);
    } else {
      networks[device.serial] = (
        points: Set.unmodifiable(points),
        enabled: enabled,
      );
    }
    busy = true;
    _notify();
    try {
      return await _saveProfiles(
        _device,
        {..._profiles},
        {..._connections},
        homeNetworks: networks,
      );
    } finally {
      busy = false;
      _notify();
    }
  }

  static _WifiSampling? _storedHomeWifi(Map profile) {
    final network = profile['homeWifi'];
    if (network is! Map) return null;
    // Older profiles stored a single pair directly under homeWifi.
    final entries = network.containsKey('points')
        ? network['points']
        : [network];
    if (entries is! List) return null;
    final points = <HomeWifi>{
      for (final entry in entries)
        if (entry is Map) ?parseHomeWifi(entry['name'], entry['accessPoint']),
    };
    return points.isEmpty
        ? null
        : (
            points: Set.unmodifiable(points),
            enabled: network['enabled'] == true,
          );
  }

  Future<void> restoreProfiles(Object? data) async {
    if (data is! List || data.isEmpty) return;
    if (_connectionFinished != null) await _waitForConnection();
    if (busy || searching || _disposed) {
      throw Exception('The monitor is busy');
    }
    final restored = {..._profiles};
    final connections = {..._connections};
    for (final item in data) {
      if (item is! Map) continue;
      if (_profile(item['address'], item['serial']) case final candidate?) {
        final config = InverterConnection.fromJson(item);
        restored.putIfAbsent(candidate.serial, () => candidate);
        connections.putIfAbsent(candidate.serial, () => config);
      }
    }
    busy = true;
    _notify();
    try {
      if (!await _saveProfiles(_device, restored, connections)) {
        throw Exception('Device profiles could not be saved');
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> _waitForConnection() async {
    while (_connectionFinished != null) {
      await _connectionFinished!.future;
    }
  }

  Future<bool> refreshForWifi(InverterCandidate device) async {
    // Returning from Android permissions can start a refresh before we know the Wi-Fi.
    if (_connectionFinished != null) await _waitForConnection();
    return _device == device && await refresh();
  }

  Future<bool> refresh() async {
    final device = _device;
    if (device == null || busy || searching || _checkingEndpoint || _disposed) {
      return false;
    }
    if (await _update(device.address, config: connection)) return true;
    return _device == device && await _recoverUsingMac(device);
  }

  Future<void> refreshInBackground(
    Future<HomeWifi?> Function() currentWifi,
  ) async {
    final device = _device;
    if (device == null || !backgroundSampling || archive == null) {
      return;
    }
    final latest = reading;
    if (latest != null &&
        DateTime.now().difference(latest.time) < EnergyArchive.resolution) {
      return;
    }
    await _update(
      device.address,
      config: connection,
      beforeBackgroundRead: () async {
        final wifi = await currentWifi();
        if (wifi == null || !homeWifi.contains(wifi)) return false;
        final settings = await SharedPreferences.getInstance();
        // Approval can change during either asynchronous Wi-Fi lookup.
        return await _stillApproved(settings, device, wifi) &&
            await currentWifi() == wifi &&
            await _stillApproved(settings, device, wifi);
      },
    );
  }

  Future<bool> _stillApproved(
    SharedPreferences settings,
    InverterCandidate device,
    HomeWifi wifi,
  ) async {
    await settings.reload();
    final stored = settings.getString(_profilesPreference);
    if (stored == null) return false;
    final data = jsonDecode(stored);
    return data is Map &&
        data['active'] == device.serial &&
        data['profiles'] is List &&
        (data['profiles'] as List).any(
          (item) =>
              item is Map &&
              item['serial'] == device.serial &&
              item['address'] == device.address &&
              mapEquals(
                connection.toJson(),
                InverterConnection.fromJson(item).toJson(),
              ) &&
              _allowsWifi(item, wifi),
        );
  }

  static bool _allowsWifi(Map profile, HomeWifi wifi) {
    final stored = _storedHomeWifi(profile);
    return stored != null && stored.enabled && stored.points.contains(wifi);
  }

  void search({bool recover = false}) {
    if (busy || searching || _checkingEndpoint || _disposed) return;
    if (recover) {
      final device = _device;
      if (!canRecover || device == null) return;
      if (readNeighbors != null && connection.endpointMac != null) {
        unawaited(_findSavedInverter(device));
        return;
      }
    }
    _scan(recover: recover);
  }

  Future<void> _findSavedInverter(InverterCandidate device) async {
    if (await _recoverUsingMac(device) ||
        _disposed ||
        _device != device ||
        busy ||
        searching) {
      return;
    }
    if (connection.isHuawei) {
      searchMessage = 'Kein passender Wechselrichter gefunden.';
      _notify();
    } else {
      _scan(recover: true);
    }
  }

  Future<bool> _recoverUsingMac(InverterCandidate device) async {
    final config = connectionFor(device.serial);
    final mac = config.endpointMac;
    if (readNeighbors == null ||
        mac == null ||
        _checkingEndpoint ||
        _disposed) {
      return false;
    }
    _checkingEndpoint = true;
    try {
      final neighbors = await readNeighbors!();
      if (_disposed || _device != device || busy || searching) return false;
      final candidate = neighbors
          .where(
            (entry) =>
                entry.mac == mac &&
                entry.address != device.address &&
                isLocalAddress(entry.address),
          )
          .singleOrNull;
      if (candidate == null ||
          endpointMacAt(neighbors, candidate.address) != mac) {
        return false;
      }
      return await _update(
        candidate.address,
        save: true,
        expectedSerial: device.serial,
        config: config,
        recoveredMac: mac,
      );
    } on Exception {
      return false;
    } finally {
      _checkingEndpoint = false;
    }
  }

  void _scan({required bool recover}) {
    final serial = recover ? _device?.serial : null;
    searching = true;
    _cancelled = false;
    candidates = [];
    _discovered.clear();
    searchMessage = null;
    _notify();
    _search = _discoverWithLock(recover).listen(
      (result) {
        if (_cancelled || _disposed) return;
        final candidate = result.device;
        if (recover) {
          if (candidate.serial == serial) unawaited(_recover(candidate));
        } else if (!_discovered.containsKey(candidate)) {
          _discovered[candidate] = result;
          candidates = [...candidates, candidate];
          _notify();
        }
      },
      onError: (Object error) {
        _finishSearch(
          error is FormatException
              ? error.message
              : 'Die Suche im Heimnetz war nicht möglich.',
        );
      },
      onDone: () => _finishSearch(
        candidates.isEmpty ? 'Kein passender Wechselrichter gefunden.' : null,
      ),
      cancelOnError: true,
    );
  }

  Stream<DiscoveredInverter> _discoverWithLock(bool recover) async* {
    final lock = _tryReadingLock() ?? await _waitForReadingLock();
    if (lock == null) return;
    try {
      if (_cancelled || _disposed) return;
      bool cancelled() => _cancelled || _disposed;
      final scan = !recover ? _discoverEnergy : null;
      yield* scan?.call(cancelled) ??
          _discover(cancelled).map(
            (device) => (
              device: device,
              connection: const InverterConnection(),
              model: 'RCT Power',
            ),
          );
    } finally {
      _releaseReadingLock(lock);
    }
  }

  void _finishSearch(String? message) {
    _search = null;
    searching = false;
    searchMessage = message;
    _notify();
  }

  Future<void> cancelSearch() async {
    final search = _search;
    if (search == null) return;
    _cancelled = true;
    await search.cancel();
    if (identical(search, _search)) _finishSearch(null);
  }

  Future<bool> connectCandidate(InverterCandidate candidate) async {
    await cancelSearch();
    return connect(
      candidate.address,
      expectedSerial: candidate.serial,
      connection: _discovered[candidate]?.connection,
    );
  }

  Future<void> _recover(InverterCandidate candidate) async {
    await connectCandidate(candidate);
  }

  Future<bool> _update(
    String address, {
    bool save = false,
    String? expectedSerial,
    InverterConnection config = const InverterConnection(),
    String? recoveredMac,
    Future<bool> Function()? beforeBackgroundRead,
  }) async {
    if (busy ||
        searching ||
        _disposed ||
        !isLocalAddress(address) ||
        !config.isValid) {
      return false;
    }
    final finished = Completer<void>();
    _connectionFinished = finished;
    busy = true;
    _notify();

    ReceivePort? readingLock;
    FinishDiagnostic? logRead;
    try {
      readingLock = _tryReadingLock();
      if (readingLock == null && beforeBackgroundRead == null) {
        readingLock = await _waitForReadingLock();
      }
      if (readingLock == null || _disposed) return false;
      if (beforeBackgroundRead != null &&
          (!await beforeBackgroundRead() || _disposed)) {
        return false;
      }
      logRead = archive?.diagnostics.begin(
        config,
        background: beforeBackgroundRead != null,
      );
      final result = config.isHuawei
          ? await _huaweiRead(
              address,
              port: config.port,
              unitId: config.unitId,
              mode: config.huaweiMode,
            )
          : await _read(address);
      if (_disposed) return false;
      final requiredSerial = save ? expectedSerial : _device?.serial;
      if (requiredSerial != null && result.serial != requiredSerial) {
        await logRead?.call(null, 'deviceMismatch');
        error =
            'Hier antwortet ein anderer Wechselrichter. '
            'Bitte prüfen Sie die Adresse unter „Wechselrichter-Adresse ändern“.';
        return false;
      }
      await logRead?.call(result, null);
      if (_disposed) return false;
      logRead = null;
      final device = (address: address, serial: result.serial);
      final mac =
          recoveredMac ??
          (beforeBackgroundRead == null
              ? await _readEndpointMac(device, save: save)
              : null);
      if (_disposed) return false;
      if (save || mac != null) {
        final previousMac = _profiles[device.serial] == device
            ? connectionFor(device.serial).endpointMac
            : null;
        final savedConfig = config.withEndpointMac(mac ?? previousMac);
        final saved = await _saveReadingProfile(
          device,
          savedConfig,
          save: save,
        );
        if (!saved && save) {
          error = 'Die Einrichtung konnte nicht gespeichert werden.';
          return false;
        }
        if (_disposed) return false;
      }
      final sample = (energy: result, time: DateTime.now());
      reading = sample;
      _readInSession = true;
      error = null;
      searchMessage = null;
      try {
        await archive?.record(sample, background: beforeBackgroundRead != null);
        archiveError = null;
      } on Exception {
        archiveError =
            'Der Messwert konnte nicht im Archiv gespeichert werden.';
      }
      return true;
    } on SocketException catch (exception) {
      await logRead?.call(null, 'connection');
      // Android uses the Linux error number for a refused TCP connection.
      error = config.isHuawei && exception.osError?.errorCode == 111
          ? 'Der Modbus-TCP-Port lehnt die Verbindung ab. '
                'Prüfen Sie in FusionSolar, ob Modbus TCP am Wechselrichter, '
                'Smart Dongle oder EMMA aktiviert ist.'
          : 'Keine Verbindung zur Anlage. Prüfen Sie das Heim-WLAN '
                'und die Adresse des Wechselrichters.';
    } on TimeoutException {
      await logRead?.call(null, 'timeout');
      error =
          'Der Wechselrichter antwortet nicht. Prüfen Sie, ob er '
          'erreichbar ist, und versuchen Sie es erneut.';
    } on FormatException {
      await logRead?.call(null, 'invalidResponse');
      error =
          'Die Anlage sendet keine lesbaren Messwerte. '
          'Bitte prüfen Sie Hersteller, Geräteadresse und Verbindungseinstellungen.';
    } on Exception {
      await logRead?.call(null, 'readFailed');
      error = 'Die Daten konnten nicht abgerufen werden.';
    } finally {
      if (readingLock != null) _releaseReadingLock(readingLock);
      busy = false;
      _connectionFinished = null;
      finished.complete();
      _notify();
    }
    return false;
  }

  Future<String?> _readEndpointMac(
    InverterCandidate device, {
    required bool save,
  }) async {
    final neighbors = readNeighbors;
    if (neighbors == null) return null;
    final firstRead = _macChecks.add(device);
    if (!save && (connection.endpointMac != null || !firstRead)) {
      return null;
    }
    try {
      return endpointMacAt(await neighbors(), device.address);
    } on Exception {
      return null;
    }
  }

  Future<bool> _saveReadingProfile(
    InverterCandidate device,
    InverterConnection config, {
    required bool save,
  }) async {
    final networks = {..._homeNetworks};
    if (save &&
        (_profiles[device.serial] != device ||
            !mapEquals(
              connectionFor(device.serial).withEndpointMac(null).toJson(),
              config.withEndpointMac(null).toJson(),
            ))) {
      networks.remove(device.serial);
    }
    try {
      return await _saveProfiles(
        device,
        {..._profiles, device.serial: device},
        {..._connections, device.serial: config},
        homeNetworks: networks,
      );
    } on Exception {
      return false;
    }
  }

  static void _releaseReadingLock(ReceivePort port) {
    IsolateNameServer.removePortNameMapping(_readingLockName);
    port.close();
  }

  static ReceivePort? _tryReadingLock() {
    final port = ReceivePort();
    if (IsolateNameServer.registerPortWithName(
      port.sendPort,
      _readingLockName,
    )) {
      return port;
    }
    port.close();
    return null;
  }

  Future<ReceivePort?> _waitForReadingLock() async {
    final elapsed = Stopwatch()..start();
    while (elapsed.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_disposed || (searching && _cancelled)) return null;
      final port = _tryReadingLock();
      if (port != null) return port;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_search?.cancel());
    super.dispose();
  }
}

typedef HuaweiReader =
    Future<EnergyReading> Function(
      String address, {
      int port,
      int unitId,
      HuaweiConnectionMode mode,
    });
