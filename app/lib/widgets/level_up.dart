import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx;
import '../services/api.dart';
import 'common.dart';

/// "LEVEL UP" celebration: winged shield with a crown, the new level, what it gave you, and Collect.
/// The shield's colours and wings grow with the level (the badge tier of every 10 levels).
Future<void> showLevelUp(BuildContext context, int level) async {
  Map<String, dynamic>? reward;
  try {
    final r = Map<String, dynamic>.from(await App.i.rpc('level_rewards_info') as Map);
    for (final x in (r['rewards'] as List)) {
      if ((x['level'] as num).toInt() == level) reward = Map<String, dynamic>.from(x as Map);
    }
  } catch (_) {}
  if (!context.mounted) return;
  Sfx.play('win', always: true);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'level',
    barrierColor: Colors.black.withValues(alpha: .7),
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (ctx, _, __) => _LevelUp(level: level, reward: reward),
    transitionBuilder: (_, a, __, child) => Transform.scale(scale: .5 + .5 * Curves.easeOutBack.transform(a.value), child: Opacity(opacity: a.value.clamp(0, 1), child: child)),
  );
}

class _LevelUp extends StatefulWidget {
  const _LevelUp({required this.level, this.reward});
  final int level;
  final Map<String, dynamic>? reward;
  @override
  State<_LevelUp> createState() => _LevelUpState();
}

class _LevelUpState extends State<_LevelUp> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.of(context).size.width, 440.0);
    final cols = levelTierColors(widget.level);
    final r = widget.reward;
    final coins = (r?['coins'] as num?)?.toInt() ?? 0;
    final items = (r?['items'] as List?) ?? const [];
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: SizedBox(
          width: w,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final t = _c.value;
              return Container(
                padding: const EdgeInsets.fromLTRB(10, 24, 10, 24),
                decoration: const BoxDecoration(
                  gradient: RadialGradient(center: Alignment(0, -.3), radius: 1.1, colors: [Color(0xFF7A3AD0), Color(0xFF3A1580), Color(0xFF1A0A3A)]),
                ),
                child: Stack(alignment: Alignment.topCenter, children: [
                  Positioned.fill(child: CustomPaint(painter: _RaysConfetti(t))),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(
                      width: w,
                      height: w * .78,
                      child: CustomPaint(painter: _Shield(widget.level, cols, t)),
                    ),
                    if (coins > 0 || items.isNotEmpty || r?['theme'] != null) ...[
                      Container(height: 1, width: w * .55, color: const Color(0x88FFD36B)),
                      const SizedBox(height: 8),
                      Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 6, children: [
                        if (coins > 0) _reward(Icons.monetization_on, const Color(0xFFFFD54F), '+${compact(coins)}'),
                        if ((r?['vip'] as num? ?? 0) > 0) _reward(Icons.workspace_premium, const Color(0xFFFFB13D), 'SVIP ${r!['vip']} · ${r['vip_days']}d'),
                        for (final it in items) _reward(Icons.card_giftcard, const Color(0xFF7AD0FF), '${'${it[0]}'.replaceAll(RegExp(r'^(p?frame|ent)_'), '').replaceAll('_', ' ')} · ${it[1]}d'),
                        if (r?['theme'] != null) _reward(Icons.palette, const Color(0xFFFF9EC2), 'Theme ${r!['theme']}'),
                      ]),
                      const SizedBox(height: 8),
                      Container(height: 1, width: w * .55, color: const Color(0x88FFD36B)),
                    ] else
                      Text('You unlocked the Lv ${widget.level} badge', style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 18),
                    GestureDetector(
                      onTap: () {
                        Sfx.play('coin', always: true);
                        App.i.refreshWallet();
                        Navigator.pop(context);
                      },
                      child: Container(
                        width: w * .45,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF4FD8FF), Color(0xFF0A7AB0)]),
                          border: Border.all(color: const Color(0xFF0A3A6A), width: 2),
                          boxShadow: [BoxShadow(color: const Color(0xFF4FD8FF).withValues(alpha: .4 + .2 * math.sin(t * 12)), blurRadius: 16)],
                        ),
                        child: const Text('COLLECT', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1)),
                      ),
                    ),
                  ]),
                ]),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _reward(IconData i, Color c, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, color: c, size: 22),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
      ]);
}

