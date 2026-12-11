import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/app_theme.dart';

enum TimerMode { countdown, stopwatch }

enum TimerSizePreset {
  small('S', 36),
  medium('M', 50),
  large('L', 66),
  extraLarge('XL', 84);

  final String label;
  final double fontSize;

  const TimerSizePreset(this.label, this.fontSize);
}

class TimerColorOption {
  final String name;
  final Color color;

  const TimerColorOption(this.name, this.color);
}

const List<TimerColorOption> kTimerPaletteSwatches = [
  TimerColorOption('Beyaz', Colors.white),
  TimerColorOption('Buz Mavisi', Color(0xFF38BDF8)),
  TimerColorOption('Mavi', Color(0xFF60A5FA)),
  TimerColorOption('İndigo', Color(0xFF818CF8)),
  TimerColorOption('Mor', Color(0xFFC084FC)),
  TimerColorOption('Pembe', Color(0xFFF472B6)),
  TimerColorOption('Mercan', Color(0xFFFB7185)),
  TimerColorOption('Turuncu', Color(0xFFFB923C)),
  TimerColorOption('Altın', Color(0xFFFBBF24)),
  TimerColorOption('Yeşil', Color(0xFF34D399)),
];

class FloatingTimerScreen extends StatefulWidget {
  final Duration initialDuration;
  final TimerMode initialMode;
  final VoidCallback? onClose;
  final bool persistSettings;
  final Duration autoHideIntroDuration;

  const FloatingTimerScreen({
    super.key,
    this.initialDuration = const Duration(minutes: 25),
    this.initialMode = TimerMode.countdown,
    this.onClose,
    this.persistSettings = true,
    this.autoHideIntroDuration = const Duration(seconds: 3),
  });

  @override
  State<FloatingTimerScreen> createState() => _FloatingTimerScreenState();
}

