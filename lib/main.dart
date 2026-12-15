import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'ui_text.dart';

import 'app_settings.dart';
import 'background_sampling.dart';
import 'dashboard_widgets.dart';
import 'inverter_connection.dart';
import 'huawei_client.dart';
import 'huawei_setup_guide.dart';
import 'wallbox_client.dart';
import 'wallbox_monitor.dart';
import 'wallbox_page.dart';
import 'demo_page.dart';
import 'energy_archive.dart';
import 'endpoint_neighbors.dart';
import 'energy_flow_diagram.dart';
import 'energy_series.dart';
import 'history_button.dart';
import 'history_page.dart';
import 'inverter_discovery.dart';
import 'monitor.dart';
import 'rct_client.dart';
import 'settings_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Linux source code: dbus and nm',
      'dbus',
      'nm',
    ], await rootBundle.loadString('licenses/Linux-networking-sources.txt'));
  });
  final settings = AppSettings();
  unawaited(settings.restore());
  runApp(
    RctMonitorApp(
      archive: EnergyArchive.shared,
      settings: settings,
      readNeighbors: Platform.isWindows || Platform.isLinux
          ? readEndpointNeighbors
          : null,
    ),
  );
}

class RctMonitorApp extends StatelessWidget {
  const RctMonitorApp({
    super.key,
    this.read = readEnergyFlow,
    this.discover,
    this.discoverEnergy,
    this.huaweiRead = readHuaweiEnergyFlow,
    this.wallboxRead = readHuaweiWallbox,
    this.readNeighbors,
    this.archive,
    this.settings,
  });

  final InverterReader read;
  final InverterDiscovery? discover;
  final EnergyInverterDiscovery? discoverEnergy;
  final HuaweiReader huaweiRead;
  final WallboxReader wallboxRead;
  final EndpointNeighborReader? readNeighbors;
  final EnergyArchive? archive;
  final AppSettings? settings;

  @override
  Widget build(BuildContext context) {
    final settings = this.settings;
    return settings == null
        ? _application()
        : ListenableBuilder(
            listenable: settings,
            builder: (context, _) => _application(),
          );
  }

  Widget _application() => MaterialApp(
    title: settings?.locale.languageCode == 'en'
        ? 'Solar system'
        : 'Solaranlage',
    debugShowCheckedModeBanner: false,
    locale: settings?.locale ?? const Locale('de'),
    supportedLocales: const [Locale('de'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    themeMode: settings?.theme ?? ThemeMode.system,
    home: _MonitorPage(
      read: read,
      discover: discover,
      discoverEnergy: discoverEnergy,
      huaweiRead: huaweiRead,
      wallboxRead: wallboxRead,
      readNeighbors: readNeighbors,
      archive: archive,
      settings: settings,
    ),
  );
}

ThemeData _theme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff206653),
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    scaffoldBackgroundColor: brightness == Brightness.light
        ? const Color(0xfff6f8f5)
        : const Color(0xff101916),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5)),
      ),
    ),
  );
}

class _MonitorPage extends StatefulWidget {
  const _MonitorPage({
    required this.read,
    required this.discover,
    required this.discoverEnergy,
    required this.huaweiRead,
    required this.wallboxRead,
    this.readNeighbors,
    this.archive,
    this.settings,
  });

  final InverterReader read;
  final InverterDiscovery? discover;
  final EnergyInverterDiscovery? discoverEnergy;
  final HuaweiReader huaweiRead;
  final WallboxReader wallboxRead;
  final EndpointNeighborReader? readNeighbors;
  final EnergyArchive? archive;
  final AppSettings? settings;