class _RaysConfetti extends CustomPainter {
  _RaysConfetti(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height * .32);
    final ray = Paint()..color = Colors.white.withValues(alpha: .06);
    for (var i = 0; i < 16; i++) {
      final a = t * 2 * math.pi * .25 + i * math.pi / 8;
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - .08) * s.width, c.dy + math.sin(a - .08) * s.width)
        ..lineTo(c.dx + math.cos(a + .08) * s.width, c.dy + math.sin(a + .08) * s.width)
        ..close();
      canvas.drawPath(p, ray);
    }
    final colors = [const Color(0xFFFF5C8A), const Color(0xFFFFC94A), const Color(0xFF7AD0FF), const Color(0xFFB06AFF)];
    for (var i = 0; i < 40; i++) {
      final r = math.Random(i * 17);
      final x = r.nextDouble() * s.width;
      final y = ((r.nextDouble() + t * (.3 + .4 * r.nextDouble())) % 1) * s.height;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 10 * (r.nextBool() ? 1 : -1) + i);
      canvas.drawRect(const Rect.fromLTWH(-4, -1.5, 8, 3), Paint()..color = colors[i % 4].withValues(alpha: .8));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RaysConfetti old) => old.t != t;
}

class _Shield extends CustomPainter {
  _Shield(this.level, this.cols, this.t);
  final int level;
  final List<Color> cols;
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final cx = s.width / 2, sw = s.width * .42, top = s.height * .2;
    final flap = math.sin(t * 2 * math.pi * 3) * .04;
    // white outer wings, then gold inner wings
    for (final side in [-1.0, 1.0]) {
      for (var layer = 0; layer < 2; layer++) {
        final gold = layer == 1;
        final n = gold ? 4 : 5 + (level >= 30 ? 1 : 0);
        for (var i = 0; i < n; i++) {
          final len = s.width * (gold ? .2 : .36) * (1 - i * .1);
          final ang = (-.55 + i * .2 + flap) * (side);
          final base = Offset(cx + side * sw * (gold ? .42 : .48), top + s.height * (.18 + i * .05));
          final tip = base + Offset(math.cos(ang) * len * side, math.sin(ang.abs() * -1 + i * .25) * len * .5);
          final f = Path()
            ..moveTo(base.dx, base.dy - 10)
            ..quadraticBezierTo((base.dx + tip.dx) / 2, tip.dy - 18, tip.dx, tip.dy)
            ..quadraticBezierTo((base.dx + tip.dx) / 2, tip.dy + 14, base.dx, base.dy + 12)
            ..close();
          canvas.drawPath(f, Paint()
            ..shader = LinearGradient(colors: gold ? const [Color(0xFFFFF0B0), Color(0xFFD08A1A)] : const [Colors.white, Color(0xFFD8D8F0)]).createShader(f.getBounds()));
          canvas.drawPath(f, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = gold ? const Color(0xFF8A5A10) : const Color(0xFFB0B0D0));
        }
      }
    }
    // shield
    final sh = Path()
      ..moveTo(cx - sw / 2, top + s.height * .08)
      ..quadraticBezierTo(cx, top - s.height * .02, cx + sw / 2, top + s.height * .08)
      ..lineTo(cx + sw / 2, top + s.height * .42)
      ..quadraticBezierTo(cx + sw * .45, top + s.height * .62, cx, top + s.height * .74)
      ..quadraticBezierTo(cx - sw * .45, top + s.height * .62, cx - sw / 2, top + s.height * .42)
      ..close();
    canvas.drawPath(sh, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF0B0), Color(0xFFE0A030), Color(0xFF8A5A10)]).createShader(sh.getBounds()));
    final inner = sh.transform((Matrix4.identity()
          ..translate(cx, top + s.height * .36)
          ..scale(.88, .88)
          ..translate(-cx, -(top + s.height * .36)))
        .storage);
    canvas.drawPath(inner, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cols.length > 1 ? cols : [cols.first, cols.first]).createShader(inner.getBounds()));
    // diamond pattern
    canvas.save();
    canvas.clipPath(inner);
    final dp = Paint()..color = Colors.white.withValues(alpha: .07);
    for (var y = top - 40; y < top + s.height * .8; y += 22) {
      for (var x = cx - sw; x < cx + sw; x += 22) {
        if (((x + y) ~/ 22).isEven) canvas.drawPath(Path()..moveTo(x, y)..lineTo(x + 11, y + 11)..lineTo(x, y + 22)..lineTo(x - 11, y + 11)..close(), dp);
      }
    }
    canvas.restore();
    // crown
    final cw = sw * .5, ct = top - s.height * .17;
    final crown = Path()
      ..moveTo(cx - cw / 2, ct + cw * .42)
      ..lineTo(cx - cw / 2, ct + cw * .12)
      ..lineTo(cx - cw / 4, ct + cw * .28)
      ..lineTo(cx, ct)
      ..lineTo(cx + cw / 4, ct + cw * .28)
      ..lineTo(cx + cw / 2, ct + cw * .12)
      ..lineTo(cx + cw / 2, ct + cw * .42)
      ..close();
    canvas.drawPath(crown, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF0B0), Color(0xFFD08A1A)]).createShader(crown.getBounds()));
    for (final dx in [-cw / 2, -cw / 4, 0.0, cw / 4, cw / 2]) {
      canvas.drawCircle(Offset(cx + dx, ct + (dx == 0 ? 0 : (dx.abs() == cw / 2 ? cw * .12 : cw * .28))), cw * .06, Paint()..color = const Color(0xFFFFE08A));
    }
    // ribbon with LEVEL UP
    final ry = top + s.height * .2, rw = s.width * .62, rh = s.height * .13;
    final ribbon = Path()
      ..moveTo(cx - rw / 2, ry + rh * .2)
      ..quadraticBezierTo(cx, ry - rh * .35, cx + rw / 2, ry + rh * .2)
      ..lineTo(cx + rw / 2, ry + rh * 1.1)
      ..quadraticBezierTo(cx, ry + rh * .55, cx - rw / 2, ry + rh * 1.1)
      ..close();
    canvas.drawPath(ribbon, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFF4F8B), Color(0xFFB0124A)]).createShader(ribbon.getBounds()));
    canvas.drawPath(ribbon, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFFFD36B));
    _text(canvas, 'LEVEL UP', Offset(cx, ry + rh * .4), rh * .6, const Color(0xFFFFE08A), stroke: const Color(0xFF7A3A00));
    // the number
    _text(canvas, '$level', Offset(cx, top + s.height * .5), s.height * .2, Colors.white, stroke: const Color(0xFF8A5A10));
    // NEW RECORD seal
    final seal = Offset(cx + sw * .4, top + s.height * .56);
    canvas.drawCircle(seal, s.width * .075, Paint()..color = const Color(0xFF1AA0E0));
    canvas.drawCircle(seal, s.width * .075, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF8AE0FF));
    _text(canvas, 'NEW', seal.translate(0, -s.width * .02), s.width * .03, Colors.white);
    _text(canvas, 'RECORD', seal.translate(0, s.width * .02), s.width * .028, Colors.white);
  }

  void _text(Canvas c, String s, Offset center, double size, Color color, {Color? stroke}) {
    if (stroke != null) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * .12
          ..color = stroke)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
    }
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: color)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_Shield old) => old.t != t || old.level != level;
}