class _FloatingTimerScreenState extends State<FloatingTimerScreen>
    with SingleTickerProviderStateMixin, WindowListener {
  static const String _prefFontSizeKey = 'timer_font_size';
  static const String _prefColorArgbKey = 'timer_color_argb';
  static const String _prefTextOpacityKey = 'timer_text_opacity';
  static const String _prefGlassOpacityKey = 'timer_glass_opacity';
  static const String _prefModeKey = 'timer_mode';
  static const String _prefCountdownSecKey = 'timer_countdown_seconds';
  static const String _prefWorkDateKey = 'timer_work_date';
  static const String _prefWorkSecondsKey = 'timer_work_seconds';
  static const String _prefCountdownLapsKey = 'timer_countdown_laps_today';

  static const double _minFontSize = 24.0;
  static const double _maxFontSize = 120.0;

  late TimerMode _mode;
  late Duration _countdownTarget;

  // Drift-free stopwatches for both modes
  final Stopwatch _countdownWatch = Stopwatch();
  Duration _countdownElapsedOffset = Duration.zero;
  bool _countdownFinished = false;

  final Stopwatch _stopwatch = Stopwatch();
  Duration _stopwatchElapsedOffset = Duration.zero;

  // Lap & daily work tracking
  int _countdownLaps = 0;
  final List<Duration> _stopwatchLaps = [];
  late String _trackedDateKey;
  int _todayWorkedMs = 0;
  DateTime? _lastActiveTickAt;
  DateTime? _lastWorkPersistAt;

  Timer? _ticker;
  Timer? _introTimer;

  bool _isAlwaysOnTop = true;
  bool _isHovered = false;
  bool _introControlsVisible = true;
  bool _showDurationEditor = false;
  bool _showSettingsPanel = false;
  bool _showLapsPanel = false;
  bool _showCustomInput = false;
  bool _showCustomPalette = false;
  bool _isSyncingWindowSize = false;

  // Visual customization state
  double _fontSize = TimerSizePreset.medium.fontSize;
  Color _selectedColor = Colors.white;
  HSVColor _paletteHsv = HSVColor.fromColor(const Color(0xFF34D399));
  double _textOpacity = 1.0;
  double _glassOpacity = 0.0;

  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;
  late final FocusNode _rootFocusNode;
  late final FocusNode _minutesFocusNode;
  late final FocusNode _secondsFocusNode;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  bool get _controlsVisible =>
      _isHovered ||
      _introControlsVisible ||
      _showDurationEditor ||
      _showSettingsPanel ||
      _showLapsPanel;

  int get _activeLapCount =>
      _mode == TimerMode.countdown ? _countdownLaps : _stopwatchLaps.length;

  Duration get _todayWorkedDuration => Duration(milliseconds: _todayWorkedMs);

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _trackedDateKey = _formatDateKey(DateTime.now());
    _countdownTarget = widget.initialDuration > Duration.zero
        ? widget.initialDuration
        : const Duration(minutes: 1);

    _minutesController = TextEditingController(
      text: (_countdownTarget.inSeconds ~/ 60).toString(),
    );
    _secondsController = TextEditingController(
      text: (_countdownTarget.inSeconds % 60).toString().padLeft(2, '0'),
    );

    _rootFocusNode = FocusNode();
    _minutesFocusNode = FocusNode();
    _secondsFocusNode = FocusNode();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (_isDesktop) {
      try {
        windowManager.addListener(this);
      } catch (_) {}
    }

    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _onTick();
    });

    if (widget.autoHideIntroDuration > Duration.zero) {
      _introTimer = Timer(widget.autoHideIntroDuration, () {
        if (!mounted) return;
        setState(() {
          _introControlsVisible = false;
        });
      });
    } else {
      _introControlsVisible = false;
    }

    if (widget.persistSettings) {
      _loadPreferences();
    }
  }

  @override
  void dispose() {
    _saveWorkStats();
    if (_isDesktop) {
      try {
        windowManager.removeListener(this);
      } catch (_) {}
    }
    _ticker?.cancel();
    _introTimer?.cancel();
    _minutesController.dispose();
    _secondsController.dispose();
    _rootFocusNode.dispose();
    _minutesFocusNode.dispose();
    _secondsFocusNode.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void onWindowBlur() {
    if (!mounted) return;
    if (_showDurationEditor || _showSettingsPanel || _showLapsPanel) return;
    _introTimer?.cancel();
    if (_isHovered || _introControlsVisible) {
      setState(() {
        _isHovered = false;
        _introControlsVisible = false;
      });
    }
  }

  @override
  void onWindowResized() async {
    if (!mounted || !_isDesktop || _isSyncingWindowSize) return;
    if (_showDurationEditor || _showSettingsPanel || _showLapsPanel) return;
    try {
      final size = await windowManager.getSize();
      if (!mounted) return;
      final byWidth = (size.width - 100) / 4.5;
      final byHeight = (size.height - 125) / 1.45;
      final nextFont = math.min(byWidth, byHeight).clamp(_minFontSize, _maxFontSize);
      if ((nextFont - _fontSize).abs() >= 1.0) {
        setState(() {
          _fontSize = nextFont;
        });
        _savePreferences();
      }
    } catch (_) {}
  }

  String _formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      final savedFontSize = prefs.getDouble(_prefFontSizeKey);
      final savedColorArgb = prefs.getInt(_prefColorArgbKey);
      final textOp = prefs.getDouble(_prefTextOpacityKey);
      final glassOp = prefs.getDouble(_prefGlassOpacityKey);
      final modeStr = prefs.getString(_prefModeKey);
      final savedSeconds = prefs.getInt(_prefCountdownSecKey);

      final todayKey = _formatDateKey(DateTime.now());
      final storedDate = prefs.getString(_prefWorkDateKey);
      final storedWorkSeconds = prefs.getInt(_prefWorkSecondsKey) ?? 0;
      final storedLaps = prefs.getInt(_prefCountdownLapsKey) ?? 0;

      setState(() {
        if (savedFontSize != null) {
          _fontSize = savedFontSize.clamp(_minFontSize, _maxFontSize);
        }
        if (savedColorArgb != null) {
          _selectedColor = Color(savedColorArgb);
          _paletteHsv = HSVColor.fromColor(_selectedColor);
        }
        if (textOp != null) {
          _textOpacity = textOp.clamp(0.25, 1.0);
        }
        if (glassOp != null) {
          _glassOpacity = glassOp.clamp(0.0, 0.45);
        }
        if (modeStr == 'stopwatch') {
          _mode = TimerMode.stopwatch;
        } else if (modeStr == 'countdown') {
          _mode = TimerMode.countdown;
        }
        if (savedSeconds != null && savedSeconds > 0) {
          _countdownTarget = Duration(seconds: savedSeconds);
          _minutesController.text = (savedSeconds ~/ 60).toString();
          _secondsController.text =
              (savedSeconds % 60).toString().padLeft(2, '0');
        }
        _trackedDateKey = todayKey;
        if (storedDate == todayKey) {
          _todayWorkedMs = math.max(0, storedWorkSeconds) * 1000;
          _countdownLaps = math.max(0, storedLaps);
        } else {
          _todayWorkedMs = 0;
          _countdownLaps = 0;
        }
      });

      _syncWindowSize();
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    if (!widget.persistSettings) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefFontSizeKey, _fontSize);
      await prefs.setInt(_prefColorArgbKey, _selectedColor.toARGB32());
      await prefs.setDouble(_prefTextOpacityKey, _textOpacity);
      await prefs.setDouble(_prefGlassOpacityKey, _glassOpacity);
      await prefs.setString(
        _prefModeKey,
        _mode == TimerMode.stopwatch ? 'stopwatch' : 'countdown',
      );
      await prefs.setInt(_prefCountdownSecKey, _countdownTarget.inSeconds);
    } catch (_) {}
  }

  Future<void> _saveWorkStats() async {
    if (!widget.persistSettings) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefWorkDateKey, _trackedDateKey);
      await prefs.setInt(_prefWorkSecondsKey, _todayWorkedMs ~/ 1000);
      await prefs.setInt(_prefCountdownLapsKey, _countdownLaps);
    } catch (_) {}
  }

  Duration get _countdownElapsed =>
      _countdownElapsedOffset +
      (_countdownWatch.isRunning ? _countdownWatch.elapsed : Duration.zero);

  Duration get _countdownRemaining {
    final rem = _countdownTarget - _countdownElapsed;
    return rem.isNegative ? Duration.zero : rem;
  }

  Duration get _stopwatchElapsed =>
      _stopwatchElapsedOffset +
      (_stopwatch.isRunning ? _stopwatch.elapsed : Duration.zero);

  bool get _isRunning => _mode == TimerMode.countdown
      ? _countdownWatch.isRunning
      : _stopwatch.isRunning;

  void _onTick() {
    if (!mounted) return;

    final now = DateTime.now();
    final todayKey = _formatDateKey(now);
    bool shouldUpdate = false;

    if (todayKey != _trackedDateKey) {
      _trackedDateKey = todayKey;
      _todayWorkedMs = 0;
      _countdownLaps = 0;
      _saveWorkStats();
      shouldUpdate = true;
    }

    final anyRunning = _countdownWatch.isRunning || _stopwatch.isRunning;
    if (anyRunning) {
      if (_lastActiveTickAt != null) {
        final deltaMs = now.difference(_lastActiveTickAt!).inMilliseconds;
        if (deltaMs > 0 && deltaMs < 2500) {
          _todayWorkedMs += deltaMs;
        }
      }
      _lastActiveTickAt = now;
      if (_lastWorkPersistAt == null ||
          now.difference(_lastWorkPersistAt!).inSeconds >= 5) {
        _lastWorkPersistAt = now;
        _saveWorkStats();
      }
      shouldUpdate = true;
    } else {
      _lastActiveTickAt = null;
    }

    if (_countdownWatch.isRunning) {
      final rem = _countdownRemaining;
      if (rem == Duration.zero && !_countdownFinished) {
        _countdownWatch.stop();
        _countdownWatch.reset();
        _countdownElapsedOffset = _countdownTarget;
        _countdownFinished = true;
        _countdownLaps += 1;
        _lastActiveTickAt = null;
        _saveWorkStats();
        _pulseController.repeat(reverse: true);
        SystemSound.play(SystemSoundType.alert);
        shouldUpdate = true;
      }
    }

    if (shouldUpdate || _countdownFinished) {
      setState(() {});
    }
  }

  Future<void> _startDragging() async {
    if (!_isDesktop) return;
    try {
      await windowManager.startDragging();
    } catch (_) {}
  }

  Future<void> _startCornerResize() async {
    if (!_isDesktop) return;
    try {
      await windowManager.startResizing(ResizeEdge.bottomRight);
    } catch (_) {}
  }

  Future<void> _toggleAlwaysOnTop() async {
    final next = !_isAlwaysOnTop;
    setState(() {
      _isAlwaysOnTop = next;
    });
    if (!_isDesktop) return;
    try {
      await windowManager.setAlwaysOnTop(next);
    } catch (_) {}
  }

  Future<void> _closeApp() async {
    await _saveWorkStats();
    if (widget.onClose != null) {
      widget.onClose!();
      return;
    }
    if (_isDesktop) {
      try {
        await windowManager.close();
      } catch (_) {}
    }
  }

  Size _compactWindowSizeForFont(double fontSize) {
    final width = (fontSize * 4.5 + 100).clamp(285.0, 620.0);
    final height = (fontSize * 1.45 + 125).clamp(170.0, 340.0);
    return Size(width, height);
  }

  Size _targetWindowSize() {
    final base = _compactWindowSizeForFont(_fontSize);
    double width = base.width;
    double height = base.height;

    if (_showSettingsPanel) {
      width = math.max(width, 395.0);
      height = base.height + (_showCustomPalette ? 315.0 : 230.0);
    } else if (_showDurationEditor) {
      width = math.max(width, 350.0);
      height = base.height + 92.0;
    } else if (_showLapsPanel && _mode == TimerMode.stopwatch) {
      width = math.max(width, 340.0);
      height = base.height + 125.0;
    }
    return Size(width, height);
  }

  Future<void> _syncWindowSize() async {
    if (!_isDesktop) return;
    _isSyncingWindowSize = true;
    try {
      await windowManager.setSize(_targetWindowSize());
    } catch (_) {
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        _isSyncingWindowSize = false;
      });
    }
  }

  void _revealControlsTemporarily() {
    _introTimer?.cancel();
    setState(() {
      _introControlsVisible = true;
    });
    if (widget.autoHideIntroDuration > Duration.zero) {
      _introTimer = Timer(widget.autoHideIntroDuration, () {
        if (!mounted) return;
        setState(() {
          _introControlsVisible = false;
        });
      });
    }
  }

  void _toggleDurationEditor() {
    setState(() {
      _showDurationEditor = !_showDurationEditor;
      if (_showDurationEditor) {
        _showSettingsPanel = false;
        _showLapsPanel = false;
        _minutesController.text = (_countdownTarget.inSeconds ~/ 60).toString();
        _secondsController.text =
            (_countdownTarget.inSeconds % 60).toString().padLeft(2, '0');
      } else {
        _showCustomInput = false;
      }
    });
    _syncWindowSize();
  }

  void _toggleSettingsPanel() {
    setState(() {
      _showSettingsPanel = !_showSettingsPanel;
      if (_showSettingsPanel) {
        _showDurationEditor = false;
        _showLapsPanel = false;
        _showCustomInput = false;
      }
    });
    _syncWindowSize();
  }

  void _toggleLapsPanel() {
    if (_mode != TimerMode.stopwatch) return;
    setState(() {
      _showLapsPanel = !_showLapsPanel;
      if (_showLapsPanel) {
        _showSettingsPanel = false;
        _showDurationEditor = false;
        _showCustomInput = false;
      }
    });
    _syncWindowSize();
  }

  void _switchMode(TimerMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      if (mode == TimerMode.stopwatch) {
        _showDurationEditor = false;
        _showCustomInput = false;
      } else {
        _showLapsPanel = false;
      }
    });
    _syncWindowSize();
    _savePreferences();
  }

  void _toggleStartPause() {
    if (_mode == TimerMode.countdown) {
      if (_countdownFinished) {
        _restartCountdown();
        return;
      }
      if (_countdownWatch.isRunning) {
        _countdownElapsedOffset += _countdownWatch.elapsed;
        _countdownWatch
          ..stop()
          ..reset();
        _lastActiveTickAt = null;
        _saveWorkStats();
      } else {
        if (_showDurationEditor || _showSettingsPanel) {
          _showDurationEditor = false;
          _showSettingsPanel = false;
          _showCustomInput = false;
          _syncWindowSize();
        }
        _lastActiveTickAt = DateTime.now();
        _countdownWatch.start();
      }
    } else {
      if (_stopwatch.isRunning) {
        _stopwatchElapsedOffset += _stopwatch.elapsed;
        _stopwatch
          ..stop()
          ..reset();
        _lastActiveTickAt = null;
        _saveWorkStats();
      } else {
        if (_showSettingsPanel) {
          _showSettingsPanel = false;
          _syncWindowSize();
        }
        _lastActiveTickAt = DateTime.now();
        _stopwatch.start();
      }
    }
    setState(() {});
  }

  void _resetActiveTimer() {
    _lastActiveTickAt = null;
    if (_mode == TimerMode.countdown) {
      _countdownWatch
        ..stop()
        ..reset();
      _countdownElapsedOffset = Duration.zero;
      _countdownFinished = false;
      _pulseController.stop();
      _pulseController.reset();
    } else {
      _stopwatch
        ..stop()
        ..reset();
      _stopwatchElapsedOffset = Duration.zero;
      _stopwatchLaps.clear();
      if (_showLapsPanel) {
        _showLapsPanel = false;
        _syncWindowSize();
      }
    }
    _saveWorkStats();
    setState(() {});
  }

  void _restartCountdown() {
    _countdownWatch
      ..stop()
      ..reset();
    _countdownElapsedOffset = Duration.zero;
    _countdownFinished = false;
    _pulseController.stop();
    _pulseController.reset();
    _lastActiveTickAt = DateTime.now();
    _countdownWatch.start();
    setState(() {});
  }

  void _recordStopwatchLap() {
    if (_mode != TimerMode.stopwatch) return;
    final elapsed = _stopwatchElapsed;
    if (elapsed == Duration.zero) return;
    setState(() {
      _stopwatchLaps.add(elapsed);
    });
  }

  void _resetTodayStats() {
    setState(() {
      _todayWorkedMs = 0;
      _countdownLaps = 0;
    });
    _saveWorkStats();
  }

  void _setFontSize(double size) {
    setState(() {
      _fontSize = size.clamp(_minFontSize, _maxFontSize);
    });
    _syncWindowSize();
  }

  void _selectColor(Color color, {bool updatePalette = true}) {
    setState(() {
      _selectedColor = color;
      if (updatePalette) {
        _paletteHsv = HSVColor.fromColor(color);
      }
    });
    _savePreferences();
  }

  void _setCountdownDuration(Duration duration) {
    final safeDuration =
        duration.inSeconds < 1 ? const Duration(seconds: 1) : duration;
    _countdownWatch
      ..stop()
      ..reset();
    _countdownElapsedOffset = Duration.zero;
    _countdownFinished = false;
    _pulseController.stop();
    _pulseController.reset();
    _lastActiveTickAt = null;
    setState(() {
      _countdownTarget = safeDuration;
      _minutesController.text = (safeDuration.inSeconds ~/ 60).toString();
      _secondsController.text =
          (safeDuration.inSeconds % 60).toString().padLeft(2, '0');
    });
    _savePreferences();
  }

  void _addCountdownTime(Duration delta) {
    if (_countdownFinished) {
      _countdownWatch
        ..stop()
        ..reset();
      _countdownElapsedOffset = Duration.zero;
      _countdownFinished = false;
      _pulseController.stop();
      _pulseController.reset();
      setState(() {
        _countdownTarget =
            delta.inSeconds < 1 ? const Duration(minutes: 1) : delta;
      });
      _savePreferences();
      return;
    }

    final currentRemaining = _countdownRemaining;
    final nextRemaining = currentRemaining + delta;
    if (nextRemaining.inSeconds < 1) {
      return;
    }

    if (_countdownWatch.isRunning || _countdownElapsedOffset > Duration.zero) {
      setState(() {
        _countdownTarget = _countdownElapsed + nextRemaining;
      });
    } else {
      _setCountdownDuration(nextRemaining);
    }
  }

  void _applyCustomInput() {
    final mins = int.tryParse(_minutesController.text.trim()) ?? 0;
    final secs = int.tryParse(_secondsController.text.trim()) ?? 0;
    final totalSeconds = (mins.clamp(0, 999) * 60) + secs.clamp(0, 59);
    if (totalSeconds <= 0) return;

    _setCountdownDuration(Duration(seconds: totalSeconds));
    setState(() {
      _showCustomInput = false;
    });
    _rootFocusNode.requestFocus();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (_minutesFocusNode.hasFocus || _secondsFocusNode.hasFocus) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() {
          _showCustomInput = false;
          _showDurationEditor = false;
        });
        _rootFocusNode.requestFocus();
        _syncWindowSize();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _toggleStartPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _resetActiveTimer();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL && _mode == TimerMode.stopwatch) {
      _recordStopwatchLap();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      _switchMode(
        _mode == TimerMode.countdown
            ? TimerMode.stopwatch
            : TimerMode.countdown,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _toggleAlwaysOnTop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape &&
        (_showDurationEditor || _showSettingsPanel || _showLapsPanel)) {
      setState(() {
        _showDurationEditor = false;
        _showSettingsPanel = false;
        _showLapsPanel = false;
        _showCustomInput = false;
      });
      _syncWindowSize();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  String _formatStopwatchWithTenths(Duration d) {
    final tenths = (d.inMilliseconds % 1000) ~/ 100;
    return '${_formatDuration(d)}.$tenths';
  }

  String _formatTodayWorkedHours(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    return '$hours sa ${minutes.toString().padLeft(2, '0')} dk';
  }

  List<Shadow> _readableTextShadows({double opacityScale = 1.0}) => [
        Shadow(
          color: Colors.black.withValues(alpha: 0.88 * opacityScale),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
        Shadow(
          color: Colors.black.withValues(alpha: 0.65 * opacityScale),
          blurRadius: 14,
          offset: const Offset(0, 2),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final isCountdown = _mode == TimerMode.countdown;
    final displayDuration =
        isCountdown ? _countdownRemaining : _stopwatchElapsed;

    final double progress = isCountdown && _countdownTarget.inMilliseconds > 0
        ? (_countdownRemaining.inMilliseconds /
                _countdownTarget.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;

    final Color digitBaseColor = _countdownFinished && isCountdown
        ? const Color(0xFFFF8A9B)
        : _selectedColor;

    final bool isDefaultWhite = _selectedColor.toARGB32() == Colors.white.toARGB32();
    final Color accentColor = _countdownFinished && isCountdown
        ? AppTheme.accentRose
        : (isDefaultWhite
            ? (_isRunning ? AppTheme.secondary : AppTheme.primaryLight)
            : _selectedColor);

    final bool showControls = _controlsVisible;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Focus(
        focusNode: _rootFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: SizedBox.expand(
          child: MouseRegion(
            onEnter: (_) {
              _introTimer?.cancel();
              if (!_isHovered) {
                setState(() => _isHovered = true);
              }
            },
            onHover: (_) {
              if (!_isHovered) {
                setState(() => _isHovered = true);
              }
            },
            onExit: (_) {
              if (_isHovered) {
                setState(() => _isHovered = false);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => _startDragging(),
              onTap: () {
                if (!_minutesFocusNode.hasFocus && !_secondsFocusNode.hasFocus) {
                  _rootFocusNode.requestFocus();
                }
                if (!showControls) {
                  _revealControlsTemporarily();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: _glassOpacity > 0.005
                      ? Colors.black.withValues(alpha: _glassOpacity)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: _glassOpacity > 0.02
                      ? Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                          width: 1,
                        )
                      : null,
                ),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Center(
                        child: SingleChildScrollView(
                          physics: const NeverScrollableScrollPhysics(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildAutoHideSection(
                                visible: showControls,
                                child: _buildTopBar(),
                              ),
                              const SizedBox(height: 4),
                              _buildTimeDisplay(
                                isCountdown: isCountdown,
                                displayDuration: displayDuration,
                                digitColor: digitBaseColor,
                                accentColor: accentColor,
                              ),
                              if (isCountdown) ...[
                                const SizedBox(height: 5),
                                _buildAutoHideSection(
                                  visible: showControls,
                                  child: _buildProgressBar(progress, accentColor),
                                ),
                              ] else
                                const SizedBox(height: 6),
                              const SizedBox(height: 5),
                              _buildAutoHideSection(
                                visible: showControls,
                                child: _buildStatsRow(isCountdown),
                              ),
                              const SizedBox(height: 6),
                              _buildAutoHideSection(
                                visible: showControls ||
                                    (isCountdown && _countdownFinished),
                                child: _buildControlButtons(isCountdown),
                              ),
                              if (isCountdown && _showDurationEditor) ...[
                                const SizedBox(height: 8),
                                _buildDurationEditor(),
                              ],
                              if (!isCountdown && _showLapsPanel) ...[
                                const SizedBox(height: 8),
                                _buildLapsPanel(),
                              ],
                              if (_showSettingsPanel) ...[
                                const SizedBox(height: 8),
                                _buildSettingsPanel(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Manual corner resize handle (visible on hover)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: _buildAutoHideSection(
                        visible: showControls,
                        child: Tooltip(
                          message: 'Boyutu sürükleyerek ayarla',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: (_) => _startCornerResize(),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.resizeDownRight,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.south_east_rounded,
                                  size: 13,
                                  color: Colors.white.withValues(alpha: 0.7),
                                  shadows: _readableTextShadows(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAutoHideSection({
    required bool visible,
    required Widget child,
  }) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        child: child,
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      color: Colors.transparent,
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 16,
            color: Colors.white.withValues(alpha: 0.78),
            shadows: _readableTextShadows(),
          ),
          const SizedBox(width: 4),
          _buildModeSelector(),
          const Spacer(),
          _buildTinyIconButton(
            icon: Icons.palette_outlined,
            tooltip: 'Görünüm & Boyut Ayarları',
            color: _showSettingsPanel ? AppTheme.secondary : Colors.white,
            onTap: _toggleSettingsPanel,
          ),
          const SizedBox(width: 6),
          _buildTinyIconButton(
            icon: _isAlwaysOnTop
                ? Icons.push_pin_rounded
                : Icons.push_pin_outlined,
            tooltip: _isAlwaysOnTop
                ? 'Her Zaman Üstte: Açık (P)'
                : 'Her Zaman Üstte: Kapalı (P)',
            color: _isAlwaysOnTop ? AppTheme.accentAmber : Colors.white70,
            onTap: _toggleAlwaysOnTop,
          ),
          const SizedBox(width: 6),
          _buildTinyIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Kapat',
            color: Colors.white,
            backgroundColor: AppTheme.accentRose.withValues(alpha: 0.72),
            onTap: _closeApp,
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector() {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.36),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeChip(
            label: 'Geri Sayım',
            selected: _mode == TimerMode.countdown,
            onTap: () => _switchMode(TimerMode.countdown),
          ),
          _buildModeChip(
            label: 'Kronometre',
            selected: _mode == TimerMode.stopwatch,
            onTap: () => _switchMode(TimerMode.stopwatch),
          ),
        ],
      ),
    );
  }

  Widget _buildModeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primary.withValues(alpha: 0.85)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildTinyIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color color = Colors.white,
    Color? backgroundColor,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: backgroundColor ?? Colors.black.withValues(alpha: 0.36),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }

  Widget _buildTimeDisplay({
    required bool isCountdown,
    required Duration displayDuration,
    required Color digitColor,
    required Color accentColor,
  }) {
    final tenths = (displayDuration.inMilliseconds % 1000) ~/ 100;
    final formatted = _formatDuration(displayDuration);
    final double activeFontSize = displayDuration.inHours > 0
        ? (_fontSize * 0.78).clamp(20.0, 96.0)
        : _fontSize;

    final Color effectiveColor = digitColor.withValues(alpha: _textOpacity);
    final shadows = [
      ..._readableTextShadows(opacityScale: _textOpacity),
      Shadow(
        color: accentColor.withValues(alpha: 0.45 * _textOpacity),
        blurRadius: 16,
      ),
    ];

    final timeRow = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            formatted,
            style: TextStyle(
              fontSize: activeFontSize,
              height: 1.05,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
              color: effectiveColor,
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: shadows,
            ),
          ),
          if (!isCountdown)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                '.$tenths',
                style: TextStyle(
                  fontSize: (activeFontSize * 0.42).clamp(14.0, 42.0),
                  fontWeight: FontWeight.w700,
                  color: effectiveColor.withValues(
                    alpha: (0.85 * _textOpacity).clamp(0.2, 1.0),
                  ),
                  fontFeatures: const [FontFeature.tabularFigures()],
                  shadows: _readableTextShadows(opacityScale: _textOpacity),
                ),
              ),
            ),
        ],
      ),
    );

    if (isCountdown && _countdownFinished) {
      return ScaleTransition(
        scale: _pulseAnimation,
        child: Column(
          children: [
            timeRow,
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.accentRose.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.accentRose.withValues(alpha: 0.45),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Text(
                'SÜRE DOLDU!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return timeRow;
  }

  Widget _buildProgressBar(double progress, Color accentColor) {
    final double barWidth = (_fontSize * 3.8).clamp(170.0, 340.0);
    return Opacity(
      opacity: _textOpacity,
      child: Container(
        width: barWidth,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.34),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 0.5,
          ),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: progress,
            child: Container(
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatsRow(bool isCountdown) {
    final workedHoursDecimal =
        (_todayWorkedDuration.inMinutes / 60.0).toStringAsFixed(1);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: [
        InkWell(
          onTap: isCountdown ? null : _toggleLapsPanel,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: !isCountdown && _showLapsPanel
                  ? AppTheme.secondary.withValues(alpha: 0.72)
                  : Colors.black.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.flag_outlined,
                  size: 11.5,
                  color: AppTheme.accentAmber,
                ),
                const SizedBox(width: 4),
                Text(
                  'Tur: $_activeLapCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        Tooltip(
          message:
              'Bugün toplam: ${_formatDuration(_todayWorkedDuration)} ($workedHoursDecimal sa)',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 11.5,
                  color: AppTheme.secondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Bugün: ${_formatTodayWorkedHours(_todayWorkedDuration)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControlButtons(bool isCountdown) {
    return Wrap(
      spacing: 7,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        _buildActionPill(
          icon: _countdownFinished && isCountdown
              ? Icons.replay_rounded
              : (_isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded),
          label: _countdownFinished && isCountdown
              ? 'Yeniden'
              : (_isRunning ? 'Duraklat' : 'Başlat'),
          backgroundColor: _isRunning
              ? AppTheme.accentAmber.withValues(alpha: 0.85)
              : AppTheme.primary.withValues(alpha: 0.86),
          onTap: _toggleStartPause,
        ),
        if (!isCountdown)
          _buildActionPill(
            icon: Icons.flag_rounded,
            label: 'Tur',
            onTap: _recordStopwatchLap,
          ),
        if (isCountdown && _countdownFinished)
          _buildActionPill(
            icon: Icons.add_rounded,
            label: '+1 dk',
            backgroundColor: AppTheme.secondary.withValues(alpha: 0.85),
            onTap: () => _addCountdownTime(const Duration(minutes: 1)),
          ),
        _buildActionPill(
          icon: Icons.refresh_rounded,
          label: 'Sıfırla',
          onTap: _resetActiveTimer,
        ),
        if (isCountdown)
          _buildActionPill(
            icon: Icons.timer_outlined,
            label: 'Süre',
            backgroundColor: _showDurationEditor
                ? AppTheme.secondary.withValues(alpha: 0.82)
                : null,
            onTap: _toggleDurationEditor,
          ),
      ],
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? backgroundColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: backgroundColor ?? Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLapsPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'Turlar (${_stopwatchLaps.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (_stopwatchLaps.isNotEmpty)
                InkWell(
                  onTap: () => setState(() => _stopwatchLaps.clear()),
                  child: const Text(
                    'Temizle',
                    style: TextStyle(
                      color: AppTheme.accentRose,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (_stopwatchLaps.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Henüz tur kaydedilmedi. (Kısayol: L)',
                style: TextStyle(color: Colors.white60, fontSize: 10.5),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 74),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _stopwatchLaps.length,
                itemBuilder: (context, idx) {
                  final lapIndex = _stopwatchLaps.length - 1 - idx;
                  final total = _stopwatchLaps[lapIndex];
                  final prev = lapIndex == 0
                      ? Duration.zero
                      : _stopwatchLaps[lapIndex - 1];
                  final split = total - prev;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Text(
                          '#${lapIndex + 1}',
                          style: const TextStyle(
                            color: AppTheme.accentAmber,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '+${_formatStopwatchWithTenths(split)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _formatStopwatchWithTenths(total),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDurationEditor() {
    if (_showCustomInput) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.56),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTimeField(_minutesController, _minutesFocusNode, 'dk'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                ':',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            _buildTimeField(_secondsController, _secondsFocusNode, 'sn'),
            const SizedBox(width: 8),
            _buildPresetChip(
              label: 'Uygula',
              selected: true,
              onTap: _applyCustomInput,
            ),
            const SizedBox(width: 4),
            _buildPresetChip(
              label: 'Geri',
              onTap: () {
                setState(() => _showCustomInput = false);
                _rootFocusNode.requestFocus();
              },
            ),
          ],
        ),
      );
    }

    const presets = [1, 5, 10, 25, 45];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 5,
          runSpacing: 5,
          alignment: WrapAlignment.center,
          children: [
            for (final mins in presets)
              _buildPresetChip(
                label: '${mins}d',
                selected: _countdownTarget == Duration(minutes: mins),
                onTap: () => _setCountdownDuration(Duration(minutes: mins)),
              ),
            _buildPresetChip(
              label: 'Özel',
              onTap: () => setState(() => _showCustomInput = true),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildPresetChip(
              label: '-1 dk',
              onTap: () => _addCountdownTime(const Duration(minutes: -1)),
            ),
            const SizedBox(width: 6),
            _buildPresetChip(
              label: '+1 dk',
              onTap: () => _addCountdownTime(const Duration(minutes: 1)),
            ),
            const SizedBox(width: 6),
            _buildPresetChip(
              label: '+5 dk',
              onTap: () => _addCountdownTime(const Duration(minutes: 5)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSettingsPanel() {
    final workedHoursDecimal =
        (_todayWorkedDuration.inMinutes / 60.0).toStringAsFixed(1);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Size presets + manual +/- & slider
          Row(
            children: [
              const Text(
                'Boyut',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              for (final preset in TimerSizePreset.values) ...[
                _buildPresetChip(
                  label: preset.label,
                  selected: (_fontSize - preset.fontSize).abs() < 1.0,
                  onTap: () {
                    _setFontSize(preset.fontSize);
                    _savePreferences();
                  },
                ),
                const SizedBox(width: 4),
              ],
              _buildPresetChip(
                label: '-',
                onTap: () {
                  _setFontSize(_fontSize - 4);
                  _savePreferences();
                },
              ),
              const SizedBox(width: 3),
              _buildPresetChip(
                label: '+',
                onTap: () {
                  _setFontSize(_fontSize + 4);
                  _savePreferences();
                },
              ),
            ],
          ),
          _buildCompactSliderRow(
            label: 'Manuel',
            valueLabel: '${_fontSize.round()}px',
            value: _fontSize,
            min: _minFontSize,
            max: _maxFontSize,
            onChanged: _setFontSize,
            onChangeEnd: (_) => _savePreferences(),
          ),
          const SizedBox(height: 4),
          // Color palette row + custom HSV palette toggle
          Row(
            children: [
              const Text(
                'Renk Paleti',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              _buildPresetChip(
                label: _showCustomPalette ? 'Paleti Gizle' : 'Özel Palet',
                selected: _showCustomPalette,
                onTap: () {
                  setState(() => _showCustomPalette = !_showCustomPalette);
                  _syncWindowSize();
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final swatch in kTimerPaletteSwatches)
                Tooltip(
                  message: swatch.name,
                  child: InkWell(
                    onTap: () => _selectColor(swatch.color),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: swatch.color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _selectedColor.toARGB32() ==
                                  swatch.color.toARGB32()
                              ? AppTheme.primaryLight
                              : Colors.white.withValues(alpha: 0.35),
                          width: _selectedColor.toARGB32() ==
                                  swatch.color.toARGB32()
                              ? 2.5
                              : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_showCustomPalette) ...[
            const SizedBox(height: 8),
            _buildCustomColorPalette(),
          ],
          const SizedBox(height: 6),
          _buildCompactSliderRow(
            label: 'Parlaklık',
            valueLabel: '${(_textOpacity * 100).round()}%',
            value: _textOpacity,
            min: 0.25,
            max: 1.0,
            onChanged: (val) => setState(() => _textOpacity = val),
            onChangeEnd: (_) => _savePreferences(),
          ),
          _buildCompactSliderRow(
            label: 'Arka Cam',
            valueLabel: '${(_glassOpacity * 100).round()}%',
            value: _glassOpacity,
            min: 0.0,
            max: 0.45,
            onChanged: (val) => setState(() => _glassOpacity = val),
            onChangeEnd: (_) => _savePreferences(),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bugün: ${_formatDuration(_todayWorkedDuration)} ($workedHoursDecimal sa)',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _buildPresetChip(
                label: 'Günü Sıfırla',
                onTap: _resetTodayStats,
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Space: Başlat/Duraklat • R: Sıfırla • L: Tur • M: Mod • P: Sabitle',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomColorPalette() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 54,
                child: Text(
                  'Renk Tonu',
                  style: TextStyle(color: Colors.white70, fontSize: 10.5),
                ),
              ),
              Expanded(
                child: Container(
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFFF0000),
                        Color(0xFFFFFF00),
                        Color(0xFF00FF00),
                        Color(0xFF00FFFF),
                        Color(0xFF0000FF),
                        Color(0xFFFF00FF),
                        Color(0xFFFF0000),
                      ],
                    ),
                  ),
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 12,
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 7),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 11),
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: _paletteHsv.hue,
                      min: 0.0,
                      max: 360.0,
                      onChanged: (hue) {
                        final nextHsv = _paletteHsv.withHue(hue).withSaturation(
                              _paletteHsv.saturation < 0.15
                                  ? 0.85
                                  : _paletteHsv.saturation,
                            );
                        setState(() => _paletteHsv = nextHsv);
                        _selectColor(nextHsv.toColor(), updatePalette: false);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: _selectedColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white70),
                ),
              ),
            ],
          ),
          _buildCompactSliderRow(
            label: 'Canlılık',
            valueLabel: '${(_paletteHsv.saturation * 100).round()}%',
            value: _paletteHsv.saturation,
            min: 0.0,
            max: 1.0,
            onChanged: (sat) {
              final nextHsv = _paletteHsv.withSaturation(sat);
              setState(() => _paletteHsv = nextHsv);
              _selectColor(nextHsv.toColor(), updatePalette: false);
            },
            onChangeEnd: (_) => _savePreferences(),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactSliderRow({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
              activeTrackColor: AppTheme.primaryLight,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeField(
    TextEditingController controller,
    FocusNode focusNode,
    String hint,
  ) {
    return SizedBox(
      width: 44,
      height: 28,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white54, fontSize: 11),
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppTheme.secondary),
          ),
        ),
        onSubmitted: (_) => _applyCustomInput(),
      ),
    );
  }

  Widget _buildPresetChip({
    required String label,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primary.withValues(alpha: 0.88)
              : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.45)
                : Colors.white.withValues(alpha: 0.18),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
