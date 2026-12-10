import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Avatar frames drawn by the art studio (realistic, painted). Every frame takes 1.6x the avatar's room; the
/// painted ones have a bigger ring, so the photo inside is drawn at 80% to fit their hole. They also get a moving
/// shine + a few twinkles on bigger avatars.
const aiFrames = {
  'frame_amethyst', 'frame_angel', 'frame_diamond', 'frame_fire', 'frame_galaxy', 'frame_ice', 'frame_laurel',
  'frame_royal', 'pframe_celestial', 'pframe_amethyst_crown',
  'pframe_dragon', 'pframe_imperial', 'pframe_inferno',
  'frame_rose', 'frame_sakura', 'frame_seraph', 'frame_serpent', 'frame_peacock', 'frame_rosequeen',
};

/// Picture frames now sit close around the photo: the whole thing takes 1.4x the avatar's room (was 1.6x),
/// so frames no longer spill over names and the seats next to them. Animated (SVGA) frames keep 1.6x.
const double frameScale = 1.4;
const double svgaFrameScale = 1.6;

/// size of each frame's empty middle, as a share of the picture's width (measured from the art),
/// so the photo is fitted to every frame's own hole instead of one size for all
const _hole = {
  'frame_amethyst': .54, 'frame_angel': .52, 'frame_diamond': .52, 'frame_fire': .52, 'frame_galaxy': .53, 'frame_ice': .52,
  'frame_laurel': .52, 'frame_peacock': .51, 'frame_rose': .53, 'frame_rosequeen': .50, 'frame_royal': .54, 'frame_sakura': .54,
  'frame_seraph': .52, 'frame_serpent': .54, 'pframe_amethyst_crown': .50, 'pframe_celestial': .51, 'pframe_dragon': .51,
  'pframe_gold_flame': .62, 'pframe_imperial': .52, 'pframe_inferno': .51,
};

double frameScaleFor(String? frame, {bool svga = false}) => svga ? svgaFrameScale : frameScale;

/// how big the photo is inside the frame: just filling the frame's hole
double photoScale(String? frame, {bool svga = false}) {
  if (frame == null) return 1.0;
  if (svga) return aiFrames.contains(frame) ? .8 : 1.0;
  final h = _hole[frame];
  if (h == null) return aiFrames.contains(frame) ? .8 * frameScale / 1.6 : 1.0;
  // a little bigger than the hole so no dark gap shows: the ring covers the photo's edge
  return (h * frameScale * 1.15).clamp(.55, 1.0);
}

/// A frame picture with a slow light sweep across it and small twinkling stars around the ring.
class ShinyFrame extends StatefulWidget {
  const ShinyFrame({super.key, required this.asset, this.animate = true});
  final String asset;
  final bool animate;
  @override
  State<ShinyFrame> createState() => _ShinyFrameState();
}

class _ShinyFrameState extends State<ShinyFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(widget.asset, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink());
    if (!widget.animate) return img;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        child: img,
        builder: (_, child) {
          final t = _c.value;
          // the sweep crosses in the first 40% of the loop, then rests
          final sweep = (t / .4).clamp(0.0, 1.0);
          return Stack(fit: StackFit.expand, children: [
            child!,
            if (t < .4)
              ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment(-1.6 + 3.2 * sweep, -1),
                  end: Alignment(-1.0 + 3.2 * sweep, 1),
                  colors: const [Color(0x00FFFFFF), Color(0x88FFFFFF), Color(0x00FFFFFF)],
                  stops: const [0, .5, 1],
                ).createShader(r),
                child: child,
              ),
            IgnorePointer(child: CustomPaint(painter: _Twinkles(t))),
          ]);
        },
      ),
    );
  }
}

class _Twinkles extends CustomPainter {
  _Twinkles(this.t);
  final double t;
  static const _spots = [(.18, .30, 0.0), (.82, .26, .33), (.76, .80, .66), (.22, .78, .5), (.50, .10, .15), (.50, .92, .82)];
  @override
  void paint(Canvas canvas, Size s) {
    for (final (x, y, ph) in _spots) {
      final k = math.sin(((t + ph) % 1) * math.pi * 2);
      if (k <= 0) continue;
      final c = Offset(x * s.width, y * s.height);
      final r = s.shortestSide * .035 * k;
      final p = Paint()..color = Colors.white.withValues(alpha: .9 * k);
      // four-point star
      final path = Path()
        ..moveTo(c.dx, c.dy - r * 2)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 2, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 2)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 2, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 2)
        ..close();
      canvas.drawPath(path, p);
      canvas.drawCircle(c, r * 1.4, Paint()..color = Colors.white.withValues(alpha: .25 * k)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    }
  }

  @override
  bool shouldRepaint(_Twinkles o) => o.t != t;
}


