import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatirlatici_/main.dart';
import 'package:hatirlatici_/widgets/floating_timer_screen.dart';

void main() {
  testWidgets('App boots directly into transparent timer', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Geri Sayım'), findsOneWidget);
    expect(find.text('Kronometre'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Başlat'), findsOneWidget);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, Colors.transparent);
  });

  testWidgets('Countdown presets, custom time, and close button work', (WidgetTester tester) async {
    bool closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: FloatingTimerScreen(
          initialDuration: const Duration(minutes: 10),
          onClose: () => closed = true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('10:00'), findsOneWidget);

    // Open duration editor and pick 5d preset
    await tester.tap(find.text('Süre'));
    await tester.pump();
    await tester.tap(find.text('5d'));
    await tester.pump();
    expect(find.text('05:00'), findsOneWidget);

    // Open custom input and apply 01:30
    await tester.tap(find.text('Özel'));
    await tester.pump();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), '1');
    await tester.enterText(fields.at(1), '30');
    await tester.tap(find.text('Uygula'));
    await tester.pump();
    expect(find.text('01:30'), findsOneWidget);

    // Close button stays responsive and triggers onClose
    await tester.tap(find.byTooltip('Kapat'));
    await tester.pump();
    expect(closed, isTrue);
  });

  testWidgets('Countdown finishes, shows SÜRE DOLDU!, and stays on screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(
          initialDuration: Duration(seconds: 1),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('00:01'), findsOneWidget);

    await tester.tap(find.text('Başlat'));
    await tester.pump();

    // Wait real wall-clock 1.2s so Stopwatch advances past 1s
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    });
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('SÜRE DOLDU!'), findsOneWidget);
    expect(find.text('Yeniden'), findsOneWidget);
    expect(find.text('+1 dk'), findsOneWidget);
  });

  testWidgets('Stopwatch mode starts, pauses, and resets', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    await tester.tap(find.text('Kronometre'));
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);

    await tester.tap(find.text('Başlat'));
    await tester.pump();
    expect(find.text('Duraklat'), findsOneWidget);

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    });
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('00:01'), findsOneWidget);

    await tester.tap(find.text('Duraklat'));
    await tester.pump();
    expect(find.text('Başlat'), findsOneWidget);

    await tester.tap(find.text('Sıfırla'));
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);
  });
}
