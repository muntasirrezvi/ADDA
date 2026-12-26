import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../ui/backdrop.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show art, Sfx;

/// Lays a game out on a fixed design canvas and scales it to fit any screen, so nothing ever overflows.
/// The background fills the whole screen; the canvas is centred.
class DesignStage extends StatelessWidget {
  const DesignStage({super.key, required this.child, this.width = 400, this.height = 820, this.background});
  final Widget child;
  final double width, height;
  final Widget? background;
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Stack(children: [
      if (background != null) Positioned.fill(child: background!),
      SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final s = math.min(box.maxWidth / width, box.maxHeight / height);
          return Center(
            child: SizedBox(
              width: width * s,
              height: height * s,
              child: FittedBox(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: MediaQuery(
                    data: mq.copyWith(size: Size(width, height), textScaler: TextScaler.noScaling, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
                    child: child,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    ]);
  }
}

/// Coins bursting out of a point and raining down. Restart by giving it a new key.
class CoinBurst extends StatefulWidget {
  const CoinBurst({super.key, this.count = 28, this.origin = const Alignment(0, 0), this.big = false});
  final int count;
  final Alignment origin;
  final bool big;
  @override
  State<CoinBurst> createState() => _CoinBurstState();
}

class _CoinBurstState extends State<CoinBurst> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.big ? 2600 : 1700), animationBehavior: AnimationBehavior.preserve)..forward();
  late final List<List<double>> _p = List.generate(widget.count, (i) {
    final r = math.Random(i * 31 + widget.count);
    return [r.nextDouble() * 2 * math.pi, .45 + r.nextDouble() * .75, r.nextDouble() * 12, .55 + r.nextDouble() * .7, r.nextDouble() * .25];
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final o = Offset((widget.origin.x + 1) / 2 * w, (widget.origin.y + 1) / 2 * h);
        return AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final children = <Widget>[];
            for (final p in _p) {
              final t = ((_c.value - p[4]) / (1 - p[4])).clamp(0.0, 1.0);
              if (t <= 0 || t >= 1) continue;
              final sp = p[1] * w * .55;
              final x = o.dx + math.cos(p[0]) * sp * t;
              final y = o.dy + math.sin(p[0]) * sp * t * .7 - sp * .9 * t + h * 1.1 * t * t;
              final size = 26.0 * p[3] * (widget.big ? 1.3 : 1);
              children.add(Positioned(
                left: x - size / 2,
                top: y - size / 2,
                child: Opacity(
                  opacity: (1 - t * t).clamp(0, 1),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(t * p[2]),
                    child: art('coin', size: size),
                  ),
                ),
              ));
            }
            return Stack(clipBehavior: Clip.none, children: children);
          },
        );
      }),
    );
  }
}

/// Rotating light rays (behind wins and featured items).
class Rays extends StatefulWidget {
  const Rays({super.key, this.color = const Color(0xFFFFD36B), this.count = 14, this.opacity = .35});
  final Color color;
  final int count;
  final double opacity;
  @override
  State<Rays> createState() => _RaysState();
}

class _RaysState extends State<Rays> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 9), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _RaysPainter(_c.value, widget.color, widget.count, widget.opacity), size: Size.infinite)),
        ),
      );
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.t, this.color, this.n, this.op);
  final double t, op;
  final Color color;
  final int n;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.longestSide;
    final paint = Paint()..shader = RadialGradient(colors: [color.withValues(alpha: op), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r * .6));
    for (var i = 0; i < n; i++) {
      final a = t * 2 * math.pi + i * 2 * math.pi / n;
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - .09) * r, c.dy + math.sin(a - .09) * r)
        ..lineTo(c.dx + math.cos(a + .09) * r, c.dy + math.sin(a + .09) * r)
        ..close();
      canvas.drawPath(p, paint);
    }
  }

  @override
  bool shouldRepaint(_RaysPainter o) => o.t != t;
}

