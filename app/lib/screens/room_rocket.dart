import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/entry_fx.dart' show entranceThumb;
import '../widgets/common.dart';
import '../widgets/gift_fx.dart' show RocketFlame;
import 'games_kit.dart' show Sfx;
import 'rocket_show.dart';

/// Room Rocket: every gift in the room fuels it. When the tank is full the rocket launches
/// and the coins inside are shared out — the biggest senders get the most.
class RoomRocketButton extends StatefulWidget {
  const RoomRocketButton({super.key, required this.roomId, required this.refresh});
  final int roomId;
  final Listenable refresh;
  @override
  State<RoomRocketButton> createState() => _RoomRocketButtonState();
}

/// 3D rocket for a rocket level (a new colour every level, gold from Lv 5)
String roomRocketArt(int level) => 'assets/home/room_rocket_${level.clamp(1, 5)}.webp';

class _RoomRocketButtonState extends State<RoomRocketButton> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;
  // drives the fuel wave, the float and the flame
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  double _shown = 0; // fuel shown, eases towards the real value

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 90), (_) => _load());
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
    _a.dispose();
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
    final pct = _pct;
    final hot = pct >= .8;
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => RocketSheet(roomId: widget.roomId, first: _d),
      ).then((_) => _load()),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, __) {
            _shown += (pct - _shown) * .08;
            final t = _a.value;
            final bob = sin(t * 2 * pi) * (hot ? 2.5 : 1.5);
            final shake = hot ? sin(t * 2 * pi * 12) * .8 : 0.0;
            return SizedBox(
              width: 56,
              height: 74,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                // glass capsule that fills with fuel
                Positioned(
                  top: 0,
                  child: Container(
                    width: 48,
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.black.withValues(alpha: .45),
                      border: Border.all(color: hot ? const Color(0xFFFFB02E) : const Color(0xFF8FD8FF), width: 1.4),
                      boxShadow: hot ? [BoxShadow(color: const Color(0xFFFF6A2B).withValues(alpha: .45 + .25 * sin(t * 2 * pi * 2).abs()), blurRadius: 14)] : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: CustomPaint(painter: _Fuel(_shown, t, hot)),
                    ),
                  ),
                ),
                if (hot) Positioned(top: 44, child: CustomPaint(size: const Size(18, 16), painter: RocketFlame(t * 6, .8))),
                Positioned(
                  top: 2 + bob,
                  left: 14 + shake,
                  child: Image.asset(roomRocketArt(lvl), height: 50, filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 26))),
                ),
                Positioned(
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: hot ? const [Color(0xFFFF8A2B), Color(0xFFC0300A)] : const [Color(0xFF3A6BE0), Color(0xFF1A2A8A)]),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white70, width: .8),
                    ),
                    child: Text('Lv$lvl ${(pct * 100).floor()}%', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// Fuel inside the rocket capsule: a liquid with a moving wave on top.
class _Fuel extends CustomPainter {
  _Fuel(this.v, this.t, this.hot);
  final double v, t;
  final bool hot;
  @override
  void paint(Canvas c, Size s) {
    if (v <= 0) return;
    final top = s.height * (1 - v);
    final path = Path()..moveTo(0, s.height);
    for (var x = 0.0; x <= s.width; x += 2) {
      path.lineTo(x, top + sin(x / s.width * 2 * pi + t * 2 * pi) * 2.2);
    }
    path
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: hot ? const [Color(0xFFFFD36B), Color(0xFFFF6A2B)] : const [Color(0xFF8FD8FF), Color(0xFF2A6BE0)],
        ).createShader(Offset.zero & s)
        ..color = Colors.white.withValues(alpha: .85),
    );
  }

  @override
  bool shouldRepaint(_Fuel o) => o.v != v || o.t != t || o.hot != hot;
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
  List<Map<String, dynamic>> _prizes = const [];
  bool _busy = false;

  Future<void> _loadPrizes() async {
    try {
      final v = await App.i.rpc('rocket_my_prizes', {'p_room': widget.roomId});
      if (mounted) setState(() => _prizes = [for (final e in v as List) Map<String, dynamic>.from(e as Map)]);
    } catch (_) {}
  }

  /// the coins go into the wallet first, then that level's launch plays
  Future<void> _collect(Map<String, dynamic> prize) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('rocket_claim', {'p_id': prize['id']}) as Map);
      await _loadPrizes();
      App.i.refreshWallet();
      if (mounted) await showRocketCollect(context, level: (r['level'] as num).toInt(), coins: (r['coins'] as num).toInt());
    } catch (e) {
      if (mounted) toast(context, '$e'.contains('already collected') ? 'Already collected' : 'Could not collect. Check your internet and try again.');
      await _loadPrizes();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _d = widget.first;
    _loadPrizes();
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
          Image.asset(roomRocketArt(lvl), height: 64, errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 44))),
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
          _LevelCards(
            levels: levels,
            level: lvl,
            pct: pct,
            launchedToday: (d['launched_today'] as num?)?.toInt() ?? 0,
            prizes: _prizes,
            busy: _busy,
            onCollect: _collect,
            onReplay: (p) => showRocketCollect(context, level: (p['level'] as num).toInt(), coins: (p['coins'] as num).toInt()),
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
          'Each launch unlocks a bigger level. Tap Collect on the level card to get your share and watch that rocket fly; '
          'anything not collected is added by itself after midnight. The rocket resets every day.',
          style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
        ),
      ]),
    );
  }
}

