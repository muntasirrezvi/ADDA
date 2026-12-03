import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/gift_fx.dart' show RocketFlame;
import 'games_kit.dart' show Floaty, Sfx;

/// Room Rocket: every gift in the room fuels it. When the tank is full the rocket launches
/// and the coins inside are shared out — the biggest senders get the most.
class RoomRocketButton extends StatefulWidget {
  const RoomRocketButton({super.key, required this.roomId, required this.refresh});
  final int roomId;
  final Listenable refresh;
  @override
  State<RoomRocketButton> createState() => _RoomRocketButtonState();
}

class _RoomRocketButtonState extends State<RoomRocketButton> {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _load());
    widget.refresh.addListener(_soon);
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _load);
  }

  @override
  void dispose() {
    _t?.cancel();
    _debounce?.cancel();
    widget.refresh.removeListener(_soon);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_rocket', {'p_room': widget.roomId}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  double get _pct {
    final target = (_d?['target'] as num?)?.toDouble() ?? 0;
    if (target <= 0) return 0;
    return (((_d?['fuel'] as num?) ?? 0) / target).clamp(0, 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final lvl = (_d?['level'] as num?)?.toInt() ?? 1;
    final hot = _pct >= .8;
    final rocket = Image.asset('assets/gifts/galaxy_rocket.webp', width: 36, height: 36, errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 26)));
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => RocketSheet(roomId: widget.roomId, first: _d),
      ).then((_) => _load()),
      child: SizedBox(
        width: 58,
        height: 62,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          SizedBox(
            width: 52,
            height: 52,
            child: CircularProgressIndicator(value: _pct, strokeWidth: 3, backgroundColor: Colors.black38, color: hot ? const Color(0xFFFF6A2B) : const Color(0xFF6FD3FF)),
          ),
          hot ? Floaty(child: rocket) : rocket,
          Positioned(
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF6FD3FF))),
              child: Text('Lv$lvl ${(_pct * 100).floor()}%', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
            ),
          ),
        ]),
      ),
    );
  }
}

class RocketSheet extends StatefulWidget {
  const RocketSheet({super.key, required this.roomId, this.first});
  final int roomId;
  final Map<String, dynamic>? first;
  @override
  State<RocketSheet> createState() => _RocketSheetState();
}

class _RocketSheetState extends State<RocketSheet> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _d = widget.first;
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_rocket', {'p_room': widget.roomId}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = _d ?? const {};
    final lvl = (d['level'] as num?)?.toInt() ?? 1;
    final fuel = (d['fuel'] as num?) ?? 0;
    final target = (d['target'] as num?) ?? 1;
    final levels = List<num>.from(d['levels'] as List? ?? const []);
    final top = List<Map>.from(d['top'] as List? ?? const []);
    final last = d['last'] as Map?;
    final pct = (fuel / (target == 0 ? 1 : target)).clamp(0, 1).toDouble();
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .82),
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1B1446), Color(0xFF0B0820)]),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 14, 18, 26), children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 12),
        Row(children: [
          Image.asset('assets/gifts/galaxy_rocket.webp', width: 64, height: 64, errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 44))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Room Rocket · Lv $lvl', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text('Prize pool ${compact((d['pool'] as num?) ?? 0)} coins', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(value: pct, minHeight: 14, backgroundColor: Colors.white10, color: const Color(0xFFFF7A2B)),
        ),
        const SizedBox(height: 6),
        Text('Fuel ${compact(fuel)} / ${compact(target)}  ·  launched today: ${d['launched_today'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 4),
        Text('Your fuel today: ${compact((d['mine'] as num?) ?? 0)}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        if (levels.isNotEmpty)
          SizedBox(
            height: 54,
            child: Row(children: [
              for (var i = 0; i < levels.length; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: i + 1 < lvl ? const Color(0xFF3A2A12) : (i + 1 == lvl ? const Color(0xFF4A2A6E) : Colors.white10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: i + 1 == lvl ? const Color(0xFFFF7A2B) : Colors.transparent),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(i + 1 < lvl ? '✓ Lv${i + 1}' : 'Lv${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                      Text(compact(levels[i]), style: const TextStyle(fontSize: 10, color: Colors.white70)),
                    ]),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 16),
        const Text('Top fuelers', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        if (top.isEmpty) const Text('No gifts yet today — send one to start the engine!', style: TextStyle(color: Colors.white60, fontSize: 12)),
        for (var i = 0; i < top.length && i < 10; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 24, child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: const TextStyle(fontWeight: FontWeight.w900))),
              Avatar(profile: Map<String, dynamic>.from(top[i]), size: 30, decor: false),
              const SizedBox(width: 8),
              Expanded(child: Text('${top[i]['username'] ?? ''}', overflow: TextOverflow.ellipsis)),
              Text(compact((top[i]['coins'] as num?) ?? 0), style: const TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
            ]),
          ),
        if (last != null) ...[
          const SizedBox(height: 14),
          Text('Last launch · Lv ${last['level']} · ${compact((last['pool'] as num?) ?? 0)} coins', style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final w in List<Map>.from(last['winners'] as List? ?? const []).take(6))
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('${w['username']} +${compact((w['coins'] as num?) ?? 0)}', style: const TextStyle(fontSize: 11)),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        const Text(
          'How it works: every gift sent in this room adds fuel. When the tank is full the rocket launches — '
          'top 3 fuelers get 40% / 25% / 15% of the prize pool, and everyone else who sent a gift shares the rest. '
          'Each launch unlocks a bigger level. The rocket resets every day.',
          style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
        ),
      ]),
    );
  }
}

