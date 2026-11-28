import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx;

/// Super Ace: 5 reels x 4 rows of cards, 1024 ways. Winning cards vanish and new ones drop;
/// every cascade raises the multiplier x1 → x2 → x3 → x5.
class SuperAce extends StatefulWidget {
  const SuperAce({super.key, required this.minBet});
  final int minBet;
  @override
  State<SuperAce> createState() => _SuperAceState();
}

const _bets = [1000, 2000, 5000, 10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000];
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
  int _dropKey = 0;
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
    });
    App.i.coins.value -= _bet;
    Sfx.play('whoosh', volume: .5);
    Map<String, dynamic>? r;
    try {
      r = Map<String, dynamic>.from(await App.i.rpc('slot_ace_spin', {'p_bet': _bet}) as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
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
      });
      _glow.repeat(reverse: true);
      Sfx.play('coin');
      await Future.delayed(_d(900));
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
      if (payout >= _bet * 10) await _bigWin(payout);
    } else {
      App.i.coins.value = (r['coins'] as num).toInt();
    }
    if (_auto && mounted) {
      await Future.delayed(_d(400));
      if (_auto && mounted) unawaited(_spin());
    }
  }

  Future<void> _bigWin(int v) async {
    final nav = Navigator.of(context);
    unawaited(Future.delayed(const Duration(milliseconds: 2600), () {
      if (nav.canPop()) nav.maybePop();
    }));
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'win',
      barrierColor: Colors.black54,
      pageBuilder: (_, __, ___) => Center(
        child: Material(
          color: Colors.transparent,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF6D8), Color(0xFFF2B83A), Color(0xFFC0620A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
              child: Text(v >= _bet * 30 ? 'SUPER WIN' : 'BIG WIN', style: serif(54, color: Colors.white).copyWith(letterSpacing: 2)),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v.toDouble()),
              duration: const Duration(milliseconds: 1800),
              builder: (_, x, __) => CoinText(grouped(x.round()), size: 34),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final cell = (w - 40) / 5;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -.3), radius: 1.2, colors: [Color(0xFF1E7A4A), Color(0xFF0A4A2A), Color(0xFF041E12)]),
        ),
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back, color: Colors.white)),
              const Spacer(),
              const LiveCoins(size: 17),
              const Spacer(),
              IconButton(onPressed: _help, icon: const Icon(Icons.help_outline, color: Colors.white)),
            ]),
            ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF1B8), Color(0xFFE9A020), Color(0xFF8A4A0A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
              child: Text('SUPER ACE', style: serif(38, color: Colors.white).copyWith(letterSpacing: 4, shadows: const [Shadow(color: Colors.black, blurRadius: 10)])),
            ),
            const SizedBox(height: 6),
            // multiplier bar
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final m in const [1, 2, 3, 5])
                AnimatedContainer(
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
            ]),
            const SizedBox(height: 8),
            // reels
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.all(6),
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
                        for (var r = 0; r < 4; r++) SizedBox(height: cell * 1.28, child: _card(c * 4 + r, r)),
                      ]),
                    ),
                ]),
              ),
            ),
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
                GestureDetector(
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
        ),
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
        child: art('ace_${_grid[i]}', fit: BoxFit.contain),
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
