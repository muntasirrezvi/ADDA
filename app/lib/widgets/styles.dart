import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// Store styles drawn by the app (no files to download):
///  * mic skins — a decorated ring around a person on the mic
///  * chat bubbles — how your messages look in rooms
///  * floating — a little animation over your photo
///  * Unique ID — a pretty number shown instead of your ID

/// The ID people see: the rented Unique ID while it lasts, otherwise the normal ID.
int? shownId(Map<String, dynamic>? p) => activeFancyId(p) ?? (p?['public_id'] as num?)?.toInt();

int? activeFancyId(Map<String, dynamic>? p) {
  final id = (p?['fancy_id'] as num?)?.toInt();
  final until = DateTime.tryParse('${p?['fancy_until'] ?? ''}');
  if (id == null || until == null || until.isBefore(DateTime.now())) return null;
  return id;
}

/// "ID 12345", or a shiny badge for a Unique ID.
class IdLabel extends StatelessWidget {
  const IdLabel(this.profile, {super.key, this.size = 12, this.color = C.mute});
  final Map<String, dynamic>? profile;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final fancy = activeFancyId(profile);
    if (fancy == null) return Text('ID ${profile?['public_id'] ?? ''}', style: TextStyle(color: color, fontSize: size));
    return FancyIdBadge(fancy, size: size);
  }
}

class FancyIdBadge extends StatelessWidget {
  const FancyIdBadge(this.id, {super.key, this.size = 12});
  final int id;
  final double size;
  @override
  Widget build(BuildContext context) {
    final short = '$id'.length <= 3;
    final colors = short
        ? const [Color(0xFFFF4D8D), Color(0xFFB026FF)]
        : '$id'.length >= 7
            ? const [Color(0xFF29B6F6), Color(0xFF3949AB)]
            : const [Color(0xFFFFD36B), Color(0xFFC77A10)];
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * .55, vertical: size * .12),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(size),
        boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .5), blurRadius: 6)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.verified, size: size * 1.05, color: Colors.white),
        SizedBox(width: size * .25),
        Text('$id', style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w900, letterSpacing: .5)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- mic skins

enum _MicKind { flame, ice, rose, galaxy, royal }

class _MicLook {
  const _MicLook(this.colors, this.icon, this.glow, this.kind);
  final List<Color> colors;
  final IconData icon;
  final Color glow;
  final _MicKind kind;
}

const _mics = <String, _MicLook>{
  'mic_neon': _MicLook([Color(0xFF7CF9FF), Color(0xFFFF3DF2), Color(0xFF6A1BFF)], Icons.bolt, Color(0xFFFF3DF2), _MicKind.galaxy),
  'mic_emerald': _MicLook([Color(0xFFD6FFE8), Color(0xFF2EE68A), Color(0xFF0B6B45)], Icons.spa, Color(0xFF2EE68A), _MicKind.ice),
  'mic_phoenix': _MicLook([Color(0xFFFFE08A), Color(0xFFFF7A1A), Color(0xFFC2185B)], Icons.local_fire_department, Color(0xFFFF8A00), _MicKind.flame),
  'mic_crystal': _MicLook([Color(0xFFE0F7FF), Color(0xFF64C8FF), Color(0xFF3A6BFF)], Icons.ac_unit, Color(0xFF64C8FF), _MicKind.ice),
  'mic_rose': _MicLook([Color(0xFFFFB3C7), Color(0xFFE91E63), Color(0xFF8E0F3A)], Icons.local_florist, Color(0xFFFF4D8D), _MicKind.rose),
  'mic_galaxy': _MicLook([Color(0xFFB388FF), Color(0xFF536DFE), Color(0xFF00E5FF)], Icons.auto_awesome, Color(0xFF7C4DFF), _MicKind.galaxy),
  'mic_royal': _MicLook([Color(0xFFFFF3B0), Color(0xFFFFC83D), Color(0xFF9C6A00)], Icons.workspace_premium, Color(0xFFFFC83D), _MicKind.royal),
};

