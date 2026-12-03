import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/tour.dart' show tourEnabled;
import '../theme.dart';

/// One shared clock for every light home-screen effect (seconds since start).
/// Painters listen to it directly, so nothing rebuilds — only small canvases repaint.
/// The ticker stops by itself when another screen covers the home screen (TickerMode).
class FxClock extends InheritedWidget {
  const FxClock({super.key, required this.time, required super.child});
  final ValueNotifier<double> time;

  static ValueNotifier<double>? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<FxClock>()?.time;

  @override
  bool updateShouldNotify(FxClock old) => old.time != time;
}

class FxClockHost extends StatefulWidget {
  const FxClockHost({super.key, required this.child});
  final Widget child;
  @override
  State<FxClockHost> createState() => _FxClockHostState();
}

class _FxClockHostState extends State<FxClockHost> with SingleTickerProviderStateMixin {
  final _t = ValueNotifier<double>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      // ~20 fps is plenty for ambient effects and keeps the GPU almost idle
      if (++_frame % 3 != 0) return;
      final dt = (d - _last).inMicroseconds / 1e6;
      _last = d;
      _t.value += dt.clamp(0, .1);
    });
  }

  bool _off = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // phone set to "Remove animations" (and test builds): keep the home screen still
    _off = tourEnabled || MediaQuery.of(context).disableAnimations;
    if (_off && _ticker.isActive) _ticker.stop();
    if (!_off && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _off ? widget.child : FxClock(time: _t, child: widget.child);
}

/// Slow drifting gold dust and soft glows behind the home screen.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key});
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    if (t == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: _GlowsPainter())),
        RepaintBoundary(child: CustomPaint(painter: _DustPainter(t), size: Size.infinite)),
      ]),
    );
  }
}

class _GlowsPainter extends CustomPainter {
  const _GlowsPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    for (final g in const [(.15, .12, 0xFF6B2E8F), (.9, .55, 0xFF8F5E1E)]) {
      final c = Offset(s.width * g.$1, s.height * g.$2);
      final rad = s.width * .5;
      p.shader = RadialGradient(colors: [Color(g.$3).withValues(alpha: .13), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: rad));
      canvas.drawCircle(c, rad, p);
    }
  }

  @override
  bool shouldRepaint(_GlowsPainter old) => false;
}

class _DustPainter extends CustomPainter {
  _DustPainter(this.t) : super(repaint: t);
  final ValueNotifier<double> t;
  static final _seeds = List.generate(26, (i) {
    final r = math.Random(i * 7919 + 13);
    return [r.nextDouble(), r.nextDouble(), .4 + r.nextDouble() * 1.8, .02 + r.nextDouble() * .05, r.nextDouble() * 6.28];
  });
  final _p = Paint();

  @override
  void paint(Canvas canvas, Size s) {
    final time = t.value;
    for (final d in _seeds) {
      final y = (d[1] - time * d[3]) % 1.0;
      final x = d[0] + .02 * math.sin(time * .6 + d[4]);
      final tw = .35 + .65 * (.5 + .5 * math.sin(time * 1.7 + d[4]));
      _p.color = C.gold.withValues(alpha: .28 * tw);
      canvas.drawCircle(Offset(x * s.width, y * s.height), d[2], _p);
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) => false;
}

/// Gold text with a bright light sweep passing over it every few seconds.
class ShimmerText extends StatelessWidget {
  const ShimmerText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    Widget paint(double time) {
      final p = (time % 4.0) / 4.0; // one sweep every 4 s, visible in the first 40%
      final x = -1.5 + (p / .4).clamp(0.0, 1.0) * 3.5;
      final fs = style.fontSize ?? 20;
      final rect = Rect.fromLTWH(0, 0, fs * text.length * .62, fs * 1.3);
      // gradient painted straight into the glyphs: no extra compositing layer
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment(x - .6, -.4),
          end: Alignment(x + .6, .4),
          colors: const [Color(0xFFF0D9A6), Color(0xFFB8924F), Color(0xFFFFF6DD), Color(0xFFB8924F), Color(0xFFF0D9A6)],
          stops: const [0, .35, .5, .65, 1],
        ).createShader(rect);
      return Text(text,
          style: TextStyle(
            fontFamily: style.fontFamily,
            fontFamilyFallback: style.fontFamilyFallback,
            fontSize: style.fontSize,
            fontWeight: style.fontWeight,
            fontStyle: style.fontStyle,
            letterSpacing: style.letterSpacing,
            foreground: paint,
          ));
    }

    if (t == null) return paint(0);
    return RepaintBoundary(child: ValueListenableBuilder<double>(valueListenable: t, builder: (_, v, __) => paint(v)));
  }
}

