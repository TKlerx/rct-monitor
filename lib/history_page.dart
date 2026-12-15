import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ui_text.dart';

import 'archive_documents.dart';
import 'energy_archive.dart';
import 'energy_reading.dart';
import 'energy_series.dart';
import 'home_button.dart';
import 'live_details.dart';

enum _Period { today, yesterday, week, month, year, all, custom }

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.archive,
    required this.serial,
    this.initialSeries = EnergySeries.solar,
    this.current,
    this.refresh,
  }) : demoSamples = null;

  const HistoryPage.demo({
    super.key,
    required this.demoSamples,
    this.initialSeries = EnergySeries.solar,
    this.current,
  }) : archive = null,
       serial = '',
       refresh = null;

  final EnergyArchive? archive;
  final String serial;
  final EnergySeries initialSeries;
  final Future<void> Function(String serial)? refresh;
  final EnergySample? current;
  final List<EnergySample>? demoSamples;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late String _serial = widget.serial;
  late final Future<List<String>> _devices =
      widget.archive?.devices() ?? Future.value(const []);
  late Future<List<EnergySample>> _samples = _load();
  _Period _period = _Period.today;
  late EnergySeries _series = widget.initialSeries;
  late Future<EnergySample?> _latest = _loadLatest();
  bool get _battery => EnergySeries.batterySeries.contains(_series);

  DateTimeRange? get _visibleDay {
    if (widget.archive == null ||
        (_period != _Period.today && _period != _Period.yesterday)) {
      return null;
    }
    final now = DateTime.now();
    final day = now.day - (_period == _Period.yesterday ? 1 : 0);
    return DateTimeRange(
      start: DateTime(now.year, now.month, day),
      end: DateTime(now.year, now.month, day + 1),
    );
  }

  Future<EnergySample?> _loadLatest() async {
    final serial = _serial.isEmpty
        ? (await _devices).firstOrNull ?? ''
        : _serial;
    final archived = await widget.archive?.latest(serial);
    final current = widget.current;
    return current != null &&
            (widget.demoSamples != null || serial == current.energy.serial) &&
            (archived == null || current.time.isAfter(archived.time))
        ? current
        : archived;
  }

  Future<void> _refresh() async {
    await widget.refresh?.call(_serial);
    if (!mounted) return;
    setState(() {
      _selection = null;
      _samples = _load();
      _latest = _loadLatest();
    });
    await _samples;
  }

  DateTimeRange? _customRange;
  EnergySample? _selection;
  _PlotData? _plotData;

  Future<List<EnergySample>> _load() async {
    if (_serial.isEmpty) _serial = (await _devices).firstOrNull ?? '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (from, until) = switch (_period) {
      _Period.today => (today, null),
      _Period.yesterday => (DateTime(now.year, now.month, now.day - 1), today),
      _Period.week => (DateTime(now.year, now.month, now.day - 6), null),
      _Period.month => (DateTime(now.year, now.month), null),
      _Period.year => (DateTime(now.year), null),
      _Period.all => (null, null),
      _Period.custom => (
        _customRange!.start,
        DateTime(
          _customRange!.end.year,
          _customRange!.end.month,
          _customRange!.end.day + 1,
        ),
      ),
    };
    if (widget.demoSamples case final samples?) {
      return [
        for (final sample in samples)
          if ((from == null || !sample.time.isBefore(from)) &&
              (until == null || sample.time.isBefore(until)))
            sample,
      ];
    }
    return await widget.archive?.between(_serial, from: from, until: until) ??
        const [];
  }

  Future<void> _changePeriod(_Period period) async {
    if (period == _Period.custom) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime.now(),
        initialDateRange: _customRange,
      );
      if (range == null || !mounted) return;
      _customRange = range;
    }
    setState(() {
      _period = period;
      _selection = null;
      _samples = _load();
    });
  }

  double? _value(EnergySample sample) => _series.value(sample.energy);

  String _reading(BuildContext context, double? value) {
    if (value == null) return '—';
    final direction = switch ((_series, value)) {
      (EnergySeries.grid, < 0) => ' Einspeisung',
      (EnergySeries.grid, > 0) => ' Bezug',
      (EnergySeries.battery, < 0) => ' Laden',
      (EnergySeries.battery, > 0) => ' Entladen',
      _ => '',
    };
    final magnitude = direction.isEmpty ? value : value.abs();
    return '${context.number(magnitude, decimals: _series.decimals)} ${_series.unit}$direction';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: HomeButton(toPrevious: widget.demoSamples != null),
      title: const AppText('Verlauf'),
    ),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.demoSamples != null) const AppText('Beispielverlauf'),
            _SeriesTabs(
              series: _series,
              battery: _battery,
              onChanged: (series) => setState(() {
                _series = series;
                _selection = null;
              }),
            ),
            FutureBuilder<EnergySample?>(
              future: _latest,
              builder: (context, snapshot) {
                final sample = snapshot.data;
                return _TodayOverview(
                  series: _series,
                  reading:
                      sample != null &&
                          DateUtils.isSameDay(
                            sample.time.toLocal(),
                            DateTime.now(),
                          )
                      ? sample.energy
                      : null,
                );
              },
            ),
            if (widget.demoSamples == null)
              const AppText('Lokal aufgezeichnete Messwerte'),
            FutureBuilder<List<String>>(
              future: _devices,
              builder: (context, snapshot) {
                final devices = {
                  ...?snapshot.data,
                  if (_serial.isNotEmpty) _serial,
                };
                if (devices.length < 2) return const SizedBox.shrink();
                return DropdownButton<String>(
                  value: _serial.isEmpty ? null : _serial,
                  isExpanded: true,
                  items: [
                    for (final device in devices)
                      DropdownMenuItem(value: device, child: AppText(device)),
                  ],
                  onChanged: (serial) => setState(() {
                    _serial = serial!;
                    _selection = null;
                    _samples = _load();
                    _latest = _loadLatest();
                  }),
                );
              },
            ),
            DropdownButton<_Period>(
              value: _period,
              isExpanded: true,
              onChanged: (period) => _changePeriod(period!),
              items: [
                for (final (period, title) in const [
                  (_Period.today, 'Heute'),
                  (_Period.yesterday, 'Gestern'),
                  (_Period.week, 'Letzte 7 Tage'),
                  (_Period.month, 'Diesen Monat'),
                  (_Period.year, 'Dieses Jahr'),
                  (_Period.all, 'Gesamter Zeitraum'),
                  (_Period.custom, 'Zeitraum wählen'),
                ])
                  DropdownMenuItem(value: period, child: AppText(title)),
              ],
            ),
            const SizedBox(height: 14),
            FutureBuilder<List<EnergySample>>(
              future: _samples,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const AppText(
                    'Der Verlauf konnte nicht geladen werden.',
                  );
                }
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                final samples = snapshot.data!;
                final day = _visibleDay;
                if (_plotData?.samples != samples ||
                    _plotData?.series != _series ||
                    _plotData?.day != day) {
                  _plotData = _PlotData(samples, _series, day: day);
                }
                final plotData = _plotData!;
                if (plotData.measured.isEmpty) {
                  return const AppText('Keine Messwerte für diesen Zeitraum.');
                }
                final selected = _selection ?? plotData.measured.last.sample;
                final colors = Theme.of(context).colorScheme;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      liveRegion: _selection != null,
                      child: Container(
                        key: const ValueKey('history-reading'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _selection == null
                              ? colors.surfaceContainerLow
                              : colors.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_series == EnergySeries.solar)
                              const AppText('PV-Leistung zum Messzeitpunkt')
                            else if (!_SeriesTabs.primary.any(
                              (tab) => tab.$1 == _series,
                            ))
                              AppText(_series.label),
                            Text(context.readingTime(selected.time)),
                            AppText(
                              _reading(context, _value(selected)),
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (plotData.isDirectional)
                      _FlowLegend(isGrid: plotData.isGrid),
                    _HistoryPlot(
                      key: ValueKey((_serial, _period, _series)),
                      data: plotData,
                      selected: _selection,
                      onSelected: (sample) {
                        if (sample != _selection) {
                          setState(() => _selection = sample);
                        }
                      },
                    ),
                    if (day != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final hourly in const [
                              '00:00',
                              '12:00',
                              '24:00',
                            ])
                              Text(
                                hourly,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (widget.archive != null)
                      TextButton.icon(
                        icon: const Icon(Icons.download),
                        label: const AppText('Messwerte als CSV speichern'),
                        onPressed: () async {
                          final csv = [
                            'utc,${_series.csvUnit}',
                            for (final sample in samples)
                              '${sample.time.toUtc().toIso8601String()},${_value(sample) ?? ''}',
                          ].join('\n');
                          try {
                            if (await saveArchiveDocument(
                                  'rct-${_series.name}.csv',
                                  'text/csv',
                                  csv,
                                ) &&
                                context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: AppText('CSV gespeichert.'),
                                ),
                              );
                            }
                          } on Exception {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: AppText(
                                    'CSV konnte nicht gespeichert werden.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                  ],
                );
              },
            ),
            FutureBuilder<EnergySample?>(
              future: _latest,
              builder: (context, snapshot) {
                final sample = _selection ?? snapshot.data;
                return sample == null
                    ? const SizedBox.shrink()
                    : LiveDetails(
                        reading: sample.energy,
                        measuredAt: sample.time,
                      );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _SeriesTabs extends StatelessWidget {
  const _SeriesTabs({
    required this.series,
    required this.battery,
    required this.onChanged,
  });

  final EnergySeries series;
  final bool battery;
  final ValueChanged<EnergySeries> onChanged;

  static const primary = [
    (EnergySeries.solar, 'Solar'),
    (EnergySeries.home, 'Haus'),
    (EnergySeries.grid, 'Netz'),
    (EnergySeries.charge, 'Akku'),
  ];

  @override
  Widget build(BuildContext context) {
    final secondary = battery
        ? EnergySeries.batterySeries.where(
            (series) => series != EnergySeries.charge,
          )
        : EnergySeries.values.where(
            (series) =>
                series != EnergySeries.solarToday &&
                !EnergySeries.batterySeries.contains(series) &&
                !primary.any((tab) => tab.$1 == series),
          );
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (option, title) in primary)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      label: AppText(title),
                      selected: series == option,
                      onSelected: (_) => onChanged(option),
                    ),
                  ),
              ],
            ),
          ),
        ),
        PopupMenuButton<EnergySeries>(
          tooltip: context.tr('Mehr Werte'),
          onSelected: onChanged,
          itemBuilder: (context) => [
            for (final option in secondary)
              PopupMenuItem(value: option, child: AppText(option.label)),
          ],
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: AppText('Mehr Werte'),
          ),
        ),
      ],
    );
  }
}

