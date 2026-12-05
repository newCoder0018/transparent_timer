import 'dart:math' as math;
import 'package:flutter/material.dart';

enum CatState {
  stretching,
  walking,
  playingYarn,
  preparingSleep,
}

class ActiveCat extends StatefulWidget {
  final double size;
  final CatState state;
  final bool facingRight;
  final Color bodyColor;
  final Color stripeColor;

  const ActiveCat({
    super.key,
    this.size = 120.0,
    required this.state,
    this.facingRight = true,
    this.bodyColor = Colors.white,
    this.stripeColor = const Color(0xFFE5E7EB),
  });

  @override
  State<ActiveCat> createState() => _ActiveCatState();
}

class _ActiveCatState extends State<ActiveCat> with TickerProviderStateMixin {
  late AnimationController _cycleController;
  late AnimationController _transitionController;
  
  CatState _previousState = CatState.stretching;

  @override
  void initState() {
    super.initState();
    _previousState = widget.state;
    _cycleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _transitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _transitionController.value = 1.0;
    _updateCycleDuration(widget.state);
  }

  @override
  void didUpdateWidget(ActiveCat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      _previousState = oldWidget.state;
      _updateCycleDuration(widget.state);
      _transitionController.forward(from: 0.0);
    }
  }
  
  void _updateCycleDuration(CatState state) {
    if (state == CatState.walking) {
      _cycleController.duration = const Duration(milliseconds: 600);
      _cycleController.repeat();
    } else if (state == CatState.playingYarn) {
      _cycleController.duration = const Duration(milliseconds: 400); // Fast playing
      _cycleController.repeat();
    } else if (state == CatState.stretching) {
      _cycleController.duration = const Duration(milliseconds: 3000); // Slow stretch
      _cycleController.repeat();
    } else if (state == CatState.preparingSleep) {
      _cycleController.duration = const Duration(milliseconds: 2500); // Slower circle
      _cycleController.repeat();
    }
  }

  @override
  void dispose() {
    _cycleController.dispose();
    _transitionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()..scale(widget.facingRight ? -1.0 : 1.0, 1.0),
      child: AnimatedBuilder(
        animation: Listenable.merge([_cycleController, _transitionController]),
        builder: (context, child) {
          return CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _ActiveCatPainter(
              cycleProgress: _cycleController.value,
              transitionProgress: _transitionController.value,
              currentState: widget.state,
              previousState: _previousState,
              bodyColor: widget.bodyColor,
              stripeColor: widget.stripeColor,
            ),
          );
        },
      ),
    );
  }
}

class _ActiveCatPainter extends CustomPainter {
  final double cycleProgress;
  final double transitionProgress;
  final CatState currentState;
  final CatState previousState;
  final Color bodyColor;
  final Color stripeColor;

