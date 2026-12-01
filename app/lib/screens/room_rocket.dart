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
  const RocketLaunchShow({super.key, required this.text, required this.onDone});
  final String text;
  final VoidCallback onDone;
  @override
  State<RocketLaunchShow> createState() => _RocketLaunchShowState();
}

class _RocketLaunchShowState extends State<RocketLaunchShow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))
    ..forward().whenComplete(widget.onDone);

  @override
  void initState() {
    super.initState();
    Sfx.play('g_rocket', always: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final size = MediaQuery.of(context).size;
          final fade = (t < .08 ? t / .08 : (t > .88 ? (1 - t) / .12 : 1.0)).clamp(0.0, 1.0);
          final lift = Curves.easeInCubic.transform(((t - .3) / .55).clamp(0.0, 1.0));
          final shake = t < .32 ? sin(t * 150) * 4 * (t / .32) : 0.0;
          final title = Curves.elasticOut.transform(((t - .45) / .4).clamp(0.0, 1.0));
          return Opacity(
            opacity: fade,
            child: Stack(fit: StackFit.expand, children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(colors: [Color(0x99FF6A2B), Color(0xCC0B0820)], radius: 1.0, center: Alignment(0, .4)),
                ),
              ),
              CustomPaint(painter: _Stars(t)),
              Align(
                alignment: const Alignment(0, .35),
                child: Transform.translate(
                  offset: Offset(shake, -lift * size.height * 1.1),
                  child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                    Positioned(top: 150, child: CustomPaint(size: Size(170, size.height * .45), painter: RocketFlame(t, (t / .25).clamp(0.0, 1.0)))),
                    Image.asset('assets/gifts/galaxy_rocket.webp', width: 220, height: 220, errorBuilder: (_, __, ___) => const Text('🚀', style: TextStyle(fontSize: 140))),
                  ]),
                ),
              ),
              Align(
                alignment: const Alignment(0, -.35),
                child: Transform.scale(
                  scale: title,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Text(
                      widget.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Color(0xFFFF6A2B), blurRadius: 18)]),
                    ),
                  ),
                ),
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
