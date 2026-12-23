import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show Sfx;

/// Shared engine for "live" coin games: everyone bets in the same 35 s round
/// (25 s betting, 10 s show) and the server picks one result.
/// only the preview test sets this
Future<dynamic> Function(String fn)? liveRpcForTests;

mixin LiveRound<T extends StatefulWidget> on State<T> {
  String get liveGame;
  int get minBet;

  Map<String, dynamic>? live;
  int chip = 1000;
  int _offset = 0;
  Timer? _tick, _poll;
  int _fails = 0;
  DateTime _retryAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  int revealedRound = -1;
  bool revealed = false;
  final Map<String, int> _pending = {};
  int _lastLeft = -1;

  int get nowMs => DateTime.now().millisecondsSinceEpoch + _offset;
  String get phase => '${live?['phase'] ?? 'bet'}';

  /// Betting really open (the last half second is kept free; see greedy_live).
  bool get betOpen => phase == 'bet' && (betUntil == 0 || nowMs < betUntil - 500);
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
    // after a failure wait before trying again (a bad answer must not turn into a request every tick)
    if (quiet && DateTime.now().isBefore(_retryAt)) return;
    _busy = true;
    try {
      final s = Map<String, dynamic>.from(await (liveRpcForTests?.call('wheel_state') ?? App.i.rpc('wheel_state', {'p_game': liveGame})) as Map);
      _fails = 0;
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
      _fails++;
      _retryAt = DateTime.now().add(Duration(seconds: _fails >= 5 ? 30 : 1 << _fails));
      if (_fails == 5 && mounted) {
        toast(context, 'This game is not available right now', bad: true);
      } else if (!quiet && mounted) {
        toast(context, errText(e), bad: true);
      }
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
    final bet = (me?['bet'] as num? ?? 0).toInt();
    // a payout smaller than the bet is still a loss
    Sfx.play(win > bet ? 'win' : (me == null ? 'pop' : 'lose'));
    setState(() => revealed = true);
    final c = live?['coins'] as num?;
    if (c != null) coinsAfterReveal(c.toInt(), delayMs: 900);
  }

  int get myWin => ((live?['me'] as Map?)?['win'] as num? ?? 0).toInt();
  /// what I have on the table this round right now, counting taps still on their way to the server
  int get roundBet {
    final ids = {...(((live?['my_bets'] as Map?) ?? const {}).keys.map((k) => '$k')), ..._pending.keys};
    return ids.fold(0, (t, id) => t + mine(id));
  }

  int get myBetTotal => ((live?['me'] as Map?)?['bet'] as num? ?? 0).toInt();

  Future<void> placeBet(String item) async {
    if (!betOpen) return toast(context, 'Betting is closed — wait for the next round');
    final waiting = _pending.values.fold<int>(0, (a, v) => a + v);
    if (App.i.coins.value < waiting + chip) return toast(context, 'Not enough coins', bad: true);
    Sfx.play('pop', volume: .6);
    setState(() => _pending[item] = (_pending[item] ?? 0) + chip);
    _outbox[item] = (_outbox[item] ?? 0) + chip;
    _flushBets();
  }

  /// Taps waiting to be sent. Only one bet request is on its way at a time; fast taps go together in the next
  /// one, so a fast tapper never ties up many database connections at once.
  final Map<String, int> _outbox = {};
  bool _sending = false;

  Future<void> _flushBets() async {
    if (_sending || _outbox.isEmpty) return;
    _sending = true;
    final batch = Map<String, int>.from(_outbox);
    _outbox.clear();
    try {
      if (!betOpen) throw Exception('betting is closed');
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet_many', {'p_game': liveGame, 'p_bets': batch}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      if (mounted) setState(() => live = {...?live, 'my_bets': r['my_bets'], 'chests': r['chests']});
    } catch (e) {
      if (mounted) {
        final closed = errText(e).toLowerCase().contains('betting is closed');
        toast(context, closed ? 'Betting closed — your coins were not taken. Bet in the next round' : errText(e), bad: !closed);
      }
    } finally {
      if (mounted) {
        setState(() {
          for (final e in batch.entries) {
            final left = (_pending[e.key] ?? e.value) - e.value;
            if (left > 0) {
              _pending[e.key] = left;
            } else {
              _pending.remove(e.key);
            }
          }
        });
      }
      _sending = false;
      if (_outbox.isNotEmpty && mounted) _flushBets();
    }
  }

  /// all my bets in this round (only while betting is open)
  int get myOpenBets => ((live?['my_bets'] as Map?)?.values ?? const []).fold<int>(0, (a, v) => a + (v as num).toInt());

  /// take back my bets while the timer is still running
  Future<void> withdrawBets([String? item]) async {
    if (phase != 'bet') return toast(context, 'Betting is closed — bets can only be taken back before the timer ends');
    final total = item == null ? myOpenBets : mine(item);
    if (total <= 0) return toast(context, 'You have no bets in this round');
    final yes = await confirm(context, item == null ? 'Take back all your bets?' : 'Take back this bet?', '${item == null ? 'Tip: hold down on one item to take back only that bet. ' : ''}You get ${grouped(total)} coins back. Bets that opened a reward chest today take that chest back too.', yes: 'Take back');
    if (!yes || !mounted) return;
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_withdraw', {'p_game': liveGame, 'p_item': item}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('coin');
      if (mounted) {
        setState(() => live = {...?live, 'my_bets': r['my_bets'], 'chests': r['chests']});
        toast(context, '${grouped((r['refunded'] as num).toInt())} coins back');
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  /// coins on the table this round, live
  int get roundTotal => myOpenBets + _pending.values.fold<int>(0, (a, v) => a + v);

  /// take back only the newest bet, then the one before it…
  Future<void> undoBet() async {
    if (phase != 'bet') return toast(context, 'Betting is closed — bets can only be taken back before the timer ends');
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_undo', {'p_game': liveGame}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('coin', volume: .6);
      if (mounted) setState(() => live = {...?live, 'my_bets': r['my_bets'], 'chests': r['chests']});
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Widget withdrawChip() => GestureDetector(
        onTap: withdrawBets,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFE85A4A), Color(0xFF9A1420)]),
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: const Color(0xFFFFD36B), width: 1.5),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.undo, size: 18, color: Colors.white),
            SizedBox(width: 4),
            Text('Withdraw all', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
          ]),
        ),
      );

  Widget chipRow({Color bg = const Color(0x33000000)}) => SizedBox(
        height: 74,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          Center(child: Padding(padding: const EdgeInsets.only(right: 4), child: RoundBetPill(total: roundTotal))),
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