/// Each mic skin has its own animation around the photo of someone on the mic: flames, ice shards, roses,
/// orbiting planets or a royal crown ring, plus a little emblem under the photo.
class MicSkin extends StatefulWidget {
  const MicSkin({super.key, required this.id, required this.size, required this.child, this.ringScale = 1.0});
  /// the photo wears a frame: the mic ring is drawn around the frame (not under it), so there is no gap between them
  final double ringScale;
  final String id;
  final double size;
  final Widget child;
  @override
  State<MicSkin> createState() => _MicSkinState();
}

class _MicSkinState extends State<MicSkin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = _mics[widget.id];
    if (look == null) return widget.child;
    final s = widget.size;
    final ring = s * widget.ringScale;
    Widget layer(bool front) => Positioned(
          left: -(ring * 1.6 - s) / 2,
          top: -(ring * 1.6 - s) / 2,
          width: ring * 1.6,
          height: ring * 1.6,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _MicPainter(look, _c.value, front))),
            ),
          ),
        );
    return SizedBox(
      width: s,
      height: s,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        layer(false),
        widget.child,
        layer(true),
        Positioned(
          bottom: -s * .2,
          child: IgnorePointer(
            child: Container(
              padding: EdgeInsets.all(s * .045),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [look.colors.first, look.colors.last]),
                boxShadow: [BoxShadow(color: look.glow.withValues(alpha: .7), blurRadius: 6)],
              ),
              child: Icon(look.icon, size: s * .2, color: Colors.white),
            ),
          ),
        ),
      ]),
    );
  }
}

class _MicPainter extends CustomPainter {
  _MicPainter(this.look, this.t, this.front);
  final _MicLook look;
  final double t;
  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final w = size.width;
    final r = w * .36; // just outside the photo (photo radius = w * .3125)
    if (!front) {
      // soft aura + sound pulse behind the photo
      canvas.drawCircle(c, r, Paint()
        ..color = look.glow.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .07
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      final pulse = (t * 3) % 1;
      canvas.drawCircle(c, r + w * .12 * pulse, Paint()
        ..color = look.colors[1].withValues(alpha: .5 * (1 - pulse))
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .012);
      return;
    }
    switch (look.kind) {
      case _MicKind.flame:
        _flames(canvas, c, r, w);
      case _MicKind.ice:
        _ice(canvas, c, r, w);
      case _MicKind.rose:
        _roses(canvas, c, r, w);
      case _MicKind.galaxy:
        _galaxy(canvas, c, r, w);
      case _MicKind.royal:
        _royal(canvas, c, r, w);
    }
  }

  void _flames(Canvas canvas, Offset c, double r, double w) {
    for (var i = 0; i < 14; i++) {
      final a = i * math.pi * 2 / 14 + t * math.pi * 2 * .25;
      final flick = .7 + .3 * math.sin(t * math.pi * 2 * 6 + i * 1.7);
      final len = w * .13 * flick;
      final dir = Offset(math.cos(a), math.sin(a));
      final side = Offset(-dir.dy, dir.dx);
      final base = c + dir * (r - w * .01);
      final tip = c + dir * (r + len);
      final path = Path()
        ..moveTo(base.dx + side.dx * w * .035, base.dy + side.dy * w * .035)
        ..quadraticBezierTo(base.dx + dir.dx * len * .6 + side.dx * w * .03, base.dy + dir.dy * len * .6 + side.dy * w * .03, tip.dx, tip.dy)
        ..quadraticBezierTo(base.dx + dir.dx * len * .6 - side.dx * w * .03, base.dy + dir.dy * len * .6 - side.dy * w * .03,
            base.dx - side.dx * w * .035, base.dy - side.dy * w * .035)
        ..close();
      canvas.drawPath(path, Paint()
        ..shader = RadialGradient(colors: [look.colors[0], look.colors[1], look.colors[2].withValues(alpha: 0)], stops: const [0, .55, 1])
            .createShader(Rect.fromCircle(center: base, radius: len + w * .02)));
    }
    canvas.drawCircle(c, r, Paint()
      ..color = look.colors[0]
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .014);
    // embers rising
    for (var i = 0; i < 8; i++) {
      final k = (t * 2 + i / 8) % 1;
      final a = i * 2.4;
      final p = c + Offset(math.cos(a) * r * 1.05, -r * .2 - k * w * .35);
      canvas.drawCircle(p, w * .008 * (1 - k) + w * .003, Paint()..color = look.colors[1].withValues(alpha: 1 - k));
    }
  }

