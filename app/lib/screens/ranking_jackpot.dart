import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show Sfx;
import 'social_vip.dart' show PremiumScreen;

/// Ranking Jackpot (like Yari): part of every game bet fills today's pool. VIP players are ranked by coins
/// played; the top 15 share the pool. Yesterday's winners collect here.
class RankingJackpotScreen extends StatefulWidget {
  const RankingJackpotScreen({super.key});
  @override
  State<RankingJackpotScreen> createState() => _RankingJackpotScreenState();
}

class _RankingJackpotScreenState extends State<RankingJackpotScreen> {
  bool _yesterday = false;
  Map<String, dynamic>? _d;
  Timer? _tick;
  int _left = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _left > 0) setState(() => _left--);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('game_jackpot', {'p_yesterday': _yesterday});
      if (!mounted || r is! Map) return;
      setState(() {
        _d = Map<String, dynamic>.from(r);
        _left = (_d!['ends_in'] as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> _claim() async {
    setState(() => _busy = true);
    try {
      final r = await App.i.rpc('game_jackpot_claim');
      Sfx.play('win');
      if (mounted && r is Map) toast(context, 'Top ${r['rank']}! +${compact(r['coins'] as num? ?? 0)} coins 🎉');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _hms(int s) => '${(s ~/ 3600).toString().padLeft(2, '0')}:${(s % 3600 ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final d = _d;
    const gold = Color(0xFFFFD36B);
    final ranks = ((d?['ranks'] as List?) ?? const []).whereType<Map>().toList();
    final mine = ranks.where((r) => r['user_id'] == myId).firstOrNull;
    final minVip = (d?['min_vip'] as num?)?.toInt() ?? 3;
    final myVip = (d?['my_vip'] as num?)?.toInt() ?? 0;
    final pool = '${d?['pool'] ?? 0}'.padLeft(10, '0');
    return Scaffold(
      backgroundColor: const Color(0xFF3A0F2A),
      appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('Ranking Jackpot')),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : Column(children: [
              // pool counter
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF8A1A3A), Color(0xFF5A0A2A)]),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: gold, width: 2),
                  boxShadow: [BoxShadow(color: gold.withValues(alpha: .35), blurRadius: 14)],
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Image.asset('assets/games/coin.webp', width: 26),
                  const SizedBox(width: 6),
                  for (final ch in pool.split(''))
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      width: 22,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFF2A0414), borderRadius: BorderRadius.circular(5)),
                      child: Text(ch, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: gold)),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              if (!_yesterday) Text('⏱  ${_hms(_left)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text('Only VIP $minVip+ can join; top 15 by coins played in games share the jackpot',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                  child: Column(children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Row(children: [
                        SizedBox(width: 44, child: Text('Rank', style: TextStyle(color: Colors.white60, fontSize: 12))),
                        Expanded(child: Text('Name', style: TextStyle(color: Colors.white60, fontSize: 12))),
                        Text('Coins played', style: TextStyle(color: Colors.white60, fontSize: 12)),
                      ]),
                    ),
                    Expanded(
                      child: ranks.isEmpty
                          ? const Center(child: Text('No VIP players yet. Play a game to get on the list!', style: TextStyle(color: Colors.white54)))
                          : ListView.builder(
                              itemCount: ranks.length,
                              itemBuilder: (_, i) => _row(ranks[i]),
                            ),
                    ),
                    // my row
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [gold.withValues(alpha: .25), gold.withValues(alpha: .08)]),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                      ),
                      child: myVip < minVip
                          ? Row(children: [
                              Expanded(child: Text('Become VIP $minVip to join the jackpot ranking', style: const TextStyle(fontWeight: FontWeight.w700))),
                              TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen())), child: const Text('Get VIP', style: TextStyle(color: gold, fontWeight: FontWeight.w900))),
                            ])
                          : Row(children: [
                              Text(mine != null ? '#${mine['rank']}' : '99+', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                              const SizedBox(width: 10),
                              Expanded(child: Text(mine != null ? 'Prize ${compact(mine['prize'] as num? ?? 0)} coins' : 'Play more to get in the top 15', style: const TextStyle(fontWeight: FontWeight.w700))),
                              if (_yesterday && mine != null)
                                d['claimed'] == true
                                    ? const Text('Collected ✓', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800))
                                    : ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF3A1A00)),
                                        onPressed: _busy ? null : _claim,
                                        child: const Text('Collect', style: TextStyle(fontWeight: FontWeight.w900)),
                                      ),
                            ]),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Row(children: [
                  for (final y in [false, true])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _yesterday == y ? gold : Colors.white12,
                            foregroundColor: _yesterday == y ? const Color(0xFF3A1A00) : Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            setState(() {
                              _yesterday = y;
                              _d = null;
                            });
                            _load();
                          },
                          child: Text(y ? 'Yesterday' : 'Today', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
    );
  }

  Widget _row(Map r) {
    final rank = (r['rank'] as num? ?? 0).toInt();
    final me = r['user_id'] == myId;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: me ? const Color(0xFFFFD36B).withValues(alpha: .14) : Colors.white.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        SizedBox(width: 36, child: Text(rank <= 3 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        Avatar(profile: Map<String, dynamic>.from(r), size: 32, decor: false),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['username'] ?? 'Someone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Prize ${compact(r['prize'] as num? ?? 0)}', style: const TextStyle(fontSize: 11, color: Color(0xFFFFD36B))),
          ]),
        ),
        Image.asset('assets/games/coin.webp', width: 14),
        const SizedBox(width: 4),
        Text(compact(r['played'] as num? ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}
