import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx, GameHudBar;

/// Super Ace: 5 reels x 4 rows of cards, 1024 ways. Winning cards vanish and new ones drop;
/// every cascade raises the multiplier x1 → x2 → x3 → x5.
class SuperAce extends StatefulWidget {
  const SuperAce({super.key, required this.minBet});
  final int minBet;
  @override
  State<SuperAce> createState() => _SuperAceState();
}

const _bets = [10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000, 20000000, 50000000, 100000000, 200000000];
const _syms = ['S', 'C', 'H', 'D', 'J', 'Q', 'K', 'A', 'W'];

class _SuperAceState extends State<SuperAce> with TickerProviderStateMixin {
  final _rnd = math.Random();
  late List<String> _grid = List.generate(20, (_) => _syms[_rnd.nextInt(8)]);
  List<bool> _hit = List.filled(20, false);
  int _mult = 1;
  int _betIdx = 3;
  bool _busy = false, _auto = false, _turbo = false;
  int _win = 0, _stepWin = 0, _today = 0;
  Map<String, dynamic>? _chests;
  int _dropKey = 0, _burst = 0;
  bool _shuffling = false;
  late final _shuf = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), animationBehavior: AnimationBehavior.preserve);
  late final _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 500), animationBehavior: AnimationBehavior.preserve);

  int get _bet => _bets[_betIdx];

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    _betIdx = math.max(3, _bets.indexWhere((b) => b >= widget.minBet)).clamp(0, _bets.length - 1);
    App.i.rpc('game_chests_info', {'p_game': 'superace'}).then((r) {
      if (mounted) setState(() => _chests = Map<String, dynamic>.from(r as Map));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _glow.dispose();
    _shuf.dispose();
    super.dispose();
  }

  Duration _d(int ms) => Duration(milliseconds: _turbo ? ms ~/ 2 : ms);

  Future<void> _spin() async {
    if (_busy) return;
    if (App.i.coins.value < _bet) {
      setState(() => _auto = false);
      return toast(context, 'Not enough coins', bad: true);
    }
    setState(() {
      _busy = true;
      _win = 0;
      _stepWin = 0;
      _mult = 1;
      _hit = List.filled(20, false);
      _shuffling = true;
    });
    _shuf.repeat();
    App.i.coins.value -= _bet;
    Sfx.play('whoosh', volume: .5);
    Map<String, dynamic>? r;
    try {
      r = Map<String, dynamic>.from(await App.i.rpc('slot_ace_spin', {'p_bet': _bet}) as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (_turbo) {
      await Future.delayed(const Duration(milliseconds: 250));
    } else {
      await Future.delayed(const Duration(milliseconds: 700));
    }
    if (mounted) {
      _shuf.stop();
      setState(() => _shuffling = false);
    }
    if (r == null || !mounted) {
      App.i.coins.value += _bet;
      if (mounted) setState(() => _busy = _auto = false);
      return;
    }
    final steps = List<Map>.from(r['steps'] as List);
    var running = 0;
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      setState(() {
        _grid = [for (final x in s['grid'] as List) '$x'];
        _hit = List.filled(20, false);
        _mult = (s['mult'] as num).toInt();
        _dropKey++;
      });
      Sfx.play('tick', volume: .5);
      await Future.delayed(_d(i == 0 ? 650 : 520));
      if (!mounted) return;
      final w = (s['win'] as num).toInt();
      if (w == 0) break;
      running += w;
      setState(() {
        _hit = [for (final x in s['hit'] as List) x == true];
        _stepWin = w;
        _win = running;
        _burst++;
      });
      _glow.repeat(reverse: true);
      Sfx.play('coin');
      await Future.delayed(_d(900));
      if (!mounted) return;
      _glow.stop();
    }
    if (!mounted) return;
    final payout = (r['payout'] as num).toInt();
    setState(() {
      _win = payout;
      _busy = false;
      _chests = Map<String, dynamic>.from(r!['chests'] as Map);
      _today = (r['today'] as num? ?? 0).toInt();
    });
    if (payout > 0) {
      Sfx.play(payout >= _bet * 10 ? 'win' : 'coin');
      coinsAfterReveal((r['coins'] as num).toInt(), delayMs: 400);
      if (payout >= _bet * 10) await showBigWin(context, payout, _bet);
    } else {
      App.i.coins.value = (r['coins'] as num).toInt();
    }
    if (_auto && mounted) {
      await Future.delayed(_d(400));
      if (_auto && mounted) unawaited(_spin());
    }
  }

  @override
  Widget build(BuildContext context) {
    const w = 400.0;
    const cell = (w - 40) / 5;
    return Scaffold(
      backgroundColor: const Color(0xFF041E12),
      body: DesignStage(
        width: 400,
        height: 860,
        background: Stack(children: [
          Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(center: Alignment(0, -.3), radius: 1.2, colors: [Color(0xFF1E7A4A), Color(0xFF0A4A2A), Color(0xFF041E12)]),
            ),
          ),
          const Positioned(left: 0, right: 0, top: -140, height: 440, child: Rays(color: Color(0xFFFFE08A), opacity: .22, count: 16)),
          const Positioned.fill(child: Sparkles(count: 28, color: Color(0xFFFFE9A8))),
        ]),
        child: Stack(children: [
          Column(children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back, color: Colors.white)),
              const Spacer(),
              const LiveCoins(size: 17),
              const Spacer(),
              IconButton(onPressed: _help, icon: const Icon(Icons.help_outline, color: Colors.white)),
            ]),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Align(alignment: Alignment.center, child: GameHudBar(game: 'superace', maxText: 230))),
            const GoldTitle('SUPER ACE', size: 38),
            const SizedBox(height: 6),
            // multiplier bar
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final m in const [1, 2, 3, 5])
                AnimatedScale(
                  scale: m == _mult ? 1.15 : 1,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.elasticOut,
                  child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: m == _mult ? const [Color(0xFFFFE08A), Color(0xFFE08A1E)] : const [Color(0xFF2A5A3A), Color(0xFF14321F)]),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: m == _mult ? Colors.white : const Color(0xFFC98A1E)),
                    boxShadow: m == _mult ? const [BoxShadow(color: Color(0xAAFFD36B), blurRadius: 12)] : null,
                  ),
                  child: Text('x$m', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: m == _mult ? const Color(0xFF4A2A06) : const Color(0xFFFFD36B))),
                ),
                ),
            ]),
            const SizedBox(height: 8),
            // reels
            Stack(children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFD36B), Color(0xFF8A5A12), Color(0xFFFFD36B)]),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Container(
                decoration: BoxDecoration(color: const Color(0xFF062A18), borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.all(2),
                child: Row(children: [
                  for (var c = 0; c < 5; c++)
                    Expanded(
                      child: Column(children: [
                        for (var r = 0; r < 4; r++) SizedBox(height: cell * 1.24, child: _card(c * 4 + r, r)),
                      ]),
                    ),
                ]),
              ),
            ),
            Positioned.fill(left: 10, right: 10, child: Marquee(fast: _busy, radius: 14, spacing: 19, color: const Color(0xFFFFF1B8))),
            if (_burst > 0 && _win > 0) Positioned.fill(child: CoinBurst(key: ValueKey('ab$_burst'), count: 18, origin: const Alignment(0, -.1))),
            ]),
            const SizedBox(height: 8),
            SizedBox(
              height: 46,
              child: Center(
                child: _win > 0
                    ? TweenAnimationBuilder<double>(
                        key: ValueKey(_win),
                        tween: Tween(begin: (_win - _stepWin).toDouble(), end: _win.toDouble()),
                        duration: const Duration(milliseconds: 700),
                        builder: (_, v, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                          const Text('WIN  ', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFD36B), fontSize: 20)),
                          CoinText(grouped(v.round()), size: 26),
                        ]),
                      )
                    : Text(_busy ? 'Good luck!' : "Today's win ${compact(_today)}", style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(children: [
                _pill(Icons.remove, _busy ? null : () => setState(() => _betIdx = math.max(0, _betIdx - 1))),
                Expanded(
                  child: Column(children: [
                    const Text('BET', style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
                    CoinText(compact(_bet), size: 20),
                  ]),
                ),
                _pill(Icons.add, _busy ? null : () => setState(() => _betIdx = math.min(_bets.length - 1, _betIdx + 1))),
                const SizedBox(width: 12),
                Pulse(
                  on: !_busy,
                  radius: 92,
                  color: const Color(0xFF7CF5B5),
                  child: GestureDetector(
                  onTap: _busy ? null : _spin,
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(colors: [Color(0xFF6AE08A), Color(0xFF1E8A4A), Color(0xFF0A4A22)]),
                      border: Border.all(color: const Color(0xFFFFD36B), width: 4),
                      boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 4))],
                    ),
                    child: _busy ? const Padding(padding: EdgeInsets.all(26), child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)) : const Icon(Icons.play_arrow_rounded, size: 60, color: Colors.white),
                  ),
                ),
                ),
                const SizedBox(width: 12),
                Column(children: [
                  _toggle('TURBO', _turbo, () => setState(() => _turbo = !_turbo)),
                  const SizedBox(height: 6),
                  _toggle(_auto ? 'STOP' : 'AUTO', _auto, () {
                    setState(() => _auto = !_auto);
                    if (_auto && !_busy) _spin();
                  }),
                ]),
              ]),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 8), child: ChestBar(state: _chests, onClaim: (lv) async {
              final r = await claimChest(context, 'superace', lv);
              if (r != null && mounted) setState(() => _chests = r);
            })),
          ]),
        ]),
      ),
    );
  }

  Widget _card(int i, int row) {
    final hit = _hit[i];
    return TweenAnimationBuilder<double>(
      key: ValueKey('c$i-$_dropKey'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: (_turbo ? 180 : 320) + (3 - row) * 40 + (i ~/ 4) * 30),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Transform.translate(offset: Offset(0, -60 * (1 - t)), child: Opacity(opacity: t.clamp(0, 1), child: child)),
      child: AnimatedBuilder(
        animation: _glow,
        builder: (_, child) => Transform.scale(
          scale: hit ? 1 + _glow.value * .08 : 1,
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              boxShadow: hit ? [BoxShadow(color: const Color(0xFFFFD36B).withValues(alpha: .4 + .5 * _glow.value), blurRadius: 14, spreadRadius: 1)] : null,
            ),
            child: child,
          ),
        ),
        child: AnimatedBuilder(
          animation: _shuf,
          builder: (_, child) {
            if (!_shuffling) return child!;
            final a = (_shuf.value + (i % 5) * .13) % 1;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .002)
                ..rotateY(a * math.pi * 2),
              child: Opacity(opacity: .85, child: child),
            );
          },
          child: Stack(fit: StackFit.expand, children: [
            art('ace_${_grid[i]}', fit: BoxFit.contain),
            if (hit)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFFE08A), width: 2.5),
                  gradient: LinearGradient(colors: [Colors.white.withValues(alpha: .0), Colors.white.withValues(alpha: .28), Colors.white.withValues(alpha: .0)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF14321F), border: Border.all(color: const Color(0xFFC98A1E), width: 2)),
          child: Icon(icon, color: onTap == null ? Colors.white30 : const Color(0xFFFFD36B)),
        ),
      );

  Widget _toggle(String l, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(colors: on ? const [Color(0xFFFFE08A), Color(0xFFE08A1E)] : const [Color(0xFF2A5A3A), Color(0xFF14321F)]),
            border: Border.all(color: const Color(0xFFC98A1E)),
          ),
          child: Text(l, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: on ? const Color(0xFF4A2A06) : Colors.white)),
        ),
      );

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Super Ace'),
          content: const SingleChildScrollView(
            child: Text('5 reels × 4 rows, 1024 ways: matching cards on 3, 4 or 5 reels next to each other from the left win, in any row. The joker is wild.\n\n'
                'Winning cards vanish and new ones drop in. Each new win in a row raises the multiplier: x1, x2, x3, then x5.\n\nVirtual coins only — no real money.'),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}
