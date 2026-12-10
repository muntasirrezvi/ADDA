import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/relation_fx.dart';
import 'profile_screen.dart';

/// Colours of the CP level hearts, Lv 1 to Lv 5.
const _cpColors = [
  [Color(0xFFFFB3CF), Color(0xFFFF4F8B), Color(0xFFC2185B)],
  [Color(0xFFE6B3FF), Color(0xFFB04FFF), Color(0xFF6A1AB0)],
  [Color(0xFFB3E0FF), Color(0xFF4FA8FF), Color(0xFF1A4AB0)],
  [Color(0xFFFFE6A0), Color(0xFFFFB13D), Color(0xFFB0600A)],
  [Color(0xFFFFB3B3), Color(0xFFFF3D3D), Color(0xFF8A0A1A)],
];

/// The CP heart badge of a level: a jewel heart in a gold rim; wings from Lv 2, a crown at Lv 5.
class CpLevelHeart extends StatefulWidget {
  const CpLevelHeart({super.key, required this.level, this.size = 44, this.beat = true, this.locked = false});
  final int level;
  final double size;
  final bool beat, locked;
  @override
  State<CpLevelHeart> createState() => _CpLevelHeartState();
}

class _CpLevelHeartState extends State<CpLevelHeart> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  @override
  void initState() {
    super.initState();
    if (widget.beat && !widget.locked) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: widget.locked ? .45 : 1,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final t = _c.value;
            final b = t < .15 ? math.sin(t / .15 * math.pi) : (t > .25 && t < .4 ? .6 * math.sin((t - .25) / .15 * math.pi) : 0.0);
            return CustomPaint(size: Size(widget.size * 1.5, widget.size), painter: _HeartPainter(widget.level.clamp(1, 5), b));
          },
        ),
      );
}

Path _heart(Offset c, double w) {
  final h = w * .9;
  final p = Path()..moveTo(c.dx, c.dy + h * .45);
  p.cubicTo(c.dx - w * .62, c.dy + h * .02, c.dx - w * .48, c.dy - h * .55, c.dx, c.dy - h * .22);
  p.cubicTo(c.dx + w * .48, c.dy - h * .55, c.dx + w * .62, c.dy + h * .02, c.dx, c.dy + h * .45);
  return p..close();
}

class _HeartPainter extends CustomPainter {
  _HeartPainter(this.level, this.beat);
  final int level;
  final double beat;
  @override
  void paint(Canvas canvas, Size size) {
    final col = _cpColors[level - 1];
    final c = size.center(Offset.zero).translate(0, size.height * .04);
    final w = size.height * (.86 + .08 * beat);
    // wings from Lv 2
    if (level >= 2) {
      for (final side in [-1.0, 1.0]) {
        for (var i = 0; i < (level >= 4 ? 4 : 3); i++) {
          final f = Path();
          final base = Offset(c.dx + side * w * .3, c.dy - w * .08 + i * w * .1);
          f.moveTo(base.dx, base.dy);
          f.quadraticBezierTo(base.dx + side * w * (.42 - i * .06), base.dy - w * (.34 - i * .1), base.dx + side * w * (.56 - i * .1), base.dy - w * (.06 - i * .05));
          f.quadraticBezierTo(base.dx + side * w * .25, base.dy + w * .06, base.dx, base.dy + w * .08);
          canvas.drawPath(f, Paint()..shader = LinearGradient(colors: [Colors.white, col[0]]).createShader(f.getBounds()));
        }
      }
    }
    canvas.drawPath(_heart(c, w * 1.02), Paint()
      ..color = col[1].withValues(alpha: .5 + .3 * beat)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .1));
    // gold rim then the jewel
    final rim = _heart(c, w * .84);
    canvas.drawPath(rim, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF3C4), Color(0xFFFFC94A), Color(0xFFB07A12)]).createShader(rim.getBounds()));
    final heart = _heart(c, w * .7);
    canvas.drawPath(heart, Paint()..shader = RadialGradient(center: const Alignment(-.3, -.4), colors: col, stops: const [0, .55, 1]).createShader(heart.getBounds()));
    canvas.drawOval(Rect.fromCenter(center: c.translate(-w * .12, -w * .13), width: w * .14, height: w * .09), Paint()..color = Colors.white.withValues(alpha: .75));
    // a small crown at Lv 5
    if (level >= 5) {
      final cw = w * .34, top = c.dy - w * .52;
      final cr = Path()
        ..moveTo(c.dx - cw / 2, top + cw * .45)
        ..lineTo(c.dx - cw / 2, top + cw * .1)
        ..lineTo(c.dx - cw / 4, top + cw * .3)
        ..lineTo(c.dx, top)
        ..lineTo(c.dx + cw / 4, top + cw * .3)
        ..lineTo(c.dx + cw / 2, top + cw * .1)
        ..lineTo(c.dx + cw / 2, top + cw * .45)
        ..close();
      canvas.drawPath(cr, Paint()..color = const Color(0xFFFFC94A));
    }
    // level number
    final tp = TextPainter(
      text: TextSpan(text: '$level', style: TextStyle(fontSize: w * .26, fontWeight: FontWeight.w900, color: Colors.white, shadows: const [Shadow(color: Colors.black54, blurRadius: 3)])),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2 + w * .02));
  }

  @override
  bool shouldRepaint(_HeartPainter old) => old.beat != beat || old.level != level;
}