  @override
  State<_MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<_MonitorPage> {
  final _form = GlobalKey<FormState>();
  final _wallboxDetails = GlobalKey();
  final _secondsUntilRefresh = ValueNotifier<int?>(null);
  final _address = TextEditingController();
  final _scroll = ScrollController();
  final _port = TextEditingController(text: '502');
  final _unit = TextEditingController(text: '1');
  late final _wallbox = WallboxMonitor(read: widget.wallboxRead);
  InverterManufacturer _manufacturer = InverterManufacturer.rct;
  HuaweiConnectionMode _huaweiMode = HuaweiConnectionMode.automatic;
  late final _monitor = Monitor(
    widget.read,
    discover: widget.discover,
    discoverEnergy: widget.discoverEnergy,
    huaweiRead: widget.huaweiRead,
    readNeighbors: widget.readNeighbors,
    archive: widget.archive,
  );
  late final _dashboard = Listenable.merge([_monitor, _wallbox]);
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _editing = false;
  bool _manual = false;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    widget.settings?.addListener(_settingsChanged);
    unawaited(_restore());
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          unawaited(_refresh());
          _startTimer();
        } else {
          _timer?.cancel();
          _secondsUntilRefresh.value = null;
        }
      },
    );
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _startTimer();
  }

  Future<void> _restore() async {
    await Future.wait([_monitor.restoreSetup(), _wallbox.restore()]);
    if (!mounted) return;
    if (_monitor.hasBackgroundSampling) {
      unawaited(scheduleBackgroundSampling(true).onError<Exception>((_, _) {}));
    }
    setState(() => _restoring = false);
    await _refresh();
  }

  void _openHistory(EnergySeries series) {
    final archive = widget.archive;
    if (archive == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => HistoryPage(
          archive: archive,
          serial: _monitor.serial ?? '',
          initialSeries: series,
          current: _monitor.reading,
          refresh: (serial) async {
            if (serial == _monitor.serial) await _refresh();
          },
        ),
      ),
    );
  }

  void _goHome() {
    if (_editing) setState(() => _editing = false);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _startTimer() {
    _timer?.cancel();
    final interval = widget.settings?.interval ?? 30;
    _secondsUntilRefresh.value = interval;
    var lastCycle = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final cycle = timer.tick ~/ interval;
      _secondsUntilRefresh.value = interval - timer.tick % interval;
      if (cycle > lastCycle) {
        lastCycle = cycle;
        unawaited(_refresh());
      }
    });
  }

  void _settingsChanged() {
    if (_timer?.isActive ?? false) _startTimer();
  }

  Future<void> _refresh() async {
    if (_editing || _monitor.searching) return;
    if (_timer?.isActive ?? false) _startTimer();
    await Future.wait([_monitor.refresh(), _wallbox.refresh()]);
  }

  void _openWallbox() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WallboxPage(
        monitor: _wallbox,
        viaEmma: _monitor.reading?.energy.details['wallboxPresent'] == 1,
      ),
    ),
  );

  void _showWallboxDetails() {
    final connected =
        _wallbox.connection != null ||
        _monitor.reading?.energy.details['wallboxPresent'] == 1;
    if (_wallboxDetails.currentContext case final details? when connected) {
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280);
      unawaited(Scrollable.ensureVisible(details, duration: duration));
    } else {
      _openWallbox();
    }
  }

  Future<void> _connect() async {
    if (_monitor.busy ||
        _monitor.searching ||
        !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (await _monitor.connect(
          _address.text.trim(),
          connection: _manufacturer == InverterManufacturer.huawei
              ? InverterConnection.huawei(
                  port: int.parse(_port.text),
                  unitId: _huaweiMode == HuaweiConnectionMode.emma
                      ? 0
                      : int.parse(_unit.text),
                  huaweiMode: _huaweiMode,
                )
              : const InverterConnection(),
        ) &&
        mounted) {
      _goHome();
    }
  }

  Future<void> _toggleManual() async {
    setState(() => _manual = !_manual);
    if (_manual) await _monitor.cancelSearch();
  }

  Future<void> _editAddress() async {
    if (_monitor.searching) await _monitor.cancelSearch();
    if (!mounted || _monitor.busy) return;
    _address.text = _monitor.address!;
    _manufacturer = _monitor.connection.manufacturer;
    _huaweiMode = _monitor.connection.huaweiMode;
    _port.text = '${_monitor.connection.port}';
    _unit.text =
        _monitor.connection.isHuawei && _huaweiMode != HuaweiConnectionMode.emma
        ? '${_monitor.connection.unitId}'
        : '1';
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _editing = true;
      _manual = true;
    });
  }

  Future<void> _connectCandidate(InverterCandidate candidate) async {
    if (await _monitor.connectCandidate(candidate) && mounted) {
      _goHome();
    }
  }

  @override
  void dispose() {
    widget.settings?.removeListener(_settingsChanged);
    _lifecycle.dispose();
    _timer?.cancel();
    _secondsUntilRefresh.dispose();
    _address.dispose();
    _port.dispose();
    _unit.dispose();
    _wallbox.dispose();
    _scroll.dispose();
    _monitor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.tr('Startseite'),
          icon: const Icon(Icons.home_outlined),
          onPressed: _goHome,
        ),
        title: const AppText('Solaranlage'),
        actions: [
          IconButton(
            onPressed: _openWallbox,
            tooltip: context.tr('Wallbox verbinden'),
            icon: const Icon(Icons.ev_station_outlined),
          ),
          if (widget.settings case final settings?)
            IconButton(
              tooltip: context.tr('Einstellungen'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => SettingsPage(
                    settings: settings,
                    archive: widget.archive,
                    monitor: _monitor,
                    wallbox: _wallbox,
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: widget.archive == null
          ? null
          : HistoryButton(onPressed: () => _openHistory(EnergySeries.solar)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListenableBuilder(
              listenable: _dashboard,
              builder: (context, _) {
                if (_restoring) {
                  return const Center(child: CircularProgressIndicator());
                }
                final setup = _editing || _monitor.address == null;
                final reading = _monitor.reading;
                final busy = _monitor.busy || _monitor.searching;
                final error = _monitor.error;
                final current = _monitor.live;

                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (setup) ...[
                          AppText(
                            'Anlage einrichten',
                            style: text.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          AppText(
                            'Verbinden Sie das Handy mit Ihrem Heim-WLAN.',
                            style: text.bodyLarge,
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: busy ? null : () => _monitor.search(),
                            icon: const Icon(Icons.search),
                            label: const AppText('Wechselrichter suchen'),
                          ),
                          if (_monitor.searching)
                            TextButton(
                              onPressed: _monitor.cancelSearch,
                              child: const AppText('Suche abbrechen'),
                            ),
                          for (final candidate in _monitor.candidates)
                            Card(
                              margin: const EdgeInsets.only(top: 6),
                              child: ListTile(
                                leading: const Icon(Icons.solar_power_outlined),
                                title: Text(
                                  _monitor.discoveredModel(candidate),
                                ),
                                subtitle: Text(candidate.address),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _monitor.busy
                                    ? null
                                    : () => _connectCandidate(candidate),
                              ),
                            ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<InverterManufacturer>(
                            isExpanded: true,
                            initialValue: _manufacturer,
                            decoration: InputDecoration(
                              labelText: context.tr('Hersteller'),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: InverterManufacturer.rct,
                                child: Text('RCT Power'),
                              ),
                              DropdownMenuItem(
                                value: InverterManufacturer.huawei,
                                child: Text('Huawei SUN2000'),
                              ),
                            ],
                            onChanged: busy
                                ? null
                                : (value) => setState(() {
                                    _manufacturer = value!;
                                    if (value == InverterManufacturer.huawei) {
                                      _manual = true;
                                    }
                                  }),
                          ),
                          const SizedBox(height: 16),
                          if (_manufacturer == InverterManufacturer.huawei) ...[
                            DropdownButtonFormField<HuaweiConnectionMode>(
                              isExpanded: true,
                              initialValue: _huaweiMode,
                              decoration: InputDecoration(
                                labelText: context.tr('Verbindungsart'),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: HuaweiConnectionMode.automatic,
                                  child: AppText('Automatisch'),
                                ),
                                DropdownMenuItem(
                                  value: HuaweiConnectionMode.emma,
                                  child: AppText('Über Huawei EMMA'),
                                ),
                                DropdownMenuItem(
                                  value: HuaweiConnectionMode.direct,
                                  child: AppText('Direkt am Wechselrichter'),
                                ),
                              ],
                              onChanged: busy
                                  ? null
                                  : (value) => setState(() {
                                      _huaweiMode = value!;
                                      if (value == HuaweiConnectionMode.emma) {
                                        _port.text = '502';
                                      }
                                    }),
                            ),
                            const SizedBox(height: 12),
                            AppText(
                              _huaweiMode == HuaweiConnectionMode.emma
                                  ? 'Geben Sie die lokale IP des EMMA ein. Die App liest die gesamte Anlage über Modbus TCP.'
                                  : 'Huawei benötigt eine freigegebene lokale Modbus-TCP-Verbindung. Port meist 502, bei direkter Verbindung auch 6607. Geräteadresse passend zur Anlage wählen.',
                            ),
                            TextButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const HuaweiSetupGuide(),
                                      ),
                                    ),
                              icon: const Icon(Icons.help_outline),
                              label: const AppText(
                                'Huawei Schritt für Schritt',
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_monitor.address == null)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (context) => const DemoPage(),
                                      ),
                                    ),
                              child: const AppText('Demo ansehen'),
                            ),
                          TextButton(
                            onPressed: _monitor.busy ? null : _toggleManual,
                            child: AppText(
                              _manual
                                  ? 'Manuelle Eingabe ausblenden'
                                  : 'IP-Adresse eingeben',
                            ),
                          ),
                          if (_manual)
                            Form(
                              key: _form,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AppText(
                                    _manufacturer ==
                                                InverterManufacturer.huawei &&
                                            _huaweiMode ==
                                                HuaweiConnectionMode.emma
                                        ? 'Die IP-Adresse des EMMA steht in der Geräteliste Ihres Routers.'
                                        : 'Die IP-Adresse des Wechselrichters finden Sie in der Geräteliste Ihres Routers.',
                                  ),
                                  Semantics(
                                    label: context.tr(
                                      'IP-Adresse des Wechselrichters',
                                    ),
                                    child: TextFormField(
                                      controller: _address,
                                      enabled: !_monitor.busy,
                                      autocorrect: false,
                                      keyboardType: TextInputType.url,
                                      textInputAction: TextInputAction.done,
                                      decoration: InputDecoration(
                                        labelText: context.tr('IP-Adresse'),
                                        hintText: context.tr(
                                          'z. B. 192.168.1.25',
                                        ),
                                        border: OutlineInputBorder(),
                                      ),
                                      validator: (value) =>
                                          isLocalAddress(value?.trim() ?? '')
                                          ? null
                                          : context.tr(
                                              'Bitte eine IP-Adresse im Heimnetz eingeben.',
                                            ),
                                      onFieldSubmitted: (_) => _connect(),
                                    ),
                                  ),
                                  if (_manufacturer ==
                                      InverterManufacturer.huawei) ...[
                                    const SizedBox(height: 16),
                                    TextFormField(
                                      controller: _port,
                                      enabled: !busy,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: context.tr('Port'),
                                      ),
                                      validator: (v) {
                                        final n = int.tryParse(v ?? '');
                                        return n != null && n > 0 && n <= 65535
                                            ? null
                                            : context.tr('Port: 1–65535');
                                      },
                                    ),
                                    if (_huaweiMode !=
                                        HuaweiConnectionMode.emma) ...[
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _unit,
                                        enabled: !busy,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: context.tr(
                                            'Modbus-Geräteadresse',
                                          ),
                                        ),
                                        validator: (v) {
                                          final n = int.tryParse(v ?? '');
                                          return n != null && n >= 0 && n <= 247
                                              ? null
                                              : context.tr(
                                                  'Geräteadresse: 0–247',
                                                );
                                        },
                                      ),
                                    ],
                                  ],
                                  const SizedBox(height: 20),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 56),
                                    ),
                                    onPressed: busy ? null : _connect,
                                    child: const AppText(
                                      'Verbinden und speichern',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (_monitor.address != null)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      setState(() => _editing = false);
                                      unawaited(_refresh());
                                    },
                              child: const AppText('Zurück zur Anlage'),
                            ),
                        ] else ...[
                          DashboardHeader(
                            sample: reading,
                            live: current,
                            label:
                                _monitor.connection.huaweiMode ==
                                        HuaweiConnectionMode.emma ||
                                    (reading?.energy.details.containsKey(
                                          'siteInverterWatts',
                                        ) ??
                                        false)
                                ? 'Gesamte Anlage über Huawei EMMA'
                                : _monitor.connection.label,
                            error: error,
                            countdown: _secondsUntilRefresh,
                          ),
                          const SizedBox(height: 16),
                          AppText('Energiefluss', style: text.titleLarge),
                          const SizedBox(height: 12),
                          EnergyFlowDiagram(
                            reading: reading?.energy,
                            live: current,
                            siteStyle: true,
                            wallbox: WallboxOverview(
                              monitor: _wallbox,
                              sample: reading,
                              live: current,
                              onTap: _showWallboxDetails,
                            ),
                            onSeries: widget.archive == null
                                ? null
                                : _openHistory,
                          ),
                          const SizedBox(height: 12),
                          DashboardSummary(
                            reading: reading?.energy,
                            showSiteTotals: _monitor.connection.isHuawei,
                            onSeries: widget.archive == null
                                ? null
                                : _openHistory,
                          ),
                          if (_wallbox.connection != null ||
                              reading?.energy.details['wallboxPresent'] ==
                                  1) ...[
                            const SizedBox(height: 20),
                            WallboxCard(
                              key: _wallboxDetails,
                              monitor: _wallbox,
                              onConfigure: _openWallbox,
                              siteSample: reading,
                              siteLive: current,
                              refreshSite: busy ? null : _refresh,
                            ),
                          ],
                          const SizedBox(height: 24),
                        ],
                        const SizedBox(height: 20),
                        if (setup)
                          WallboxCard(
                            monitor: _wallbox,
                            onConfigure: _openWallbox,
                          ),
                        const SizedBox(height: 20),
                        if (_monitor.searching) const LinearProgressIndicator(),
                        if (_monitor.searchMessage case final message?)
                          AppText(message, style: text.bodyLarge),
                        if (_monitor.archiveError case final message?)
                          AppText(message, style: text.bodyLarge),
                        if (setup || _monitor.searching)
                          Semantics(
                            liveRegion: true,
                            child: AppText(
                              _monitor.searching
                                  ? 'Wechselrichter wird im Heimnetz gesucht …'
                                  : busy
                                  ? 'Verbindung wird geprüft …'
                                  : error ?? '',
                              style: text.bodyLarge,
                            ),
                          ),
                        if (!setup) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 56),
                            ),
                            onPressed: busy ? null : _refresh,
                            child: AppText(
                              error == null
                                  ? 'Messwerte neu abrufen'
                                  : 'Verbindung erneut versuchen',
                            ),
                          ),
                          if (error != null && _monitor.canRecover)
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => _monitor.search(recover: true),
                              child: const AppText(
                                'Wechselrichter wiederfinden',
                              ),
                            ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: _monitor.busy ? null : _editAddress,
                            child: const AppText(
                              'Wechselrichter-Adresse ändern',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
