import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated layer for premium room themes (drawn over the theme colours, under everything else).
const animatedThemes = {'palace', 'galaxy', 'sakura', 'gold', 'love', 'aurora', 'neon', 'diamond', 'castle_night', 'sea_palace', 'sky_lounge', 'zodiac'};

/// Themes with a rendered 3D picture underneath the animation (assets/themes/<id>.webp).
const pictureThemes = {'castle_night', 'sea_palace', 'sky_lounge', 'moon_lake', 'royal_hall', 'neon_city', 'cherry_garden', 'desert_night', 'ocean_reef'};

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
      case 'zodiac':
        _nebula(canvas, s, const [Color(0xFF2A3AE0), Color(0xFF6A2AC0), Color(0xFF1A80FF)]);
        _stars(canvas, s, 110, const Color(0xFFDDE6FF));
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
      case 'castle_night':
        _pulse(canvas, s, const Offset(.24, .41), 70, const Color(0xFFFFF1C8), .35);
        _stars(canvas, Size(s.width, s.height * .5), 70, Colors.white);
        _fireworks(canvas, s);
        _rise(canvas, s, 16, (c, p, i, r) => _sparkle(c, p, r * .45, const Color(0xFFFFD36B), i));
      case 'sea_palace':
        _shafts(canvas, s);
        _pulse(canvas, s, const Offset(.5, .58), 90, const Color(0xFF6AFFE8), .45);
        _fish(canvas, s);
        _bubbles(canvas, s);
      case 'sky_lounge':
        _stars(canvas, Size(s.width, s.height * .55), 80, Colors.white);
        _shooting(canvas, s);
        _pulse(canvas, s, const Offset(.27, .14), 46, const Color(0xFFFFC27A), .5);
        _pulse(canvas, s, const Offset(.73, .14), 46, const Color(0xFFFFC27A), .5);
        _pulse(canvas, s, const Offset(.36, .29), 80, const Color(0xFFFFF0D8), .25);
        _bokeh(canvas, s, 12, const [Color(0xFFFFB46B), Color(0xFFFF7AC8)]);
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

  /// soft breathing glow at a spot given as a fraction of the screen
  void _pulse(Canvas c, Size s, Offset at, double r, Color col, double a) {
    final p = .75 + .25 * math.sin(t * 1.3 + at.dx * 9);
    final o = Offset(at.dx * s.width, at.dy * s.height);
    final rr = r * (.9 + .15 * p);
    c.drawCircle(o, rr, Paint()..shader = RadialGradient(colors: [col.withValues(alpha: a * p), col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: rr)));
  }

  /// a burst every ~1.6 s somewhere in the upper sky
  void _fireworks(Canvas c, Size s) {
    const cols = [Color(0xFFFF4E6A), Color(0xFFFFD36B), Color(0xFF6AE0FF), Color(0xFFB36BFF), Color(0xFF7CFF8A)];
    const period = 1.6;
    for (var back = 0; back < 3; back++) {
      final n = (t / period).floor() - back;
      if (n < 0) continue;
      final age = (t - n * period) / (period * 2.2); // each burst lives ~3.5 s
      if (age < 0 || age > 1) continue;
      final cx = (.15 + .7 * _rnd(n, 7)) * s.width;
      final cy = (.08 + .3 * _rnd(n, 8)) * s.height;
      final col = cols[n % cols.length];
      final rise = (age / .18).clamp(0.0, 1.0);
      if (age < .18) {
        // the rocket trail going up
        final y = s.height * .62 - (s.height * .62 - cy) * Curves.easeOut.transform(rise);
        c.drawCircle(Offset(cx, y), 2.2, Paint()..color = col);
        continue;
      }
      final e = Curves.easeOutCubic.transform(((age - .18) / .82).clamp(0.0, 1.0));
      final fade = (1 - e) * (1 - e);
      final radius = s.width * (.16 + .1 * _rnd(n, 9)) * e;
      final pts = 28;
      final paint = Paint()..color = col.withValues(alpha: fade);
      final glow = Paint()
        ..color = col.withValues(alpha: fade * .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      for (var k = 0; k < pts; k++) {
        final a = k / pts * math.pi * 2;
        final p = Offset(cx + math.cos(a) * radius, cy + math.sin(a) * radius + e * e * 26);
        c.drawCircle(p, 2.2 * (1 - e * .5), paint);
        c.drawCircle(p, 6, glow);
      }
      if (e < .25) c.drawCircle(Offset(cx, cy), 26 * (1 - e * 4), Paint()..color = Colors.white.withValues(alpha: .5 * (1 - e * 4)));
    }
  }

  void _shafts(Canvas c, Size s) {
    for (var i = 0; i < 6; i++) {
      final x = s.width * (.1 + .16 * i) + math.sin(t * .25 + i * 1.7) * 30;
      final w = 30 + _rnd(i, 3) * 50;
      final a = .06 + .06 * (.5 + .5 * math.sin(t * .5 + i));
      final path = Path()
        ..moveTo(x - w / 2, 0)
        ..lineTo(x + w / 2, 0)
        ..lineTo(x + w * 1.6 + 60, s.height * .8)
        ..lineTo(x - w * .4 + 60, s.height * .8)
        ..close();
      c.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0xFFCFFFFF).withValues(alpha: a), Colors.transparent]).createShader(Rect.fromLTWH(0, 0, s.width, s.height * .8)));
    }
  }

  void _bubbles(Canvas c, Size s) {
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 34; i++) {
      final sp = .04 * (.5 + _rnd(i, 5));
      final y = (1.05 - ((_rnd(i, 2) + t * sp) % 1.1)) * s.height;
      final x = _rnd(i, 1) * s.width + math.sin(t * 1.4 + i) * 8;
      final r = 2 + _rnd(i, 4) * 6;
      ring.color = Colors.white.withValues(alpha: .45);
      c.drawCircle(Offset(x, y), r, ring);
      c.drawCircle(Offset(x - r * .35, y - r * .35), r * .25, Paint()..color = Colors.white.withValues(alpha: .6));
    }
  }

  void _fish(Canvas c, Size s) {
    const cols = [Color(0xFFFFB020), Color(0xFFFF6A8A), Color(0xFF6AE0FF)];
    for (var i = 0; i < 7; i++) {
      final dir = i.isEven ? 1.0 : -1.0;
      final sp = .025 + _rnd(i, 6) * .02;
      final f = (_rnd(i, 2) + t * sp) % 1.3 - .15;
      final x = dir > 0 ? f * s.width : (1 - f) * s.width;
      final y = s.height * (.3 + .35 * _rnd(i, 3)) + math.sin(t * 1.2 + i) * 10;
      final len = 14 + _rnd(i, 4) * 14;
      final wag = math.sin(t * 9 + i) * .25;
      c.save();
      c.translate(x, y);
      c.scale(dir, 1);
      final col = cols[i % cols.length].withValues(alpha: .85);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: len, height: len * .45), Paint()..color = col);
      final tail = Path()
        ..moveTo(-len * .45, 0)
        ..lineTo(-len * .8, -len * (.25 + wag))
        ..lineTo(-len * .8, len * (.25 - wag))
        ..close();
      c.drawPath(tail, Paint()..color = col);
      c.drawCircle(Offset(len * .25, -len * .05), 1.4, Paint()..color = Colors.black87);
      c.restore();
    }
  }

  void _shooting(Canvas c, Size s) {
    const period = 3.2;
    final n = (t / period).floor();
    final age = (t - n * period) / .9;
    if (age > 1) return;
    final sx = (.3 + .6 * _rnd(n, 2)) * s.width;
    final sy = (.04 + .2 * _rnd(n, 3)) * s.height;
    final len = s.width * .35;
    final head = Offset(sx - len * age, sy + len * .45 * age);
    final tailP = Offset(head.dx + len * .35, head.dy - len * .16);
    c.drawLine(tailP, head, Paint()
      ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .9 * (1 - age))]).createShader(Rect.fromPoints(tailP, head))
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_FxPainter o) => o.t != t || o.id != id;
}


