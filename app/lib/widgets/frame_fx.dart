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
  'frame_phoenix_flame', 'frame_black_dragon', 'frame_galaxy_amethyst', 'frame_neon_pulse', 'frame_frost_sapphire',
  'frame_emerald_wreath', 'frame_rose_love', 'frame_arabian_gold',
  'frame_golden_wing', 'frame_rose_ring', 'frame_sapphire_crown', 'frame_gold_jewel', 'frame_plus_heart', 'frame_plus_leaf', 'frame_plus_ice',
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
  'frame_super_admin': .346, 'frame_official': .387, 'frame_high_roller': .403,
  'frame_superintendent': .534, 'frame_bd': .501, 'frame_moderator': .504,
  'frame_newbie': .719,
  'frame_diamond_wings': .871,
  'frame_stardust': .767,
};

/// frames whose art is much bigger than the photo get more room
const _bigFrames = {'frame_super_admin': 2.0, 'frame_official': 1.78, 'frame_high_roller': 1.71};
/// role frames (Superintendent, BD, Moderator) sit fully inside the avatar's own space, so the crown and the name
/// banner are never cut off by a seat, a list row or a card; the photo is fitted into the ring
const _insideFrames = {'frame_superintendent', 'frame_bd', 'frame_moderator', 'frame_newbie', 'frame_diamond_wings', 'frame_stardust'};
/// those frames fill the seat's own round box (the seat's ring is hidden under a frame), so no gap shows around them
const double _insideScale = 1.12;
/// photo size for those frames (share of the frame's width), measured so the round photo's edge lies under the ring
const _insidePhoto = {'frame_superintendent': .68, 'frame_bd': .62, 'frame_moderator': .64, 'frame_newbie': .74, 'frame_diamond_wings': .895, 'frame_stardust': .84};
/// frames that already move by themselves (animated pictures) — no extra flapping
const animatedFrames = {'frame_spring_bunnies', 'frame_sapphire_mosque', 'frame_pink_moon', 'frame_rich', 'frame_top1', 'frame_top2', 'frame_top3', 'frame_super_admin', 'frame_official', 'frame_high_roller', 'frame_superintendent', 'frame_bd', 'frame_moderator', 'frame_newbie', 'frame_diamond_wings', 'frame_stardust'};

