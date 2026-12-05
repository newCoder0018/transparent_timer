import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/app_theme.dart';

enum TimerMode { countdown, stopwatch }

class FloatingTimerScreen extends StatefulWidget {
  final Duration initialDuration;
  final TimerMode initialMode;
  final VoidCallback? onClose;

  const FloatingTimerScreen({
    super.key,
    this.initialDuration = const Duration(minutes: 25),
    this.initialMode = TimerMode.countdown,
    this.onClose,
  });

  @override
  State<FloatingTimerScreen> createState() => _FloatingTimerScreenState();
}

class _FloatingTimerScreenState extends State<FloatingTimerScreen>
    with SingleTickerProviderStateMixin {
  static const Size _compactWindowSize = Size(340, 185);
  static const Size _expandedWindowSize = Size(340, 275);

  late TimerMode _mode;
  late Duration _countdownTarget;

  // Drift-free stopwatches for both modes
  final Stopwatch _countdownWatch = Stopwatch();
  Duration _countdownElapsedOffset = Duration.zero;
  bool _countdownFinished = false;

  final Stopwatch _stopwatch = Stopwatch();
  Duration _stopwatchElapsedOffset = Duration.zero;

  Timer? _ticker;
  bool _isAlwaysOnTop = true;
  bool _showDurationEditor = false;
  bool _showCustomInput = false;

  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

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
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _minutesController.dispose();
    _secondsController.dispose();
    _pulseController.dispose();
    super.dispose();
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

    if (_countdownWatch.isRunning || _stopwatch.isRunning || _countdownFinished) {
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

  Future<void> _syncWindowSize() async {
    if (!_isDesktop) return;
    try {
      await windowManager.setSize(
        _showDurationEditor ? _expandedWindowSize : _compactWindowSize,
      );
    } catch (_) {}
  }

  void _toggleDurationEditor() {
    setState(() {
      _showDurationEditor = !_showDurationEditor;
      if (!_showDurationEditor) {
        _showCustomInput = false;
      } else {
        _minutesController.text = (_countdownTarget.inSeconds ~/ 60).toString();
        _secondsController.text =
            (_countdownTarget.inSeconds % 60).toString().padLeft(2, '0');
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
        if (_showDurationEditor) {
          _showDurationEditor = false;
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
        _countdownTarget = delta.inSeconds < 1 ? const Duration(minutes: 1) : delta;
      });
      return;
    }

    final currentRemaining = _countdownRemaining;
    final nextRemaining = currentRemaining + delta;
    if (nextRemaining.inSeconds < 1) {
      return;
    }

    if (_countdownWatch.isRunning || _countdownElapsedOffset > Duration.zero) {
      // Adjust target relative to elapsed so remaining changes cleanly by delta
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

  List<Shadow> get _readableTextShadows => [
        Shadow(
          color: Colors.black.withValues(alpha: 0.92),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
        Shadow(
          color: Colors.black.withValues(alpha: 0.72),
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

    final Color accentColor = _countdownFinished && isCountdown
        ? AppTheme.accentRose
        : (_isRunning ? AppTheme.secondary : AppTheme.primaryLight);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (_) => _startDragging(),
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildTopBar(),
              const SizedBox(height: 6),
              _buildTimeDisplay(
                isCountdown: isCountdown,
                displayDuration: displayDuration,
                accentColor: accentColor,
              ),
              if (isCountdown) ...[
                const SizedBox(height: 6),
                _buildProgressBar(progress, accentColor),
              ] else
                const SizedBox(height: 9),
              const SizedBox(height: 10),
              _buildControlButtons(isCountdown),
              if (isCountdown && _showDurationEditor) ...[
                const SizedBox(height: 10),
                _buildDurationEditor(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        Icon(
          Icons.drag_indicator_rounded,
          size: 16,
          color: Colors.white.withValues(alpha: 0.75),
          shadows: _readableTextShadows,
        ),
        const SizedBox(width: 4),
        _buildModeSelector(),
        const Spacer(),
        _buildTinyIconButton(
          icon: _isAlwaysOnTop
              ? Icons.push_pin_rounded
              : Icons.push_pin_outlined,
          tooltip: _isAlwaysOnTop ? 'Her Zaman Üstte: Açık' : 'Her Zaman Üstte: Kapalı',
          color: _isAlwaysOnTop ? AppTheme.accentAmber : Colors.white70,
          onTap: _toggleAlwaysOnTop,
        ),
        const SizedBox(width: 6),
        _buildTinyIconButton(
          icon: Icons.close_rounded,
          tooltip: 'Kapat',
          color: Colors.white,
          backgroundColor: AppTheme.accentRose.withValues(alpha: 0.65),
          onTap: _closeApp,
        ),
      ],
    );
  }

  Widget _buildModeSelector() {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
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
          color: selected ? AppTheme.primary.withValues(alpha: 0.85) : Colors.transparent,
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
            color: backgroundColor ?? Colors.black.withValues(alpha: 0.42),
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
    required Color accentColor,
  }) {
    final tenths = (displayDuration.inMilliseconds % 1000) ~/ 100;
    final formatted = _formatDuration(displayDuration);

    final timeRow = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          formatted,
          style: TextStyle(
            fontSize: displayDuration.inHours > 0 ? 40 : 48,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
            color: _countdownFinished && isCountdown
                ? const Color(0xFFFF8A9B)
                : Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
            shadows: [
              ..._readableTextShadows,
              Shadow(
                color: accentColor.withValues(alpha: 0.55),
                blurRadius: 16,
              ),
            ],
          ),
        ),
        if (!isCountdown)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text(
              '.$tenths',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.85),
                fontFeatures: const [FontFeature.tabularFigures()],
                shadows: _readableTextShadows,
              ),
            ),
          ),
      ],
    );

    if (isCountdown && _countdownFinished) {
      return ScaleTransition(
        scale: _pulseAnimation,
        child: Column(
          children: [
            timeRow,
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.accentRose.withValues(alpha: 0.85),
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

    return GestureDetector(
      onTap: isCountdown && !_isRunning ? _toggleDurationEditor : null,
      child: timeRow,
    );
  }

  Widget _buildProgressBar(double progress, Color accentColor) {
    return Container(
      width: 210,
      height: 4,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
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
    );
  }

  Widget _buildControlButtons(bool isCountdown) {
    return Wrap(
      spacing: 8,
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
              : AppTheme.primary.withValues(alpha: 0.88),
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
            icon: Icons.tune_rounded,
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: backgroundColor ?? Colors.black.withValues(alpha: 0.46),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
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
            _buildTimeField(_minutesController, 'dk'),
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
            _buildTimeField(_secondsController, 'sn'),
            const SizedBox(width: 8),
            _buildPresetChip(
              label: 'Uygula',
              selected: true,
              onTap: _applyCustomInput,
            ),
            const SizedBox(width: 4),
            _buildPresetChip(
              label: 'Geri',
              onTap: () => setState(() => _showCustomInput = false),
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

  Widget _buildTimeField(TextEditingController controller, String hint) {
    return SizedBox(
      width: 44,
      height: 28,
      child: TextField(
        controller: controller,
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
              : Colors.black.withValues(alpha: 0.45),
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
