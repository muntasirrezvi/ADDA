import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated layer for premium room themes (drawn over the theme colours, under everything else).
const animatedThemes = {'palace', 'galaxy', 'sakura', 'gold', 'love', 'aurora', 'neon', 'diamond'};

class ThemeFx extends StatefulWidget {
  const ThemeFx({super.key, required this.themeId});
  final String themeId;
  @override
  State<ThemeFx> createState() => _ThemeFxState();
}

class _ThemeFxState extends State<ThemeFx> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 30), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!animatedThemes.contains(widget.themeId)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _FxPainter(widget.themeId, _c.value * 30), size: Size.infinite)),
      ),
    );
  }
}

class _FxPainter extends CustomPainter {
  _FxPainter(this.id, this.t);
  final String id;
  final double t; // seconds
  @override
  void paint(Canvas canvas, Size s) {
    switch (id) {
      case 'galaxy':
        _nebula(canvas, s, const [Color(0xFF7A3AE0), Color(0xFF1AA0FF), Color(0xFFE040A0)]);
        _stars(canvas, s, 90, Colors.white);
      case 'sakura':
        _glow(canvas, s, const Color(0xFFFF9AC8), .18);
        _fall(canvas, s, 34, (c, p, i, r) => _petal(c, p, r, const Color(0xFFFFB7D5), i), speed: .05);
      case 'gold':
        _rays(canvas, s, const Color(0xFFFFD36B), .12);
        _fall(canvas, s, 60, (c, p, i, r) => _sparkle(c, p, r * .5, const Color(0xFFFFE3A0), i), speed: .07);
      case 'palace':
        _rays(canvas, s, const Color(0xFFE9B949), .08);
        _bokeh(canvas, s, 22, const [Color(0xFFFFD36B), Color(0xFFB06AE0)]);
      case 'love':
        _glow(canvas, s, const Color(0xFFFF4A7A), .2);
        _rise(canvas, s, 26, (c, p, i, r) => _heart(c, p, r, i.isEven ? const Color(0xFFFF4A7A) : const Color(0xFFFF9AB8)));
      case 'aurora':
        _aurora(canvas, s);
        _stars(canvas, s, 60, Colors.white);
      case 'neon':
        _neon(canvas, s);
      case 'diamond':
        _glow(canvas, s, const Color(0xFF9AD8FF), .16);
        _bokeh(canvas, s, 18, const [Color(0xFFBFEAFF), Color(0xFFFFFFFF)]);
        _fall(canvas, s, 40, (c, p, i, r) => _sparkle(c, p, r * .7, Colors.white, i), speed: .03);
    }
  }

  double _rnd(int i, int k) => (math.sin(i * 12.9898 + k * 78.233) * 43758.5453) % 1;

  void _glow(Canvas c, Size s, Color col, double a) {
    final p = 0.5 + 0.5 * math.sin(t * .6);
    c.drawRect(Offset.zero & s, Paint()..shader = RadialGradient(center: const Alignment(0, -.6), radius: 1.0, colors: [col.withValues(alpha: a * (.7 + .3 * p)), Colors.transparent]).createShader(Offset.zero & s));
  }

  void _stars(Canvas c, Size s, int n, Color col) {
    final p = Paint();
    for (var i = 0; i < n; i++) {
      final tw = .3 + .7 * (.5 + .5 * math.sin(t * (1 + _rnd(i, 3) * 3) + i));
      p.color = col.withValues(alpha: tw * .8);
      c.drawCircle(Offset(_rnd(i, 1) * s.width, _rnd(i, 2) * s.height), .6 + _rnd(i, 4) * 1.6, p);
    }
  }

  void _nebula(Canvas c, Size s, List<Color> cols) {
    for (var i = 0; i < 4; i++) {
      final x = s.width * (.2 + .6 * (.5 + .5 * math.sin(t * .05 + i * 2)));
      final y = s.height * (.15 + .5 * (.5 + .5 * math.cos(t * .04 + i * 1.3)));
      final r = s.width * (.5 + .2 * i);
      c.drawCircle(Offset(x, y), r, Paint()..shader = RadialGradient(colors: [cols[i % cols.length].withValues(alpha: .22), Colors.transparent]).createShader(Rect.fromCircle(center: Offset(x, y), radius: r)));
    }
  }

  void _rays(Canvas c, Size s, Color col, double a) {
    final o = Offset(s.width / 2, -s.height * .05);
    final paint = Paint()..shader = RadialGradient(center: Alignment.topCenter, radius: 1.2, colors: [col.withValues(alpha: a), Colors.transparent]).createShader(Offset.zero & s);
    for (var i = 0; i < 9; i++) {
      final ang = math.pi / 2 + (i - 4) * .22 + math.sin(t * .3 + i) * .05;
      final path = Path()
        ..moveTo(o.dx, o.dy)
        ..lineTo(o.dx + math.cos(ang - .05) * s.height * 1.4, o.dy + math.sin(ang - .05) * s.height * 1.4)
        ..lineTo(o.dx + math.cos(ang + .05) * s.height * 1.4, o.dy + math.sin(ang + .05) * s.height * 1.4)
        ..close();
      c.drawPath(path, paint);
    }
  }

