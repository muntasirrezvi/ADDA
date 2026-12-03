import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games.dart';
import 'games_kit.dart';
import 'wallet_screen.dart';

/// The Games tab: lucky games anyone can play on their own, any time.
/// Party games need friends, so they live inside rooms.
class GamesTab extends StatelessWidget {
  const GamesTab({super.key, required this.openRooms});
  final VoidCallback openRooms;

  Future<void> _play(BuildContext context, LuckyGame g) async {
    final minBet = await gamesGate(context);
    if (minBet == null || !context.mounted) return;
    Sfx.play('pop');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => g.open(minBet, null)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Games'),
        actions: [
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.gold2)),
              child: Row(children: [
                ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => CoinText(compact(c), size: 14)),
                const SizedBox(width: 4),
                const Icon(Icons.add_circle, color: C.gold, size: 18),
              ]),
            ),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
        const Text('Play solo — no room needed. Results are drawn on our server, fair for everyone.', style: TextStyle(color: C.mute, fontSize: 12)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 16,
          crossAxisSpacing: 6,
          childAspectRatio: .76,
          children: [for (final g in luckyGames) Center(child: GameIcon(title: g.title, image: g.image, sub: g.short, color: g.color, size: 64, onTap: () => _play(context, g)))],
        ),
        const Section('Party games'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF2A1F5A), Color(0xFF120D24)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final a in const ['lk_pin_red', 'carrom', 'luckybag', 'bottle', 'vs']) Padding(padding: const EdgeInsets.only(right: 4), child: art(a, size: 40)),
            ]),
            const SizedBox(height: 10),
            const Text('Ludo, Carrom, Lucky Bag, PK Battle and Spin the Bottle', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('These are played live with other people, so they start inside a voice room. Join or create a room, then tap the games button.', style: TextStyle(color: C.mute, fontSize: 12)),
            const SizedBox(height: 10),
            GoldButton(label: 'Find a room to play', icon: Icons.mic_external_on, onTap: openRooms),
          ]),
        ),
      ]),
    );
  }
}