/// Full-screen blast-off when a rocket launches in the room.
class RocketLaunchShow extends StatefulWidget {
  const RocketLaunchShow({super.key, required this.text, required this.onDone, this.roomId});
  final String text;
  final VoidCallback onDone;
  final int? roomId;
  @override
  State<RocketLaunchShow> createState() => _RocketLaunchShowState();
}

class _RocketLaunchShowState extends State<RocketLaunchShow> with SingleTickerProviderStateMixin {
  // slow launch (~3.5 s lift-off), then the results stay on screen so people can read who got what
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 11000))
    ..forward().whenComplete(widget.onDone);
  Map<String, dynamic>? _res;

  @override
  void initState() {
    super.initState();
    Sfx.play('g_rocket', always: true);
    if (widget.roomId != null) _loadResults();
  }

  Future<void> _loadResults() async {
    // the launch row is written in the same step as the chat message, but give it a moment
    for (var i = 0; i < 3 && mounted; i++) {
      try {
        final v = await App.i.rpc('rocket_last_launch', {'p_room': widget.roomId});
        if (v is Map && mounted) {
          setState(() => _res = Map<String, dynamic>.from(v));
          return;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _results(double show) {
    final w = List<Map<String, dynamic>>.from((_res?['winners'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    if (w.isEmpty) return const SizedBox.shrink();
    final top = w.where((e) => (e['rank'] as num? ?? 0) > 0).toList();
    final rest = w.where((e) => (e['rank'] as num? ?? 0) == 0).toList();
    final mine = w.where((e) => e['user_id'] == myId).firstOrNull;
    const medal = ['🥇', '🥈', '🥉'];
    return Opacity(
      opacity: show,
      child: Transform.translate(
        offset: Offset(0, (1 - show) * 40),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 22),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: const Color(0xE6140C24),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: C.gold.withValues(alpha: .6)),
            boxShadow: [BoxShadow(color: const Color(0xFFFF6A2B).withValues(alpha: .35), blurRadius: 20)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${grouped((_res?['pool'] as num?) ?? 0)} coins shared', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 8),
            for (final e in top)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 26, child: Text(medal[((e['rank'] as num).toInt() - 1).clamp(0, 2)], style: const TextStyle(fontSize: 18))),
                  Avatar(profile: e, size: 30, decor: false),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${e['username'] ?? 'Someone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text('+${grouped(e['coins'] as num)}', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900)),
                  const SizedBox(width: 3),
                  const Text('🪙', style: TextStyle(fontSize: 13)),
                ]),
              ),
            if (rest.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${rest.length} more ${rest.length == 1 ? 'person' : 'people'} got ${grouped(rest.first['coins'] as num)} coins each',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ),
            if (mine != null)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(gradient: C.goldGrad, borderRadius: BorderRadius.circular(20)),
                child: Text('You got ${grouped(mine['coins'] as num)} coins!', style: const TextStyle(color: Color(0xFF2A1A00), fontWeight: FontWeight.w900)),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final size = MediaQuery.of(context).size;
          final fade = (t < .04 ? t / .04 : (t > .94 ? (1 - t) / .06 : 1.0)).clamp(0.0, 1.0);
          final lift = Curves.easeInCubic.transform(((t - .14) / .34).clamp(0.0, 1.0));
          final shake = t < .16 ? sin(t * 260) * 4 * (t / .16) : 0.0;
          final title = Curves.elasticOut.transform(((t - .3) / .2).clamp(0.0, 1.0));
          final show = Curves.easeOut.transform(((t - .4) / .08).clamp(0.0, 1.0));
          return Opacity(
            opacity: fade,
            child: Stack(fit: StackFit.expand, children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(colors: [Color(0x99FF6A2B), Color(0xCC0B0820)], radius: 1.0, center: Alignment(0, .4)),
                ),
              ),
              CustomPaint(painter: _Stars(t)),
              if (lift < 1)
                Align(
                  alignment: const Alignment(0, .35),
                  child: Transform.translate(
                    offset: Offset(shake, -lift * size.height * 1.1),
                    child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                      Positioned(top: 150, child: CustomPaint(size: Size(170, size.height * .45), painter: RocketFlame(t, (t / .14).clamp(0.0, 1.0)))),
                      Image.asset('assets/gifts/galaxy_rocket.webp', width: 220, height: 220, errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 140))),
                    ]),
                  ),
                ),
              Align(
                alignment: const Alignment(0, -.1),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Transform.scale(
                    scale: title,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: Text(
                        widget.text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Color(0xFFFF6A2B), blurRadius: 18)]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _results(show),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _Stars extends CustomPainter {
  _Stars(this.t);
  final double t;
  @override
  void paint(Canvas c, Size s) {
    final r = Random(3);
    for (var i = 0; i < 70; i++) {
      final x = r.nextDouble() * s.width;
      final y = (r.nextDouble() * s.height + t * s.height * (1 + r.nextDouble() * 2)) % s.height;
      c.drawLine(Offset(x, y), Offset(x, y - 6 - 30 * t), Paint()
        ..color = Colors.white.withValues(alpha: .25 + .5 * r.nextDouble())
        ..strokeWidth = 1.4);
    }
  }

  @override
  bool shouldRepaint(_Stars o) => o.t != t;
}

// =====================================================================  room support
/// Weekly Room Support: the room climbs levels by gift income + unique visitors.
/// After the week ends the owner and the room admins (partners) claim coins.
Future<void> showRoomSupport(BuildContext context, int roomId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RoomSupportSheet(roomId: roomId),
    );

class RoomSupportSheet extends StatefulWidget {
  const RoomSupportSheet({super.key, required this.roomId});
  final int roomId;
  @override
  State<RoomSupportSheet> createState() => _RoomSupportSheetState();
}

class _RoomSupportSheetState extends State<RoomSupportSheet> {
  Map<String, dynamic>? _d;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_support', {'p_room': widget.roomId}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  Future<void> _claim() async {
    setState(() => _busy = true);
    Map? got;
    final ok = await attempt(context, () async {
      got = await App.i.rpc('room_support_claim', {'p_room': widget.roomId}) as Map?;
      await App.i.refreshWallet();
    });
    if (ok && mounted) {
      Sfx.play('win', always: true);
      toast(context, 'You got ${compact((got?['coins'] as num?) ?? 0)} coins 🎉');
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  String _left(String? iso) {
    final end = DateTime.tryParse(iso ?? '');
    if (end == null) return '';
    final d = end.difference(DateTime.now());
    if (d.isNegative) return 'ending now';
    return d.inDays > 0 ? '${d.inDays}d ${d.inHours % 24}h left' : '${d.inHours}h ${d.inMinutes % 60}m left';
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final levels = List<Map>.from(d?['levels'] as List? ?? const []);
    final lv = (d?['level'] as num?)?.toInt() ?? 0;
    final coins = (d?['coins'] as num?) ?? 0;
    final users = (d?['users'] as num?) ?? 0;
    final next = lv < levels.length ? levels[lv] : null;
    final last = d?['last'] as Map?;
    final role = d?['role'] as String?;
    final claimed = d?['claimed'] == true;
    final lastLv = (last?['level'] as num?)?.toInt() ?? 0;
    final myReward = role == null ? 0 : ((last?[role] as num?) ?? 0);
    final partners = List<Map>.from(d?['partners'] as List? ?? const []);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .85),
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1240), Color(0xFF0E0718)]),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: d == null
          ? const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()))
          : ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 14, 18, 26), children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 12),
              Row(children: [
                const Text('🏆', style: TextStyle(fontSize: 34)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Room Support · Lv $lv', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                    Text('This week · ${_left(d['ends_at'] as String?)}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              if (next != null) ...[
                _bar('Gift income', coins, next['coins'] as num),
                const SizedBox(height: 10),
                _bar('Visitors', users, next['users'] as num),
                const SizedBox(height: 6),
                Text('Reach both to unlock Lv ${lv + 1}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
              ] else
                const Text('Top level reached this week! 🎉', style: TextStyle(color: C.gold, fontWeight: FontWeight.w900)),
              const SizedBox(height: 16),
              // level table
              Container(
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: Row(children: [
                      SizedBox(width: 40, child: Text('Lv', style: TextStyle(color: Colors.white54, fontSize: 11))),
                      Expanded(child: Text('Gifts / Visitors', style: TextStyle(color: Colors.white54, fontSize: 11))),
                      SizedBox(width: 62, child: Text('Owner', textAlign: TextAlign.end, style: TextStyle(color: Colors.white54, fontSize: 11))),
                      SizedBox(width: 62, child: Text('Partner', textAlign: TextAlign.end, style: TextStyle(color: Colors.white54, fontSize: 11))),
                    ]),
                  ),
                  for (var i = 0; i < levels.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      color: i + 1 == lv ? const Color(0x33FFC940) : null,
                      child: Row(children: [
                        SizedBox(width: 40, child: Text('${i + 1 <= lv ? '✓' : ''}${i + 1}', style: const TextStyle(fontWeight: FontWeight.w900))),
                        Expanded(child: Text('${compact(levels[i]['coins'] as num)} / ${levels[i]['users']}', style: const TextStyle(fontSize: 12))),
                        SizedBox(width: 62, child: Text(compact(levels[i]['owner'] as num), textAlign: TextAlign.end, style: const TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w800))),
                        SizedBox(width: 62, child: Text(compact(levels[i]['partner'] as num), textAlign: TextAlign.end, style: const TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w800))),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
              Text('Last week: Lv $lastLv  ·  ${compact((last?['coins'] as num?) ?? 0)} gifts  ·  ${last?['users'] ?? 0} visitors',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (role != null)
                GoldButton(
                  label: claimed
                      ? 'Claimed ✓'
                      : lastLv == 0
                          ? 'Nothing to claim yet'
                          : 'Claim ${compact(myReward)} coins (${role == 'owner' ? 'owner' : 'partner'})',
                  icon: Icons.redeem,
                  onTap: (claimed || lastLv == 0 || _busy) ? null : _claim,
                ),
              const SizedBox(height: 14),
              Text('Partners (${partners.length})', style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              if (partners.isEmpty) const Text('Room admins are partners — the owner can add them from the room menu.', style: TextStyle(color: Colors.white60, fontSize: 12)),
              Wrap(spacing: 10, runSpacing: 8, children: [
                for (final p in partners)
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Avatar(profile: Map<String, dynamic>.from(p), size: 40, decor: false),
                    SizedBox(width: 56, child: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                  ]),
              ]),
              const SizedBox(height: 14),
              const Text(
                'Every gift in the room and every new visitor this week counts. When the week ends (Monday 12 AM, Bangladesh time) '
                'the owner and room admins can claim the reward for the level the room reached.',
                style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
              ),
            ]),
    );
  }

  Widget _bar(String label, num have, num need) {
    final p = need <= 0 ? 1.0 : (have / need).clamp(0, 1).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        const Spacer(),
        Text('${compact(have)} / ${compact(need)}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ]),
      const SizedBox(height: 4),
      ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: p, minHeight: 10, backgroundColor: Colors.white10, color: const Color(0xFFFFC940))),
    ]);
  }
}
