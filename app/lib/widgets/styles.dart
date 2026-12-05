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

class _MicLook {
  const _MicLook(this.colors, this.icon, this.glow);
  final List<Color> colors;
  final IconData icon;
  final Color glow;
}

const _mics = <String, _MicLook>{
  'mic_phoenix': _MicLook([Color(0xFFFFE08A), Color(0xFFFF7A1A), Color(0xFFC2185B)], Icons.local_fire_department, Color(0xFFFF8A00)),
  'mic_crystal': _MicLook([Color(0xFFE0F7FF), Color(0xFF64C8FF), Color(0xFF3A6BFF)], Icons.ac_unit, Color(0xFF64C8FF)),
  'mic_rose': _MicLook([Color(0xFFFFB3C7), Color(0xFFE91E63), Color(0xFF8E0F3A)], Icons.local_florist, Color(0xFFFF4D8D)),
  'mic_galaxy': _MicLook([Color(0xFFB388FF), Color(0xFF536DFE), Color(0xFF00E5FF)], Icons.auto_awesome, Color(0xFF7C4DFF)),
  'mic_royal': _MicLook([Color(0xFFFFF3B0), Color(0xFFFFC83D), Color(0xFF9C6A00)], Icons.workspace_premium, Color(0xFFFFC83D)),
};

/// A turning, glowing ring with a little emblem under the photo of someone on the mic.
class MicSkin extends StatefulWidget {
  const MicSkin({super.key, required this.id, required this.size, required this.child});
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
    return SizedBox(
      width: s,
      height: s,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned(
          left: -s * .14,
          top: -s * .14,
          width: s * 1.28,
          height: s * 1.28,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => CustomPaint(painter: _MicRingPainter(look, _c.value)),
            ),
          ),
        ),
        widget.child,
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

class _MicRingPainter extends CustomPainter {
  _MicRingPainter(this.look, this.t);
  final _MicLook look;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 * .9;
    final glow = Paint()
      ..color = look.glow.withValues(alpha: .35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .09
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(c, r, glow);
    final ring = Paint()
      ..shader = SweepGradient(colors: [...look.colors, look.colors.first], transform: GradientRotation(t * math.pi * 2)).createShader(Rect.fromCircle(center: c, radius: r))
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .045;
    canvas.drawCircle(c, r, ring);
    // little gems going round
    final dot = Paint()..color = Colors.white;
    for (var i = 0; i < 6; i++) {
      final a = t * math.pi * 2 + i * math.pi / 3;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(p, size.width * (i.isEven ? .028 : .018), dot..color = (i.isEven ? Colors.white : look.colors[1]).withValues(alpha: .95));
    }
  }

  @override
  bool shouldRepaint(_MicRingPainter old) => old.t != t;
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
  if (mic != null) w = MicSkin(id: mic, size: size, child: w);
  final fl = activeDecor(p, 'float');
  if (fl != null) w = FloatFx(id: fl, size: size, child: w);
  return w;
}
