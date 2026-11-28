import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show art;
import 'profile_screen.dart';

/// Full-screen room treasure showcase: five levels on the left, the current box on a glowing
/// launch pad, room progress, reset countdown, your reward and today's game ranking.
class RoomTreasure extends StatefulWidget {
  const RoomTreasure({super.key, required this.roomId, this.onChanged});
  final int roomId;
  final VoidCallback? onChanged;
  @override
  State<RoomTreasure> createState() => _RoomTreasureState();
}

class _RoomTreasureState extends State<RoomTreasure> with TickerProviderStateMixin {
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _rank = [];
  int _sel = 1;
  bool _picked = false;
  Timer? _tick, _poll;
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 6), animationBehavior: AnimationBehavior.preserve)..repeat();
  late final _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400), animationBehavior: AnimationBehavior.preserve)..repeat(reverse: true);
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200), animationBehavior: AnimationBehavior.preserve);
  int? _won;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    _spin.dispose();
    _float.dispose();
    _open.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_boxes', {'p_room': widget.roomId}) as Map);
      final t = Map<String, dynamic>.from(await App.i.rpc('room_top', {'p_room': widget.roomId, 'p_period': 'day'}) as Map);
      final rank = List<Map<String, dynamic>>.from(t['list'] as List).where((r) => (r['games'] as num) > 0).toList()
        ..sort((a, b) => (b['games'] as num).compareTo(a['games'] as num));
      if (!mounted) return;
      setState(() {
        _d = d;
        _rank = rank;
        if (!_picked) _sel = _focusLevel;
      });
    } catch (_) {}
  }

  List<Map> get _boxes => List<Map>.from(_d?['boxes'] as List? ?? const []);
  num get _total => (_d?['total'] as num?) ?? 0;
  num get _mine => (_d?['mine'] as num?) ?? 0;

  /// the box to show first: one ready to open, else the next one to unlock
  int get _focusLevel {
    final b = _boxes;
    final ready = b.where((x) => x['open'] == true && x['claimed'] == null).firstOrNull;
    if (ready != null && _mine > 0) return (ready['level'] as num).toInt();
    final next = b.where((x) => x['open'] != true).firstOrNull;
    return (next?['level'] as num?)?.toInt() ?? 5;
  }

  Duration get _untilReset {
    // boxes reset at midnight Bangladesh time (UTC+6)
    final now = DateTime.now().toUtc().add(const Duration(hours: 6));
    final next = DateTime.utc(now.year, now.month, now.day).add(const Duration(days: 1));
    return next.difference(now);
  }

  Future<void> _claim() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('room_box_claim', {'p_room': widget.roomId, 'p_level': _sel}) as Map);
      _won = (r['amount'] as num).toInt();
      _open.forward(from: 0);
      unawaited(Future.delayed(const Duration(milliseconds: 1500), () => App.i.coins.value = (r['coins'] as num).toInt()));
      await _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final box = _boxes.where((b) => b['level'] == _sel).firstOrNull;
    final need = (box?['need'] as num?) ?? 1;
    final open = box?['open'] == true;
    final claimed = box?['claimed'];
    final pct = ((box?['pct'] as num?) ?? 0.01).toDouble();
    final progress = (_total / need).clamp(0, 1).toDouble();
    final left = _untilReset;
    String two(int v) => v.toString().padLeft(2, '0');
    return Material(
      color: Colors.transparent,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: mq.size.height * .9,
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF071A24), Color(0xFF0B2B33), Color(0xFF061217)]),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: Color(0xFF2FD3C6), width: 1.5)),
          ),
          child: SafeArea(
            top: false,
            child: _d == null
                ? const Center(child: CircularProgressIndicator(color: C.gold))
                : Column(children: [
                    // header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 6, 0),
                      child: Row(children: [
                        Text('Room Treasure', style: serif(22, color: const Color(0xFFBFFBF3))),
                        const Spacer(),
                        IconButton(onPressed: () => _help(context), icon: const Icon(Icons.help_outline, color: Color(0xFF2FD3C6))),
                        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white70)),
                      ]),
                    ),
                    Expanded(
                      flex: 11,
                      child: Row(children: [
                        // level column
                        SizedBox(
                          width: 78,
                          child: ListView(padding: const EdgeInsets.only(left: 8, top: 6), children: [
                            for (final b in _boxes.reversed) _levelTile(b),
                          ]),
                        ),
                        // stage
                        Expanded(
                          child: Stack(alignment: Alignment.center, children: [
                            Positioned.fill(child: AnimatedBuilder(animation: _spin, builder: (_, __) => CustomPaint(painter: _Pad(_spin.value, open, claimed != null)))),
                            AnimatedBuilder(
                              animation: Listenable.merge([_float, _open]),
                              builder: (_, __) {
                                final o = _open.value;
                                final shake = o > 0 && o < .45 ? math.sin(o * 90) * 6 * (1 - o / .45) : 0.0;
                                final lift = o > .45 ? -40 * Curves.easeOut.transform(((o - .45) / .55).clamp(0, 1)) : 0.0;
                                return Transform.translate(
                                  offset: Offset(shake, -10 + 10 * math.sin(_float.value * math.pi) + lift - 30),
                                  child: Transform.scale(
                                    scale: 1 + (o > .45 ? .15 * math.sin(((o - .45) / .55) * math.pi) : 0),
                                    child: Opacity(opacity: open ? 1 : .55, child: art('chest_$_sel', size: math.min(170, mq.size.width * .42))),
                                  ),
                                );
                              },
                            ),
                            // burst of coins when opened
                            Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: _open, builder: (_, __) => CustomPaint(painter: _Burst(_open.value))))),
                            if (_won != null && _open.value > .5)
                              Positioned(
                                top: 20,
                                child: FadeTransition(
                                  opacity: CurvedAnimation(parent: _open, curve: const Interval(.5, .7)),
                                  child: Column(children: [
                                    const Text('YOU WON', style: TextStyle(letterSpacing: 4, fontWeight: FontWeight.w900, color: Color(0xFFFFE9A8))),
                                    CoinText('+${grouped(_won!)}', size: 26),
                                  ]),
                                ),
                              ),
                            if (!open)
                              const Positioned(top: 30, child: Icon(Icons.lock, color: Colors.white54, size: 30)),
                            Positioned(
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(14)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Text('Reset countdown  ', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                  for (final (i, v) in [left.inHours, left.inMinutes % 60, left.inSeconds % 60].indexed) ...[
                                    if (i > 0) const Text(' : ', style: TextStyle(color: Colors.white70)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(color: const Color(0xFF0E3B44), borderRadius: BorderRadius.circular(5)),
                                      child: Text(two(v), style: const TextStyle(fontWeight: FontWeight.w900, fontFeatures: [])),
                                    ),
                                  ],
                                ]),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 12),
                      ]),
                    ),
                    // progress
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Column(children: [
                        Row(children: [
                          Text('LV.$_sel  ', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF2FD3C6))),
                          Expanded(
                            child: Stack(children: [
                              Container(height: 14, decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1C5C63)))),
                              FractionallySizedBox(
                                widthFactor: progress,
                                child: Container(
                                  height: 14,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xFF2FD3C6), Color(0xFFFFE08A)]),
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: [BoxShadow(color: const Color(0xFF2FD3C6).withValues(alpha: .5), blurRadius: 8)],
                                  ),
                                ),
                              ),
                            ]),
                          ),
                          Text('  ${(progress * 100).floor()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                        const SizedBox(height: 4),
                        Text('Room played ${compact(_total)} / ${compact(need)} today · you played ${compact(_mine)}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                      ]),
                    ),
                    // reward panel
                    _panel('Reward', Row(children: [
                      _rewardCard(
                        top: '${(pct * 100).toStringAsFixed(pct < 0.01 ? 1 : 0)}% of your play',
                        child: art('chest_$_sel', size: 46),
                        bottom: _mine > 0 ? '≈ ${compact(_mine * pct * .5)}–${compact(_mine * pct * 1.5)}' : 'Play to earn',
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: claimed != null
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.check_circle, color: C.emerald, size: 30),
                                Text('Opened · +${grouped((claimed as num).toInt())}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.emerald)),
                              ])
                            : !open
                                ? Text('Unlocks when the room plays ${compact(need)} coins of games today. Every bet in this room counts!',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12.5))
                                : _mine <= 0
                                    ? const Text('This box is open! Play any game in this room to get your share.', style: TextStyle(color: Color(0xFFFFE08A), fontSize: 12.5))
                                    : SizedBox(
                                        height: 46,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: const LinearGradient(colors: [Color(0xFFFFF1B8), Color(0xFFF2B83A)]),
                                            borderRadius: BorderRadius.circular(24),
                                            boxShadow: [BoxShadow(color: const Color(0xFFF2B83A).withValues(alpha: .5), blurRadius: 14)],
                                          ),
                                          child: TextButton(
                                            onPressed: _busy ? null : _claim,
                                            child: Text(_busy ? 'Opening…' : 'OPEN BOX', style: const TextStyle(color: Color(0xFF4A2A06), fontWeight: FontWeight.w900, letterSpacing: 2)),
                                          ),
                                        ),
                                      ),
                      ),
                    ])),
                    // ranking
                    Expanded(
                      flex: 6,
                      child: _panel(
                        'Ranking',
                        _rank.isEmpty
                            ? const Center(child: Text('No games played here today yet', style: TextStyle(color: Colors.white54)))
                            : ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: _rank.length,
                                itemBuilder: (_, i) {
                                  final r = _rank[i];
                                  return ListTile(
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                    leading: SizedBox(
                                      width: 70,
                                      child: Row(children: [
                                        SizedBox(width: 22, child: Text('${i + 1}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: i < 3 ? const Color(0xFFFFE08A) : Colors.white54))),
                                        const SizedBox(width: 6),
                                        Avatar(profile: r, size: 36),
                                      ]),
                                    ),
                                    title: Text('${r['username']}', overflow: TextOverflow.ellipsis),
                                    trailing: CoinText(compact(r['games'] as num), size: 13),
                                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: r['user_id'] as String))),
                                  );
                                },
                              ),
                        expand: true,
                      ),
                    ),
                  ]),
          ),
        ),
      ),
    );
  }

  Widget _levelTile(Map b) {
    final lv = (b['level'] as num).toInt();
    final sel = lv == _sel;
    final ready = b['open'] == true && b['claimed'] == null && _mine > 0;
    return GestureDetector(
      onTap: () => setState(() {
        _sel = lv;
        _picked = true;
        _won = null;
        _open.reset();
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
        decoration: BoxDecoration(
          color: sel ? const Color(0xFF12474F) : Colors.black26,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel ? const Color(0xFF2FD3C6) : Colors.white10, width: sel ? 1.6 : 1),
        ),
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Opacity(opacity: b['open'] == true ? 1 : .45, child: art('chest_$lv', size: 46)),
            if (b['claimed'] != null) const Positioned(right: -4, top: -4, child: Icon(Icons.check_circle, color: C.emerald, size: 16)),
            if (ready) const Positioned(right: -4, top: -4, child: CircleAvatar(radius: 6, backgroundColor: C.ruby)),
          ]),
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: b['open'] == true ? const Color(0xFF1E8C6E) : const Color(0xFF8F6A1E), borderRadius: BorderRadius.circular(6)),
            child: Text('LV.$lv', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
          ),
        ]),
      ),
    );
  }

  Widget _rewardCard({required String top, required Widget child, required String bottom}) => Container(
        width: 112,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF8F6A1E), Color(0xFF3A2A0A)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFFE08A)),
        ),
        child: Column(children: [
          FittedBox(child: Text(top, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFFFE9A8)))),
          const SizedBox(height: 2),
          child,
          const SizedBox(height: 2),
          FittedBox(child: Text(bottom, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
        ]),
      );

  Widget _panel(String title, Widget child, {bool expand = false}) => Container(
        margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        decoration: BoxDecoration(
          color: const Color(0xFF0C3239).withValues(alpha: .8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1F7A80)),
        ),
        child: Column(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, children: [
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFF145A62),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ),
          if (expand) Expanded(child: child) else child,
        ]),
      );

  void _help(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('How room treasure works', style: serif(20)),
          content: const Text(
              'Every coin bet on any game while you are in this room fills the room\'s treasure. There are 5 boxes; each opens when the room reaches its target today.\n\n'
              'Everyone who played in this room today can open each open box once. Your reward is a share of what you played — bigger boxes give a bigger share.\n\n'
              'Boxes reset every night at 12:00 AM.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it', style: TextStyle(color: C.gold)))],
        ),
      );
}

