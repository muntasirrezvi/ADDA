// The small movements of the approved design: shine on gold buttons, the ripple where you tap,
// cards popping in one after another, shimmering headings and bobbing pictures.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'backdrop.dart';

/// False in tests and when the phone asks for no animations.
bool moving(BuildContext context) => !Fx.still && MediaQuery.maybeDisableAnimationsOf(context) != true;

/// A light that sweeps across a gold button every 3 seconds, with a soft breathing glow.
class Shine extends StatefulWidget {
  const Shine({super.key, required this.child, this.radius = 999});
  final Widget child;
  final double radius;
  @override
  State<Shine> createState() => _ShineState();
}

class _ShineState extends State<Shine> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 3), animationBehavior: AnimationBehavior.preserve);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!moving(context)) return widget.child;
    if (!_c.isAnimating) _c.repeat();
    return RepaintBoundary(child: CustomPaint(foregroundPainter: _SweepPainter(_c, widget.radius), child: widget.child));
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t, this.radius) : super(repaint: t);
  final Animation<double> t;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    // crosses during the first 60% of the cycle, then rests, as in the design
    if (t.value >= .6) return;
    final x = -.6 * size.width + 1.9 * size.width * Curves.easeInOut.transform(t.value / .6);
    final band = Rect.fromLTWH(x, 0, size.width * .4, size.height);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(math.min(radius, size.height / 2))));
    canvas.drawRect(band, Paint()..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0x88FFFFFF), Color(0x00FFFFFF)]).createShader(band));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.radius != radius;
}

/// A circle of light growing from the finger.
class Ripple extends StatefulWidget {
  const Ripple({super.key, required this.child});
  final Widget child;
  @override
  State<Ripple> createState() => _RippleState();
}

class _RippleState extends State<Ripple> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600), animationBehavior: AnimationBehavior.preserve, value: 1);
  Offset _at = Offset.zero;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          if (!moving(context)) return;
          _at = e.localPosition;
          _c.forward(from: 0);
        },
        child: CustomPaint(foregroundPainter: _RipplePainter(_c, () => _at), child: widget.child),
      );
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.t, this.at) : super(repaint: t);
  final Animation<double> t;
  final Offset Function() at;

  @override
  void paint(Canvas canvas, Size size) {
    // nothing on whole-page targets, and nothing once it has faded
    if (t.value >= 1 || size.width > 500) return;
    final v = Curves.easeOut.transform(t.value);
    final r = math.max(1.0, math.max(size.width, size.height) * v);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)));
    canvas.drawCircle(at(), r, Paint()..shader = RadialGradient(colors: [Color.fromRGBO(255, 255, 255, .4 * (1 - v)), const Color(0x00FFFFFF)], stops: const [0, .7]).createShader(Rect.fromCircle(center: at(), radius: r)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RipplePainter old) => false;
}

/// Blocks of a page rise into place one after another, once, when the page opens.
class Stagger extends StatefulWidget {
  const Stagger({super.key, required this.builder});
  /// gets a wrapper to put around the block number [i]
  final Widget Function(BuildContext context, Widget Function(int i, Widget child) pop) builder;
  @override
  State<Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<Stagger> with SingleTickerProviderStateMixin {
  static const _steps = 12, _each = 45, _move = 550, _total = _steps * _each + _move;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _total), animationBehavior: AnimationBehavior.preserve);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (moving(context)) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _pop(int i, Widget child) {
    final from = math.min(i, _steps) * _each / _total;
    final a = CurvedAnimation(parent: _c, curve: Interval(from, math.min(1, from + _move / _total), curve: const Cubic(.2, 1.4, .4, 1)));
    return AnimatedBuilder(
      animation: _c,
      child: child,
      builder: (_, child) {
        final v = a.value;
        // the same widgets at the end as during the move, so nothing loses its state
        return Opacity(opacity: v.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: Transform.scale(scale: .94 + .06 * v, child: child)));
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _pop);
}

/// A light running along a heading.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4), animationBehavior: AnimationBehavior.preserve);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const _colors = [Color(0xFFFFF4D1), Color(0xFFFFD98A), Colors.white, Color(0xFFE8C47C), Color(0xFFFFF4D1)];
  static const _stops = [.2, .35, .45, .55, .8];

  Widget _mask(double v, Widget child) => ShaderMask(
        shaderCallback: (r) => const LinearGradient(colors: _colors, stops: _stops, tileMode: TileMode.repeated)
            .createShader(Rect.fromLTWH(r.left - r.width * 2.5 * v, r.top, r.width * 2.5, r.height)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    if (!moving(context)) return _mask(0, widget.child);
    if (!_c.isAnimating) _c.repeat();
    return AnimatedBuilder(animation: _c, child: widget.child, builder: (_, child) => _mask(_c.value, child!));
  }
}

/// A picture that bobs and tilts a little. Still on the Low graphics setting.
class Bob extends StatefulWidget {
  const Bob({super.key, required this.child, this.phase = 0});
  final Widget child;
  final double phase;
  @override
  State<Bob> createState() => _BobState();
}

