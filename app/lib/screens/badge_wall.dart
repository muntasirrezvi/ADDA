import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'level_wealth.dart';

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
          LevelEmblem(lv, size: 46),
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
          Builder(builder: (context) {
            // one chip per honour (its best rank), at most 4 here; the rest open with "More"
            final best = <String, int>{};
            for (final h in live) {
              final b = '${h['b']}';
              final r = (h['r'] as num?)?.toInt() ?? 3;
              if (!best.containsKey(b) || r < best[b]!) best[b] = r;
            }
            final list = best.entries.toList()..sort((x, y) => x.value.compareTo(y.value));
            final more = list.length > 4 || won.isNotEmpty;
            return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final e in list.take(4)) HonorBadge(e.key, e.value, big: true),
              if (more)
                GestureDetector(
                  onTap: () => _allHonours(context, list, won),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: C.gold)),
                    child: Text(list.length > 4 ? '+${list.length - 4} More ›' : 'More ›', style: const TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
            ]);
          }),
        ],
        if (widget.userId == myId) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: C.gold, side: const BorderSide(color: C.gold)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelWealthScreen())),
                icon: const Icon(Icons.card_giftcard, size: 18),
                label: const Text('Level rewards'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: C.gold, side: const BorderSide(color: C.gold)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelWealthScreen(wealth: true))),
                icon: const Icon(Icons.diamond, size: 18),
                label: const Text('Wealth'),
              ),
            ),
          ]),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Text('Level badges · ${levels.length}/100', style: const TextStyle(fontWeight: FontWeight.w800)),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LevelBadgesScreen(level: lv, xp: xp))),
            child: const Text('See all 100 ›', style: TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: levels.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => LevelEmblem(levels[levels.length - 1 - i], size: 52),
          ),
        ),
      ]),
    );
  }

  void _howTo(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelGuideScreen()));

  void _allHonours(BuildContext context, List<MapEntry<String, int>> list, Map<String, dynamic> won) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.card,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Honours', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final e in list) HonorBadge(e.key, e.value, big: true)]),
            if (won.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('Times won', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final e in won.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(honors[e.key]?.title ?? e.key, style: const TextStyle(color: C.mute))),
                    Text('×${e.value}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.gold)),
                  ]),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}


/// XP needed to reach a level (same formula as the server: 50 x (L-1)^2).
int xpForLevel(int l) => 50 * (l - 1) * (l - 1);

/// All 100 level badges: the ones you have are in colour, the rest are locked.
class LevelBadgesScreen extends StatelessWidget {
  const LevelBadgesScreen({super.key, required this.level, required this.xp});
  final int level, xp;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Level badges'), actions: [
        IconButton(icon: const Icon(Icons.help_outline), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelGuideScreen()))),
      ]),
      body: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 14, crossAxisSpacing: 10, childAspectRatio: .78),
        itemCount: 100,
        itemBuilder: (_, i) {
          final l = i + 1;
          final have = l <= level;
          return GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  LevelEmblem(l, size: 130, locked: !have),
                  const SizedBox(height: 12),
                  Text('${levelTierName(l)} · Lv $l', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 6),
                  Text(
                    have ? 'You have this badge. It was free when you reached Lv $l.' : 'Free when you reach Lv $l: ${grouped(xpForLevel(l))} XP (${grouped(xpForLevel(l) - xp)} XP to go).',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.mute),
                  ),
                ]),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
              ),
            ),
            child: Column(children: [
              Stack(alignment: Alignment.center, children: [
                LevelEmblem(l, size: 64, locked: !have),
                if (!have) const Icon(Icons.lock, size: 18, color: Colors.white70),
              ]),
              const SizedBox(height: 2),
              Text(have ? 'Owned' : '${compact(xpForLevel(l))} XP', style: TextStyle(fontSize: 10, color: have ? C.gold : C.mute)),
            ]),
          );
        },
      ),
    );
  }
}

/// How the ID level works: what gives XP (with daily limits), how much each level needs, and what you get.
class LevelGuideScreen extends StatefulWidget {
  const LevelGuideScreen({super.key});
  @override
  State<LevelGuideScreen> createState() => _LevelGuideScreenState();
}