  void _bokeh(Canvas c, Size s, int n, List<Color> cols) {
    for (var i = 0; i < n; i++) {
      final x = _rnd(i, 1) * s.width + math.sin(t * .2 + i) * 20;
      final y = (_rnd(i, 2) * s.height - t * (6 + _rnd(i, 3) * 10)) % s.height;
      final r = 8 + _rnd(i, 4) * 26;
      final col = cols[i % cols.length];
      c.drawCircle(Offset(x, y), r, Paint()..shader = RadialGradient(colors: [col.withValues(alpha: .22), col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset(x, y), radius: r)));
    }
  }

  void _fall(Canvas c, Size s, int n, void Function(Canvas, Offset, int, double) draw, {double speed = .05}) {
    for (var i = 0; i < n; i++) {
      final sp = speed * (.6 + _rnd(i, 5));
      final y = ((_rnd(i, 2) + t * sp) % 1.1 - .05) * s.height;
      final x = _rnd(i, 1) * s.width + math.sin(t * .8 + i) * 18;
      draw(c, Offset(x, y), i, 4 + _rnd(i, 4) * 6);
    }
  }

  void _rise(Canvas c, Size s, int n, void Function(Canvas, Offset, int, double) draw) {
    for (var i = 0; i < n; i++) {
      final sp = .03 * (.6 + _rnd(i, 5));
      final y = (1.05 - ((_rnd(i, 2) + t * sp) % 1.1)) * s.height;
      final x = _rnd(i, 1) * s.width + math.sin(t * .9 + i) * 14;
      draw(c, Offset(x, y), i, 5 + _rnd(i, 4) * 8);
    }
  }

  void _petal(Canvas c, Offset p, double r, Color col, int i) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(t * (.5 + _rnd(i, 6)) + i);
    c.scale(1, .5 + .5 * math.sin(t * 2 + i).abs());
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 1.2), Paint()..color = col.withValues(alpha: .75));
    c.restore();
  }

  void _sparkle(Canvas c, Offset p, double r, Color col, int i) {
    final tw = .4 + .6 * (.5 + .5 * math.sin(t * 4 + i));
    final paint = Paint()..color = col.withValues(alpha: tw);
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r);
    c.drawPath(path, paint);
  }

  void _heart(Canvas c, Offset p, double r, Color col) {
    final path = Path()
      ..moveTo(p.dx, p.dy + r * .7)
      ..cubicTo(p.dx - r * 1.2, p.dy - r * .2, p.dx - r * .5, p.dy - r * 1.1, p.dx, p.dy - r * .35)
      ..cubicTo(p.dx + r * .5, p.dy - r * 1.1, p.dx + r * 1.2, p.dy - r * .2, p.dx, p.dy + r * .7);
    c.drawPath(path, Paint()..color = col.withValues(alpha: .55));
  }

  void _aurora(Canvas c, Size s) {
    const cols = [Color(0xFF3AF0A0), Color(0xFF2AC8FF), Color(0xFF9A6AFF)];
    for (var k = 0; k < 3; k++) {
      final path = Path()..moveTo(0, 0);
      final base = s.height * (.18 + k * .1);
      for (var x = 0.0; x <= s.width; x += 8) {
        path.lineTo(x, base + math.sin(x / s.width * 4 + t * (.3 + k * .1) + k) * 40 + math.sin(x / 50 + t) * 6);
      }
      path
        ..lineTo(s.width, 0)
        ..close();
      c.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [cols[k].withValues(alpha: .28), Colors.transparent]).createShader(Rect.fromLTWH(0, 0, s.width, base + 50)));
    }
  }

  void _neon(Canvas c, Size s) {
    // perspective grid floor and a glowing horizon
    final hz = s.height * .62;
    final pulse = .5 + .5 * math.sin(t * 1.5);
    c.drawRect(Rect.fromLTWH(0, hz - 60, s.width, 120), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, const Color(0xFFFF2AD0).withValues(alpha: .25 + .1 * pulse), Colors.transparent]).createShader(Rect.fromLTWH(0, hz - 60, s.width, 120)));
    final line = Paint()
      ..color = const Color(0xFF2AE0FF).withValues(alpha: .35)
      ..strokeWidth = 1.2;
    for (var i = -10; i <= 10; i++) {
      c.drawLine(Offset(s.width / 2, hz), Offset(s.width / 2 + i * s.width * .18, s.height), line);
    }
    for (var k = 0; k < 10; k++) {
      final f = ((k + (t * .5) % 1) / 10);
      final y = hz + (s.height - hz) * f * f;
      c.drawLine(Offset(0, y), Offset(s.width, y), line..color = const Color(0xFFFF2AD0).withValues(alpha: .25 + .25 * f));
    }
    _stars(c, Size(s.width, hz), 40, const Color(0xFFBFEAFF));
  }

  @override
  bool shouldRepaint(_FxPainter o) => o.t != t || o.id != id;
}
