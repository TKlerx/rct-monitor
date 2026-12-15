import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'energy_archive.dart';
import 'home_wifi.dart';
import 'monitor.dart';
import 'rct_client.dart';

const _jobName = 'trusted-home-energy-sampling';

Future<bool> requestBackgroundWifiAccess() async {
  // Android requires the foreground and background grants in separate requests.
  if (!await Permission.locationWhenInUse.request().isGranted) return false;
  return Permission.locationAlways.request().isGranted;
}

Future<HomeWifi?> currentHomeWifi() async {
  if (!await Permission.locationAlways.isGranted) return null;
  final connection = await Connectivity().checkConnectivity();
  if (!connection.contains(ConnectivityResult.wifi) ||
      connection.contains(ConnectivityResult.vpn)) {
    return null;
  }
  final wifi = NetworkInfo();
  final accessPoint = await wifi.getWifiBSSID();
  final name = await wifi.getWifiName();
  if (name == null || accessPoint != await wifi.getWifiBSSID()) return null;
  final ssid = name.length >= 2 && name.startsWith('"') && name.endsWith('"')
      ? name.substring(1, name.length - 1)
      : name;
  return parseHomeWifi(ssid, accessPoint);
}

Future<void> scheduleBackgroundSampling(bool enabled) async {
  if (!Platform.isAndroid) return;
  final workmanager = Workmanager();
  if (!enabled) {
    await workmanager.cancelByUniqueName(_jobName);
    return;
  }
  await workmanager.initialize(backgroundSamplingDispatcher);
  // Let the worker check Wi-Fi itself, including networks without internet.
  await workmanager.registerPeriodicTask(
    _jobName,
    _jobName,
    frequency: const Duration(minutes: 15),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

@pragma('vm:entry-point')
void backgroundSamplingDispatcher() {
  Monitor? activeMonitor;
  Future<void>? activeRead;
  var stopped = false;
  Workmanager().executeTask(
    (name, _) async {
      if (name != _jobName) return true;
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.reload();
        if (stopped) return true;
        final monitor = Monitor(readEnergyFlow, archive: EnergyArchive.shared);
        activeMonitor = monitor;
        await monitor.restoreSetup();
        if (!stopped) {
          await (activeRead = monitor.refreshInBackground(currentHomeWifi));
        }
      } on Exception {
        // The next periodic run can retry an unavailable network or device.
      } finally {
        activeMonitor?.dispose();
        activeMonitor = null;
      }
      return true;
    },
    onTaskStopped: (_, _) async {
      stopped = true;
      activeMonitor?.dispose();
      activeMonitor = null;
      await activeRead;
    },
  );
}