class _LevelGuideScreenState extends State<LevelGuideScreen> {
  Map<String, dynamic> _r = const {};

  @override
  void initState() {
    super.initState();
    db.from('app_settings').select('value').eq('key', 'xp_rules').maybeSingle().then((v) {
      if (mounted && v != null) setState(() => _r = Map<String, dynamic>.from(v['value'] as Map));
    }, onError: (_) {});
  }

  num _n(String k, num d) => (_r[k] as num?) ?? d;

  @override
  Widget build(BuildContext context) {
    final rows = <(IconData, String, String, String)>[
      (Icons.card_giftcard, 'Send gifts', '1 XP for every ${grouped(_n('gift_coins_per_xp', 20000))} coins', 'No limit'),
      (Icons.diamond, 'Receive gifts', '1 XP for every ${grouped(_n('received_diamonds_per_xp', 20000))} diamonds', 'No limit'),
      (Icons.add_card, 'Buy coins', '1 XP for every ${grouped(_n('buy_coins_per_xp', 20000))} coins', 'No limit'),
      (Icons.casino, 'Play games', '1 XP for every ${grouped(_n('bet_coins_per_xp', 100000))} coins bet', 'Up to ${_n('bet_daily_cap', 500)} XP a day'),
      (Icons.event_available, 'Daily check-in', '${_n('checkin', 20)} XP', 'Once a day'),
      (Icons.task_alt, 'Diamond tasks', '${_n('diamond_task', 10)} XP each', 'No limit'),
      (Icons.mic, 'Go on mic', '${_n('mic', 5)} XP each time', 'Up to ${_n('mic_daily_cap', 30)} XP a day'),
      (Icons.meeting_room, 'Join a room', '${_n('join', 5)} XP', 'Up to ${_n('join_daily_cap', 10)} XP a day'),
      (Icons.chat, 'Chat in rooms', '${_n('chat', 1)} XP a message', 'Up to ${_n('chat_daily_cap', 30)} XP a day'),
      (Icons.videocam, 'Post a reel', '${_n('reel', 20)} XP', 'Up to ${_n('reel_daily_cap', 60)} XP a day'),
      (Icons.person_add, 'New follower', '${_n('follower', 2)} XP', 'Up to ${_n('follower_daily_cap', 40)} XP a day'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('How levels work')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 30), children: [
        const Text('Your ID level goes from Lv 1 to Lv 100. You earn XP (experience points) from everything you do in Adda. When your XP passes the next step, you level up straight away and get that level\'s badge for free.',
            style: TextStyle(height: 1.4)),
        const Section('1. How you earn XP'),
        for (final r in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
            child: Row(children: [
              Icon(r.$1, color: C.gold, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(r.$3, style: const TextStyle(fontSize: 12, color: C.mute)),
                ]),
              ),
              Text(r.$4, style: const TextStyle(fontSize: 11, color: C.gold)),
            ]),
          ),
        const Section('2. XP needed for each level'),
        const Text('Each level needs more XP than the one before: Lv N needs 50 × (N − 1)² XP in total.', style: TextStyle(color: C.mute, fontSize: 12)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in const [2, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100])
            Container(
              width: 100,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line)),
              child: Column(children: [
                Text('Lv $l', style: const TextStyle(fontWeight: FontWeight.w900)),
                Text('${grouped(xpForLevel(l))} XP', style: const TextStyle(fontSize: 11, color: C.gold)),
              ]),
            ),
        ]),
        const Section('3. What you get'),
        const Text('• A free badge for every level, 1 to 100 — 100 badges in all.\n'
            '• A new badge design every 10 levels, and one more star for each level inside it.\n'
            '• Your badge shows next to your name everywhere: rooms, chat, profile.\n'
            '• Your level never goes down.', style: TextStyle(height: 1.5)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: [for (final l in const [1, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]) LevelEmblem(l, size: 58)]),
        const Section('Honour badges'),
        const Text('Every day the top 3 gift senders, gift receivers, game players, winners and coin senders of the last 7 days get a gold, silver or bronze honour badge for a week.',
            style: TextStyle(height: 1.4)),
      ]),
    );
  }
}