/// Zodiac theme: a glowing star-sign wheel that slowly turns behind the 12 seats set in a circle.
class ZodiacWheel extends StatefulWidget {
  const ZodiacWheel({super.key});
  @override
  State<ZodiacWheel> createState() => _ZodiacWheelState();
}

class _ZodiacWheelState extends State<ZodiacWheel> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 120), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _ZodiacPainter(_c.value), size: Size.infinite))),
      );
}

class _ZodiacPainter extends CustomPainter {
  _ZodiacPainter(this.t);
  final double t;
  static const _signs = ['♈', '♉', '♊', '♋', '♌', '♍', '♎', '♏', '♐', '♑', '♒', '♓'];

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = math.min(s.width, s.height) / 2;
    const gold = Color(0xFFE9C46A);
    // soft glow in the middle
    canvas.drawCircle(c, r * .55, Paint()..shader = RadialGradient(colors: [const Color(0xFF6A8CFF).withValues(alpha: .35), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: r * .55)));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = gold.withValues(alpha: .55)
      ..strokeWidth = 1.2;
    for (final f in [.98, .86, .5, .3]) {
      canvas.drawCircle(c, r * f, line..strokeWidth = f > .9 ? 2 : 1);
    }
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * 2 * math.pi);
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(Offset(math.cos(a) * r * .5, math.sin(a) * r * .5), Offset(math.cos(a) * r * .86, math.sin(a) * r * .86), line..strokeWidth = .8);
      final m = a + math.pi / 12;
      final tp = TextPainter(
        text: TextSpan(text: _signs[i], style: TextStyle(fontSize: r * .085, color: gold.withValues(alpha: .85), shadows: const [Shadow(color: Color(0xFF6A8CFF), blurRadius: 8)])),
        textDirection: TextDirection.ltr,
      )..layout();
      final p = Offset(math.cos(m) * r * .92, math.sin(m) * r * .92);
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    // inner star
    final star = Path();
    for (var i = 0; i < 12; i++) {
      final rr = i.isEven ? r * .28 : r * .12;
      final a = i * math.pi / 6;
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = gold.withValues(alpha: .18));
    canvas.drawPath(star, line..strokeWidth = 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ZodiacPainter o) => o.t != t;
}
