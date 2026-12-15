import 'package:material_ui/material_ui.dart';

import 'ui_text.dart';

const _steps = [
  (
    icon: Icons.settings_ethernet,
    title: 'Modbus in FusionSolar aktivieren',
    detail:
        'Aktivieren Sie mit Installateurzugang Modbus TCP am EMMA, Smart Dongle oder Wechselrichter. Falls eine Client-IP verlangt wird, geben Sie die lokale IP des Handys oder PCs mit Solaranlage ein. Die App benötigt lokales Modbus TCP ohne TLS.',
    hint: 'FusionSolar → Modbus TCP',
  ),
  (
    icon: Icons.router_outlined,
    title: 'Adresse des Modbus-Endpunkts finden',
    detail:
        'Suchen Sie im Router nach dem EMMA, Smart Dongle oder Wechselrichter, der Modbus bereitstellt. Verwenden Sie dessen private IP und den konfigurierten Port. Bei EMMA ist der Port üblicherweise 502.',
    hint: 'Lokale IP und Modbus-Port',
  ),
  (
    icon: Icons.solar_power_outlined,
    title: 'Verbindungsart und Geräteadresse wählen',
    detail:
        'Wählen Sie in der App „Über Huawei EMMA“ für die gesamte Anlage. Die App ermittelt die angeschlossenen Wechselrichter. Wählen Sie „Direkt am Wechselrichter“ für einen SUN2000 oder Smart Dongle und übernehmen Sie die Modbus-ID des gewünschten Wechselrichters aus FusionSolar.',
    hint: 'Huawei SUN2000 → Verbindungsart',
  ),
  (
    icon: Icons.sensors,
    title: 'Verbindung in der App testen',
    detail:
        'Tippen Sie auf „Verbinden und speichern“ und vergleichen Sie die Live-Werte mit FusionSolar. Bei einem Verbindungsfehler prüfen Sie das Heimnetz, die Modbus-Freigabe, die Client-IP und den Port.',
    hint: 'Huawei SUN2000 → Verbinden und speichern',
  ),
];

class HuaweiSetupGuide extends StatefulWidget {
  const HuaweiSetupGuide({super.key});

  @override
  State<HuaweiSetupGuide> createState() => _HuaweiSetupGuideState();
}

class _HuaweiSetupGuideState extends State<HuaweiSetupGuide> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final step = _steps[_step];
    final last = _step == _steps.length - 1;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    return Scaffold(
      appBar: AppBar(title: const AppText('Huawei einrichten')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr('Schritt')} ${_step + 1} / ${_steps.length}',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (_step + 1) / _steps.length,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: duration,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: animation.drive(
                          Tween(begin: const Offset(.05, 0), end: Offset.zero),
                        ),
                        child: child,
                      ),
                    ),
                    child: SingleChildScrollView(
                      key: ValueKey(_step),
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  step.icon,
                                  size: 52,
                                  color: colors.onPrimaryContainer,
                                ),
                                const SizedBox(height: 12),
                                AppText(
                                  step.hint,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          AppText(
                            step.title,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          AppText(
                            step.detail,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (_step > 0)
                        TextButton(
                          onPressed: () => setState(() => _step--),
                          child: const AppText('Zurück'),
                        ),
                      const Spacer(),
                      Flexible(
                        flex: 3,
                        child: FilledButton(
                          onPressed: () {
                            if (last) {
                              Navigator.of(context).pop();
                            } else {
                              setState(() => _step++);
                            }
                          },
                          child: AppText(last ? 'Fertig' : 'Weiter'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