  void _ice(Canvas canvas, Offset c, double r, double w) {
    canvas.drawCircle(c, r, Paint()
      ..shader = SweepGradient(colors: [look.colors[0], look.colors[1], look.colors[0]], transform: GradientRotation(t * math.pi * 2)).createShader(Rect.fromCircle(center: c, radius: r))
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .018);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + t * math.pi * 2 * .1;
      final dir = Offset(math.cos(a), math.sin(a));
      final side = Offset(-dir.dy, dir.dx);
      final len = w * (i.isEven ? .14 : .09);
      final b = c + dir * r;
      final shard = Path()
        ..moveTo(b.dx + side.dx * w * .025, b.dy + side.dy * w * .025)
        ..lineTo(b.dx + dir.dx * len, b.dy + dir.dy * len)
        ..lineTo(b.dx - side.dx * w * .025, b.dy - side.dy * w * .025)
        ..lineTo(b.dx - dir.dx * w * .02, b.dy - dir.dy * w * .02)
        ..close();
      canvas.drawPath(shard, Paint()..shader = LinearGradient(colors: [Colors.white, look.colors[1], look.colors[2]]).createShader(shard.getBounds()));
      canvas.drawPath(shard, Paint()
        ..color = Colors.white.withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1);
    }
    // twinkles
    for (var i = 0; i < 6; i++) {
      final k = math.sin(((t * 2 + i / 6) % 1) * math.pi);
      final a = i * 1.05 + .4;
      final p = c + Offset(math.cos(a), math.sin(a)) * (r + w * .1);
      _star(canvas, p, w * .02 * k, Colors.white.withValues(alpha: k));
    }
  }

  void _roses(Canvas canvas, Offset c, double r, double w) {
    // green vine ring
    canvas.drawCircle(c, r, Paint()
      ..color = const Color(0xFF2E7D32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .012);
    for (var i = 0; i < 7; i++) {
      final a = i * math.pi * 2 / 7 + t * math.pi * 2 * .15;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      final rr = w * (i.isEven ? .055 : .045);
      // leaves
      final lp = Paint()..color = const Color(0xFF43A047);
      canvas.drawOval(Rect.fromCenter(center: p + Offset(math.cos(a + 1.2), math.sin(a + 1.2)) * rr * 1.1, width: rr * 1.3, height: rr * .7), lp);
      // layered rose
      for (var k = 0; k < 3; k++) {
        canvas.drawCircle(p, rr * (1 - k * .3), Paint()..color = Color.lerp(look.colors[2], look.colors[0], k / 2)!);
      }
      canvas.drawArc(Rect.fromCircle(center: p, radius: rr * .55), a, 3.6, false, Paint()
        ..color = look.colors[2]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
    }
    // falling petals
    for (var i = 0; i < 6; i++) {
      final k = (t * 1.5 + i / 6) % 1;
      final x = c.dx + math.sin(i * 2.1 + k * 6) * r * 1.1;
      final y = c.dy - r * 1.1 + k * r * 2.4;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(k * 6 + i);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * .03, height: w * .018), Paint()..color = look.colors[1].withValues(alpha: (1 - k) * .9));
      canvas.restore();
    }
  }

  void _galaxy(Canvas canvas, Offset c, double r, double w) {
    for (var o = 0; o < 3; o++) {
      final tilt = o * math.pi / 3 + t * math.pi * .2;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(tilt);
      final rect = Rect.fromCenter(center: Offset.zero, width: (r + w * .05) * 2, height: (r + w * .05) * .9);
      canvas.drawOval(rect, Paint()
        ..color = look.colors[o].withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
      final a = t * math.pi * 2 * (1 + o * .6) + o * 2;
      final p = Offset(math.cos(a) * rect.width / 2, math.sin(a) * rect.height / 2);
      canvas.drawCircle(p, w * .04, Paint()..color = look.colors[o].withValues(alpha: .35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(p, w * (.022 + o * .006), Paint()
        ..shader = RadialGradient(colors: [Colors.white, look.colors[o]], center: const Alignment(-.3, -.3)).createShader(Rect.fromCircle(center: p, radius: w * .03)));
      canvas.restore();
    }
    final rnd = math.Random(7);
    for (var i = 0; i < 16; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final d = r + rnd.nextDouble() * w * .14;
      final k = .5 + .5 * math.sin(t * math.pi * 2 * 3 + i);
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * d, w * .006, Paint()..color = Colors.white.withValues(alpha: k));
    }
  }

  void _royal(Canvas canvas, Offset c, double r, double w) {
    final gold = Paint()
      ..shader = SweepGradient(colors: [look.colors[0], look.colors[1], look.colors[2], look.colors[1], look.colors[0]], transform: GradientRotation(t * math.pi * 2))
          .createShader(Rect.fromCircle(center: c, radius: r + w * .1));
    canvas.drawCircle(c, r, Paint()
      ..shader = gold.shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .03);
    // crown spikes all around
    final pulse = 1 + .08 * math.sin(t * math.pi * 2 * 2);
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final dir = Offset(math.cos(a), math.sin(a));
      final side = Offset(-dir.dy, dir.dx);
      final b = c + dir * (r + w * .012);
      final len = w * (i.isEven ? .1 : .065) * pulse;
      final spike = Path()
        ..moveTo(b.dx + side.dx * w * .03, b.dy + side.dy * w * .03)
        ..lineTo(b.dx + dir.dx * len, b.dy + dir.dy * len)
        ..lineTo(b.dx - side.dx * w * .03, b.dy - side.dy * w * .03)
        ..close();
      canvas.drawPath(spike, gold);
      if (i.isEven) {
        final gem = b + dir * len;
        final colors = [const Color(0xFFE53935), const Color(0xFF1E88E5), const Color(0xFF43A047)];
        canvas.drawCircle(gem, w * .018, Paint()..color = colors[(i ~/ 2) % 3]);
        canvas.drawCircle(gem - Offset(w * .005, w * .005), w * .006, Paint()..color = Colors.white.withValues(alpha: .9));
      }
    }
    // a shine running around the ring
    final a = t * math.pi * 2;
    _star(canvas, c + Offset(math.cos(a), math.sin(a)) * r, w * .03, Colors.white);
  }

  void _star(Canvas canvas, Offset p, double r, Color color) {
    if (r <= 0) return;
    final path = Path()
      ..moveTo(p.dx, p.dy - r * 2)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + r * 2, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r * 2)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - r * 2, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r * 2)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MicPainter old) => old.t != t || old.front != front;
}

