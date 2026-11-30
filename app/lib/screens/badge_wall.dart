import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Level progress and every badge a person has earned, on their profile.
class BadgeWallCard extends StatefulWidget {
  const BadgeWallCard({super.key, required this.userId});
  final String userId;
  @override
  State<BadgeWallCard> createState() => _BadgeWallCardState();
}

class _BadgeWallCardState extends State<BadgeWallCard> {
  Map<String, dynamic>? _w;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('user_badge_wall', {'p_user': widget.userId});
      if (mounted && r is Map) setState(() => _w = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    if (w == null) return const SizedBox(height: 8);
    final lv = (w['level'] as num?)?.toInt() ?? 1;
    final xp = (w['xp'] as num?)?.toInt() ?? 0;
    final a = (w['this_xp'] as num?)?.toInt() ?? 0;
    final b = (w['next_xp'] as num?)?.toInt() ?? 1;
    final frac = lv >= 100 ? 1.0 : ((xp - a) / (b - a)).clamp(0.0, 1.0);
    final levels = ((w['levels'] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    final live = (w['live'] as List?) ?? const [];
    final won = Map<String, dynamic>.from((w['won'] as Map?) ?? const {});
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          LevelBadge(lv, big: true),
          const SizedBox(width: 8),
          Text('${levelTierName(lv)} level', style: const TextStyle(fontWeight: FontWeight.w800)),
          const Spacer(),
          GestureDetector(
            onTap: () => _howTo(context),
            child: const Row(children: [Icon(Icons.help_outline, size: 15, color: C.mute), SizedBox(width: 3), Text('How to level up', style: TextStyle(color: C.mute, fontSize: 12))]),
          ),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: frac, minHeight: 8, backgroundColor: Colors.white12, valueColor: const AlwaysStoppedAnimation(C.gold)),
        ),
        const SizedBox(height: 4),
        Text(lv >= 100 ? 'Top level reached · ${grouped(xp)} XP' : '${grouped(xp - a)} / ${grouped(b - a)} XP to Lv ${lv + 1}', style: const TextStyle(color: C.mute, fontSize: 11)),
        if (live.isNotEmpty || won.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Honours', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final h in live) HonorBadge('${h['b']}', (h['r'] as num?)?.toInt() ?? 3, big: true),
          ]),
          if (won.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(won.entries.map((e) => '${honors[e.key]?.title ?? e.key} ×${e.value}').join(' · '), style: const TextStyle(color: C.mute, fontSize: 11)),
          ],
        ],
        if (levels.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Level badges · ${levels.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SizedBox(
            height: 26,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: levels.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => Center(child: LevelBadge(levels[levels.length - 1 - i])),
            ),
          ),
        ],
      ]),
    );
  }

  void _howTo(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('How your level grows'),
          content: const Text(
            'Your ID level goes up with everything you do in Adda:\n\n'
            '• Sending gifts and receiving gifts\n'
            '• Playing games\n'
            '• Buying coins\n'
            '• Daily check-in and diamond tasks\n'
            '• Chatting in rooms, joining rooms and going on mic\n'
            '• Posting reels and getting new followers\n\n'
            'Every new level gives you its own badge. The badge changes look every 10 levels.\n\n'
            'Every day the top 3 gift senders, gift receivers, game players, winners and coin senders of the last 7 days get a gold, silver or bronze honour badge for a week.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}