class _TodayOverview extends StatelessWidget {
  const _TodayOverview({required this.series, required this.reading});

  final EnergySeries series;
  final EnergyReading? reading;

  @override
  Widget build(BuildContext context) {
    final metrics = switch (series) {
      EnergySeries.solar ||
      EnergySeries.solarToday ||
      EnergySeries.selfConsumption => [EnergySeries.solarToday],
      EnergySeries.home ||
      EnergySeries.homeToday ||
      EnergySeries.selfSufficiency => [EnergySeries.homeToday],
      EnergySeries.grid ||
      EnergySeries.gridImport ||
      EnergySeries.gridExport ||
      EnergySeries.gridImportToday ||
      EnergySeries.gridExportToday => [
        EnergySeries.gridImportToday,
        EnergySeries.gridExportToday,
      ],
      _ => [EnergySeries.charge, EnergySeries.capacity],
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Wrap(
        spacing: 24,
        runSpacing: 12,
        children: [
          for (final metric in metrics)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(metric.label),
                Text(
                  _format(context, metric),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
        ],
      ),
    );
  }

  String _format(BuildContext context, EnergySeries metric) {
    final sample = reading;
    final value = sample == null ? null : metric.value(sample);
    return value == null
        ? '—'
        : '${context.number(value, decimals: metric.decimals)} ${metric.unit}';
  }
}

class _PlotData {
  _PlotData(this.samples, this.series, {this.day});

