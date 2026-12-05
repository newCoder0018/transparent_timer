import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/app_theme.dart';

enum TimerMode { countdown, stopwatch }

enum TimerSizePreset {
  small('S', 36, 30, Size(290, 160)),
  medium('M', 50, 40, Size(340, 185)),
  large('L', 66, 52, Size(390, 210)),
  extraLarge('XL', 84, 64, Size(445, 235));

  final String label;
  final double fontSize;
  final double hourFontSize;
  final Size compactWindowSize;

  const TimerSizePreset(
    this.label,
    this.fontSize,
    this.hourFontSize,
    this.compactWindowSize,
  );
}

class TimerColorOption {
  final String name;
  final Color color;

  const TimerColorOption(this.name, this.color);
}

const List<TimerColorOption> kTimerColors = [
  TimerColorOption('Beyaz', Colors.white),
  TimerColorOption('Yeşil', Color(0xFF34D399)),
  TimerColorOption('Mavi', Color(0xFF60A5FA)),
  TimerColorOption('Turuncu', Color(0xFFFB923C)),
  TimerColorOption('Pembe', Color(0xFFF472B6)),
  TimerColorOption('Sarı', Color(0xFFFBBF24)),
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
    with SingleTickerProviderStateMixin {
  static const String _prefSizeKey = 'timer_size_index';
  static const String _prefColorKey = 'timer_color_index';
  static const String _prefTextOpacityKey = 'timer_text_opacity';
  static const String _prefGlassOpacityKey = 'timer_glass_opacity';
  static const String _prefModeKey = 'timer_mode';
  static const String _prefCountdownSecKey = 'timer_countdown_seconds';

  late TimerMode _mode;
  late Duration _countdownTarget;

  // Drift-free stopwatches for both modes
  final Stopwatch _countdownWatch = Stopwatch();
  Duration _countdownElapsedOffset = Duration.zero;
  bool _countdownFinished = false;

  final Stopwatch _stopwatch = Stopwatch();
  Duration _stopwatchElapsedOffset = Duration.zero;

  Timer? _ticker;
  Timer? _introTimer;

  bool _isAlwaysOnTop = true;
  bool _isHovered = false;
  bool _introControlsVisible = true;
  bool _showDurationEditor = false;
  bool _showSettingsPanel = false;
  bool _showCustomInput = false;

  // Visual customization state
  TimerSizePreset _sizePreset = TimerSizePreset.medium;
  int _colorIndex = 0;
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
      _showSettingsPanel;

  Color get _selectedColor =>
      kTimerColors[_colorIndex.clamp(0, kTimerColors.length - 1)].color;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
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

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      final sizeIdx = prefs.getInt(_prefSizeKey);
      final colorIdx = prefs.getInt(_prefColorKey);
      final textOp = prefs.getDouble(_prefTextOpacityKey);
      final glassOp = prefs.getDouble(_prefGlassOpacityKey);
      final modeStr = prefs.getString(_prefModeKey);
      final savedSeconds = prefs.getInt(_prefCountdownSecKey);

      setState(() {
        if (sizeIdx != null &&
            sizeIdx >= 0 &&
            sizeIdx < TimerSizePreset.values.length) {
          _sizePreset = TimerSizePreset.values[sizeIdx];
        }
        if (colorIdx != null &&
            colorIdx >= 0 &&
            colorIdx < kTimerColors.length) {
          _colorIndex = colorIdx;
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
      });

      _syncWindowSize();
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    if (!widget.persistSettings) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefSizeKey, _sizePreset.index);
      await prefs.setInt(_prefColorKey, _colorIndex);
      await prefs.setDouble(_prefTextOpacityKey, _textOpacity);
      await prefs.setDouble(_prefGlassOpacityKey, _glassOpacity);
      await prefs.setString(
        _prefModeKey,
        _mode == TimerMode.stopwatch ? 'stopwatch' : 'countdown',
      );
      await prefs.setInt(_prefCountdownSecKey, _countdownTarget.inSeconds);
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

    if (_countdownWatch.isRunning) {
      final rem = _countdownRemaining;
      if (rem == Duration.zero && !_countdownFinished) {
        _countdownWatch.stop();
        _countdownWatch.reset();
        _countdownElapsedOffset = _countdownTarget;
        _countdownFinished = true;
        _pulseController.repeat(reverse: true);
        SystemSound.play(SystemSoundType.alert);
      }
    }

    if (_countdownWatch.isRunning ||
        _stopwatch.isRunning ||
        _countdownFinished) {
      setState(() {});
    }
  }

  Future<void> _startDragging() async {
    if (!_isDesktop) return;
    try {
      await windowManager.startDragging();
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

  Size _targetWindowSize() {
    final base = _sizePreset.compactWindowSize;
    double width = base.width;
    double height = base.height;

    if (_showSettingsPanel) {
      width = width < 365 ? 365 : width;
      height = base.height + 195;
    } else if (_showDurationEditor) {
      width = width < 340 ? 340 : width;
      height = base.height + 90;
    }
    return Size(width, height);
  }

  Future<void> _syncWindowSize() async {
    if (!_isDesktop) return;
    try {
      await windowManager.setSize(_targetWindowSize());
    } catch (_) {}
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
        _showCustomInput = false;
      }
    });
    _syncWindowSize();
  }

  void _switchMode(TimerMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      if (mode == TimerMode.stopwatch && _showDurationEditor) {
        _showDurationEditor = false;
        _showCustomInput = false;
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
      } else {
        if (_showDurationEditor || _showSettingsPanel) {
          _showDurationEditor = false;
          _showSettingsPanel = false;
          _showCustomInput = false;
          _syncWindowSize();
        }
        _countdownWatch.start();
      }
    } else {
      if (_stopwatch.isRunning) {
        _stopwatchElapsedOffset += _stopwatch.elapsed;
        _stopwatch
          ..stop()
          ..reset();
      } else {
        _stopwatch.start();
      }
    }
    setState(() {});
  }

  void _resetActiveTimer() {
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
    }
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
    _countdownWatch.start();
    setState(() {});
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
        (_showDurationEditor || _showSettingsPanel)) {
      setState(() {
        _showDurationEditor = false;
        _showSettingsPanel = false;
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

    final Color accentColor = _countdownFinished && isCountdown
        ? AppTheme.accentRose
        : (_colorIndex == 0
            ? (_isRunning ? AppTheme.secondary : AppTheme.primaryLight)
            : _selectedColor);

    final bool showControls = _controlsVisible;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Focus(
        focusNode: _rootFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          onEnter: (_) {
            _introTimer?.cancel();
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                        const SizedBox(height: 6),
                        _buildProgressBar(progress, accentColor),
                      ] else
                        const SizedBox(height: 9),
                      const SizedBox(height: 8),
                      _buildAutoHideSection(
                        visible: showControls ||
                            (isCountdown && _countdownFinished),
                        child: _buildControlButtons(isCountdown),
                      ),
                      if (isCountdown && _showDurationEditor) ...[
                        const SizedBox(height: 8),
                        _buildDurationEditor(),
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
        duration: const Duration(milliseconds: 200),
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
            icon: Icons.tune_rounded,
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
        ? _sizePreset.hourFontSize
        : _sizePreset.fontSize;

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
                  fontSize: (activeFontSize * 0.42).clamp(16.0, 34.0),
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
    final double barWidth =
        (_sizePreset.compactWindowSize.width - 110).clamp(170.0, 310.0);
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Size selector row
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
                  selected: _sizePreset == preset,
                  onTap: () {
                    setState(() => _sizePreset = preset);
                    _syncWindowSize();
                    _savePreferences();
                  },
                ),
                if (preset != TimerSizePreset.extraLarge)
                  const SizedBox(width: 4),
              ],
            ],
          ),
          const SizedBox(height: 8),
          // Color selector row
          Row(
            children: [
              const Text(
                'Renk',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              for (int i = 0; i < kTimerColors.length; i++) ...[
                Tooltip(
                  message: kTimerColors[i].name,
                  child: InkWell(
                    onTap: () {
                      setState(() => _colorIndex = i);
                      _savePreferences();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: kTimerColors[i].color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorIndex == i
                              ? AppTheme.primaryLight
                              : Colors.white.withValues(alpha: 0.35),
                          width: _colorIndex == i ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
                if (i < kTimerColors.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 6),
          // Text opacity / brightness slider
          _buildCompactSliderRow(
            label: 'Parlaklık',
            valueLabel: '${(_textOpacity * 100).round()}%',
            value: _textOpacity,
            min: 0.25,
            max: 1.0,
            onChanged: (val) => setState(() => _textOpacity = val),
            onChangeEnd: (_) => _savePreferences(),
          ),
          // Glass tint opacity slider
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
          const Center(
            child: Text(
              'Space: Başlat/Duraklat • R: Sıfırla • M: Mod • P: Sabitle',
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
          width: 62,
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
              value: value,
              min: min,
              max: max,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ),
        SizedBox(
          width: 34,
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
