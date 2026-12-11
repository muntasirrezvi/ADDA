import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx, GameHudBar;
import 'live_round.dart';

/// Live fruit board: 9 boxes (Watermelon x2 · Mango x2 around the edge, 77 x8 in the middle).
/// A light runs round the boxes and stops on the winner. Rounds run by themselves every 35 seconds.
class Fruit777 extends StatefulWidget {
  const Fruit777({super.key, required this.minBet});
  final int minBet;
  @override
  State<Fruit777> createState() => _Fruit777State();
}

// 3 x 3 board, row by row; the light runs round the 8 outer boxes, 77 sits in the middle
const _board = ['watermelon', 'mango', 'watermelon', 'mango', 'seven', 'mango', 'watermelon', 'mango', 'watermelon'];
const _ring = [0, 1, 2, 5, 8, 7, 6, 3];
const _art = {'watermelon': 'fruit_watermelon', 'mango': 'food_mango', 'seven': 'sym_77'};
const _mult = {'watermelon': 2, 'seven': 8, 'mango': 2};

class _Fruit777State extends State<Fruit777> with TickerProviderStateMixin, LiveRound<Fruit777> {
  @override
  String get liveGame => 'fruit777';
  @override
  int get minBet => widget.minBet;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200), animationBehavior: AnimationBehavior.preserve);
  late final _lights = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), animationBehavior: AnimationBehavior.preserve)..repeat();
  int _start = 0; // ring position the light starts from
  int _steps = 0; // ring steps this round
  bool _toCentre = false;
  int _lit = -1; // board box that is lit (-1 none)
  String? _winner;

  @override
  void initState() {
    super.initState();
    startLive();
  }

  @override
  void dispose() {
    stopLive();
    _spin.dispose();
    _lights.dispose();
    super.dispose();
  }

  @override
  Future<void> onResult(String result) async {
    _winner = null;
    _toCentre = result == 'seven';
    // the light does 3 laps, then stops on a box with the winning fruit (77 is reached by jumping to the middle)
    final targets = [for (var i = 0; i < _ring.length; i++) if (_board[_ring[i]] == result) i];
    final end = _toCentre ? math.Random().nextInt(_ring.length) : targets[math.Random().nextInt(targets.length)];
    _start = _lit < 0 ? 0 : math.max(0, _ring.indexOf(_lit));
    _steps = 24 + ((end - _start) % _ring.length + _ring.length) % _ring.length;
    var last = -1;
    void tick() {
      final step = (Curves.easeOutCubic.transform(_spin.value) * _steps).floor();
      if (step != last) {
        last = step;
        setState(() => _lit = _ring[(_start + step) % _ring.length]);
        Sfx.play('tick', volume: .25);
      }
    }

    _spin.addListener(tick);
    await _spin.forward(from: 0);
    _spin.removeListener(tick);
    if (!mounted) return;
    if (_toCentre) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      Sfx.play('tick', volume: .5);
      _lit = 4;
    }
    setState(() => _winner = result);
    finishReveal();
  }

  @override
  Widget build(BuildContext context) {
    const w = 400.0;
    return Scaffold(
      backgroundColor: const Color(0xFF1A0B3A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Fruit 777'),
        actions: [IconButton(icon: const Icon(Icons.help_outline), onPressed: _help), const Padding(padding: EdgeInsets.only(right: 12), child: Center(child: LiveCoins()))],
      ),
      body: DesignStage(
        width: 400,
        height: 820,
        background: Stack(children: [
          Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(center: Alignment(0, -.5), radius: 1.2, colors: [Color(0xFF5A2BB0), Color(0xFF2A1168), Color(0xFF12063A)]),
            ),
          ),
          const Positioned.fill(child: Sparkles(count: 34, color: Color(0xFFE2C8FF))),
        ]),
        child: live == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : Stack(children: [
                ListView(padding: const EdgeInsets.only(bottom: 20), children: [
                  // sound, top-30 and today's winners: its own line above the board, never on it
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                    child: Align(alignment: Alignment.centerLeft, child: GameHudBar(game: 'fruit777', maxText: w * .62)),
                  ),
                  SizedBox(
                    height: w * .92,
                    child: Stack(alignment: Alignment.center, children: [
                      if (_winner != null && revealed) const Positioned.fill(child: Rays(color: Color(0xFFFFE08A), opacity: .4, count: 16)),
                      _boardView(w * .9),
                    ]),
                  ),
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A0B3A),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFE9B949), width: 1.5),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Text('YOUR BET  ', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white70, fontSize: 12)),
                        Text(compact(phase == 'bet' || roundBet > 0 ? roundBet : myBetTotal), style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 16)),
                        Container(width: 1, height: 18, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 12)),
                        const Text("TODAY'S WIN  ", style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white70, fontSize: 12)),
                        Text(compact(todayWin), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFD54F), fontSize: 16)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _results(),
                  const SizedBox(height: 8),
                  _betCards(),
                  const SizedBox(height: 6),
                  chipRow(),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: chestRow()),
                ]),
                if (revealed && phase == 'show' && myBetTotal > 0) Positioned(left: 0, right: 0, top: w * .32, child: _winBanner()),
                if (revealed && phase == 'show' && myWin > 0) Positioned.fill(child: CoinBurst(key: ValueKey('fw${history.length}$myWin'), count: 36, origin: const Alignment(0, -.45), big: myWin >= myBetTotal * 5)),
              ]),
      ),
    );
  }

  Widget _boardView(double size) {
    final bet = phase == 'bet';
    final box = size * .29;
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          // cabinet with running bulbs
          AnimatedBuilder(
            animation: _lights,
            builder: (_, __) => CustomPaint(size: Size.square(size), painter: _Cabinet(_lights.value)),
          ),
          // 9 boxes
          SizedBox.square(
            dimension: box * 3 + 16,
            child: GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [for (var i = 0; i < 9; i++) _box(i, box)],
            ),
          ),
          // timer on top of the cabinet
          Positioned(
            top: 0,
            child: Pulse(
              on: bet && secondsLeft <= 5,
              radius: 30,
              color: const Color(0xFFFF9A3A),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFF9A3A), Color(0xFFC0420A)]),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFFD36B), width: 2),
                ),
                child: Text(bet ? 'BET  ${secondsLeft}s' : (_winner == null ? 'GOOD LUCK' : 'WINNER'),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1.5)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _box(int i, double size) {
    final id = _board[i];
    final lit = _lit == i;
    final won = lit && _winner != null && revealed;
    final centre = i == 4;
    return AnimatedScale(
      duration: const Duration(milliseconds: 120),
      scale: lit ? 1.06 : 1,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: lit ? const [Color(0xFFFFF3B0), Color(0xFFFFB627)] : const [Color(0xFFFFE08A), Color(0xFFB8781A)],
          ),
          boxShadow: [
            if (lit) BoxShadow(color: const Color(0xFFFFE07A).withValues(alpha: won ? .95 : .7), blurRadius: won ? 26 : 16, spreadRadius: won ? 3 : 1),
            const BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3)),
          ],
        ),
        padding: const EdgeInsets.all(3.5),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            gradient: RadialGradient(
              center: const Alignment(0, -.3),
              radius: .95,
              colors: centre
                  ? (lit ? const [Color(0xFFFF6A8A), Color(0xFF9A0A3A)] : const [Color(0xFFD0306A), Color(0xFF5A0628)])
                  : (lit ? const [Color(0xFF8A6AFF), Color(0xFF3A1D9A)] : const [Color(0xFF5A3AC0), Color(0xFF1E0E5A)]),
            ),
          ),
          child: Stack(alignment: Alignment.center, children: [
            // glass shine
            Positioned(top: 3, left: 6, right: 6, height: size * .3, child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .28), Colors.white.withValues(alpha: 0)])))),
            Padding(padding: EdgeInsets.all(size * (centre ? .1 : .14)), child: art(_art[id]!, size: size * (centre ? .78 : .66))),
            Positioned(
              bottom: 3,
              child: Text('x${_mult[id]}', style: TextStyle(fontSize: size * .14, fontWeight: FontWeight.w900, color: const Color(0xFFFFE08A), shadows: const [Shadow(color: Colors.black, blurRadius: 3, offset: Offset(0, 1))])),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _results() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFF1A0B3A), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF6A3FD0))),
        child: Row(children: [
          const Text('Results: ', style: TextStyle(fontWeight: FontWeight.w800)),
          Expanded(
            child: SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final (i, h) in history.take(15).indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Stack(clipBehavior: Clip.none, children: [
                      art(_art['$h'] ?? 'sym_77', size: 34),
                      if (i == 0) Positioned(bottom: -4, left: 0, right: 0, child: Container(color: const Color(0xFFE9B949), child: const Text('New', textAlign: TextAlign.center, style: TextStyle(fontSize: 8, color: Colors.black, fontWeight: FontWeight.w900)))),
                    ]),
                  ),
              ]),
            ),
          ),
        ]),
      );

  Widget _betCards() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFD36B), Color(0xFFC98A1E)]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          for (final id in const ['watermelon', 'seven', 'mango'])
            Expanded(
              child: GestureDetector(
                onTap: () => placeBet(id),
                onLongPress: () => withdrawBets(id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.all(4),
                  padding: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: _winner == id && revealed ? [const Color(0xFFFFE08A), const Color(0xFFE9A020)] : [const Color(0xFF6A5AE0), const Color(0xFF2E8BE0)]),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _winner == id && revealed ? Colors.white : const Color(0xFF9BC8FF), width: 2),
                  ),
                  child: Column(children: [
                    SizedBox(height: 64, child: art(_art[id]!, size: id == 'seven' ? 74 : 62)),
                    Text('x${_mult[id]}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFFFFE08A), shadows: [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(0, 2))])),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: const BoxDecoration(color: Color(0xFF1E5FC0), borderRadius: BorderRadius.vertical(bottom: Radius.circular(10))),
                      child: Text(mine(id) > 0 ? 'You ${compact(mine(id))}' : 'Tap to bet', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: mine(id) > 0 ? Colors.white : Colors.white54)),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      );

  Widget _winBanner() => Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .4, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: myWin > 0 ? [const Color(0xFFE2412F), const Color(0xFF8A0A18)] : [const Color(0xFF3A2A6A), const Color(0xFF1A0B3A)]),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFFFD36B), width: 2),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(myWin > 0 ? 'YOU WIN' : 'NO LUCK', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 3, color: Color(0xFFFFE9A8))),
              if (myWin > 0) CoinText('+${grouped(myWin)}', size: 26) else const Text('Try the next round!', style: TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
      );

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Fruit 777'),
          content: const Text('Pick a chip and tap Watermelon (x2), 77 (x8) or Mango (x2) while the timer runs. When it ends a light runs round the 9 boxes for everyone and stops on the winner. '
              'Win pays your bet times the multiplier. Virtual coins only — no real money.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

/// Cabinet behind the boxes: gold frame with bulbs that chase round the edge.
class _Cabinet extends CustomPainter {
  _Cabinet(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(28));
    canvas.drawRRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFE08A), Color(0xFFC98A1E), Color(0xFFFFE08A)]).createShader(Offset.zero & s));
    canvas.drawRRect(r.deflate(9), Paint()..shader = const RadialGradient(colors: [Color(0xFF3A1D8A), Color(0xFF12063A)]).createShader(Offset.zero & s));
    const n = 32;
    final per = (s.width - 28) * 4 / n;
    for (var i = 0; i < n; i++) {
      // walk round the frame
      var d = i * per;
      final w = s.width - 28;
      Offset p;
      if (d < w) {
        p = Offset(14 + d, 5);
      } else if ((d -= w) < w) {
        p = Offset(s.width - 5, 14 + d);
      } else if ((d -= w) < w) {
        p = Offset(s.width - 14 - d, s.height - 5);
      } else {
        d -= w;
        p = Offset(5, s.height - 14 - d);
      }
      final on = ((i + (t * n).floor()) % 4) == 0;
      if (on) canvas.drawCircle(p, 7, Paint()..color = const Color(0xFFFFF6C8).withValues(alpha: .55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(p, 3, Paint()..color = on ? Colors.white : const Color(0xFFB8781A));
    }
  }

  @override
  bool shouldRepaint(_Cabinet o) => o.t != t;
}