/// One card per level: that level's rocket, how full it is, and the Collect button once it has launched.
class _LevelCards extends StatefulWidget {
  const _LevelCards({required this.levels, required this.level, required this.pct, required this.launchedToday,
      required this.prizes, required this.busy, required this.onCollect, required this.onReplay});
  final List<num> levels;
  final int level, launchedToday;
  final double pct;
  final List<Map<String, dynamic>> prizes;
  final bool busy;
  final void Function(Map<String, dynamic>) onCollect, onReplay;
  @override
  State<_LevelCards> createState() => _LevelCardsState();
}

class _LevelCardsState extends State<_LevelCards> {
  static const _w = 142.0;
  late final ScrollController _s = ScrollController(initialScrollOffset: max(0, (widget.level - 2) * _w));

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 204,
        child: ListView.builder(
          controller: _s,
          scrollDirection: Axis.horizontal,
          itemCount: widget.levels.length,
          itemBuilder: (_, i) => _card(i + 1),
        ),
      );

  Widget _card(int l) {
    final mine = widget.prizes.where((p) => p['level'] == l).toList();
    final open = mine.where((p) => p['claimed'] != true).firstOrNull;
    final done = mine.lastOrNull;
    final current = l == widget.level;
    final launched = l < widget.level || (current && l == widget.levels.length && widget.launchedToday >= l);
    final tint = rocketTint[(l - 1).clamp(0, 4)];
    final Widget state;
    if (open != null) {
      state = _pill('COLLECT', const Color(0xFFFFC928), const Color(0xFF23180A));
    } else if (done != null && !current) {
      state = _pill('✓ Collected', const Color(0xFF1F9D58), Colors.white);
    } else if (current) {
      state = Column(children: [
        ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: widget.pct, minHeight: 8, backgroundColor: Colors.white12, color: tint)),
        const SizedBox(height: 4),
        Text('${(widget.pct * 100).floor()}% of ${compact(widget.levels[l - 1])}', style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
      ]);
    } else if (launched) {
      state = _pill('Launched ✓', Colors.white12, Colors.white70);
    } else {
      state = _pill('🔒 ${compact(widget.levels[l - 1])}', Colors.black54, Colors.white70);
    }
    final tap = widget.busy ? null : (open != null ? () => widget.onCollect(open) : (done != null ? () => widget.onReplay(done) : null));
    return GestureDetector(
      onTap: tap,
      child: Container(
        width: _w - 10,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: open != null ? const Color(0xFFFFD23F) : (current ? tint : Colors.white12), width: open != null ? 2.6 : 1.4),
          boxShadow: open != null ? [const BoxShadow(color: Color(0x88FFC928), blurRadius: 14)] : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(rocketCard(l), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1A1446))),
            if (l > widget.level && open == null && done == null) const ColoredBox(color: Color(0x88000010)),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(10)),
                child: Text('Lv $l', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: l >= 4 ? const Color(0xFF231500) : Colors.white)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(9, 18, 9, 9),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xF2080A22)], stops: [0, .45])),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(rocketNames[(l - 1).clamp(0, 4)], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  const SizedBox(height: 5),
                  state,
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(String t, Color bg, Color fg) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Text(t, maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: fg)),
      );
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
  // opens slowly: a long ignition and a gentle lift-off, then the reward panel
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 14000))
    ..forward().whenComplete(_finish);
  NavigatorState? _nav;

  void _finish() {
    final nav = _nav;
    final res = _res;
    widget.onDone();
    if (nav != null && nav.mounted && res != null) showRocketReward(nav.context, res);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _nav = Navigator.maybeOf(context);
  }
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
                child: Text('You won ${grouped(mine['coins'] as num)} coins! Tap Collect', style: const TextStyle(color: Color(0xFF2A1A00), fontWeight: FontWeight.w900)),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lvl = ((_res?['level'] as num?) ?? 1).toInt();
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final size = MediaQuery.of(context).size;
            final fade = (t < .05 ? t / .05 : (t > .95 ? (1 - t) / .05 : 1.0)).clamp(0.0, 1.0);
            // slow ignition (rumble, flame grows), then a gentle lift-off that speeds up
            final ign = (t / .2).clamp(0.0, 1.0);
            final lift = Curves.easeInCubic.transform(((t - .2) / .38).clamp(0.0, 1.0));
            final shake = t < .2 ? sin(t * 360) * 2.2 * ign : (lift < .2 ? sin(t * 360) * 1.2 * (1 - lift * 5) : 0.0);
            final rocketY = size.height * .52 - lift * size.height * 1.25;
            final title = Curves.easeOutBack.transform(((t - .56) / .1).clamp(0.0, 1.0));
            final show = Curves.easeOut.transform(((t - .6) / .08).clamp(0.0, 1.0));
            return Opacity(
              opacity: fade,
              child: Stack(fit: StackFit.expand, children: [
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xEE070418), Color(0xDD1A0B3A), Color(0xCC6A1F1A)]),
                  ),
                ),
                // stars streaking past, smoke trail, burst and coin rain
                CustomPaint(painter: _LaunchFx(t, lift, rocketY, size)),
                if (lift < 1)
                  Positioned(
                    left: size.width / 2 - 60 + shake,
                    top: rocketY,
                    child: SizedBox(
                      width: 120,
                      height: 196,
                      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                        Positioned(top: 172, child: CustomPaint(size: Size(80, 120 + 160 * lift), painter: RocketFlame(t * 3, ign))),
                        Image.asset(roomRocketArt(lvl), height: 196, filterQuality: FilterQuality.medium,
                            errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 120))),
                      ]),
                    ),
                  ),
                Align(
                  alignment: const Alignment(0, -.15),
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
      ),
    );
  }
}