/// Gentle up-down float, driven by the shared clock.
class FxFloat extends StatelessWidget {
  const FxFloat({super.key, required this.child, this.amp = 3, this.speed = 1.6, this.phase = 0});
  final Widget child;
  final double amp, speed, phase;
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    if (t == null) return child;
    return RepaintBoundary(
        child: ValueListenableBuilder<double>(
      valueListenable: t,
      child: RepaintBoundary(child: child),
      builder: (_, v, c) => Transform.translate(offset: Offset(0, amp * math.sin(v * speed + phase)), child: c),
    ));
  }
}

/// Three tiny bouncing bars: "people are talking here".
class LiveBars extends StatelessWidget {
  const LiveBars({super.key, this.color = Colors.white, this.size = 12, this.seed = 0});
  final Color color;
  final double size;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    return SizedBox(width: size, height: size, child: t == null ? Icon(Icons.graphic_eq, size: size, color: color) : RepaintBoundary(child: CustomPaint(painter: _BarsPainter(t, color, seed))));
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.color, this.seed) : super(repaint: t);
  final ValueNotifier<double> t;
  final Color color;
  final int seed;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color;
    final w = s.width / 5;
    for (var i = 0; i < 3; i++) {
      final h = s.height * (.3 + .7 * (.5 + .5 * math.sin(t.value * (6 + i * 1.7) + seed + i * 2.1)).abs());
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * 2 * w, s.height - h, w, h), Radius.circular(w / 2)), p);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.color != color;
}

/// Soft breathing gold border for featured rooms.
class GlowBorder extends StatelessWidget {
  const GlowBorder({super.key, required this.radius});
  final double radius;
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    if (t == null) return const SizedBox.shrink();
    return IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _GlowPainter(t, radius), size: Size.infinite)));
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t, this.radius) : super(repaint: t);
  final ValueNotifier<double> t;
  final double radius;
  @override
  void paint(Canvas canvas, Size s) {
    final a = .35 + .45 * (.5 + .5 * math.sin(t.value * 2.2));
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radius)).deflate(.75);
    canvas.drawRRect(rr, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        transform: GradientRotation(t.value * .8),
        colors: [C.gold.withValues(alpha: a), const Color(0xFFFFF1C9).withValues(alpha: a), C.gold2.withValues(alpha: a * .4), C.gold.withValues(alpha: a)],
      ).createShader(Offset.zero & s));
  }

  @override
  bool shouldRepaint(_GlowPainter old) => false;
}

/// Diagonal light streak sweeping across a banner every few seconds.
class LightSweep extends StatelessWidget {
  const LightSweep({super.key, this.period = 5, this.offset = 0, this.radius = 0});
  final double period, offset, radius;
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    if (t == null) return const SizedBox.shrink();
    return IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _SweepPainter(t, period, offset, radius), size: Size.infinite)));
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t, this.period, this.offset, [this.radius = 0]) : super(repaint: t);
  final ValueNotifier<double> t;
  final double period, offset, radius;
  @override
  void paint(Canvas canvas, Size s) {
    final p = ((t.value + offset) % period) / period;
    if (p > .3) return;
    final x = -s.width * .4 + (p / .3) * s.width * 1.8;
    final band = s.width * .22;
    final rect = Rect.fromLTWH(x - band, 0, band * 2, s.height);
    canvas.save();
    if (radius > 0) canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radius)));
    canvas.translate(x, s.height / 2);
    canvas.skew(-.35, 0);
    canvas.translate(-x, -s.height / 2);
    canvas.drawRect(rect, Paint()
      ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .22), Colors.white.withValues(alpha: 0)]).createShader(rect));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepPainter old) => false;
}

/// Fades and slides a child in once, with a small delay based on its position.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), animationBehavior: AnimationBehavior.preserve);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 55 * math.min(widget.index, 8)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, c) => Opacity(
          opacity: _a.value,
          child: Transform.translate(offset: Offset(0, 24 * (1 - _a.value)), child: Transform.scale(scale: .96 + .04 * _a.value, child: c)),
        ),
      );
}

/// Press feedback: the card dips slightly while touched.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(scale: _down ? .96 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

// ------------------------------------------------------------------ premium home cards

