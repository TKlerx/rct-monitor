import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rct_monitor/main.dart' as app;
import 'package:rct_monitor/history_button.dart';

const _restoreSetup = bool.fromEnvironment('RCT_RESTORE_SETUP');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    _restoreSetup
        ? 'reconnects to the simulator after a process restart'
        : 'connects to the simulator and displays zero watts',
    (tester) async {
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      app.main();
      await tester.pump();

      final setup = find.text('Anlage einrichten');
      if (!_restoreSetup) {
        final manual = find.text('IP-Adresse eingeben');
        await _pumpUntil(tester, () {
          final button = tester
              .widgetList<TextButton>(
                find.widgetWithText(TextButton, 'IP-Adresse eingeben'),
              )
              .singleOrNull;
          return button?.onPressed != null;
        }, 'manual setup to become available');
        await tester.ensureVisible(manual);
        await tester.tap(manual);
        await tester.pump();
        final connect = find.widgetWithText(
          FilledButton,
          'Verbinden und speichern',
        );
        await _pumpUntil(tester, () {
          final button = tester.widgetList<FilledButton>(connect).singleOrNull;
          return button?.onPressed != null;
        }, 'the setup form to become ready');
        expect(setup, findsOneWidget);

        final address = find.byType(TextFormField);
        await tester.ensureVisible(address);
        await tester.enterText(address, '10.0.2.2');
        await tester.ensureVisible(connect);
        await tester.tap(connect);
      }

      // A cached reading after restart must not pass as a fresh response.
      final live = find.text('Live');
      await _pumpUntil(
        tester,
        () => live.evaluate().isNotEmpty,
        'a live reading',
      );
      expect(live, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('solar-energy')),
          matching: find.text('0 W'),
        ),
        findsOneWidget,
      );
      expect(setup, findsNothing);
      await tester.tap(find.byType(HistoryButton));
      await _pumpUntil(
        tester,
        () =>
            find.text('0 W').evaluate().isNotEmpty &&
            find.text('Lokal aufgezeichnete Messwerte').evaluate().isNotEmpty &&
            find.byType(InteractiveViewer).evaluate().isNotEmpty,
        'the locally archived zero-watt sample',
      );
    },
  );
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition,
  String description,
) async {
  final elapsed = Stopwatch()..start();
  while (!condition()) {
    if (elapsed.elapsed >= const Duration(seconds: 15)) {
      fail('Timed out waiting for $description.');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}