class _BobState extends State<Bob> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 3), animationBehavior: AnimationBehavior.preserve);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: Fx.pref,
        builder: (context, _, __) {
          if (!moving(context) || Fx.level == 'low') {
            _c.stop();
            return widget.child;
          }
          if (!_c.isAnimating) _c.repeat();
          return AnimatedBuilder(
            animation: _c,
            child: widget.child,
            builder: (_, child) {
              final v = (1 - math.cos((_c.value + widget.phase) * 2 * math.pi)) / 2;
              return Transform.translate(offset: Offset(0, -3 * v), child: Transform.rotate(angle: -.07 * v, child: Transform.scale(scale: 1 + .06 * v, child: child)));
            },
          );
        },
      );
}

/// One clock for all the slow glows, so a long list does not start a hundred of them.
/// It runs only while something is listening.
class GlowClock extends ChangeNotifier {
  GlowClock._();
  static final i = GlowClock._();
  Ticker? _ticker;
  Duration _now = Duration.zero;
  int _users = 0;

  /// seconds since it started
  double get t => _now.inMicroseconds / 1e6;

  /// 0 → 1 → 0 once every [seconds]
  double wave(double seconds) => (1 - math.cos(t / seconds * 2 * math.pi)) / 2;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_users++ == 0) {
      _ticker ??= Ticker((d) {
        // 30 pictures a second is plenty for a slow glow
        if ((d - _now).inMilliseconds.abs() < 32) return;
        _now = d;
        notifyListeners();
      });
      _now = Duration.zero;
      _ticker!.start();
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (--_users == 0) _ticker?.stop();
  }
}

/// Glows follow the Graphics setting: none on Low, in tests or with animations off.
bool glowing(BuildContext context) => moving(context) && Fx.level != 'low';

/// A soft light breathing around a box: gold buttons and the chosen tab.
class Pulse extends StatelessWidget {
  const Pulse({super.key, required this.child, this.color = const Color(0xFFFFCF6B), this.radius = 999, this.seconds = 2.4, this.spread = 18});
  final Widget child;
  final Color color;
  final double radius, seconds, spread;
  @override
  Widget build(BuildContext context) {
    if (!glowing(context)) return child;
    return RepaintBoundary(child: CustomPaint(painter: _PulsePainter(color, radius, seconds, spread), child: child));
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.color, this.radius, this.seconds, this.spread) : super(repaint: GlowClock.i);
  final Color color;
  final double radius, seconds, spread;
  @override
  void paint(Canvas canvas, Size size) {
    final k = GlowClock.i.wave(seconds);
    final r = RRect.fromRectAndRadius((Offset.zero & size).shift(Offset(0, spread * .3)).deflate(4), Radius.circular(math.min(radius, size.height / 2)));
    canvas.drawRRect(r, Paint()
      ..color = color.withValues(alpha: .15 + .6 * k)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, spread * (.45 + .35 * k)));
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.color != color || old.radius != radius;
}

/// The coloured edge that slowly turns around a card.
class Rim extends StatelessWidget {
  const Rim({super.key, required this.child, this.radius = 22, this.seconds = 7});
  final Widget child;
  final double radius, seconds;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: Fx.pref,
        builder: (context, _, __) => CustomPaint(foregroundPainter: _RimPainter(radius, seconds, glowing(context)), child: child),
      );
}

class _RimPainter extends CustomPainter {
  _RimPainter(this.radius, this.seconds, this.turn) : super(repaint: turn ? GlowClock.i : null);
  final double radius, seconds;
  final bool turn;
  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(.75);
    final a = turn ? GlowClock.i.t / seconds * 2 * math.pi : 0.0;
    canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..shader = SweepGradient(
            colors: const [Color(0x99B27CFF), Color(0x88FF4F9A), Color(0xAAFFD98A), Color(0x883FC4FF), Color(0x99B27CFF)],
            transform: GradientRotation(a),
          ).createShader(box));
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.turn != turn || old.radius != radius;
}

/// The purple light that comes and goes around a photo.
class Halo extends StatelessWidget {
  const Halo({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!glowing(context)) return child;
    return CustomPaint(painter: _HaloPainter(), child: child);
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter() : super(repaint: GlowClock.i);
  @override
  void paint(Canvas canvas, Size size) {
    final k = GlowClock.i.wave(4);
    if (k < .02) return;
    canvas.drawCircle(size.center(Offset.zero), size.shortestSide / 2, Paint()
      ..color = const Color(0xFFB27CFF).withValues(alpha: .55 * k)
      ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 7));
  }

  @override
  bool shouldRepaint(_HaloPainter old) => false;
}

/// A line of text that runs from right to left, over and over.
class Marquee extends StatefulWidget {
  const Marquee(this.child, {super.key});
  final Widget child;
  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    while (mounted && !Fx.still && _scroll.hasClients && MediaQuery.maybeDisableAnimationsOf(context) != true) {
      _scroll.jumpTo(0);
      final far = _scroll.position.maxScrollExtent;
      if (far <= 0) return;
      // about the speed of the design
      await _scroll.animateTo(far, duration: Duration(milliseconds: (far * 22).round()), curve: Curves.linear);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          // the line starts off the right edge and leaves by the left one
          child: Padding(padding: EdgeInsets.symmetric(horizontal: moving(context) ? box.maxWidth : 0), child: widget.child),
        ),
      );
}
