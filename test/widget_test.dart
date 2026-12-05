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

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, Colors.transparent);
  });

  testWidgets('Auto-hiding controls hide when mouse is outside and show on hover',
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

    // Initially controls should be faded out (opacity 0)
    final initialOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(initialOpacities, everyElement(0.0));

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

  testWidgets('Size presets and color options update timer style',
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
    expect(find.text('Renk'), findsOneWidget);
    expect(find.text('Parlaklık'), findsOneWidget);
    expect(find.text('Arka Cam'), findsOneWidget);

    await tester.tap(find.text('XL'));
    await tester.pump();
    await tester.tap(find.byTooltip('Yeşil'));
    await tester.pump();

    final timerText = tester.widget<Text>(find.text('25:00'));
    expect(timerText.style?.fontSize, 84.0);
    expect(timerText.style?.color, const Color(0xFF34D399));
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

  testWidgets('Countdown finishes, shows SÜRE DOLDU!, and stays on screen',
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
    expect(find.text('Yeniden'), findsOneWidget);
    expect(find.text('+1 dk'), findsOneWidget);
  });

  testWidgets('Stopwatch mode starts, pauses, and resets',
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