// ---------------------------------------------------------------- chat bubbles

class BubbleLook {
  const BubbleLook(this.colors, this.border, this.text, this.icon);
  final List<Color> colors;
  final Color border;
  final Color text;
  final String icon;
}

const bubbles = <String, BubbleLook>{
  'bubble_gold': BubbleLook([Color(0xFF5A3A08), Color(0xFF2A1A04)], Color(0xFFFFD36B), Color(0xFFFFF2C8), '✨'),
  'bubble_love': BubbleLook([Color(0xFFFF6FA5), Color(0xFFC2185B)], Color(0xFFFFC1D8), Colors.white, '💗'),
  'bubble_neon': BubbleLook([Color(0xFF1A0A3A), Color(0xFF0A0420)], Color(0xFF00E5FF), Color(0xFFB2F5FF), '⚡'),
  'bubble_ocean': BubbleLook([Color(0xFF1FA2FF), Color(0xFF12348F)], Color(0xFFA6E3FF), Colors.white, '🌊'),
  'bubble_king': BubbleLook([Color(0xFF7A1A1A), Color(0xFF3A0808)], Color(0xFFFFC83D), Color(0xFFFFE9B0), '👑'),
  // VIP 1 and above, when no bubble from the Store is worn
  'bubble_vip': BubbleLook([Color(0xFF4A1D86), Color(0xFF22103F)], Color(0xFFD1A3FF), Color(0xFFF3E8FF), ''),
};