/// Glowing pulse around a widget (spin buttons, ready items).
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child, this.color = const Color(0xFFFFD36B), this.on = true, this.radius = 60});
  final Widget child;
  final Color color;
  final bool on;
  final double radius;
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.on) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      // the ring never takes part in layout, so the pulse can't push neighbours around
      builder: (_, child) => Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: IgnorePointer(
            child: OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Container(
                width: widget.radius * (1 + _c.value * .45),
                height: widget.radius * (1 + _c.value * .45),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: widget.color.withValues(alpha: (1 - _c.value) * .8), width: 3)),
              ),
            ),
          ),
        ),
        Transform.scale(scale: 1 + math.sin(_c.value * math.pi) * .04, child: child),
      ]),
    );
  }
}

/// Full-screen BIG / MEGA / SUPER WIN celebration with rays, coin rain and a counting number.
Future<void> showBigWin(BuildContext context, int amount, int bet) async {
  final x = bet > 0 ? amount / bet : 0;
  final title = x >= 50 ? 'SUPER WIN' : x >= 20 ? 'MEGA WIN' : 'BIG WIN';
  final nav = Navigator.of(context);
  Sfx.play('win');
  var closed = false;
  unawaited(Future.delayed(const Duration(milliseconds: 3400), () {
    if (!closed && nav.canPop()) nav.maybePop();
  }));
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'win',
    barrierColor: Colors.black.withValues(alpha: .72),
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (ctx, a, __) => Material(
      color: Colors.transparent,
      child: Stack(alignment: Alignment.center, children: [
        const Positioned.fill(child: Rays(opacity: .45, count: 18)),
        const Positioned.fill(child: CoinBurst(count: 46, origin: Alignment(0, -.1), big: true)),
        ScaleTransition(
          scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF6D8), Color(0xFFF2B83A), Color(0xFFC0420A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
              child: Text(title, style: serif(58, color: Colors.white).copyWith(letterSpacing: 2, shadows: const [Shadow(color: Colors.black, blurRadius: 18)])),
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: amount.toDouble()),
              duration: const Duration(milliseconds: 2200),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => CoinText(grouped(v.round()), size: 38),
            ),
            if (x > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('×${x.toStringAsFixed(x >= 10 ? 0 : 1)}', style: const TextStyle(color: Color(0xFFFFE9A8), fontWeight: FontWeight.w900, fontSize: 22))),
          ]),
        ),
      ]),
    ),
  );
  closed = true;
}

/// One slot reel. While [spinning] it scrolls a blurred strip of random symbols; when it stops,
/// the real symbols drop in with a bounce.
class ReelColumn extends StatefulWidget {
  const ReelColumn({super.key, required this.rows, required this.spinning, required this.cell, required this.randomCell});
  final int rows;
  final bool spinning;
  final Widget Function(int row) cell;
  final Widget Function(int seed) randomCell;
  @override
  State<ReelColumn> createState() => _ReelColumnState();
}

class _ReelColumnState extends State<ReelColumn> with SingleTickerProviderStateMixin {
  late final _roll = AnimationController(vsync: this, duration: const Duration(milliseconds: 170), animationBehavior: AnimationBehavior.preserve);
  int _cycle = 0, _stops = 0;
  double _last = 0;

  @override
  void initState() {
    super.initState();
    _roll.addListener(() {
      if (_roll.value < _last) _cycle++;
      _last = _roll.value;
    });
    if (widget.spinning) _roll.repeat();
  }

  @override
  void didUpdateWidget(ReelColumn old) {
    super.didUpdateWidget(old);
    if (widget.spinning && !old.spinning) _roll.repeat();
    if (!widget.spinning && old.spinning) {
      _roll.stop();
      _stops++;
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(builder: (context, box) {
        final h = box.maxHeight / widget.rows;
        if (widget.spinning) {
          return AnimatedBuilder(
            animation: _roll,
            builder: (_, __) => ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaY: 5, sigmaX: .3),
              child: Transform.translate(
                offset: Offset(0, (_roll.value - 1) * h),
                child: OverflowBox(
                  maxHeight: h * (widget.rows + 1),
                  alignment: Alignment.topCenter,
                  child: Column(children: [
                    for (var r = 0; r <= widget.rows; r++) SizedBox(height: h, child: widget.randomCell(_cycle * 7 + (widget.rows - r))),
                  ]),
                ),
              ),
            ),
          );
        }
        return TweenAnimationBuilder<double>(
          key: ValueKey(_stops),
          tween: Tween(begin: _stops == 0 ? 0 : -.35, end: 0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.translate(offset: Offset(0, v * h), child: child),
          child: Column(children: [for (var r = 0; r < widget.rows; r++) SizedBox(height: h, child: widget.cell(r))]),
        );
      }),
    );
  }
}