/// Painted frames come alive: the sides (wings, flames, leaves) spread and fold a little, like wings
/// flapping slowly, with a soft sway. One shared clock drives every frame on screen.
class FrameFlap extends StatefulWidget {
  const FrameFlap({super.key, required this.child});
  final Widget child;
  @override
  State<FrameFlap> createState() => _FrameFlapState();
}

class _FrameFlapState extends State<FrameFlap> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) {
            final t = _c.value * 2 * math.pi;
            // quick spread, slow fold: like a wing beat
            final flap = (math.sin(t) + .35 * math.sin(2 * t)) / 1.35;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..rotateZ(.018 * math.sin(t * .5))
                ..scale(1 + .045 * flap, 1 - .012 * flap),
              child: child,
            );
          },
          child: widget.child,
        ),
      );
}

// ---------------------------------------------------------------------------------------------- frame motion
// Every painted frame moves in its own way (Rezvi): wings flap like a real bird, snakes sway and turn their
// head, flowers drop petals, fire throws sparks, the galaxy turns, jewels twinkle. Wings and snake heads are
// cut out as separate pictures by media/ai-art/frame_layers.py (assets/store/layers/), the pivots below match it.

/// wing frames: (ring radius, height of the wing joint, how far the wings beat in degrees) — shares of the width
const _wingFrames = <String, (double, double, double)>{
  'frame_amethyst': (.37, .55, 7.0),
  'frame_seraph': (.425, .5, 9.0),
  'pframe_inferno': (.36, .45, 8.0),
  'frame_fire': (.375, .30, 6.0),
  'frame_laurel': (.325, .70, 4.0),
};

/// snake frames: (neck x, neck y) the head turns around
const _snakeFrames = <String, (double, double)>{
  'pframe_dragon': (.62, .26),
  'frame_serpent': (.55, .24),
};

/// flower frames: petal colours
const _petalFrames = <String, List<Color>>{
  'frame_sakura': [Color(0xFFFFC6DA), Color(0xFFFFA8C6), Color(0xFFFFE4EE)],
  'frame_rose': [Color(0xFFD7263D), Color(0xFFF48FB1), Color(0xFFB0102A)],
  'frame_rosequeen': [Color(0xFFC8102E), Color(0xFFE85A71)],
};

/// frames that throw sparks
const _emberFrames = {'frame_fire', 'pframe_inferno', 'pframe_gold_flame'};

/// frames that slowly turn round (they are round all the way)
const _spinFrames = {'frame_galaxy'};

/// frames that sway a little (the peacock fans its tail)
const _swayFrames = {'frame_peacock'};

Alignment _at(double x, double y) => Alignment(x * 2 - 1, y * 2 - 1);

/// A store frame that moves the way its picture asks for. [still] shows just the picture.
class FrameMotion extends StatefulWidget {
  const FrameMotion({super.key, required this.id, this.still = false});
  final String id;
  final bool still;
  @override
  State<FrameMotion> createState() => _FrameMotionState();
}