/// Every frame picture, measured pixel by pixel (tool: media/frames/measure_frames.py):
/// (hole centre x, hole centre y, ring's inner radius, art's reach from the hole centre, height / width),
/// all as shares of the picture's width (y as share of its height). With these every frame is drawn the same
/// way: its art reaches exactly [frameOuter] × the avatar box (all frames equally big, nothing cut), the hole's
/// centre sits on the photo's centre and the photo fills the hole, its edge just under the ring.
const _geo = <String, (double, double, double, double, double)>{
  // measured from the SVGA art's first frame
  'frame_rich': (0.5010, 0.4940, 0.3438, 0.4235, 1.0000),
  'frame_spring_bunnies': (0.5050, 0.4750, 0.3100, 0.5000, 1.0000),
  'frame_sapphire_mosque': (0.5300, 0.4820, 0.3250, 0.4550, 1.0000),
  'frame_pink_moon': (0.5150, 0.5350, 0.2850, 0.5175, 1.0000),
  'frame_top1': (0.4895, 0.5105, 0.3150, 0.5080, 1.0000),
  'frame_top2': (0.4895, 0.5100, 0.3150, 0.5100, 1.0000),
  'frame_top3': (0.4895, 0.4959, 0.3150, 0.4959, 1.0000),
  'frame_gold_jewel': (0.4985, 0.5006, 0.3257, 0.5006, 1.0000),
  'frame_golden_wing': (0.4960, 0.5179, 0.2800, 0.4679, 1.0000),
  'frame_plus_heart': (0.4988, 0.4987, 0.2785, 0.4126, 1.0000),
  'frame_plus_ice': (0.4988, 0.4987, 0.2785, 0.4831, 1.0000),
  'frame_plus_leaf': (0.4988, 0.4987, 0.2785, 0.4262, 1.0000),
  'frame_rose_ring': (0.4854, 0.5127, 0.3180, 0.4785, 1.0000),
  'frame_sapphire_crown': (0.4973, 0.5274, 0.2627, 0.4941, 1.0000),
  'frame_phoenix_flame': (0.5025, 0.4965, 0.2591, 0.4965, 1.0000),
  'frame_black_dragon': (0.5015, 0.5013, 0.2800, 0.4763, 1.0000),
  'frame_galaxy_amethyst': (0.5010, 0.5006, 0.3000, 0.4944, 1.0000),
  'frame_neon_pulse': (0.5024, 0.5002, 0.3300, 0.4898, 1.0000),
  'frame_frost_sapphire': (0.5019, 0.5024, 0.2800, 0.4590, 1.0000),
  'frame_emerald_wreath': (0.5016, 0.5009, 0.3167, 0.4924, 1.0000),
  'frame_rose_love': (0.5025, 0.5019, 0.3200, 0.4909, 1.0000),
  'frame_arabian_gold': (0.5014, 0.5000, 0.2800, 0.4933, 1.0000),
  'frame_amethyst': (0.5032, 0.5009, 0.2883, 0.4856, 1.0000),
  'frame_angel': (0.5006, 0.5092, 0.2916, 0.4916, 1.0000),
  'frame_bd': (0.4998, 0.5302, 0.2917, 0.5106, 1.0000),
  'frame_diamond': (0.5018, 0.5039, 0.2835, 0.4863, 1.0000),
  'frame_diamond_wings': (0.4986, 0.4820, 0.4268, 0.5030, 1.0000),
  'frame_fire': (0.5020, 0.5098, 0.2812, 0.4903, 1.0000),
  'frame_galaxy': (0.5000, 0.5053, 0.2774, 0.5053, 1.0000),
  'frame_high_roller': (0.5028, 0.5036, 0.2095, 0.4947, 0.9975),
  'frame_ice': (0.5007, 0.5020, 0.2946, 0.4844, 1.0000),
  'frame_laurel': (0.4999, 0.5077, 0.2873, 0.4689, 1.0000),
  'frame_moderator': (0.4998, 0.5353, 0.3005, 0.5021, 1.0000),
  'frame_newbie': (0.4987, 0.4866, 0.3530, 0.5013, 1.0000),
  'frame_official': (0.4982, 0.5248, 0.2233, 0.4918, 0.9975),
  'frame_peacock': (0.5005, 0.4995, 0.2539, 0.4927, 1.0000),
  'frame_rose': (0.4998, 0.4999, 0.2639, 0.4826, 1.0000),
  'frame_rosequeen': (0.4981, 0.4994, 0.2498, 0.4643, 1.0000),
  'frame_royal': (0.4984, 0.4979, 0.2710, 0.4846, 1.0000),
  'frame_sakura': (0.5024, 0.5110, 0.2914, 0.4829, 1.0000),
  'frame_seraph': (0.5025, 0.5043, 0.3031, 0.4850, 1.0000),
  'frame_serpent': (0.5006, 0.4961, 0.2744, 0.4785, 1.0000),
  'frame_stardust': (0.5000, 0.5000, 0.3825, 0.4950, 1.0000),
  'frame_super_admin': (0.4994, 0.5097, 0.1833, 0.4891, 0.9975),
  'frame_superintendent': (0.4991, 0.5409, 0.3178, 0.5389, 1.0000),
  'pframe_amethyst_crown': (0.4862, 0.4907, 0.2464, 0.4956, 1.0000),
  'pframe_celestial': (0.4998, 0.5035, 0.2734, 0.4859, 1.0000),
  'pframe_dragon': (0.5071, 0.4524, 0.3328, 0.5301, 1.0000),
  'pframe_gold_flame': (0.4979, 0.4941, 0.3231, 0.4669, 1.0000),
  'pframe_imperial': (0.5004, 0.5005, 0.2991, 0.4829, 1.0000),
  'pframe_inferno': (0.5003, 0.5002, 0.2557, 0.4827, 1.0000),
};

/// how far every measured frame's art reaches, as a share of the avatar box (the same for all frames)
const double frameOuter = 1.12;

/// Where a measured frame picture goes on an avatar of [size], and how big the photo is. Null for frames
/// without measurements (they keep the old fitting).
({double left, double top, double width, double height, double photo})? frameFit(String frame, double size) {
  final g = _geo[frame];
  if (g == null) return null;
  final (cx, cy, r, half, hw) = g;
  final w = size * frameOuter / (2 * half);
  final h = w * hw;
  return (left: size / 2 - cx * w, top: size / 2 - cy * h, width: w, height: h, photo: 2 * r * w * 1.04);
}

double frameScaleFor(String? frame, {bool svga = false}) =>
    _geo.containsKey(frame) ? frameOuter : svga ? svgaFrameScale : _insideFrames.contains(frame) ? _insideScale : (_bigFrames[frame] ?? frameScale);

/// how big the photo is inside the frame: just filling the frame's hole
double photoScale(String? frame, {bool svga = false}) {
  if (frame == null) return 1.0;
  final g = _geo[frame];
  if (g != null) return 2 * g.$3 * frameOuter / (2 * g.$4) * 1.04;
  if (svga) return aiFrames.contains(frame) ? .8 : 1.0;
  final h = _hole[frame];
  if (h == null) return aiFrames.contains(frame) ? .8 * frameScale / 1.6 : 1.0;
  // a little bigger than the hole so no dark gap shows: the ring covers the photo's edge
  // role frames: the photo fills just the ring's hole (a hair bigger, so no gap shows under the ring)
  // role frames: the photo is as wide as the (oval) hole, its edge hidden under the gold ring, so no gap shows
  if (_insideFrames.contains(frame)) return (_insidePhoto[frame] ?? h * 1.06) * _insideScale;
  return (h * frameScaleFor(frame) * 1.15).clamp(.55, 1.0);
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
