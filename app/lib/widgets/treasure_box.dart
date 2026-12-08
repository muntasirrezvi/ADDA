import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'common.dart';
import 'real_fx.dart';

/// Room Treasure Box (like Viya): every gift in the room fills today's box. When a level fills it opens:
/// the top gifter of the day gets half the coins plus an item, people in the room share the rest.
class TreasureBoxButton extends StatefulWidget {
  const TreasureBoxButton({super.key, required this.roomId, required this.refresh, this.hidden = false});
  final int roomId;
  final Listenable refresh;

  /// keeps track of the box without showing a button on the room (opened from Tools instead)
  final bool hidden;
  @override
  State<TreasureBoxButton> createState() => TreasureBoxButtonState();
}

class TreasureBoxButtonState extends State<TreasureBoxButton> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;
  int? _openedSeen;
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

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
    _a.dispose();
    widget.refresh.removeListener(_soon);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_treasure_state', {'p_room': widget.roomId}) as Map);
      if (!mounted) return;
      final opened = (d['opened'] as num?)?.toInt() ?? 0;
      final before = _openedSeen;
      setState(() {
        _d = d;
        _openedSeen = opened;
      });
      // a level opened while we were here → the reward show
      if (before != null && opened > before) {
        final opens = (d['opens'] as List? ?? []).whereType<Map>().toList();
        final last = opens.isEmpty ? null : Map<String, dynamic>.from(opens.last);
        if (last != null) _openShow(last);
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _levels => (_d?['levels'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  /// (next level number, its goal, progress) — null when every level is open today.
  (int, int, int)? get _next {
    final opened = (_d?['opened'] as num?)?.toInt() ?? 0;
    final progress = (_d?['progress'] as num?)?.toInt() ?? 0;
    for (final l in _levels) {
      final lv = (l['lv'] as num?)?.toInt() ?? 0;
      if (lv > opened) return (lv, (l['need'] as num?)?.toInt() ?? 1, progress);
    }
    return null;
  }

  /// the goal of the level before [lv] (progress counts up across the day)
  int _prevNeed(int lv) {
    for (final l in _levels) {
      if ((l['lv'] as num?)?.toInt() == lv - 1) return (l['need'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  double get _pct {
    final n = _next;
    if (n == null) return 1;
    final from = _prevNeed(n.$1);
    final span = n.$2 - from;
    return span <= 0 ? 0 : ((n.$3 - from) / span).clamp(0.0, 1.0);
  }

  void _openShow(Map<String, dynamic> o) {
    final lucky = (o['lucky'] as List? ?? []).whereType<Map>().toList();
    final mine = lucky.where((l) => l['user_id'] == myId).map((l) => (l['coins'] as num?)?.toInt() ?? 0).fold<int>(0, (a, b) => a + b);
    final iAmTop = o['top_user'] == myId;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFF5A2A08), Color(0xFF241004)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              border: Border.all(color: C.gold, width: 1.5),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/gifts/treasure.webp', width: 110, height: 110, errorBuilder: (_, __, ___) => const Text('🎁', style: TextStyle(fontSize: 70))),
              Text('Treasure Box Lv ${o['level']} opened!', textAlign: TextAlign.center, style: serif(20, color: const Color(0xFFFFE27A))),
              const SizedBox(height: 8),
              Text('Top gifter: ${o['top_name'] ?? 'Someone'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (iAmTop)
                const Text('You are today\'s top gifter — your coins and item are in your wallet and store 🎉', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF7CF5B5), fontSize: 13))
              else if (mine > 0)
                Text('You were lucky! +${grouped(mine)} coins', style: const TextStyle(color: Color(0xFF7CF5B5), fontWeight: FontWeight.w800, fontSize: 15))
              else
                const Text('Stay in the room and send gifts — the next box could be yours', textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 12.5)),
              const SizedBox(height: 14),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Nice!')),
            ]),
          ),
          const Positioned.fill(child: IgnorePointer(child: RealFx('goldrain'))),
        ]),
      ),
    );
  }

  /// open the box sheet (from the room Tools)
  void openSheet() => _sheet();

  @override
  Widget build(BuildContext context) {
    if (widget.hidden) return const SizedBox.shrink();
    final n = _next;
    final pct = _pct;
    return GestureDetector(
      onTap: _sheet,
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, __) {
          final shake = pct >= .9 ? sin(_a.value * pi * 8) * .08 : 0.0;
          return SizedBox(
            width: 54,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 50,
                height: 50,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox(
                    width: 50,
                    height: 50,
                    child: CircularProgressIndicator(value: pct, strokeWidth: 3.5, backgroundColor: Colors.black38, color: const Color(0xFFFFC83D)),
                  ),
                  Transform.rotate(
                    angle: shake,
                    child: Image.asset('assets/gifts/treasure.webp', width: 38, height: 38, errorBuilder: (_, __, ___) => const Text('🎁', style: TextStyle(fontSize: 26))),
                  ),
                ]),
              ),
              Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                child: Text(n == null ? 'Done' : 'Lv${n.$1} ${(pct * 100).floor()}%', style: const TextStyle(color: Color(0xFFFFE27A), fontSize: 9.5, fontWeight: FontWeight.w800)),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _sheet() {
    _load();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1208),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final d = _d ?? {};
        final opened = (d['opened'] as num?)?.toInt() ?? 0;
        final progress = (d['progress'] as num?)?.toInt() ?? 0;
        final top = (d['top'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        final days = (d['item_days'] as num?)?.toInt() ?? 3;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .8),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
              Row(children: [
                Image.asset('assets/gifts/treasure.webp', width: 44, height: 44, errorBuilder: (_, __, ___) => const Text('🎁', style: TextStyle(fontSize: 30))),
                const SizedBox(width: 10),
                Expanded(child: Text('Treasure Box', style: serif(22, color: const Color(0xFFFFE27A)))),
                Text('Today ${compact(progress)}', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 6),
              Text(
                'Every gift sent in this room today fills the box. When a level fills, it opens: the top gifter of the day gets half the coins'
                ' (and an item for $days days on bigger levels), and up to 8 lucky people in the room right now share the other half. Resets every day.',
                style: const TextStyle(color: C.mute, fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 12),
              for (final l in _levels) _levelRow(l, opened, progress, ((d['pct'] as num?)?.toDouble() ?? .03) * 100),
              const SizedBox(height: 10),
              Row(children: [
                Text('Today\'s top gifters', style: serif(16)),
                const Spacer(),
                Text('You: ${compact((d['mine'] as num?) ?? 0)}', style: const TextStyle(color: C.gold, fontSize: 12.5)),
              ]),
              const SizedBox(height: 6),
              if (top.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('No gifts yet today — be the first!', style: TextStyle(color: C.mute))),
              for (var i = 0; i < top.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: SizedBox(
                    width: 64,
                    child: Row(children: [
                      SizedBox(width: 20, child: Text('${i + 1}', style: TextStyle(color: i == 0 ? C.gold : Colors.white70, fontWeight: FontWeight.w900))),
                      Avatar(profile: top[i], size: 36),
                    ]),
                  ),
                  title: Text('${top[i]['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: CoinText(compact((top[i]['coins'] as num?) ?? 0), size: 12),
                ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _levelRow(Map<String, dynamic> l, int opened, int progress, double pct) {
    final lv = (l['lv'] as num?)?.toInt() ?? 0;
    final goal = (l['need'] as num?)?.toInt() ?? 1;
    final from = _prevNeed(lv);
    final done = lv <= opened;
    final cur = lv == opened + 1;
    final reward = ((goal - from) * pct / 100).floor();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cur ? const Color(0x33FFC83D) : Colors.white.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cur ? C.gold : Colors.white10),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: done ? const Color(0xFF2E7D32) : Colors.black38, border: Border.all(color: C.gold)),
          child: done ? const Icon(Icons.check, color: Colors.white) : Text('Lv$lv', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900, fontSize: 12)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Goal ${compact(goal)} · Prize ${compact(reward)} coins', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            if (l['item_name'] != null) Text('+ ${l['item_name']} (${l['item_kind']}) for the top gifter', style: const TextStyle(color: Color(0xFFFFE27A), fontSize: 11.5)),
            if (cur) ...[
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: goal <= from ? 0 : ((progress - from) / (goal - from)).clamp(0.0, 1.0), minHeight: 6, backgroundColor: Colors.black38, color: const Color(0xFFFFC83D)),
              ),
              const SizedBox(height: 2),
              Text('${compact(progress)} / ${compact(goal)}', style: const TextStyle(color: C.mute, fontSize: 11)),
            ],
          ]),
        ),
      ]),
    );
  }
}
