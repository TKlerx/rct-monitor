import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import 'ui_text.dart';

import 'app_settings.dart';
import 'archive_documents.dart';
import 'background_sampling.dart';
import 'demo_page.dart';
import 'diagnostic_log.dart';
import 'energy_archive.dart';
import 'home_button.dart';
import 'home_wifi.dart';
import 'inverter_discovery.dart';
import 'monitor.dart';
import 'huawei_setup_guide.dart';
import 'wallbox_monitor.dart';
import 'wallbox_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    this.archive,
    this.monitor,
    this.wallbox,
    this.requestWifiAccess = requestBackgroundWifiAccess,
    this.readWifi = currentHomeWifi,
  });

  final AppSettings settings;
  final EnergyArchive? archive;
  final Monitor? monitor;
  final WallboxMonitor? wallbox;
  final Future<bool> Function() requestWifiAccess;
  final Future<HomeWifi?> Function() readWifi;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;
  bool _confirmingWifi = false;
  Future<int>? _count;
  Future<int>? _size;
  String? _connectingProfile;
  ({String serial, String message})? _profileError;

  @override
  void initState() {
    super.initState();
    _count = widget.archive?.count();
    _size = widget.archive?.sizeBytes();
  }

  Future<void> _selectProfile(
    Monitor monitor,
    InverterCandidate profile,
  ) async {
    setState(() {
      _connectingProfile = profile.serial;
      _profileError = null;
    });
    final connected = await monitor.connect(
      profile.address,
      expectedSerial: profile.serial,
    );
    if (!mounted) return;
    setState(() {
      _connectingProfile = null;
      if (monitor.error case final message? when !connected) {
        _profileError = (serial: profile.serial, message: message);
      }
    });
  }

  Future<void> _setBackgroundSampling(
    Monitor monitor,
    bool enabled, {
    InverterCandidate? profile,
    HomeWifi? remove,
  }) async {
    final address = profile?.address ?? monitor.address;
    final serial = profile?.serial ?? monitor.serial;
    if (address == null || serial == null || _confirmingWifi) return;
    final device = (address: address, serial: serial);
    setState(() => _confirmingWifi = true);
    try {
      final points = {...monitor.homeWifiFor(serial)};
      if (remove != null) {
        if (!await _confirm(
          'Zugangspunkt entfernen?',
          Text('${remove.name}\n${remove.accessPoint}'),
        )) {
          return;
        }
        points.remove(remove);
      } else if (enabled) {
        if (!await _confirm(
          'Hintergrundmessung einrichten',
          const AppText(
            'Solaranlage verwendet den Android-Standortzugriff, um WLAN-Namen und Zugangspunktkennung zu lesen, auch wenn die App geschlossen ist oder nicht verwendet wird. So speichert die App Hintergrundmesswerte nur im bestätigten Heim-WLAN. Die WLAN-Daten bleiben auf diesem Gerät. Die App liest keine GPS-Koordinaten.',
          ),
        )) {
          return;
        }
        if (!await widget.requestWifiAccess()) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const AppText(
                  'Erlaube in Android den präzisen Standortzugriff „Immer zulassen“ und versuche es erneut.',
                ),
                action: SnackBarAction(
                  label: context.tr('Android-Einstellungen'),
                  onPressed: openAppSettings,
                ),
              ),
            );
          }
          return;
        }
        final wifi = await widget.readWifi();
        if (monitor.backgroundSampling && points.contains(wifi)) {
          _showMessage('Dieser Zugangspunkt ist bereits bestätigt.');
          return;
        }
        if (wifi == null ||
            !await monitor.refreshForWifi(device) ||
            await widget.readWifi() != wifi) {
          _showMessage(
            'WLAN oder Wechselrichter konnten nicht bestätigt werden.',
          );
          return;
        }
        if (!await _confirm(
          'Heim-WLAN bestätigen',
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(wifi.name),
              Text(wifi.accessPoint),
              const SizedBox(height: 8),
              const AppText(
                'Diesen Zugangspunkt für Hintergrundmessungen dieses Wechselrichters verwenden?',
              ),
            ],
          ),
        )) {
          return;
        }
        if (await widget.readWifi() != wifi) {
          _showMessage(
            'WLAN oder Wechselrichter konnten nicht bestätigt werden.',
          );
          return;
        }
        points.add(wifi);
        // Schedule first. A worker cannot poll until the confirmed profile is saved.
        await scheduleBackgroundSampling(true);
      }
      if (!mounted) return;
      if (!await monitor.setHomeWifi(device, points, enabled: enabled)) {
        _showMessage('Die Einstellung konnte nicht gespeichert werden.');
        return;
      }
      if (!monitor.hasBackgroundSampling) {
        await scheduleBackgroundSampling(false);
      }
    } on Exception {
      _showMessage('Die Hintergrundmessung konnte nicht eingerichtet werden.');
    } finally {
      if (mounted) setState(() => _confirmingWifi = false);
    }
  }

  Future<bool> _confirm(String title, Widget content) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: AppText(title),
            content: content,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const AppText('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const AppText('Bestätigen'),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _openPrivacyPolicy() async {
    const channel = MethodChannel('rct_monitor/privacy');
    final opened = await channel.invokeMethod<bool>('openPrivacyPolicy');
    if (!mounted || opened == true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: AppText('Der Browser konnte nicht geöffnet werden.'),
      ),
    );
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: AppText(message)));
    }
  }

  Future<void> _changeLog(Future<void> Function() change) async {
    setState(() => _busy = true);
    try {
      await change();
    } on Exception {
      if (mounted) _showMessage('Protokoll konnte nicht geändert werden.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportLog(DiagnosticLog log) async {
    setState(() => _busy = true);
    try {
      if (await saveArchiveDocument(
            'solar-local-diagnostics.json',
            'application/json',
            await log.exportJson(),
          ) &&
          mounted) {
        _showMessage('Diagnoseprotokoll gespeichert.');
      }
    } on Exception {
      if (mounted) _showMessage('Protokoll konnte nicht gespeichert werden.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectLogLimit(DiagnosticLog log, int? value) async {
    if (value == null || value == log.limit) return;
    if (value < log.limit &&
        !await _confirm(
          'Protokoll verkleinern?',
          const AppText(
            'Ältere Einträge über dem neuen Limit werden sofort gelöscht. Das Messwertarchiv bleibt erhalten.',
          ),
        )) {
      return;
    }
    if (mounted) await _changeLog(() => log.setLimit(value));
  }

  String _logSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${context.number(bytes / 1024, decimals: 1)} KiB';
    }
    return '${context.number(bytes / (1024 * 1024), decimals: 2)} MiB';
  }

  Widget _logControls(DiagnosticLog log) => ExpansionTile(
    key: const ValueKey('diagnosticLog'),
    tilePadding: EdgeInsets.zero,
    title: const AppText('Diagnoseprotokoll'),
    subtitle: log.unavailable
        ? const AppText('Protokoll nicht verfügbar')
        : Text(
            '${context.tr(log.recording ? 'Aufnahme läuft' : 'Aufnahme aus')} · ${context.number(log.count)} / ${context.number(log.limit)}',
          ),
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const AppText('Dauerhaft protokollieren'),
        subtitle: const AppText(
          'Bei vollem Protokoll wird der älteste Eintrag ersetzt. Nur vertraulich teilen.',
        ),
        value: log.recording,
        onChanged: _busy
            ? null
            : (value) => _changeLog(() => log.setEnabled(value)),
      ),
      InputDecorator(
        decoration: InputDecoration(labelText: context.tr('Maximale Einträge')),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            isExpanded: true,
            isDense: true,
            value: log.limit,
            items: [
              for (final limit in DiagnosticLog.presets)
                DropdownMenuItem(
                  value: limit,
                  child: Text(context.number(limit)),
                ),
            ],
            onChanged: _busy || log.unavailable
                ? null
                : (value) => _selectLogLimit(log, value),
          ),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const AppText('Größe der JSON-Einträge'),
        subtitle: Text(log.unavailable ? '—' : _logSize(log.sizeBytes)),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const AppText('Ältester Eintrag'),
        subtitle: Text(
          log.oldest == null || log.unavailable
              ? '—'
              : context.readingTime(log.oldest!.toLocal()),
        ),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: _busy || log.count == 0 ? null : () => _exportLog(log),
            child: const AppText('JSON speichern'),
          ),
          TextButton(
            onPressed: _busy || log.count == 0
                ? null
                : () async {
                    if (await _confirm(
                          'Protokoll löschen?',
                          const AppText(
                            'Die Messwerte im Archiv bleiben erhalten.',
                          ),
                        ) &&
                        mounted) {
                      await _changeLog(log.clear);
                    }
                  },
            child: const AppText('Protokoll löschen'),
          ),
        ],
      ),
    ],
  );

  Future<void> _backup({required bool restore}) async {
    final archive = widget.archive;
    if (archive == null) return;
    setState(() => _busy = true);
    String? message;
    try {
      if (restore) {
        final contents = await openArchiveBackup();
        if (contents != null) {
          final imported = await archive.restoreBackup(contents);
          await widget.settings.update(imported.settings);
          _count = archive.count();
          _size = archive.sizeBytes();
          message = '${imported.added} Messungen wiederhergestellt.';
          try {
            await widget.monitor?.restoreProfiles(imported.settings['devices']);
            await widget.wallbox?.restoreConnection(
              imported.settings['wallbox'],
            );
          } on Exception {
            message =
                'Messungen wiederhergestellt. Geräteprofile konnten nicht vollständig gespeichert werden.';
          }
        }
      } else {
        final contents = await archive.createBackup(
          settings: {
            ...widget.settings.toJson(),
            if (widget.wallbox?.connection case final config?)
              'wallbox': config.toJson(),
            if (widget.monitor case final monitor?)
              'devices': [
                for (final profile in monitor.profiles)
                  monitor.exportProfile(profile),
              ],
          },
        );
        if (await saveArchiveDocument(
          'rct-monitor-backup.json',
          'application/json',
          contents,
        )) {
          message = 'Sicherung gespeichert.';
        }
      }
    } on Exception {
      message = restore
          ? 'Die Sicherung konnte nicht gelesen werden.'
          : 'Die Sicherung konnte nicht gespeichert werden.';
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (message != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: AppText(message)));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        leading: const HomeButton(),
        title: const AppText('Einstellungen'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _section(context, 'Geräte und Verbindungen', [
                  if (widget.monitor case final monitor?)
                    ListenableBuilder(
                      listenable: monitor,
                      builder: (context, _) => Column(
                        children: [
                          if (defaultTargetPlatform == TargetPlatform.android &&
                              monitor.serial != null &&
                              widget.archive != null) ...[
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const AppText('Im Hintergrund messen'),
                              subtitle: Text(
                                monitor.homeWifi.isNotEmpty
                                    ? monitor.homeWifi
                                          .map((wifi) => wifi.name)
                                          .toSet()
                                          .join(', ')
                                    : context.tr(
                                        'Nur am bestätigten Heim-WLAN',
                                      ),
                              ),
                              value: monitor.backgroundSampling,
                              onChanged:
                                  _confirmingWifi ||
                                      monitor.searching ||
                                      monitor.busy
                                  ? null
                                  : (enabled) => _setBackgroundSampling(
                                      monitor,
                                      enabled,
                                    ),
                            ),
                            if (monitor.backgroundSampling)
                              TextButton.icon(
                                icon: const Icon(Icons.add),
                                label: const AppText(
                                  'Aktuellen Zugangspunkt hinzufügen',
                                ),
                                onPressed:
                                    _confirmingWifi ||
                                        monitor.searching ||
                                        monitor.busy
                                    ? null
                                    : () =>
                                          _setBackgroundSampling(monitor, true),
                              ),
                          ],
                          if (monitor.profiles.isNotEmpty)
                            ExpansionTile(
                              key: const ValueKey('savedInverters'),
                              tilePadding: EdgeInsets.zero,
                              title: const AppText(
                                'Gespeicherte Wechselrichter',
                              ),
                              children: [
                                for (final profile in monitor.profiles) ...[
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(profile.serial),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${monitor.connectionFor(profile.serial).label} · ${profile.address}',
                                        ),
                                        if (_connectingProfile ==
                                            profile.serial)
                                          const AppText(
                                            'Verbindung wird geprüft …',
                                          ),
                                        if (_profileError case final error?
                                            when error.serial == profile.serial)
                                          AppText(error.message),
                                      ],
                                    ),
                                    selected: profile.serial == monitor.serial,
                                    trailing: profile.serial == monitor.serial
                                        ? const Icon(Icons.check)
                                        : const Icon(Icons.chevron_right),
                                    onTap:
                                        monitor.busy ||
                                            monitor.searching ||
                                            profile.serial == monitor.serial
                                        ? null
                                        : () =>
                                              _selectProfile(monitor, profile),
                                  ),
                                  for (final wifi in monitor.homeWifiFor(
                                    profile.serial,
                                  ))
                                    ListTile(
                                      leading: const Icon(Icons.wifi),
                                      title: Text(wifi.name),
                                      subtitle: Text(wifi.accessPoint),
                                      trailing: IconButton(
                                        tooltip: context.tr(
                                          'Zugangspunkt entfernen',
                                        ),
                                        icon: const Icon(Icons.wifi_off),
                                        onPressed:
                                            _confirmingWifi ||
                                                monitor.busy ||
                                                monitor.searching
                                            ? null
                                            : () => _setBackgroundSampling(
                                                monitor,
                                                monitor.samplingFor(
                                                  profile.serial,
                                                ),
                                                profile: profile,
                                                remove: wifi,
                                              ),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ExpansionTile(
                            key: const ValueKey('connectionDiagnostics'),
                            tilePadding: EdgeInsets.zero,
                            title: const AppText('Verbindungsdiagnose'),
                            children: [
                              ListTile(
                                title: const AppText('Hersteller'),
                                subtitle: Text(monitor.connection.label),
                              ),
                              ListTile(
                                title: const AppText('IP-Adresse'),
                                subtitle: Text(monitor.address ?? '—'),
                              ),
                              if (monitor.connection.endpointMac
                                  case final mac?)
                                ListTile(
                                  title: const AppText(
                                    'MAC-Adresse des Endpunkts',
                                  ),
                                  subtitle: Text(mac),
                                ),
                              ListTile(
                                title: const AppText('Seriennummer'),
                                subtitle: Text(monitor.serial ?? '—'),
                              ),
                              if (monitor.error case final error?)
                                AppText(error),
                              if (monitor.archiveError case final error?)
                                AppText(error),
                              if (monitor.reading case final reading?) ...[
                                if (reading.energy.deviceName case final name?)
                                  ListTile(
                                    title: const AppText('Gerätename'),
                                    subtitle: Text(name),
                                  ),
                                if (reading.energy.firmwareVersion
                                    case final version?)
                                  ListTile(
                                    title: const AppText('Firmware-Version'),
                                    subtitle: Text(version),
                                  ),
                                ListTile(
                                  title: const AppText(
                                    'Letzter erfolgreicher Abruf',
                                  ),
                                  subtitle: Text(
                                    context.readingTime(reading.time),
                                  ),
                                ),
                              ],
                              TextButton(
                                onPressed:
                                    monitor.address == null ||
                                        monitor.busy ||
                                        monitor.searching
                                    ? null
                                    : monitor.refresh,
                                child: const AppText('Verbindung prüfen'),
                              ),
                            ],
                          ),
                          if (widget.archive case final archive?)
                            _logControls(archive.diagnostics),
                        ],
                      ),
                    ),
                  if (widget.wallbox case final wallbox?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.ev_station_outlined),
                      title: const AppText('Wallbox'),
                      subtitle: Text(
                        wallbox.connection?.address ??
                            context.tr(
                              widget
                                          .monitor
                                          ?.reading
                                          ?.energy
                                          .details['wallboxPresent'] ==
                                      1
                                  ? 'Über Huawei EMMA verbunden'
                                  : 'Nicht verbunden',
                            ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => WallboxPage(
                            monitor: wallbox,
                            viaEmma:
                                widget
                                    .monitor
                                    ?.reading
                                    ?.energy
                                    .details['wallboxPresent'] ==
                                1,
                          ),
                        ),
                      ),
                    ),
                ]),
                _section(context, 'Anzeige und Aktualisierung', [
                  DropdownButtonFormField<int>(
                    decoration: InputDecoration(
                      labelText: context.tr('Aktualisierungsintervall'),
                    ),
                    initialValue: widget.settings.interval,
                    isExpanded: true,
                    items: [
                      for (final seconds in AppSettings.intervals)
                        DropdownMenuItem(
                          value: seconds,
                          child: AppText('$seconds s'),
                        ),
                    ],
                    onChanged: (value) =>
                        widget.settings.update({'interval': value}),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<ThemeMode>(
                    decoration: InputDecoration(
                      labelText: context.tr('Darstellung'),
                    ),
                    initialValue: widget.settings.theme,
                    isExpanded: true,
                    items: [
                      for (final (mode, label) in const [
                        (ThemeMode.system, 'System'),
                        (ThemeMode.light, 'Hell'),
                        (ThemeMode.dark, 'Dunkel'),
                      ])
                        DropdownMenuItem(value: mode, child: AppText(label)),
                    ],
                    onChanged: (value) =>
                        widget.settings.update({'theme': value!.name}),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: context.tr('Sprache'),
                    ),
                    initialValue: widget.settings.locale.languageCode,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'de', child: AppText('Deutsch')),
                      DropdownMenuItem(value: 'en', child: AppText('English')),
                    ],
                    onChanged: (value) =>
                        widget.settings.update({'language': value}),
                  ),
                ]),
                if (widget.archive != null)
                  _section(context, 'Verlauf und Sicherung', [
                    FutureBuilder<int>(
                      future: _count,
                      builder: (context, snapshot) => AppText(
                        '${snapshot.data == null ? '—' : context.number(snapshot.data!)} lokale Messungen',
                      ),
                    ),
                    FutureBuilder<int>(
                      future: _size,
                      builder: (context, snapshot) => AppText(
                        'Archivgröße: ${snapshot.data == null ? '—' : '${context.number((snapshot.data! / 1024).ceil())} KiB'}',
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _backup(restore: false),
                      child: const AppText('Sicherung erstellen'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _backup(restore: true),
                      child: const AppText('Sicherung wiederherstellen'),
                    ),
                    if (_busy) const LinearProgressIndicator(),
                  ]),
                _section(context, 'Hilfe', [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.help_outline),
                    title: const AppText('Huawei Schritt für Schritt'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const HuaweiSetupGuide(),
                      ),
                    ),
                  ),
                  ListTile(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => const DemoPage(),
                      ),
                    ),
                    leading: const Icon(Icons.play_arrow),
                    trailing: const Icon(Icons.chevron_right),
                    title: const AppText('Demo ansehen'),
                  ),
                  if (defaultTargetPlatform == TargetPlatform.android)
                    ListTile(
                      onTap: _openPrivacyPolicy,
                      leading: const Icon(Icons.privacy_tip_outlined),
                      trailing: const Icon(Icons.open_in_new),
                      title: const AppText('Datenschutzerklärung'),
                    ),
                  ListTile(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SelectionArea(
                          child: LicensePage(applicationName: 'Solaranlage'),
                        ),
                      ),
                    ),
                    leading: const Icon(Icons.article_outlined),
                    trailing: const Icon(Icons.chevron_right),
                    title: const AppText('Open-Source-Lizenzen'),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppText(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      );
}
