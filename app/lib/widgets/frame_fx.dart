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

const double frameScale = 1.6;

/// how big the photo is inside the frame
double photoScale(String? frame) => frame != null && aiFrames.contains(frame) ? .8 : 1.0;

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