class _FrameMotionState extends State<FrameMotion> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _spinFrames.contains(widget.id) ? 60000 : _snakeFrames.containsKey(widget.id) ? 3600 : 2000),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.still) _c.repeat();
  }

  @override
  void didUpdateWidget(FrameMotion old) {
    super.didUpdateWidget(old);
    if (widget.still && _c.isAnimating) _c.stop();
    if (!widget.still && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _img(String path) => Image.asset(path, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const SizedBox.shrink());

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final full = _img('assets/store/$id.webp');
    if (widget.still) return full;
    final wing = _wingFrames[id];
    final snake = _snakeFrames[id];
    final petals = _petalFrames[id];
    final embers = _emberFrames.contains(id);
    final base = wing != null || snake != null ? _img('assets/store/layers/${id}_base.webp') : full;
    final l = wing != null ? _img('assets/store/layers/${id}_l.webp') : null;
    final r = wing != null ? _img('assets/store/layers/${id}_r.webp') : null;
    final head = snake != null ? _img('assets/store/layers/${id}_head.webp') : null;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          final tt = t * 2 * math.pi;
          Widget body;
          if (wing != null) {
            final (core, py, amp) = wing;
            // quick downstroke, slower lift: a real wing beat
            final flap = (math.sin(tt) + .35 * math.sin(2 * tt)) / 1.35;
            final a = amp * flap * math.pi / 180;
            body = Stack(fit: StackFit.expand, children: [
              Transform.rotate(angle: a, alignment: _at(.5 - core * .95, py), child: l),
              Transform.rotate(angle: -a, alignment: _at(.5 + core * .95, py), child: r),
              base,
            ]);
          } else if (snake != null) {
            final (nx, ny) = snake;
            // the body sways slowly, the head turns twice as often and a little later, like a snake looking round
            final sway = 5 * math.sin(tt) * math.pi / 180;
            final turn = 10 * math.sin(2 * tt - .9) * math.pi / 180;
            body = Transform.rotate(
              angle: sway,
              child: Stack(fit: StackFit.expand, children: [
                base,
                Transform.rotate(angle: turn, alignment: _at(nx, ny), child: head),
              ]),
            );
          } else if (_spinFrames.contains(id)) {
            body = Transform.rotate(angle: tt, child: base);
          } else if (_swayFrames.contains(id)) {
            body = Transform.rotate(angle: 3 * math.sin(tt) * math.pi / 180, child: Transform.scale(scale: 1 + .015 * math.sin(tt), child: base));
          } else {
            // jewels and flowers breathe very softly
            body = Transform.scale(scale: 1 + .012 * math.sin(tt), child: base);
          }
          return Stack(fit: StackFit.expand, children: [
            body,
            IgnorePointer(
              child: CustomPaint(
                painter: petals != null
                    ? _Petals(t, petals)
                    : embers
                        ? _Embers(t)
                        : _Twinkles(_spinFrames.contains(id) ? (t * 30) % 1 : t),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// petals falling off a flower frame, drifting and turning
class _Petals extends CustomPainter {
  _Petals(this.t, this.colors);
  final double t;
  final List<Color> colors;
  // (start angle round the ring, phase, size)
  static const _p = [(.2, 0.0, 1.0), (1.1, .25, .8), (2.3, .5, 1.1), (3.4, .15, .9), (4.4, .7, 1.0), (5.5, .4, .85), (0.6, .85, .7)];
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    for (var i = 0; i < _p.length; i++) {
      final (ang, ph, sz) = _p[i];
      final k = (t + ph) % 1; // 0 = leaves the ring, 1 = gone
      final x = w / 2 + math.cos(ang) * w * .40 + math.sin(k * math.pi * 2 + i) * w * .04;
      final y = w / 2 + math.sin(ang) * w * .40 + k * w * .16;
      final fade = k < .15 ? k / .15 : 1 - (k - .15) / .85;
      final p = Paint()..color = colors[i % colors.length].withValues(alpha: .9 * fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(k * math.pi * 2 * (i.isEven ? 1 : -1));
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * .045 * sz, height: w * .028 * sz), p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Petals o) => o.t != t;
}

/// sparks rising from a fire frame
class _Embers extends CustomPainter {
  _Embers(this.t);
  final double t;
  static const _e = [(.18, 0.0), (.30, .3), (.72, .15), (.84, .55), (.12, .7), (.88, .85), (.25, .45), (.78, .35)];
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    for (var i = 0; i < _e.length; i++) {
      final (x0, ph) = _e[i];
      final k = (t + ph) % 1;
      final x = x0 * w + math.sin(k * math.pi * 3 + i) * w * .025;
      final y = w * (.78 - k * .62);
      final a = (k < .2 ? k / .2 : 1 - (k - .2) / .8).clamp(0.0, 1.0);
      final r = w * .011 * (1 - k * .5);
      canvas.drawCircle(Offset(x, y), r * 2.4, Paint()..color = const Color(0xFFFF7A1A).withValues(alpha: .35 * a)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(Offset(x, y), r, Paint()..color = const Color(0xFFFFE08A).withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(_Embers o) => o.t != t;
}