/// The decorated box for a chat message (null = the normal look).
BoxDecoration? bubbleDecoration(String? id, {double radius = 14}) {
  final b = bubbles[id];
  if (b == null) return null;
  return BoxDecoration(
    gradient: LinearGradient(colors: b.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: b.border, width: 1.4),
    boxShadow: [BoxShadow(color: b.border.withValues(alpha: .35), blurRadius: 8)],
  );
}

/// A chat bubble in a store style, with its little emblem in the corner.
class StyledBubble extends StatelessWidget {
  const StyledBubble({super.key, required this.id, required this.child, this.padding = const EdgeInsets.fromLTRB(10, 7, 12, 7)});
  final String? id;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final b = bubbles[id];
    if (b == null) return child;
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        padding: padding,
        decoration: bubbleDecoration(id),
        child: DefaultTextStyle.merge(style: TextStyle(color: b.text), child: child),
      ),
      Positioned(right: -6, top: -8, child: Text(b.icon, style: const TextStyle(fontSize: 14))),
    ]);
  }
}

// ---------------------------------------------------------------- floating

class _FloatLook {
  const _FloatLook(this.glyphs, this.colors, {this.rise = true});
  final List<String> glyphs;
  final List<Color> colors;
  final bool rise;
}

const _floats = <String, _FloatLook>{
  'float_hearts': _FloatLook(['❤', '💗', '💖'], [Color(0xFFFF4D8D)]),
  'float_stars': _FloatLook(['✦', '★', '✧'], [Color(0xFFFFE08A), Color(0xFF8FD3FF)], rise: false),
  'float_petals': _FloatLook(['🌸', '🌹', '🌸'], [Color(0xFFFF8FB1)], rise: false),
  'float_bubbles': _FloatLook(['○', '◯', '○'], [Color(0xFF8FE3FF), Color(0xFFFFFFFF)]),
  'float_crown': _FloatLook(['👑', '✨', '👑'], [Color(0xFFFFC83D)]),
};

/// Little things drifting around a photo: hearts rise, stars and petals fall.
class FloatFx extends StatefulWidget {
  const FloatFx({super.key, required this.id, required this.size, required this.child});
  final String id;
  final double size;
  final Widget child;
  @override
  State<FloatFx> createState() => _FloatFxState();
}

class _FloatFxState extends State<FloatFx> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = _floats[widget.id];
    if (look == null) return widget.child;
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: widget.child),
        Positioned(
          left: -s * .35,
          top: -s * .45,
          width: s * 1.7,
          height: s * 1.7,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final w = s * 1.7;
                return Stack(children: [
                  for (var i = 0; i < 7; i++) _particle(look, i, w),
                ]);
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _particle(_FloatLook look, int i, double w) {
    final phase = (_c.value + i / 7) % 1.0;
    final x = (.12 + (i * 0.137) % .76) + math.sin((phase + i) * math.pi * 2) * .04;
    final y = look.rise ? 1 - phase : phase;
    final fade = math.sin(phase * math.pi);
    final size = w * (.08 + (i % 3) * .025);
    return Positioned(
      left: x * w - size / 2,
      top: y * w - size / 2,
      child: Opacity(
        opacity: fade.clamp(0.0, 1.0),
        child: Text(
          look.glyphs[i % look.glyphs.length],
          style: TextStyle(fontSize: size, color: look.colors[i % look.colors.length], shadows: [Shadow(color: look.colors.first.withValues(alpha: .7), blurRadius: 6)]),
        ),
      ),
    );
  }
}

/// A photo with whatever the person wears from the store: mic skin (when [onMic]) and floating.
Widget styledAvatar(Map<String, dynamic>? p, double size, Widget avatar, {bool onMic = false}) {
  var w = avatar;
  final mic = onMic ? activeDecor(p, 'mic') : null;
  if (mic != null) {
    final frame = activeDecor(p, 'frame');
    final ringScale = frame == null ? 1.0 : frameScaleFor(frame, svga: svgaFrames[frame] != null && size >= 40);
    w = MicSkin(id: mic, size: size, ringScale: ringScale, child: w);
  }
  final fl = activeDecor(p, 'float');
  if (fl != null) w = FloatFx(id: fl, size: size, child: w);
  return w;
}
