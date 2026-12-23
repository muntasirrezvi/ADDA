import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../widgets/common.dart';
import 'games.dart';
import 'ranking_jackpot.dart';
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
        // Ranking Jackpot: VIP players' daily top 15 share a pool from every bet
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RankingJackpotScreen())),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF8A1A3A), Color(0xFF3A0F2A)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFD36B), width: 1.4),
            ),
            child: Row(children: [
              Image.asset('assets/games/sym_77.webp', width: 40, height: 40, errorBuilder: (_, __, ___) => const Text('🎰', style: TextStyle(fontSize: 30))),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ranking Jackpot', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFFFFD36B))),
                  Text('VIP players: top 15 of the day share the jackpot', style: TextStyle(fontSize: 12, color: Colors.white70)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFFFFD36B)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        const Section('Coin games'),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth > 560 ? 3 : 2;
          final w = (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [for (final g in luckyGames) SizedBox(width: w, child: _GameCard(game: g, onTap: () => _play(context, g)))]);
        }),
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

/// One coin game: big picture, name and how it pays, on the game's own colour.
class _GameCard extends StatelessWidget {
  const _GameCard({required this.game, required this.onTap});
  final LuckyGame game;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: game.title,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
            decoration: tint(game.color),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              art(game.image, size: 92),
              const SizedBox(height: 10),
              Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(game.short, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ]),
          ),
        ),
      );
}
