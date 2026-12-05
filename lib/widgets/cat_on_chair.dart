import 'dart:math' as math;
import 'package:flutter/material.dart';

class CatOnChair extends StatefulWidget {
  final double size;

  const CatOnChair({
    super.key,
    this.size = 105.0,
  });

  @override
  State<CatOnChair> createState() => _CatOnChairState();
}

class _CatOnChairState extends State<CatOnChair> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double animationValue = _controller.value;

        // --- ASYMMETRIC BREATHING CALCULATION (Inhale: 30%, Exhale: 50%, Pause: 20%) ---
        double breathShift;
        if (animationValue < 0.30) {
          // Inhale phase: 0.0 -> 0.30. Map to 0.0 -> 1.0
          final double p = animationValue / 0.30;
          breathShift = math.sin(p * math.pi / 2.0); // Fast but smooth inhale
        } else if (animationValue < 0.80) {
          // Exhale phase: 0.30 -> 0.80. Map to 1.0 -> 0.0
          final double p = (animationValue - 0.30) / 0.50;
          breathShift = 0.5 + 0.5 * math.cos(p * math.pi); // Slow relaxed exhale
        } else {
          // Pause phase: 0.80 -> 1.0. Flat at 0.0
          breathShift = 0.0;
        }

        // Extremely subtle scaling transforms to simulate highly realistic ribcage expansion
        final double scaleY = 1.0 + (breathShift * 0.026); // 2.6% vertical expansion
        final double scaleX = 1.0 + (breathShift * 0.012); // 1.2% horizontal expansion
        final double translateY = -(breathShift * 1.5);    // 1.5px vertical lift

        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // 1. Photorealistic Sleeping White Cat Image with Organic Breathing Transform
              Transform(
                transform: Matrix4.identity()
                  ..translate(0.0, translateY)
                  ..scale(scaleX, scaleY),
                alignment: Alignment.center,
                child: ClipOval(
                  child: Image.asset(
                    'assets/sleeping_cat.png',
                    width: widget.size,
                    height: widget.size,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      // High-fidelity fallback in case of loading issues
                      return Container(
                        width: widget.size,
                        height: widget.size,
                        color: const Color(0xFF2C1E1A),
                        child: const Center(
                          child: Icon(
                            Icons.pets_rounded,
                            color: Colors.white60,
                            size: 32,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // 2. Floating Cozy "Zzz" Particles Overlay
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    size: Size(widget.size, widget.size),
                    painter: CatZzzPainter(animationValue: animationValue),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CatZzzPainter extends CustomPainter {
  final double animationValue;

  CatZzzPainter({required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Position starting points for Zzz around the center/head area of the curled-up cat
    // In our custom white cat asset, the cat is curled in a circle, so the head sits beautifully towards the left/middle.
    final double headX = w * 0.35;
    final double headY = h * 0.38;

    // Draw three staggered "Z"s that drift upwards and fade out
    _drawZ(canvas, headX, headY, (animationValue + 0.0) % 1.0, w * 0.08);
    _drawZ(canvas, headX + w * 0.12, headY - h * 0.08, (animationValue + 0.33) % 1.0, w * 0.06);
    _drawZ(canvas, headX - w * 0.04, headY - h * 0.14, (animationValue + 0.66) % 1.0, w * 0.05);
  }

  void _drawZ(Canvas canvas, double startX, double startY, double progress, double baseSize) {
    // Drifts up and sways horizontally using a sine wave
    final double yOffset = -30.0 * progress;
    final double xOffset = math.sin(progress * 2.0 * math.pi * 1.5) * 6.0;

    final double currentX = startX + xOffset;
    final double currentY = startY + yOffset;

    // Fades in and out softly
    final double opacity = math.sin(progress * math.pi) * 0.85;
    if (opacity <= 0.0) return;

    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: 'Z',
        style: TextStyle(
          fontSize: baseSize + (progress * 5.0),
          fontWeight: FontWeight.w900,
          color: const Color(0xFFF06292).withOpacity(opacity), // Rosy pink Zzz matches cushion and app theme
          shadows: [
            Shadow(
              color: Colors.white.withOpacity(opacity * 0.5),
              blurRadius: 4.0,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    );

    tp.layout();
    tp.paint(canvas, Offset(currentX - tp.width / 2, currentY - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CatZzzPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue;
  }
}
