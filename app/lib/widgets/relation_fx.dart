import 'dart:math' as math;

import 'package:flutter/material.dart';

/// CP (couple) and close-friend logos and photo frames, drawn in code so they stay sharp at any size.

const cpPink = Color(0xFFFF4F8B);
const cpRose = Color(0xFFFF9EC2);
const bffGold = Color(0xFFFFC94A);

/// Beating heart with a "CP" plate and two little wings.
class CpLogo extends StatefulWidget {
  const CpLogo({super.key, this.size = 44, this.beat = true});
  final double size;
  final bool beat;
  @override
  State<CpLogo> createState() => _CpLogoState();
}

class _CpLogoState extends State<CpLogo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  @override
  void initState() {
    super.initState();
    if (widget.beat) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // two quick beats then a rest, like a real heart
        final t = _c.value;
        final b = t < .15 ? math.sin(t / .15 * math.pi) : (t > .25 && t < .4 ? .6 * math.sin((t - .25) / .15 * math.pi) : 0.0);
        return SizedBox(
          width: s * 1.7,
          height: s,
          child: CustomPaint(painter: _CpPainter(b), child: Center(
            child: Padding(
              padding: EdgeInsets.only(top: s * .02),
              child: Text('CP', style: TextStyle(fontSize: s * .3, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: .5,
                  shadows: const [Shadow(color: Color(0xAA7A0030), blurRadius: 3, offset: Offset(0, 1))])),
            ),
          )),
        );
      },
    );
  }
}

Path _heart(Offset c, double w) {
  final h = w * .9;
  final p = Path()..moveTo(c.dx, c.dy + h * .45);
  p.cubicTo(c.dx - w * .62, c.dy + h * .02, c.dx - w * .48, c.dy - h * .55, c.dx, c.dy - h * .22);
  p.cubicTo(c.dx + w * .48, c.dy - h * .55, c.dx + w * .62, c.dy + h * .02, c.dx, c.dy + h * .45);
  return p..close();
}

class _CpPainter extends CustomPainter {
  _CpPainter(this.beat);
  final double beat;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final w = size.height * (1 + .1 * beat);
    // wings
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final f = Path();
        final base = Offset(c.dx + side * w * .32, c.dy - w * .05 + i * w * .1);
        f.moveTo(base.dx, base.dy);
        f.quadraticBezierTo(base.dx + side * w * (.42 - i * .06), base.dy - w * (.32 - i * .1), base.dx + side * w * (.55 - i * .1), base.dy - w * (.06 - i * .05));
        f.quadraticBezierTo(base.dx + side * w * .25, base.dy + w * .06, base.dx, base.dy + w * .08);
        canvas.drawPath(f, Paint()..shader = LinearGradient(colors: [Colors.white, cpRose.withValues(alpha: .7)]).createShader(f.getBounds()));
      }
    }
    // glow
    canvas.drawPath(_heart(c, w * 1.05), Paint()
      ..color = cpPink.withValues(alpha: .45 + .3 * beat)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .12));
    final heart = _heart(c, w * .82);
    canvas.drawPath(heart, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.4), colors: [Color(0xFFFFB3CF), cpPink, Color(0xFFC2185B)], stops: [0, .55, 1]).createShader(heart.getBounds()));
    canvas.drawPath(heart, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .04
      ..shader = const LinearGradient(colors: [Color(0xFFFFF1C4), Color(0xFFFFC94A)]).createShader(heart.getBounds()));
    // shine
    canvas.drawOval(Rect.fromCenter(center: c.translate(-w * .14, -w * .14), width: w * .16, height: w * .1), Paint()..color = Colors.white.withValues(alpha: .7));
  }

  @override
  bool shouldRepaint(_CpPainter old) => old.beat != beat;
}

/// Gold shield with two linked rings: the close-friend logo.
class BffLogo extends StatelessWidget {
  const BffLogo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _BffPainter(), child: Center(
          child: Padding(
            padding: EdgeInsets.only(top: size * .44),
            child: Text('BFF', style: TextStyle(fontSize: size * .2, fontWeight: FontWeight.w900, color: const Color(0xFF5A3A08), letterSpacing: .4)),
          ),
        )),
      );
}

class _BffPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shield = Path()
      ..moveTo(w * .5, h * .02)
      ..lineTo(w * .92, h * .18)
      ..quadraticBezierTo(w * .9, h * .72, w * .5, h * .98)
      ..quadraticBezierTo(w * .1, h * .72, w * .08, h * .18)
      ..close();
    canvas.drawPath(shield, Paint()
      ..color = bffGold.withValues(alpha: .5)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .08));
    canvas.drawPath(shield, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3C4), Color(0xFFFFC94A), Color(0xFFB87A12)]).createShader(Offset.zero & s));
    canvas.drawPath(shield, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .045
      ..color = const Color(0xFF8A5A0A));
    // two linked rings
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .07;
    ring.color = const Color(0xFF3FA9F5);
    canvas.drawCircle(Offset(w * .4, h * .34), w * .13, ring);
    ring.color = const Color(0xFFFF6FA0);
    canvas.drawCircle(Offset(w * .6, h * .34), w * .13, ring);
  }

  @override
  bool shouldRepaint(_BffPainter old) => false;
}

/// A photo inside a CP ring (pink with little hearts) or a friend ring (gold with stars).
class RelationRing extends StatefulWidget {
  const RelationRing({super.key, required this.child, required this.size, this.cp = true});
  final Widget child;
  final double size;
  final bool cp;
  @override
  State<RelationRing> createState() => _RelationRingState();
}

class _RelationRingState extends State<RelationRing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 1.28,
      height: s * 1.28,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(size: Size.square(s * 1.28), painter: _RingPainter(_c.value, widget.cp))),
        ClipOval(child: SizedBox(width: s, height: s, child: widget.child)),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.cp);
  final double t;
  final bool cp;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * .44;
    final colors = cp ? const [Color(0xFFFFB3CF), cpPink, Color(0xFFC2185B), cpPink, Color(0xFFFFB3CF)] : const [Color(0xFFFFF3C4), bffGold, Color(0xFFB87A12), bffGold, Color(0xFFFFF3C4)];
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .07
      ..shader = SweepGradient(colors: colors, transform: GradientRotation(t * 2 * math.pi)).createShader(Rect.fromCircle(center: c, radius: r)));
    // little hearts / stars travelling round the ring
    for (var i = 0; i < 6; i++) {
      final a = (t + i / 6) * 2 * math.pi;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      final k = size.width * .075;
      if (cp) {
        final h = _heart(p, k * 1.4);
        canvas.drawPath(h, Paint()..color = Colors.white);
        canvas.drawPath(_heart(p, k), Paint()..color = cpPink);
      } else {
        final star = Path();
        for (var j = 0; j < 10; j++) {
          final rr = j.isEven ? k * .7 : k * .3;
          final aa = -math.pi / 2 + j * math.pi / 5;
          final q = p + Offset(math.cos(aa), math.sin(aa)) * rr;
          if (j == 0) {
            star.moveTo(q.dx, q.dy);
          } else {
            star.lineTo(q.dx, q.dy);
          }
        }
        canvas.drawPath(star..close(), Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t;
}
