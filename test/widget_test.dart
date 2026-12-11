import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatirlatici_/main.dart';
import 'package:hatirlatici_/widgets/floating_timer_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App boots directly into transparent timer',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Geri Sayım'), findsOneWidget);
    expect(find.text('Kronometre'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Başlat'), findsOneWidget);
    expect(find.text('Tur: 0'), findsOneWidget);
    expect(find.text('Bugün: 0 sa 00 dk'), findsOneWidget);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, Colors.transparent);
  });

  testWidgets(
      'Auto-hiding controls leave ONLY time when mouse exits and return on hover',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(
          persistSettings: false,
          autoHideIntroDuration: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially all non-time controls (top bar, progress bar, stats, buttons, resize) are hidden
    final initialOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(initialOpacities.length, greaterThanOrEqualTo(4));
    expect(initialOpacities, everyElement(0.0));
    expect(find.text('25:00'), findsOneWidget);

    // Move mouse over the timer -> controls become visible
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.byType(FloatingTimerScreen)));
    await tester.pumpAndSettle();

    final hoveredOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(hoveredOpacities, everyElement(1.0));

    // Move mouse away -> controls fade back out
    await gesture.moveTo(const Offset(-50, -50));
    await tester.pumpAndSettle();

    final exitedOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(exitedOpacities, everyElement(0.0));
  });

  testWidgets('Manual size controls and color palette update timer style',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(
          persistSettings: false,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Görünüm & Boyut Ayarları'));
    await tester.pumpAndSettle();

    expect(find.text('Boyut'), findsOneWidget);
    expect(find.text('Manuel'), findsOneWidget);
    expect(find.text('Renk Paleti'), findsOneWidget);
    expect(find.text('Özel Palet'), findsOneWidget);

    await tester.tap(find.text('XL'));
    await tester.pump();
    await tester.tap(find.text('+'));
    await tester.pump();
    await tester.tap(find.byTooltip('Yeşil'));
    await tester.pump();

    final timerText = tester.widget<Text>(find.text('25:00'));
    expect(timerText.style?.fontSize, 88.0);
    expect(timerText.style?.color, const Color(0xFF34D399));

    // Expand custom HSV palette
    await tester.tap(find.text('Özel Palet'));
    await tester.pumpAndSettle();
    expect(find.text('Renk Tonu'), findsOneWidget);
    expect(find.text('Canlılık'), findsOneWidget);
  });

  testWidgets('Daily worked hours load for today and reset cleanly',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final todayKey =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    SharedPreferences.setMockInitialValues({
      'timer_work_date': todayKey,
      'timer_work_seconds': 5400, // 1 hr 30 min
      'timer_countdown_laps_today': 3,
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(persistSettings: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bugün: 1 sa 30 dk'), findsOneWidget);
    expect(find.text('Tur: 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Görünüm & Boyut Ayarları'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Günü Sıfırla'));
    await tester.pump();

    expect(find.text('Bugün: 0 sa 00 dk'), findsOneWidget);
    expect(find.text('Tur: 0'), findsOneWidget);
  });

  testWidgets('Stopwatch records laps with Tur button and L shortcut',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(persistSettings: false),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Kronometre'));
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);

    await tester.tap(find.text('Başlat'));
    await tester.pump();

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    // Tap Tur button for lap 1
    await tester.tap(find.widgetWithText(InkWell, 'Tur'));
    await tester.pump();
    expect(find.text('Tur: 1'), findsOneWidget);

    // Press L shortcut for lap 2
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(find.text('Tur: 2'), findsOneWidget);

    // Open laps drawer by tapping Tur: 2 badge
    await tester.tap(find.text('Tur: 2'));
    await tester.pumpAndSettle();
    expect(find.text('Turlar (2)'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
  });

  testWidgets('Keyboard shortcuts control start/pause, mode, pin, and reset',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(
          persistSettings: false,
        ),
      ),
    );
    await tester.pump();

    // Space starts and pauses countdown
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Duraklat'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Başlat'), findsOneWidget);

    // M switches mode to Kronometre
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);

    // P toggles always-on-top pin
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(find.byTooltip('Her Zaman Üstte: Kapalı (P)'), findsOneWidget);

    // R resets active timer cleanly
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(find.text('Başlat'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
  });

  testWidgets('Countdown presets, custom time, and close button work',
      (WidgetTester tester) async {
    bool closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: FloatingTimerScreen(
          initialDuration: const Duration(minutes: 10),
          persistSettings: false,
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

  testWidgets(
      'Countdown finishes, increments lap count, shows SÜRE DOLDU!, and stays on screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FloatingTimerScreen(
          initialDuration: Duration(seconds: 1),
          persistSettings: false,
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
    expect(find.text('Tur: 1'), findsOneWidget);
    expect(find.text('Yeniden'), findsOneWidget);
    expect(find.text('+1 dk'), findsOneWidget);
  });
}
