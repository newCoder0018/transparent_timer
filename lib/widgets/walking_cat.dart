import 'dart:math' as math;
import 'package:flutter/material.dart';

class WalkingCat extends StatefulWidget {
  final double size;
  final bool facingRight;
  final Color bodyColor;
  final Color stripeColor;
  final bool isStretching;

  const WalkingCat({
    super.key,
    this.size = 100.0,
    this.facingRight = true,
    this.bodyColor = const Color(0xFF6B7B8D),
    this.stripeColor = const Color(0xFF525F6B),
    this.isStretching = false,
  });

  @override
  State<WalkingCat> createState() => _WalkingCatState();
}

class _WalkingCatState extends State<WalkingCat> with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _stretchController;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _stretchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    if (!widget.isStretching) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(WalkingCat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isStretching != widget.isStretching) {
      if (widget.isStretching) {
        _controller.stop();
        _stretchController.forward().then((_) {
          if (mounted) _stretchController.reverse();
        });
      } else {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _stretchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()..scale(widget.facingRight ? -1.0 : 1.0, 1.0),
      child: AnimatedBuilder(
        animation: Listenable.merge([_controller, _stretchController]),
        builder: (context, child) {
          return CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _WalkingCatPainter(
              progress: _controller.value,
              stretchProgress: _stretchController.value,
              facingRight: widget.facingRight,
              bodyColor: widget.bodyColor,
              stripeColor: widget.stripeColor,
            ),
          );
        },
      ),
    );
  }
}

class _WalkingCatPainter extends CustomPainter {
  final double progress;
  final double stretchProgress;
  final bool facingRight;
  final Color bodyColor;
  final Color stripeColor;

  _WalkingCatPainter({
    required this.progress,
    required this.stretchProgress,
    required this.facingRight,
    required this.bodyColor,
    required this.stripeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // A smooth easing for stretching
    final double s = Curves.easeInOutCubic.transform(stretchProgress);

    final double walkCycle = progress * 2 * math.pi;

    // Body bounce
    final double bodyBounce = math.sin(walkCycle * 2).abs() * h * 0.03 * (1 - s);

    // Key positions
    final double bodyY = h * 0.40 - bodyBounce + (s * h * 0.15); // Lowers to ground during stretch
    final double bodyW = w * 0.45;
    final double bodyH = h * 0.32;
    final double bodyX = w * 0.30;

    _drawTail(canvas, bodyX, bodyY, bodyH, w, h, walkCycle, s);
    _drawBody(canvas, bodyX, bodyY, bodyW, bodyH, s);
    _drawLegs(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, s);
    _drawHead(canvas, bodyX, bodyY, bodyW, bodyH, w, h, bodyBounce, s);
  }

  void _drawTail(Canvas canvas, double bodyX, double bodyY, double bodyH, double w, double h, double walkCycle, double s) {
    final tailPaint = Paint()
      ..color = bodyColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = bodyH * 0.4
      ..strokeCap = StrokeCap.round;

    final double tailStartX = bodyX + w * 0.40;
    final double tailStartY = bodyY + bodyH * 0.2;
    final double tailEndX = tailStartX + w * 0.25;
    final double tailEndY = tailStartY - h * 0.2;

    // Sway based on walk, or stick up if stretching
    final double sway = math.sin(walkCycle) * bodyH * 0.3 * (1 - s);
    final double stretchSwayX = s * bodyH * 0.3; 
    final double stretchSwayY = s * bodyH * 0.4; 

    final path = Path();
    path.moveTo(tailStartX, tailStartY);
    path.quadraticBezierTo(
      tailStartX - bodyH * 0.5 + stretchSwayX, tailStartY - bodyH * 0.8 - stretchSwayY,
      tailEndX + sway, tailEndY - stretchSwayY
    );
    canvas.drawPath(path, tailPaint);

    final stripePaint = Paint()
      ..color = stripeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = bodyH * 0.4
      ..strokeCap = StrokeCap.butt;
    // (Omitted stripes for tail to keep it simple, or draw simple overlay)
  }

  void _drawBody(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double s) {
    final paint = Paint()
      ..color = bodyColor
      ..style = PaintingStyle.fill;
    
    // Stretch elongates the body slightly
    final double stretchW = s * bodyW * 0.2;
    final double stretchH = s * bodyH * 0.1;

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(bodyX + bodyW / 2 + stretchW/2, bodyY + bodyH / 2),
        width: bodyW + stretchW,
        height: bodyH - stretchH,
      ),
      Radius.circular(bodyH * 0.5),
    );
    canvas.drawRRect(bodyRect, paint);