/// Glowing launch pad with turning rings and light beams.
class _Pad extends CustomPainter {
  _Pad(this.t, this.open, this.done);
  final double t;
  final bool open, done;
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height * .72);
    final w = math.min(s.width * .9, 320.0);
    final teal = open ? const Color(0xFF2FD3C6) : const Color(0xFF3A5A60);
    final gold = const Color(0xFFFFD36B);
    // light column
    final beam = Rect.fromCenter(center: c.translate(0, -s.height * .3), width: w * .55, height: s.height * .6);
    canvas.drawRect(beam, Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [teal.withValues(alpha: open ? .35 : .12), teal.withValues(alpha: 0)]).createShader(beam));
    // base glow
    final base = Rect.fromCenter(center: c, width: w, height: w * .32);
    canvas.drawOval(base.inflate(14), Paint()..shader = RadialGradient(colors: [(open ? gold : teal).withValues(alpha: .55), Colors.transparent]).createShader(base.inflate(14)));
    canvas.drawOval(base, Paint()..color = const Color(0xFF0A2228));
    for (var i = 0; i < 3; i++) {
      final r = base.deflate(i * w * .07);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == 0 ? 3 : 2
        ..shader = SweepGradient(
          transform: GradientRotation(t * 2 * math.pi * (i.isEven ? 1 : -1)),
          colors: [teal, teal.withValues(alpha: .1), gold.withValues(alpha: open ? .9 : .2), teal.withValues(alpha: .1), teal],
        ).createShader(r);
      canvas.drawOval(r, p);
    }
    // centre light disc
    final core = base.deflate(w * .24);
    canvas.drawOval(core, Paint()..shader = RadialGradient(colors: [(open ? const Color(0xFFFFF3C4) : teal).withValues(alpha: done ? .4 : .9), (open ? gold : teal).withValues(alpha: .0)]).createShader(core));
    // rising sparks
    if (open) {
      final rnd = math.Random(3);
      for (var i = 0; i < 18; i++) {
        final ph = (t * 1.5 + rnd.nextDouble()) % 1.0;
        final x = c.dx + (rnd.nextDouble() - .5) * w * .5;
        final y = c.dy - ph * s.height * .55;
        canvas.drawCircle(Offset(x, y), 1.5 + rnd.nextDouble() * 1.8, Paint()..color = gold.withValues(alpha: (1 - ph) * .8));
      }
    }
  }

  @override
  bool shouldRepaint(_Pad o) => o.t != t || o.open != open || o.done != done;
}

/// Coins and sparkles exploding out of the box.
class _Burst extends CustomPainter {
  _Burst(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size s) {
    if (v < .45 || v >= 1) return;
    final p = ((v - .45) / .55).clamp(0.0, 1.0);
    final c = Offset(s.width / 2, s.height * .5);
    final rnd = math.Random(11);
    // flash
    canvas.drawCircle(c, 40 + 160 * p, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFF3C4).withValues(alpha: (1 - p) * .8), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: 40 + 160 * p)));
    for (var i = 0; i < 40; i++) {
      final a = rnd.nextDouble() * 2 * math.pi;
      final sp = 120 + rnd.nextDouble() * 200;
      final pos = c + Offset(math.cos(a) * sp * p, math.sin(a) * sp * p + 260 * p * p - 60 * p);
      final r = 4.0 + rnd.nextDouble() * 5;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.scale(math.cos(p * 12 + i).abs() * .8 + .2, 1);
      canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFF2B83A).withValues(alpha: 1 - p * .6));
      canvas.drawCircle(Offset.zero, r * .6, Paint()..color = const Color(0xFFFFE9A8).withValues(alpha: 1 - p * .6));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Burst o) => o.v != v;
}