  final List<EnergySample> samples;
  final EnergySeries series;
  final DateTimeRange? day;
  bool get isGrid =>
      series == EnergySeries.grid ||
      series == EnergySeries.gridImport ||
      series == EnergySeries.gridExport;

  bool get isDirectional =>
      isGrid ||
      series == EnergySeries.battery ||
      series == EnergySeries.batteryCharging ||
      series == EnergySeries.batteryDischarging;

  late final measured = [
    for (final sample in samples)
      if (measure(sample) case final value?) (sample: sample, value: value),
  ];
  late final scale = _PlotScale(
    first: (day?.start ?? samples.first.time).millisecondsSinceEpoch,
    span: (day?.duration ?? samples.last.time.difference(samples.first.time))
        .inMilliseconds,
    min: [
      if (isDirectional) 0.0,
      ...measured.map((point) => point.value),
    ].reduce(math.min),
    max: [
      if (isDirectional) 0.0,
      ...measured.map((point) => point.value),
    ].reduce(math.max),
  );

  double? measure(EnergySample sample) {
    final value = series.value(sample.energy);
    if (value == null) return null;
    return series == EnergySeries.grid ||
            series == EnergySeries.gridImport ||
            series == EnergySeries.batteryCharging
        ? -value
        : value;
  }
}

class _FlowLegend extends StatelessWidget {
  const _FlowLegend({required this.isGrid});