  _ActiveCatPainter({
    required this.cycleProgress,
    required this.transitionProgress,
    required this.currentState,
    required this.previousState,
    required this.bodyColor,
    required this.stripeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Use transition progress to interpolate states if needed, but for simplicity,
    // we'll primarily use the current state's logic and fade/blend physically.
    
    // We compute a "stretch amount" based on state
    double stretchAmount = 0.0;
    double walkCycle = 0.0;
    double playCycle = 0.0;
    double sleepCycle = 0.0;
    
    if (currentState == CatState.stretching) {
      // 0 to 1 back to 0
      stretchAmount = math.sin(cycleProgress * math.pi);
    } else if (currentState == CatState.walking) {
      walkCycle = cycleProgress * 2 * math.pi;
    } else if (currentState == CatState.playingYarn) {
      playCycle = cycleProgress * 2 * math.pi;
    } else if (currentState == CatState.preparingSleep) {
      sleepCycle = cycleProgress; // 0 to 1
    }

    final double bodyY = h * 0.50 + (stretchAmount * h * 0.15); 
    final double bodyW = w * 0.45;
    final double bodyH = h * 0.32;
    final double bodyX = w * 0.30;
    
    // Spin transformation for preparing to sleep
    if (currentState == CatState.preparingSleep) {
       canvas.save();
       canvas.translate(bodyX + bodyW/2, bodyY + bodyH/2);
       // Rotate to simulate curling up
       double curlRotation = Curves.easeInOut.transform(sleepCycle) * math.pi * 2;
       canvas.rotate(curlRotation * 0.5); // Only slight rotation for visual
       canvas.translate(-(bodyX + bodyW/2), -(bodyY + bodyH/2));
    }

    _drawTail(canvas, bodyX, bodyY, bodyH, w, h, walkCycle, stretchAmount, playCycle, sleepCycle);
    _drawBody(canvas, bodyX, bodyY, bodyW, bodyH, stretchAmount, sleepCycle);
    _drawLegs(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, stretchAmount, playCycle, sleepCycle);
    _drawHead(canvas, bodyX, bodyY, bodyW, bodyH, w, h, walkCycle, stretchAmount, playCycle, sleepCycle);
    
    if (currentState == CatState.playingYarn) {
      _drawYarn(canvas, bodyX, bodyY, bodyW, bodyH, w, h, playCycle);
    }
    
    if (currentState == CatState.preparingSleep) {
       canvas.restore();
    }
  }

  void _drawYarn(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double w, double h, double playCycle) {
    final yarnPaint = Paint()..color = Colors.redAccent..style = PaintingStyle.fill;
    final yarnX = bodyX - bodyW * 0.4 + math.sin(playCycle) * 15.0; // Yarn rolls back and forth
    final yarnY = bodyY + bodyH * 0.8 + (math.cos(playCycle * 2).abs() * -10.0); // Bounces
    canvas.drawCircle(Offset(yarnX, yarnY), bodyH * 0.3, yarnPaint);
    
    // String attached to yarn
    final stringPaint = Paint()..color = Colors.redAccent..style = PaintingStyle.stroke..strokeWidth = 2.0;
    final stringPath = Path();
    stringPath.moveTo(yarnX, yarnY - bodyH * 0.3);
    stringPath.quadraticBezierTo(yarnX + 20, yarnY - 30, yarnX + 40, yarnY);
    canvas.drawPath(stringPath, stringPaint);
  }

  void _drawTail(Canvas canvas, double bodyX, double bodyY, double bodyH, double w, double h, double walkCycle, double stretchAmount, double playCycle, double sleepCycle) {
    final tailPaint = Paint()
      ..color = bodyColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = bodyH * 0.4
      ..strokeCap = StrokeCap.round;

    final double tailStartX = bodyX + w * 0.40;
    final double tailStartY = bodyY + bodyH * 0.2;
    double tailEndX = tailStartX + w * 0.25;
    double tailEndY = tailStartY - h * 0.2;
    
    if (currentState == CatState.preparingSleep) {
      tailEndX = tailStartX - w * 0.1;
      tailEndY = tailStartY + h * 0.1;
    }

    final double sway = currentState == CatState.walking 
        ? math.sin(walkCycle) * bodyH * 0.3 
        : (currentState == CatState.playingYarn ? math.sin(playCycle*2) * bodyH * 0.5 : 0.0);
        
    final double stretchSwayX = stretchAmount * bodyH * 0.3; 
    final double stretchSwayY = stretchAmount * bodyH * 0.4; 

    final path = Path();
    path.moveTo(tailStartX, tailStartY);
    path.quadraticBezierTo(
      tailStartX - bodyH * 0.5 + stretchSwayX, tailStartY - bodyH * 0.8 - stretchSwayY,
      tailEndX + sway, tailEndY - stretchSwayY
    );
    canvas.drawPath(path, tailPaint);
  }

  void _drawBody(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double stretchAmount, double sleepCycle) {
    final paint = Paint()
      ..color = bodyColor
      ..style = PaintingStyle.fill;
    
    double stretchW = stretchAmount * bodyW * 0.2;
    double stretchH = stretchAmount * bodyH * 0.1;
    
    if (currentState == CatState.preparingSleep) {
      stretchW = -bodyW * 0.1; // curl up tighter
      stretchH = bodyH * 0.2; // curl up rounder
    }

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(bodyX + bodyW / 2 + stretchW/2, bodyY + bodyH / 2),
        width: bodyW + stretchW,
        height: bodyH - stretchH,
      ),
      Radius.circular(bodyH * 0.5),
    );
    
    // Shadow
    canvas.drawRRect(bodyRect.shift(const Offset(0, 4)), Paint()..color=Colors.black.withOpacity(0.1));
    canvas.drawRRect(bodyRect, paint);