const _privileges = <List<(IconData, String)>>[
  [(Icons.favorite, 'Couple card with pink CP rings on both profiles'), (Icons.timer, '"Together N days" counter')],
  [(Icons.flight, 'Winged purple CP heart on both profiles'), (Icons.favorite, 'Everything from Lv 1')],
  [(Icons.diamond, 'Sapphire CP heart with bigger wings'), (Icons.favorite, 'Everything from Lv 2')],
  [(Icons.auto_awesome, 'Golden CP heart with four-feather wings'), (Icons.favorite, 'Everything from Lv 3')],
  [(Icons.workspace_premium, 'Ruby CP heart with a crown — the top couple badge'), (Icons.favorite, 'Everything from Lv 4')],
];

/// Couples (CP): the pair, their CP level heart, privileges of every level and the rules.
class CpScreen extends StatefulWidget {
  const CpScreen({super.key, this.userId});
  final String? userId;
  @override
  State<CpScreen> createState() => _CpScreenState();
}

class _CpScreenState extends State<CpScreen> {
  Map<String, dynamic>? _d;
  int _tab = 0;
  int _pick = 1;
  final _keys = [GlobalKey(), GlobalKey(), GlobalKey()];

  String get _uid => widget.userId ?? myId!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('cp_info', {'p_user': _uid}) as Map);
      await Profiles.load([_uid, if (r['partner'] != null) '${r['partner']}']);
      if (mounted) setState(() {
        _d = r;
        _pick = ((r['level'] as num?) ?? 1).toInt();
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  void _go(int i) {
    setState(() => _tab = i);
    final c = _keys[i].currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Couples (CP) / Heart'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Row(children: [
            for (final (i, t) in const ['CP', 'Privileges', 'Rules'].indexed)
              Expanded(
                child: InkWell(
                  onTap: () => _go(i),
                  child: Column(children: [
                    Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _tab == i ? Colors.white : C.mute)),
                    const SizedBox(height: 8),
                    Container(height: 3, width: 26, decoration: BoxDecoration(color: _tab == i ? const Color(0xFF3FD0C0) : Colors.transparent, borderRadius: BorderRadius.circular(2))),
                  ]),
                ),
              ),
          ]),
        ),
      ),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 40), children: [
              KeyedSubtree(key: _keys[0], child: _hero(d)),
              const SizedBox(height: 22),
              KeyedSubtree(key: _keys[1], child: Text('Privileges', style: serif(22))),
              const SizedBox(height: 10),
              _privilegesCard(d),
              const SizedBox(height: 22),
              KeyedSubtree(key: _keys[2], child: Text('Rules', style: serif(22))),
              const SizedBox(height: 10),
              _rules(d),
            ]),
    );
  }

  Widget _hero(Map<String, dynamic> d) {
    final me = Profiles.get(_uid);
    final has = d['has'] == true;
    final partner = has ? Profiles.get('${d['partner']}') : null;
    final lv = ((d['level'] as num?) ?? 1).toInt();
    final pts = ((d['points'] as num?) ?? 0).toInt();
    final next = (d['next_at'] as num?)?.toInt();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF5A0E1E), Color(0xFF2A0A14), Color(0xFF3A1020)]),
        border: Border.all(color: const Color(0x55FF7AA0)),
      ),
      child: Stack(children: [
        const Positioned.fill(child: IgnorePointer(child: _FloatingHearts())),
        Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _side(me)),
            Padding(padding: const EdgeInsets.only(top: 22), child: CpLevelHeart(level: has ? lv : 1, size: 48, locked: !has)),
            Expanded(
              child: partner != null
                  ? GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: '${d['partner']}'))),
                      child: _side(partner),
                    )
                  : Column(children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1E3A4A)),
                        child: const Icon(Icons.add, size: 40, color: Color(0xFF3FD0C0)),
                      ),
                      const SizedBox(height: 10),
                      if (_uid == myId)
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0E6A6A)),
                          onPressed: () => toast(context, 'Open the profile of the person you love and tap "Be my CP" 💞'),
                          child: const Text('Invite'),
                        ),
                    ]),
            ),
          ]),
          const SizedBox(height: 14),
          if (!has)
            Text(_uid == myId ? "You don't have CP yet" : 'No CP yet', style: const TextStyle(fontSize: 15))
          else ...[
            Text('Together ${d['days']} days · CP Lv $lv', style: const TextStyle(fontWeight: FontWeight.w800, color: cpRose)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: next == null ? 1 : (pts / next).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(cpPink),
              ),
            ),
            const SizedBox(height: 4),
            Text(next == null ? 'Top CP level · ${grouped(pts)} CP points' : '${grouped(pts)} / ${grouped(next)} CP points to Lv ${lv + 1}',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ]),
      ]),
    );
  }

  Widget _side(Map<String, dynamic>? p) => Column(children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: Avatar(profile: p, size: 90, decor: false),
        ),
        const SizedBox(height: 8),
        Text('${p?['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        if (vipLevelOf(p) > 0) Padding(padding: const EdgeInsets.only(top: 3), child: VipBadge(p)),
      ]);

  Widget _privilegesCard(Map<String, dynamic> d) {
    final lv = d['has'] == true ? ((d['level'] as num?) ?? 1).toInt() : 0;
    final steps = (d['levels'] as List?) ?? const [];
    return Container(
      decoration: BoxDecoration(color: const Color(0xFF1E2A3A), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white10)),
      child: Column(children: [
        const SizedBox(height: 12),
        Row(children: [
          for (var l = 1; l <= 5; l++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _pick = l),
                child: Column(children: [
                  CpLevelHeart(level: l, size: 34, beat: l == _pick, locked: lv < l),
                  const SizedBox(height: 6),
                  Text('LV.$l', style: TextStyle(fontSize: 16, color: l == _pick ? const Color(0xFF3FD0C0) : Colors.white70)),
                  const SizedBox(height: 6),
                  Container(height: 3, width: 40, color: l == _pick ? const Color(0xFF3FD0C0) : Colors.transparent),
                ]),
              ),
            ),
        ]),
        const Divider(height: 1, color: Colors.white10),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_pick - 1 < steps.length ? 'Needs ${grouped((steps[_pick - 1] as num))} CP points' : '', style: const TextStyle(color: C.mute, fontSize: 12)),
            const SizedBox(height: 8),
            for (final (icon, text) in _privileges[_pick - 1])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(icon, size: 20, color: lv >= _pick ? cpPink : C.mute),
                  const SizedBox(width: 10),
                  Expanded(child: Text(text)),
                  if (lv >= _pick) const Icon(Icons.check_circle, size: 18, color: Color(0xFF3FD07A)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _rules(Map<String, dynamic> d) {
    final steps = ((d['levels'] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    Widget rule(String q, String a) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF1E2A3A), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(q, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(a, style: const TextStyle(color: Colors.white70, height: 1.4)),
          ]),
        );
    return Column(children: [
      rule('How to become CP?', 'Open the profile of the person you want and tap "Be my CP". When they accept, you are a couple. You can have one CP at a time.'),
      rule('How does the CP level go up?',
          'Every coin of gifts you two send each other after becoming CP is a CP point.\n${[for (var i = 0; i < steps.length; i++) 'Lv ${i + 1}: ${grouped(steps[i])} points'].join(' · ')}'),
      rule('How to end a CP?', 'On your profile, press and hold the couple card, then confirm. CP points start again from zero with a new CP.'),
    ]);
  }
}

class _FloatingHearts extends StatefulWidget {
  const _FloatingHearts();
  @override
  State<_FloatingHearts> createState() => _FloatingHeartsState();
}

class _FloatingHeartsState extends State<_FloatingHearts> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _HeartsPainter(_c.value)));
}

class _HeartsPainter extends CustomPainter {
  _HeartsPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    for (var i = 0; i < 14; i++) {
      final r = math.Random(i * 31);
      final x = r.nextDouble() * s.width;
      final y = ((r.nextDouble() - t * (.3 + .4 * r.nextDouble())) % 1) * s.height;
      final w = 8 + 10 * r.nextDouble();
      canvas.drawPath(_heart(Offset(x, y), w), Paint()..color = const Color(0xFFFF6A9A).withValues(alpha: .12 + .15 * r.nextDouble()));
    }
  }

  @override
  bool shouldRepaint(_HeartsPainter old) => old.t != t;
}