  final bool isGrid;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        _label(
          context,
          isGrid ? 'Einspeisung' : 'Entladen',
          _positiveFlowColor(context),
        ),
        _label(
          context,
          isGrid ? 'Netzbezug' : 'Laden',
          _negativeFlowColor(context),
        ),
      ],
    ),
  );

  Widget _label(BuildContext context, String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: color),
      const SizedBox(width: 6),
      AppText(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

Color _positiveFlowColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.green.shade300
    : Colors.green.shade800;

Color _negativeFlowColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.red.shade300
    : Colors.red.shade800;

class _PlotScale {
  const _PlotScale({
    required this.first,
    required this.span,
    required this.min,
    required this.max,
  });

  static const inset = 12.0;
  final int first;
  final int span;
  final double min;
  final double max;

  double _width(double width) => math.max(1, width - inset * 2);

  double timeAt(double x, double width) =>
      first + span * ((x - inset) / _width(width)).clamp(0, 1);

  Offset point(Size size, EnergySample sample, double value) {
    final x = span == 0
        ? size.width / 2
        : inset +
              (sample.time.millisecondsSinceEpoch - first) /
                  span *
                  _width(size.width);
    return Offset(x, yAt(size, value));
  }

  double yAt(Size size, double value) {
    final normalized = max == min ? .5 : (value - min) / (max - min);
    return inset + (1 - normalized) * (size.height - inset * 2);
  }
}

class _HistoryPlot extends StatefulWidget {
  const _HistoryPlot({
    super.key,
    required this.data,
    required this.selected,
    required this.onSelected,
  });

  final _PlotData data;
  final EnergySample? selected;
  final ValueChanged<EnergySample> onSelected;

  @override
  State<_HistoryPlot> createState() => _HistoryPlotState();
}

class _HistoryPlotState extends State<_HistoryPlot> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _select(double x, double width) {
    final target = widget.data.scale.timeAt(x, width);
    final points = widget.data.measured;
    var low = 0;
    var high = points.length - 1;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (points[mid].sample.time.millisecondsSinceEpoch < target) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    var sample = points[low].sample;
    if (low > 0) {
      final previous = points[low - 1].sample;
      if (target - previous.time.millisecondsSinceEpoch <=
          sample.time.millisecondsSinceEpoch - target) {
        sample = previous;
      }
    }
    widget.onSelected(sample);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      key: const ValueKey('history-plot'),
      height: 190,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            transformationController: _transform,
            maxScale: 8,
            child: LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (tap) =>
                    _select(tap.localPosition.dx, constraints.maxWidth),
                onHorizontalDragStart: (drag) =>
                    _select(drag.localPosition.dx, constraints.maxWidth),
                onHorizontalDragUpdate: (drag) =>
                    _select(drag.localPosition.dx, constraints.maxWidth),
                onLongPressStart: (press) =>
                    _select(press.localPosition.dx, constraints.maxWidth),
                onLongPressMoveUpdate: (press) =>
                    _select(press.localPosition.dx, constraints.maxWidth),
                child: CustomPaint(
                  key: const ValueKey('history-curve'),
                  size: Size.infinite,
                  painter: _HistoryChart(
                    data: widget.data,
                    color: colors.primary,
                    zeroColor: colors.onSurfaceVariant,
                    positiveColor: _positiveFlowColor(context),
                    negativeColor: _negativeFlowColor(context),
                  ),
                ),
              ),
            ),
          ),
          if (widget.selected case final sample?)
            IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('history-cursor'),
                painter: _HistoryCursor(
                  offset: (size) => widget.data.scale.point(
                    size,
                    sample,
                    widget.data.measure(sample)!,
                  ),
                  transform: _transform,
                  colors: colors,
                  marker: _markerColor(context, widget.data.measure(sample)!),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color _markerColor(BuildContext context, double value) {
    final colors = Theme.of(context).colorScheme;
    if (!widget.data.isDirectional) return colors.primary;
    if (value == 0) return colors.onSurfaceVariant;
    return value > 0
        ? _positiveFlowColor(context)
        : _negativeFlowColor(context);
  }
}