    // Belly 
    final bellyPaint = Paint()..color = Colors.black.withOpacity(0.04)..style = PaintingStyle.fill;
    final bellyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(bodyX + bodyW / 2 + stretchW/2, bodyY + bodyH * 0.70 - stretchH/2),
        width: (bodyW + stretchW) * 0.75,
        height: (bodyH - stretchH) * 0.25,
      ),
      Radius.circular(bodyH * 0.3),
    );
    canvas.drawRRect(bellyRect, bellyPaint);
  }

  void _drawLegs(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double walkCycle, double stretchAmount, double playCycle, double sleepCycle) {
    _drawLegPair(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, stretchAmount, playCycle, sleepCycle, isBack: true);
    _drawLegPair(canvas, bodyX, bodyY, bodyW, bodyH, walkCycle, stretchAmount, playCycle, sleepCycle, isBack: false);
  }

  void _drawLegPair(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH,
      double walkCycle, double stretchAmount, double playCycle, double sleepCycle, {required bool isBack}) {
    final paint = Paint()
      ..color = isBack ? bodyColor.withOpacity(0.8) : bodyColor
      ..style = PaintingStyle.fill;

    final pawPaint = Paint()..color = const Color(0xFFFFB6C1)..style = PaintingStyle.fill;

    final double legWidth = bodyW * 0.12;
    double legHeight = bodyH * 0.60;
    
    if (currentState == CatState.preparingSleep) {
      legHeight = bodyH * 0.2; // Legs tucked in
    }
    
    final double legBottom = bodyY + bodyH * 0.9;

    double frontLegPhase = walkCycle + math.pi / 2;
    double backLegPhase = isBack ? walkCycle : walkCycle + math.pi;

    double frontLegX = bodyX + bodyW * (isBack ? 0.20 : 0.25) + (stretchAmount * bodyW * 0.2);
    double frontLegSwing = 0.0;
    double frontLegLift = 0.0;
    
    if (currentState == CatState.walking) {
       // Narin pıtı pıtı yürüme
       frontLegSwing = math.sin(frontLegPhase) * bodyH * 0.35;
       frontLegLift = -math.sin(frontLegPhase).clamp(0.0, 1.0) * bodyH * 0.25;
    } else if (currentState == CatState.playingYarn) {
       // Patting yarn
       frontLegSwing = -bodyW * 0.2 + (isBack ? 0 : math.cos(playCycle) * bodyW * 0.3);
       frontLegLift = -bodyH * 0.2 + (isBack ? 0 : -math.sin(playCycle).abs() * bodyH * 0.4);
    } else if (currentState == CatState.stretching) {
       frontLegSwing = stretchAmount * bodyH * 0.5;
    }

    _drawSingleLeg(canvas, paint, pawPaint, frontLegX, legBottom, legWidth, legHeight, frontLegSwing, frontLegLift, currentState);

    double backLegX = bodyX + bodyW * (isBack ? 0.70 : 0.75) - (stretchAmount * bodyW * 0.1);
    double backLegSwing = 0.0;
    double backLegLift = 0.0;
    
    if (currentState == CatState.walking) {
       backLegSwing = math.sin(backLegPhase) * bodyH * 0.35;
       backLegLift = -math.sin(backLegPhase).clamp(0.0, 1.0) * bodyH * 0.25;
    } else if (currentState == CatState.stretching) {
       backLegSwing = -stretchAmount * bodyH * 0.5;
    } else if (currentState == CatState.playingYarn) {
       backLegSwing = bodyW * 0.1; // Back legs planted
       backLegLift = 0;
    }

    _drawSingleLeg(canvas, paint, pawPaint, backLegX, legBottom, legWidth, legHeight, backLegSwing, backLegLift, currentState);
  }

  void _drawSingleLeg(Canvas canvas, Paint paint, Paint pawPaint, double x, double baseY, double w, double h, double swing, double lift, CatState state) {
    final path = Path();
    path.moveTo(x, baseY - h * 0.5);
    path.lineTo(x + w, baseY - h * 0.5);
    
    if (state == CatState.walking || state == CatState.playingYarn) {
      // More realistic knee bend
      double kneeX = x + w/2 + swing/2;
      double kneeY = baseY + lift/2;
      path.quadraticBezierTo(kneeX, kneeY, x + w + swing, baseY + h + lift);
      path.lineTo(x + swing, baseY + h + lift);
      path.quadraticBezierTo(kneeX - w/2, kneeY, x, baseY - h * 0.5);
    } else {
      path.lineTo(x + w + swing, baseY + h + lift);
      path.lineTo(x + swing, baseY + h + lift);
      path.lineTo(x, baseY - h * 0.5);
    }
    path.close();

    canvas.drawPath(path, paint);
    canvas.drawCircle(Offset(x + w / 2 + swing, baseY + h + lift), w / 2, pawPaint);
  }

  void _drawHead(Canvas canvas, double bodyX, double bodyY, double bodyW, double bodyH, double w, double h, double walkCycle, double stretchAmount, double playCycle, double sleepCycle) {
    final headRadius = bodyH * 0.65;
    
    double headX = bodyX + (stretchAmount * bodyW * 0.3); 
    double bounce = currentState == CatState.walking ? (math.sin(walkCycle * 2).abs() * h * 0.02) : 0;
    double headY = bodyY + bodyH * 0.15 - bounce + (stretchAmount * bodyH * 0.2);
    
    if (currentState == CatState.playingYarn) {
       headX -= math.sin(playCycle) * bodyW * 0.1;
       headY += math.cos(playCycle * 2).abs() * bodyH * 0.1;
    }
    
    if (currentState == CatState.preparingSleep) {
       headX = bodyX + bodyW * 0.2;
       headY = bodyY + bodyH * 0.5; // Tuck head down
    }

    final headPaint = Paint()..color = bodyColor..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(headX, headY), headRadius, headPaint);

    final earPaint = Paint()..color = bodyColor..style = PaintingStyle.fill;
    final earInnerPaint = Paint()..color = const Color(0xFFF48FB1)..style = PaintingStyle.fill;

    _drawEar(canvas, headX - headRadius * 0.2, headY - headRadius * 0.8, headRadius * 0.8, -math.pi / 6, earPaint, earInnerPaint);
    _drawEar(canvas, headX + headRadius * 0.4, headY - headRadius * 0.5, headRadius * 0.8, math.pi / 4, earPaint, earInnerPaint);

    final eyePaint = Paint()..color = Colors.black87..style = PaintingStyle.fill;
    if (currentState == CatState.preparingSleep && sleepCycle > 0.5) {
      // closed eyes
      final closedEyePaint = Paint()..color=Colors.black54..style=PaintingStyle.stroke..strokeWidth=2;
      canvas.drawLine(Offset(headX - headRadius * 0.4, headY - headRadius * 0.1), Offset(headX - headRadius * 0.2, headY - headRadius * 0.1), closedEyePaint);
    } else {
      // Open eyes
      canvas.drawCircle(Offset(headX - headRadius * 0.3, headY - headRadius * 0.1), headRadius * 0.15, eyePaint);
      if (currentState == CatState.playingYarn) {
         // dilated pupil
         canvas.drawCircle(Offset(headX - headRadius * 0.3, headY - headRadius * 0.1), headRadius * 0.12, Paint()..color=Colors.black);
      }
    }

    final nosePaint = Paint()..color = const Color(0xFFFFB6C1)..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(headX - headRadius * 0.4, headY + headRadius * 0.1), headRadius * 0.12, nosePaint);

    if (stretchAmount > 0.1) {
      final yawnPaint = Paint()..color = const Color(0xFFEF9A9A)..style = PaintingStyle.fill;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(headX - headRadius * 0.4, headY + headRadius * 0.3 + (stretchAmount * headRadius * 0.1)), 
          width: headRadius * 0.3, 
          height: headRadius * (0.2 + stretchAmount * 0.4)
        ), 
        yawnPaint
      );
    } else {
      final mouthPaint = Paint()..color = Colors.black.withOpacity(0.5)..style = PaintingStyle.stroke..strokeWidth = 2.0;
      final mouthPath = Path();
      mouthPath.moveTo(headX - headRadius * 0.4, headY + headRadius * 0.2);
      mouthPath.quadraticBezierTo(
        headX - headRadius * 0.4, headY + headRadius * 0.35, 
        headX - headRadius * 0.2, headY + headRadius * 0.3
      );
      canvas.drawPath(mouthPath, mouthPaint);
    }

    // Whiskers
    final whiskerPaint = Paint()..color = Colors.black.withOpacity(0.15)..style = PaintingStyle.stroke..strokeWidth = 1.5;
    canvas.drawLine(Offset(headX, headY), Offset(headX + headRadius * 0.8, headY - headRadius * 0.1), whiskerPaint);
    canvas.drawLine(Offset(headX, headY + headRadius * 0.1), Offset(headX + headRadius * 0.85, headY + headRadius * 0.1), whiskerPaint);
  }

  void _drawEar(Canvas canvas, double x, double y, double size, double rotation, Paint earPaint, Paint innerPaint) {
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
  bool shouldRepaint(covariant _ActiveCatPainter oldDelegate) {
    return true; // Always repaint on animation tick
  }
}
