import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';
import 'cat_on_chair.dart';
import 'active_cat.dart';
import '../theme/app_theme.dart';

class CatBreakOverlay extends StatefulWidget {
  final VoidCallback onComplete;
  final Duration sleepDuration;
  final Duration awakeDuration;
  final bool active;

  const CatBreakOverlay({
    super.key,
    required this.onComplete,
    this.sleepDuration = const Duration(minutes: 25), // 25 min default
    this.awakeDuration = const Duration(seconds: 120), // 2 minutes active sequence
    this.active = false,
  });

  @override
  State<CatBreakOverlay> createState() => _CatBreakOverlayState();
}

class _CatBreakOverlayState extends State<CatBreakOverlay> with TickerProviderStateMixin {
  Timer? _sleepTimer;
  Timer? _awakeTimer;
  Timer? _countdownTimer;
  int _secondsRemaining = 0;
  bool _isSleeping = false;
  bool _isAnimating = false;
  AnimationController? _walkController;
  AnimationController? _zzzController;
  Animation<Offset>? _zzzAnimation;
  Animation<Offset>? _walkAnimation;

  static const Duration _moveDuration = Duration(milliseconds: 950);
  static const Duration _scaleDuration = Duration(milliseconds: 750);

  Alignment get _cornerAlignment => const Alignment(0.95, 0.95);

  double get _idleSize => 72.0;
  double get _activeSize => 140.0;

  @override
  void didUpdateWidget(covariant CatBreakOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _startSequence();
    }
  }

  void _startSequence() {
    if (_isAnimating) return;
    _isAnimating = true;
    
    setState(() {
      _isSleeping = false;
      _secondsRemaining = widget.sleepDuration.inSeconds;
    });

    Future.delayed(_moveDuration + const Duration(milliseconds: 150), () {
      if (!mounted) return;
      setState(() => _isSleeping = true);

      _zzzController?.dispose();
      _zzzController = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 1),
      )..repeat(reverse: true);
      _zzzAnimation = Tween<Offset>(
        begin: const Offset(0, 0),
        end: const Offset(0, -0.2),
      ).animate(CurvedAnimation(parent: _zzzController!, curve: Curves.easeInOut));
      
      _sleepTimer = Timer(widget.sleepDuration, _startAwakeSequence);

      _awakeTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        setState(() {
          if (_secondsRemaining > 0) {
            _secondsRemaining--;
          } else {
            _countdownTimer?.cancel();
          }
        });
      });
    });
  }

  void _startAwakeSequence() async {
    setState(() {
      _isSleeping = false;
    });

    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux)) {
      try {
        await windowManager.setMinimumSize(const Size(300, 300));
        await windowManager.maximize();
      } catch (_) {}
    }

    _walkController = AnimationController(
      vsync: this,
      duration: widget.awakeDuration, // 120 seconds
    )..forward(); // Run once for the 2 minute sequence
    
    // Position Sequence:
    // 0.0 - 0.125 (0-15s): Stretch at left (-1.0)
    // 0.125 - 0.50 (15-60s): Walk to center (0.0)
    // 0.50 - 0.75 (60-90s): Play yarn at center (0.0)
    // 0.75 - 1.0 (90-120s): Walk to right corner to prepare sleep (0.8)
    _walkAnimation = TweenSequence<Offset>([
      TweenSequenceItem(tween: ConstantTween(const Offset(-1.0, 0)), weight: 12.5),
      TweenSequenceItem(tween: Tween(begin: const Offset(-1.0, 0), end: const Offset(0, 0)), weight: 37.5),
      TweenSequenceItem(tween: ConstantTween(const Offset(0, 0)), weight: 25.0),
      TweenSequenceItem(tween: Tween(begin: const Offset(0, 0), end: const Offset(0.8, 0)), weight: 25.0),
    ]).animate(_walkController!);
    
    _awakeTimer = Timer(widget.awakeDuration, _finishSequence);
  }

  void _finishSequence() {
    _sleepTimer?.cancel();
    _awakeTimer?.cancel();
    _countdownTimer?.cancel();
    _walkController?.dispose();
    _walkController = null;
    _walkAnimation = null;
    _zzzController?.dispose();
    _zzzController = null;
    _zzzAnimation = null;    
    Future.delayed(_moveDuration + const Duration(milliseconds: 100), () {
      if (mounted) {
        setState(() {
          _isSleeping = false;
          _isAnimating = false;
        });
        widget.onComplete();
      }
    });
  }

  void _skipBreak() {
    _finishSequence();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _awakeTimer?.cancel();
    _countdownTimer?.cancel();
    _walkController?.dispose();
    _zzzController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = widget.active || _isAnimating || _isSleeping;
    final bool isAwake = !_isSleeping && _awakeTimer != null;

    return Positioned.fill(
      child: Stack(
        children: [
          if (!isAwake)
            AnimatedAlign(
              alignment: _cornerAlignment,
              duration: _moveDuration,
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: _scaleDuration,
                curve: Curves.easeInOutCubic,
                width: active ? _activeSize : _idleSize,
                height: active ? _activeSize : _idleSize,
                margin: EdgeInsets.all(active ? 0 : 20),
                padding: EdgeInsets.all(active ? 6 : 12),
                decoration: BoxDecoration(
                  color: active ? Colors.transparent : AppTheme.primary,
                  shape: BoxShape.circle,
                  boxShadow: active
                      ? null
                      : [
                          BoxShadow(
                            color: AppTheme.primary.withOpacity(0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: _buildContent(active, isDark),
              ),
            ),
            
          if (isAwake && _walkAnimation != null && _walkController != null)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _walkController!,
                  builder: (context, child) {
                    final val = _walkController!.value;
                    CatState state = CatState.stretching; // 0-15s
                    bool facingRight = true;
                    
                    if (val >= 0.125 && val < 0.50) {
                      state = CatState.walking; // 15-60s
                    } else if (val >= 0.50 && val < 0.75) {
                      state = CatState.playingYarn; // 60-90s
                    } else if (val >= 0.75) {
                      state = CatState.preparingSleep; // 90-120s
                    }

                    return SlideTransition(
                      position: _walkAnimation!,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 60.0),
                          child: ActiveCat(
                            size: 150,
                            state: state,
                            facingRight: facingRight,
                            bodyColor: Colors.white,
                            stripeColor: const Color(0xFFE5E7EB),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(bool active, bool isDark) {
    if (!active) {
      return const Center(
        child: Icon(
          Icons.pets_rounded,
          size: 28,
          color: Colors.white,
        ),
      );
    }

    final double progress = widget.sleepDuration.inSeconds > 0
        ? _secondsRemaining / widget.sleepDuration.inSeconds
        : 0.0;

    return Tooltip(
      message: 'Mola Süresi - Kediyi uyandırmak için tıkla! 🐾',
      verticalOffset: -50,
      preferBelow: false,
      child: GestureDetector(
        onTap: _skipBreak,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isSleeping && _zzzAnimation != null) ...[
              SlideTransition(
                position: _zzzAnimation!,
                child: const Text('💤', style: TextStyle(fontSize: 24)),
              ),
            ],
            SizedBox(
              width: _activeSize - 12,
              height: _activeSize - 12,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 2.5,
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF06292)),
                backgroundColor: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06),
              ),
            ),

            ClipRect(
              child: Container(
                width: _activeSize - 22,
                height: _activeSize - 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF06292).withOpacity(isDark ? 0.18 : 0.08),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Center(
                  child: CatOnChair(size: 110),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