class _HistoryCursor extends CustomPainter {
  _HistoryCursor({
    required this.offset,
    required this.transform,
    required this.colors,
    required this.marker,
  }) : super(repaint: transform);

  final Offset Function(Size) offset;
  final TransformationController transform;
  final ColorScheme colors;
  final Color marker;

  @override
  void paint(Canvas canvas, Size size) {
    final point = MatrixUtils.transformPoint(transform.value, offset(size));
    if (!(Offset.zero & size).contains(point)) return;

    canvas.drawLine(
      Offset(point.dx, 0),
      Offset(point.dx, size.height),
      Paint()
        ..color = colors.onSurface.withValues(alpha: .64)
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      point,
      11,
      Paint()..color = marker.withValues(alpha: .28),
    );
    canvas.drawCircle(point, 7, Paint()..color = colors.surface);
    canvas.drawCircle(point, 5, Paint()..color = marker);
  }

  @override
  bool shouldRepaint(_HistoryCursor oldDelegate) => true;
}

class _HistoryChart extends CustomPainter {
  const _HistoryChart({
    required this.data,
    required this.color,
    required this.zeroColor,
    required this.positiveColor,
    required this.negativeColor,
  });

  final _PlotData data;
  final Color color;
  final Color zeroColor;
  final Color positiveColor;
  final Color negativeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    final grid = Paint()..color = color.withValues(alpha: .15);
    final zeroY = data.scale.yAt(size, 0);
    for (var index = 0; index < 5; index++) {
      final y = (index + 1) * size.height / 6;
      if (data.isDirectional && (y - zeroY).abs() < 3) continue;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final neutral = Paint()
      ..color = zeroColor
      ..strokeWidth = 1.5;
    final positive = Paint()
      ..color = positiveColor
      ..strokeWidth = 2;
    final negative = Paint()
      ..color = negativeColor
      ..strokeWidth = 2;
    if (data.isDirectional) {
      for (var x = 0.0; x < size.width; x += 11) {
        canvas.drawLine(
          Offset(x, zeroY),
          Offset(math.min(x + 6, size.width), zeroY),
          neutral,
        );
      }
    }

    Paint paintFor(double value) {
      if (!data.isDirectional) return line;
      return switch (value) {
        > 0 => positive,
        < 0 => negative,
        _ => neutral,
      };
    }

    ({Offset point, double value, int bucket, bool background})? previous;
    for (final sample in data.samples) {
      final value = data.measure(sample);
      if (value == null) {
        previous = null;
        continue;
      }
      final point = data.scale.point(size, sample, value);
      final timestamp = sample.time.millisecondsSinceEpoch;
      final bucket =
          timestamp - timestamp % EnergyArchive.resolution.inMilliseconds;
      final prior = previous;
      final background = sample.energy.details['backgroundSample'] == 1;
      if (prior == null ||
          bucket - prior.bucket >
              (background || prior.background
                      ? const Duration(minutes: 20)
                      : EnergyArchive.resolution)
                  .inMilliseconds) {
        canvas.drawCircle(point, 2, paintFor(value));
      } else if (data.isDirectional && prior.value * value < 0) {
        final split = Offset.lerp(
          prior.point,
          point,
          -prior.value / (value - prior.value),
        )!;
        canvas.drawLine(prior.point, split, paintFor(prior.value));
        canvas.drawLine(split, point, paintFor(value));
      } else {
        canvas.drawLine(
          prior.point,
          point,
          paintFor(value == 0 ? prior.value : value),
        );
      }
      previous = (
        point: point,
        value: value,
        bucket: bucket,
        background: background,
      );
    }
  }

  @override
  bool shouldRepaint(_HistoryChart oldDelegate) =>
      data != oldDelegate.data ||
      color != oldDelegate.color ||
      zeroColor != oldDelegate.zeroColor ||
      positiveColor != oldDelegate.positiveColor ||
      negativeColor != oldDelegate.negativeColor;
}