/// Gradient card with a thin light border, a soft radial glow and optional faint light rays.
class PremiumCard extends StatelessWidget {
  const PremiumCard({super.key, required this.colors, required this.child, this.radius = 20, this.glow = const Alignment(.7, -.6), this.rays = false, this.shadow});
  final List<Color> colors;
  final Widget child;
  final double radius;
  final Alignment glow;
  final bool rays;
  final Color? shadow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadow == null ? null : [BoxShadow(color: shadow!.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 5))],
        ),
        // everything is drawn by one painter (no clip layers: they crashed the emulator's software GPU)
        child: CustomPaint(painter: _CardPainter(colors, radius, glow, rays), child: child),
      );
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.colors, this.radius, this.glow, this.rays);
  final List<Color> colors;
  final double radius;
  final Alignment glow;
  final bool rays;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r));
    canvas.drawRRect(rr, Paint()..shader = RadialGradient(center: glow, radius: .9, colors: [Colors.white.withValues(alpha: .2), Colors.white.withValues(alpha: 0)]).createShader(r));
    if (rays && 1 < 0) {
      canvas.save();
      canvas.clipRRect(rr);
      final o = Offset(s.width * .85, -s.height * .3);
      final p = Paint()..color = Colors.white.withValues(alpha: .06);
      for (var i = 0; i < 7; i++) {
        final a = math.pi * .45 + i * .16;
        canvas.drawPath(
            Path()
              ..moveTo(o.dx, o.dy)
              ..lineTo(o.dx + math.cos(a - .04) * s.width * 2, o.dy + math.sin(a - .04) * s.width * 2)
              ..lineTo(o.dx + math.cos(a + .04) * s.width * 2, o.dy + math.sin(a + .04) * s.width * 2)
              ..close(),
            p);
      }
      canvas.restore();
    }
    if (1 < 0) canvas.drawRRect(
      rr.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: .3), Colors.white.withValues(alpha: .05), Colors.white.withValues(alpha: .15)],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_CardPainter o) => o.colors != colors || o.radius != radius || o.glow != glow || o.rays != rays;
}

/// Text with numbers like "200K", "100%" or "2x" shown in gold.
class HighlightText extends StatelessWidget {
  const HighlightText(this.text, {super.key, required this.style, this.maxLines = 1});
  final String text;
  final TextStyle style;
  final int maxLines;
  static final _num = RegExp(r'\d[\d,.]*\s?[KkMmBb%x]?(\s?coins)?');

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    var at = 0;
    for (final m in _num.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(TextSpan(text: m.group(0), style: const TextStyle(color: Color(0xFFFFD45C), fontWeight: FontWeight.w900)));
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: style, children: spans), maxLines: maxLines, overflow: TextOverflow.ellipsis);
  }
}

/// Glossy gold pill button.
class GoldPill extends StatelessWidget {
  const GoldPill({super.key, required this.label, this.icon, this.small = false});
  final String label;
  final IconData? icon;
  final bool small;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16, vertical: small ? 6 : 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE28A), Color(0xFFF5B33B), Color(0xFFE08A1E)]),
          border: Border.all(color: const Color(0xFFFFF1C2).withValues(alpha: .8), width: .8),
          boxShadow: [BoxShadow(color: const Color(0xFFE08A1E).withValues(alpha: .45), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: small ? 14 : 16, color: const Color(0xFF3A1E00)), const SizedBox(width: 5)],
          Text(label, style: TextStyle(color: const Color(0xFF3A1E00), fontWeight: FontWeight.w900, fontSize: small ? 12 : 13)),
        ]),
      );
}

/// Slowly floats (bob) or spins a picture on the shared home clock.
class IdleArt extends StatelessWidget {
  const IdleArt({super.key, required this.child, this.spin = false, this.phase = 0});
  final Widget child;
  final bool spin;
  final double phase;
  @override
  Widget build(BuildContext context) {
    final t = FxClock.of(context);
    if (t == null) return child;
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (_, c) => spin
          ? Transform.rotate(angle: t.value * .6, child: c)
          : Transform.translate(offset: Offset(0, math.sin(t.value * 1.6 + phase) * 4), child: c),
    );
  }
}

/// Picture for a banner or event card, picked from its action or title.
String? homeArtFor(String action, String title) {
  final t = title.toLowerCase();
  if (action == 'invite') return 'assets/home/chest_coins.webp';
  if (action.startsWith('topup')) return 'assets/games/coins_pile.webp';
  if (action == 'leaderboard') return 'assets/gifts/crown.webp';
  if (action == 'wheel') return 'assets/games/wheel.webp';
  if (action == 'family') return 'assets/home/shield.webp';
  if (action == 'vip') return 'assets/gifts/vip_crown.webp';
  if (action == 'tasks') return 'assets/games/sym_star.webp';
  if (action == 'store') return 'assets/gifts/treasure.webp';
  if (t.contains('rocket')) return 'assets/games/rocket.webp';
  if (t.contains('jackpot')) return 'assets/games/sym_seven.webp';
  return null;
}

final _emoji = RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]', unicode: true);

/// Title without emoji (the 3D picture replaces them).
String noEmoji(String s) => s.replaceAll(_emoji, '').trim();