/// Slowly drifting glowing particles for game backgrounds.
class Sparkles extends StatefulWidget {
  const Sparkles({super.key, this.count = 26, this.color = const Color(0xFFFFE3A0), this.up = true});
  final int count;
  final Color color;
  final bool up;
  @override
  State<Sparkles> createState() => _SparklesState();
}

class _SparklesState extends State<Sparkles> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 14), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Fx.level == 'low' ? const SizedBox.shrink() : IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _SparklePainter(_c.value, widget.count, widget.color, widget.up), size: Size.infinite)),
        ),
      );
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t, this.n, this.color, this.up);
  final double t;
  final int n;
  final Color color;
  final bool up;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (var i = 0; i < n; i++) {
      final r = math.Random(i * 97 + 13);
      final speed = .5 + r.nextDouble();
      final ph = (t * speed + r.nextDouble()) % 1;
      final x = r.nextDouble() * s.width + math.sin((ph + i) * 2 * math.pi) * 14;
      final y = up ? s.height * (1 - ph) : s.height * ph;
      final tw = .5 + .5 * math.sin((t * 9 + i) * 2 * math.pi);
      p.color = color.withValues(alpha: (.25 + .55 * tw) * math.sin(ph * math.pi));
      canvas.drawCircle(Offset(x, y), 1.4 + r.nextDouble() * 2.6, p);
    }
  }

  @override
  bool shouldRepaint(_SparklePainter o) => o.t != t;
}

/// Chasing marquee bulbs around a rectangle (like a casino cabinet).
class Marquee extends StatefulWidget {
  const Marquee({super.key, this.spacing = 22, this.radius = 14, this.color = const Color(0xFFFFD36B), this.fast = false});
  final double spacing, radius;
  final Color color;
  final bool fast;
  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void didUpdateWidget(Marquee old) {
    super.didUpdateWidget(old);
    if (old.fast != widget.fast) _c.duration = Duration(milliseconds: widget.fast ? 260 : 900);
    if (!_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _MarqueePainter(_c.value, widget.spacing, widget.radius, widget.color), size: Size.infinite)),
        ),
      );
}

class _MarqueePainter extends CustomPainter {
  _MarqueePainter(this.t, this.gap, this.radius, this.color);
  final double t, gap, radius;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    if (s.isEmpty) return;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radius)));
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final m = metrics.first;
    final n = (m.length / gap).floor();
    if (n <= 0) return;
    final on = Paint()..color = color;
    final glow = Paint()
      ..color = color.withValues(alpha: .7)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final off = Paint()..color = color.withValues(alpha: .22);
    final shift = (t * 3).floor();
    for (var i = 0; i < n; i++) {
      final pos = m.getTangentForOffset(i * m.length / n)?.position;
      if (pos == null) continue;
      final lit = (i + shift) % 3 == 0;
      if (lit) canvas.drawCircle(pos, 5, glow);
      canvas.drawCircle(pos, 2.6, lit ? on : off);
    }
  }

  @override
  bool shouldRepaint(_MarqueePainter o) => o.t != t;
}

/// Shimmering gold title text.
class GoldTitle extends StatefulWidget {
  const GoldTitle(this.text, {super.key, this.size = 36});
  final String text;
  final double size;
  @override
  State<GoldTitle> createState() => _GoldTitleState();
}

class _GoldTitleState extends State<GoldTitle> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => ShaderMask(
          shaderCallback: (r) {
            final x = -1.5 + _c.value * 3;
            return LinearGradient(
              begin: Alignment(x - .6, -1),
              end: Alignment(x + .6, 1),
              colors: const [Color(0xFFF2A02A), Color(0xFFFFF8E0), Color(0xFFF2A02A)],
              stops: const [.3, .5, .7],
              tileMode: TileMode.clamp,
            ).createShader(r);
          },
          child: Text(widget.text,
              style: serif(widget.size, color: Colors.white).copyWith(letterSpacing: 3, shadows: const [Shadow(color: Color(0xFF6A2A00), offset: Offset(0, 3)), Shadow(color: Colors.black, blurRadius: 12)])),
        ),
      );
}