/// Everything around the rocket, drawn in one pass so it stays smooth.
class _LaunchFx extends CustomPainter {
  _LaunchFx(this.t, this.lift, this.rocketY, this.screen);
  final double t, lift, rocketY;
  final Size screen;

  @override
  void paint(Canvas c, Size s) {
    final r = Random(11);
    final cx = s.width / 2;
    // stars: still at first, streaking down once the rocket flies
    for (var i = 0; i < 80; i++) {
      final x = r.nextDouble() * s.width;
      final sp = .5 + r.nextDouble() * 1.5;
      final y = (r.nextDouble() * s.height + lift * s.height * 3 * sp) % s.height;
      final len = 1 + lift * 40 * sp;
      c.drawLine(Offset(x, y), Offset(x, y - len), Paint()
        ..color = Colors.white.withValues(alpha: .25 + .45 * r.nextDouble())
        ..strokeWidth = 1.3);
    }
    // smoke clouds at the launch pad and along the trail
    final pad = Offset(cx, s.height * .52 + 200);
    for (var i = 0; i < 26; i++) {
      final ph = r.nextDouble();
      final grow = ((t - .04 - ph * .1) / .5).clamp(0.0, 1.0);
      if (grow <= 0) continue;
      final dir = (r.nextDouble() - .5) * 2;
      final p = pad + Offset(dir * 160 * grow, -20 * grow + r.nextDouble() * 20);
      final rad = 18 + 60 * grow * (.5 + r.nextDouble());
      c.drawCircle(p, rad, Paint()
        ..color = const Color(0xFFC9C2D9).withValues(alpha: .35 * (1 - grow * .8))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    }
    if (lift > 0 && lift < 1) {
      for (var i = 0; i < 18; i++) {
        final k = i / 18;
        final y = rocketY + 196 + k * (s.height - rocketY);
        final w = 14 + k * 50;
        c.drawCircle(Offset(cx + sin(i * 1.7 + t * 20) * 6 * k, y), w, Paint()
          ..color = const Color(0xFFE8E0F5).withValues(alpha: .22 * (1 - k))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      }
    }
    // burst high up when the rocket has left the screen
    final b = ((t - .54) / .24).clamp(0.0, 1.0);
    if (b > 0 && b < 1) {
      final centre = Offset(cx, s.height * .2);
      c.drawCircle(centre, 40 + 200 * b, Paint()
        ..color = const Color(0xFFFFE9A8).withValues(alpha: .5 * (1 - b))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
      const cols = [Color(0xFFFFD36B), Color(0xFFFF6A8A), Color(0xFF7FD6FF), Color(0xFFB98BFF), Color(0xFFFFFFFF)];
      for (var i = 0; i < 90; i++) {
        final a = r.nextDouble() * 2 * pi;
        final v = 120 + r.nextDouble() * 220;
        final d = Curves.easeOutCubic.transform(b) * v;
        final p = centre + Offset(cos(a) * d, sin(a) * d + 60 * b * b);
        c.drawCircle(p, 2.6 * (1 - b) + .8, Paint()..color = cols[i % cols.length].withValues(alpha: 1 - b));
      }
    }
    // gold coins raining down while the results show
    final rain = ((t - .6) / .36).clamp(0.0, 1.0);
    if (rain > 0) {
      for (var i = 0; i < 46; i++) {
        final x = r.nextDouble() * s.width;
        final start = r.nextDouble() * .5;
        final f = ((rain - start) / .5);
        if (f <= 0 || f >= 1) continue;
        final y = -20 + f * (s.height + 40);
        final spin = cos((t * 30) + i).abs();
        final rr = 7 + r.nextDouble() * 5;
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rr * 2 * (.3 + .7 * spin), height: rr * 2), Paint()
          ..shader = const LinearGradient(colors: [Color(0xFFFFF1B0), Color(0xFFE9A020)]).createShader(Rect.fromCircle(center: Offset(x, y), radius: rr)));
      }
    }
  }

  @override
  bool shouldRepaint(_LaunchFx o) => o.t != t;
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


/// Reward panel after a rocket launch, like Yari: everyone who got coins, top 3 marked,
/// and "Better luck next time" if you got nothing.
Future<void> showRocketReward(BuildContext context, Map<String, dynamic> res) {
  final w = List<Map<String, dynamic>>.from(((res['winners'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
  final mine = w.where((e) => e['user_id'] == myId).firstOrNull;
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 60),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0F4A52), Color(0xFF0A2A36)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF5FE0D0), width: 1.6),
          boxShadow: [BoxShadow(color: const Color(0xFF5FE0D0).withValues(alpha: .35), blurRadius: 20)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(alignment: Alignment.center, children: [
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1C8A7A), Color(0xFF0F5A62)]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF8FF5E5)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Image.asset(roomRocketArt(((res['level'] as num?) ?? 1).toInt()), height: 22),
                const SizedBox(width: 6),
                const Text('Reward', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              ]),
            ),
            Positioned(right: 4, top: 4, child: IconButton(icon: const Icon(Icons.close, size: 20), onPressed: () => Navigator.pop(ctx))),
          ]),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFF1C6A8A), borderRadius: BorderRadius.circular(14)),
            child: Text(mine != null ? 'You won ${grouped(mine['coins'] as num)} coins. Collect on the level card!' : 'Better luck next time!',
                style: TextStyle(fontWeight: FontWeight.w800, color: mine != null ? C.gold : Colors.white)),
          ),
          const SizedBox(height: 4),
          Text('• ${w.length} ${w.length == 1 ? 'person' : 'people'} received reward •', style: const TextStyle(color: Color(0xFF9FE5DA), fontSize: 12)),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              itemCount: w.length,
              itemBuilder: (_, i) {
                final e = w[i];
                final rank = (e['rank'] as num? ?? 0).toInt();
                final me = e['user_id'] == myId;
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: me ? C.gold.withValues(alpha: .16) : Colors.black.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: me ? C.gold : const Color(0xFF2A6A70)),
                  ),
                  child: Row(children: [
                    Avatar(profile: e, size: 36, decor: false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${e['username'] ?? 'Someone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (rank > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: const [Color(0xFFE0A21F), Color(0xFF9FB0C8), Color(0xFFC98A52)][(rank - 1).clamp(0, 2)],
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('TOP$rank', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF1A1206))),
                          ),
                      ]),
                    ),
                    // Top 1/2/3 also win an entrance / frame / crown for some days
                    for (final it in ((e['items'] as List?) ?? const []).whereType<Map>())
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF2A6A70))),
                            child: Image.asset(
                              '${it['id']}'.startsWith('ent_') ? entranceThumb('${it['id']}') : 'assets/store/${it['id']}.webp',
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.card_giftcard, size: 18, color: C.gold),
                            ),
                          ),
                          Text('${it['days']}d', style: const TextStyle(fontSize: 9, color: Color(0xFF9FE5DA))),
                        ]),
                      ),
                    Image.asset('assets/games/coins_pile.webp', width: 26, height: 26),
                    const SizedBox(width: 4),
                    Text('x${grouped(e['coins'] as num)}', style: const TextStyle(fontWeight: FontWeight.w900, color: C.gold)),
                  ]),
                );
              },
            ),
          ),
        ]),
      ),
    ),
  );
}
