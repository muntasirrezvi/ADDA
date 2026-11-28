import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show Sfx;

/// Shared engine for "live" coin games: everyone bets in the same 35 s round
/// (25 s betting, 10 s show) and the server picks one result.
mixin LiveRound<T extends StatefulWidget> on State<T> {
  String get liveGame;
  int get minBet;

  Map<String, dynamic>? live;
  int chip = 1000;
  int _offset = 0;
  Timer? _tick, _poll;
  bool _busy = false;
  int revealedRound = -1;
  bool revealed = false;
  final Map<String, int> _pending = {};
  int _lastLeft = -1;

  int get nowMs => DateTime.now().millisecondsSinceEpoch + _offset;
  String get phase => '${live?['phase'] ?? 'bet'}';
  int get round => (live?['round'] as num? ?? 0).toInt();
  int get betUntil => (live?['bet_until_ms'] as num? ?? 0).toInt();
  int get endsMs => (live?['ends_ms'] as num? ?? 0).toInt();
  int get secondsLeft => ((((phase == 'bet' ? betUntil : endsMs) - nowMs) / 1000).ceil()).clamp(0, 99);
  Map<String, dynamic>? get chests => live?['chests'] as Map<String, dynamic>?;
  int get todayWin => (chests?['win'] as num? ?? 0).toInt();
  List get history => (live?['history'] as List?) ?? const [];
  int mine(String id) => ((live?['my_bets'] as Map?)?[id] as num? ?? 0).toInt() + (_pending[id] ?? 0);
  int total(String id) => ((live?['all_bets'] as Map?)?[id] as num? ?? 0).toInt();

  /// called once per round when the result arrives; play the animation, then call [finishReveal]
  Future<void> onResult(String result);

  void startLive() {
    App.i.holdCoins(true);
    chip = casinoChips.firstWhere((c) => c >= minBet, orElse: () => casinoChips.first);
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _load(quiet: true));
  }

  void stopLive() {
    App.i.holdCoins(false);
    _tick?.cancel();
    _poll?.cancel();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      final s = Map<String, dynamic>.from(await App.i.rpc('wheel_state', {'p_game': liveGame}) as Map);
      if (!mounted) return;
      _offset = (s['now_ms'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
      final c = s['coins'] as num?;
      if (c != null && (s['phase'] != 'show' || revealed)) App.i.coins.value = c.toInt();
      final isNew = (s['round'] as num).toInt() != round;
      setState(() {
        live = s;
        if (isNew) revealed = false;
      });
      if (s['phase'] == 'show' && s['result'] != null && revealedRound != round) {
        revealedRound = round;
        unawaited(onResult('${s['result']}'));
      }
    } catch (e) {
      if (!quiet && mounted) toast(context, errText(e), bad: true);
    } finally {
      _busy = false;
    }
  }

  void _onTick() {
    if (live == null) return;
    if (phase == 'bet' && nowMs >= betUntil) {
      _load(quiet: true);
    } else if (nowMs >= endsMs + 300) {
      _load(quiet: true);
    }
    final left = secondsLeft;
    if (phase == 'bet' && left <= 3 && left >= 1 && left != _lastLeft) Sfx.play('tick', volume: .4);
    _lastLeft = left;
    if (mounted) setState(() {});
  }

  /// the result animation is done: show my win and release the held balance
  void finishReveal() {
    if (!mounted) return;
    final me = live?['me'] as Map?;
    final win = (me?['win'] as num? ?? 0).toInt();
    Sfx.play(win > 0 ? 'win' : (me == null ? 'pop' : 'lose'));
    setState(() => revealed = true);
    final c = live?['coins'] as num?;
    if (c != null) coinsAfterReveal(c.toInt(), delayMs: 900);
  }

  int get myWin => ((live?['me'] as Map?)?['win'] as num? ?? 0).toInt();
  int get myBetTotal => ((live?['me'] as Map?)?['bet'] as num? ?? 0).toInt();

  Future<void> placeBet(String item) async {
    if (phase != 'bet') return toast(context, 'Betting is closed — wait for the next round');
    if (App.i.coins.value < chip) return toast(context, 'Not enough coins', bad: true);
    Sfx.play('pop', volume: .6);
    setState(() => _pending[item] = (_pending[item] ?? 0) + chip);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet', {'p_game': liveGame, 'p_item': item, 'p_amount': chip}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      if (mounted) setState(() => live = {...?live, 'my_bets': r['my_bets'], 'chests': r['chests']});
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _pending[item] = (_pending[item] ?? chip) - chip);
    }
  }

  Widget chipRow({Color bg = const Color(0x33000000)}) => SizedBox(
        height: 74,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          for (final c in casinoChips.where((c) => c >= minBet))
            GestureDetector(
              onTap: () {
                Sfx.play('pop', volume: .5);
                setState(() => chip = c);
              },
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: PokerChip(value: c, selected: c == chip)),
            ),
        ]),
      );

  Widget chestRow() => ChestBar(state: chests, onClaim: (lv) async {
        final r = await claimChest(context, liveGame, lv);
        if (r != null && mounted) setState(() => live = {...?live, 'chests': r});
      });
}