    // Belly (lighter underside or slight shadow for depth since it's white)
    final bellyPaint = Paint()
      ..color = Colors.black.withOpacity(0.04)
      ..style = PaintingStyle.fill;
    final bellyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(bodyX + bodyW / 2 + stretchW/2, bodyY + bodyH * 0.70 - stretchH/2),
        width: (bodyW + stretchW) * 0.75,
        height: (bodyH - stretchH) * 0.25,
      ),
      Radius.circular(bodyH * 0.3),
    );
    canvas.drawRRect(bellyRect, bellyPaint);

    // Stripes on back
    final stripePaint = Paint()
      ..color = stripeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = bodyH * 0.12
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(bodyX + bodyW * 0.4, bodyY + bodyH * 0.1),
      Offset(bodyX + bodyW * 0.4, bodyY + bodyH * 0.35),
      stripePaint,
    );
    canvas.drawLine(
      Offset(bodyX + bodyW * 0.6, bodyY + bodyH * 0.1),
      Offset(bodyX + bodyW * 0.6, bodyY + bodyH * 0.4),
      stripePaint,
    );
    canvas.drawLine(
      Offset(bodyX + bodyW * 0.8, bodyY + bodyH * 0.15),
      Offset(bodyX + bodyW * 0.8, bodyY + bodyH * 0.35),
      stripePaint,
    );
  }

  void _drawLegs(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double walkCycle, double s) {
    _drawLegPair(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, s, isBack: true);
    _drawLegPair(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, s, isBack: false);
  }

  void _drawLegPair(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH,
      double walkCycle, double s, {required bool isBack}) {
    final paint = Paint()
      ..color = isBack ? bodyColor.withOpacity(0.7) : bodyColor
      ..style = PaintingStyle.fill;

    final pawPaint = Paint()
      ..color = const Color(0xFFFFB6C1) // Pink paws
      ..style = PaintingStyle.fill;

    final double legWidth = bodyW * 0.12;
    final double legHeight = bodyH * 0.60;
    final double legBottom = bodyY + bodyH * 0.9;

    double frontLegPhase = walkCycle + math.pi / 2;
    double backLegPhase = isBack ? walkCycle : walkCycle + math.pi;

    // Front leg stretch forward
    double frontLegX = bodyX + bodyW * (isBack ? 0.20 : 0.25) + (s * bodyW * 0.2);
    double frontLegSwing = math.sin(frontLegPhase) * bodyH * 0.45 * (1 - s) + (s * bodyH * 0.5); 
    double frontLegLift = -math.sin(frontLegPhase).clamp(0.0, 1.0) * bodyH * 0.3 * (1 - s); 

    _drawSingleLeg(canvas, paint, pawPaint,
      frontLegX, legBottom, legWidth, legHeight,
      frontLegSwing, frontLegLift);

    // Back leg stretch backward
    double backLegX = bodyX + bodyW * (isBack ? 0.70 : 0.75) - (s * bodyW * 0.1);
    double backLegSwing = math.sin(backLegPhase) * bodyH * 0.45 * (1 - s) - (s * bodyH * 0.5); 
    double backLegLift = -math.sin(backLegPhase).clamp(0.0, 1.0) * bodyH * 0.3 * (1 - s);

    _drawSingleLeg(canvas, paint, pawPaint,
      backLegX, legBottom, legWidth, legHeight,
      backLegSwing, backLegLift);
  }

  void _drawSingleLeg(Canvas canvas, Paint paint, Paint pawPaint,
      double x, double baseY, double w, double h,
      double swing, double lift) {
    final path = Path();
    path.moveTo(x, baseY - h * 0.5);
    path.lineTo(x + w, baseY - h * 0.5);
    path.lineTo(x + w + swing, baseY + h + lift);
    path.lineTo(x + swing, baseY + h + lift);
    path.close();

    canvas.drawPath(path, paint);
    canvas.drawCircle(Offset(x + w / 2 + swing, baseY + h + lift), w / 2, pawPaint);
  }

  void _drawHead(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH,
      double w, double h, double bounce, double s) {
    final headRadius = bodyH * 0.65;
    final headX = bodyX + (s * bodyW * 0.3); // Stretches forward
    final headY = bodyY + bodyH * 0.15 - bounce + (s * bodyH * 0.2); // Lowers slightly

    final headPaint = Paint()..color = bodyColor..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(headX, headY), headRadius, headPaint);

    final earPaint = Paint()..color = bodyColor..style = PaintingStyle.fill;
    final earInnerPaint = Paint()..color = const Color(0xFFF48FB1)..style = PaintingStyle.fill;

    // Left ear
    _drawEar(canvas, headX - headRadius * 0.2, headY - headRadius * 0.8,
        headRadius * 0.8, -math.pi / 6, earPaint, earInnerPaint);
    // Right ear
    _drawEar(canvas, headX + headRadius * 0.4, headY - headRadius * 0.5,
        headRadius * 0.8, math.pi / 4, earPaint, earInnerPaint);

    // Eye
    final eyePaint = Paint()..color = Colors.black87..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(headX - headRadius * 0.3, headY - headRadius * 0.1), headRadius * 0.15, eyePaint);

    // Nose
    final nosePaint = Paint()..color = const Color(0xFFFFB6C1)..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(headX - headRadius * 0.4, headY + headRadius * 0.1), headRadius * 0.12, nosePaint);

    // Mouth / Yawn
    if (s > 0.05) {
      final yawnPaint = Paint()..color = const Color(0xFFEF9A9A)..style = PaintingStyle.fill;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(headX - headRadius * 0.4, headY + headRadius * 0.3 + (s * headRadius * 0.1)), 
          width: headRadius * 0.3, 
          height: headRadius * (0.2 + s * 0.4)
        ), 
        yawnPaint
      );
    } else {
      final mouthPaint = Paint()
        ..color = Colors.black.withOpacity(0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      final mouthPath = Path();
      mouthPath.moveTo(headX - headRadius * 0.4, headY + headRadius * 0.2);
      mouthPath.quadraticBezierTo(
        headX - headRadius * 0.4, headY + headRadius * 0.35, 
        headX - headRadius * 0.2, headY + headRadius * 0.3
      );
      canvas.drawPath(mouthPath, mouthPaint);
    }

    // Whiskers
    final whiskerPaint = Paint()
      ..color = Colors.black.withOpacity(0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawLine(Offset(headX, headY), Offset(headX + headRadius * 0.8, headY - headRadius * 0.1), whiskerPaint);
    canvas.drawLine(Offset(headX, headY + headRadius * 0.1), Offset(headX + headRadius * 0.85, headY + headRadius * 0.1), whiskerPaint);
  }

  void _drawEar(Canvas canvas, double x, double y, double size, double rotation,
      Paint earPaint, Paint innerPaint) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rotation);

    final path = Path();
    path.moveTo(-size / 2, size / 2);
    path.lineTo(0, -size / 2);
    path.lineTo(size / 2, size / 2);
    path.close();
    canvas.drawPath(path, earPaint);

    final innerPath = Path();
    innerPath.moveTo(-size / 4, size / 3);
    innerPath.lineTo(0, -size / 4);
    innerPath.lineTo(size / 4, size / 3);
    innerPath.close();
    canvas.drawPath(innerPath, innerPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WalkingCatPainter oldDelegate) {
    return oldDelegate.progress != progress ||
           oldDelegate.stretchProgress != stretchProgress ||
           oldDelegate.facingRight != facingRight;
  }
}
