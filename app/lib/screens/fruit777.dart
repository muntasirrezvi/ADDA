import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/game_top.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show Sfx, showGameTop30;
import 'live_round.dart';

/// Lucky 77: a live wheel (77 x8, Watermelon x2, Grapes x2). Rounds run by themselves; the server
/// picks the winner and the wheel turns to it. (The server still calls grapes "mango".)
class Fruit777 extends StatefulWidget {
  const Fruit777({super.key, required this.minBet});
  final int minBet;
  @override
  State<Fruit777> createState() => _Fruit777State();
}

// the wheel, clockwise from the top
const _seg = ['seven', 'watermelon', 'mango', 'watermelon', 'mango', 'watermelon', 'seven', 'mango', 'watermelon', 'mango', 'watermelon', 'mango'];
const _art = {'watermelon': 'g-lmelon', 'mango': 'g-lgrape', 'seven': 'g-l77'};
const _mult = {'watermelon': 2, 'seven': 8, 'mango': 2};

class _Fruit777State extends State<Fruit777> with TickerProviderStateMixin, LiveRound<Fruit777> {
  @override
  String get liveGame => 'fruit777';
  @override
  int get minBet => widget.minBet;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200), animationBehavior: AnimationBehavior.preserve);
  double _from = 0, _to = 0; // wheel angle in turns
  String? _winner;

  double get _angle => _from + (_to - _from) * const Cubic(.12, .8, .15, 1).transform(_spin.value);

  @override
  void initState() {
    super.initState();
    startLive();
  }

  @override
  void dispose() {
    stopLive();
    _spin.dispose();
    super.dispose();
  }

  @override
  Future<void> onResult(String result) async {
    _winner = null;
    final at = [for (var i = 0; i < _seg.length; i++) if (_seg[i] == result) i];
    final i = at[math.Random().nextInt(at.length)];
    // five full turns, then the winning slice stops under the pointer
    final start = _angle % 1;
    setState(() {
      _from = start;
      _to = 5 + (1 - i / _seg.length);
    });
    var last = -1;
    void tick() {
      final step = (_angle * _seg.length).floor();
      if (step != last) {
        last = step;
        Sfx.play('tick', volume: .25);
      }
    }

    _spin.addListener(tick);
    await _spin.forward(from: 0);
    _spin.removeListener(tick);
    if (!mounted) return;
    setState(() => _winner = result);
    finishReveal();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF12063A),
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.6), radius: 1.3, colors: [Color(0xFF5A2BB0), Color(0xFF2A1168), Color(0xFF0C0424)])),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: live == null
                    ? const Center(child: CircularProgressIndicator(color: C.gold))
                    : Stack(children: [
                        ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 20), children: [
                          GameTop(coins: (live?['coins'] as num? ?? App.i.coins.value).toInt(), onWinners: () => showGameTop30(context, 'fruit777'), onRules: _help),
                          Image.asset('assets/ui/g-logo77.webp', height: 64),
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            _pill('Round $round'),
                            const SizedBox(width: 8),
                            _pill(phase == 'bet' ? 'Bet · ${secondsLeft}s' : (_winner == null ? 'Spinning' : 'Winner'), hot: true),
                          ]),
                          const SizedBox(height: 4),
                          _wheel(),
                          const SizedBox(height: 8),
                          _results(),
                          const SizedBox(height: 14),
                          _betCards(),
                          const SizedBox(height: 6),
                          chipRow(),
                          chestRow(),
                          const SizedBox(height: 6),
                          Text('Your bet ${compact(phase == 'bet' || roundBet > 0 ? roundBet : myBetTotal)} · Today\'s win ${compact(todayWin)}', textAlign: TextAlign.center, style: jost(12, FontWeight.w700)),
                          Text('Game coins only, just for fun', textAlign: TextAlign.center, style: jost(11, FontWeight.w400, const Color(0xFFD8CDEE))),
                        ]),
                        if (revealed && phase == 'show' && myBetTotal > 0) Positioned(left: 0, right: 0, top: 260, child: _winBanner()),
                        if (revealed && phase == 'show' && myWin > 0) Positioned.fill(child: CoinBurst(key: ValueKey('fw${history.length}$myWin'), count: 36, origin: const Alignment(0, -.45), big: myWin >= myBetTotal * 5)),
                      ]),
              ),
            ),
          ),
        ),
      );

  Widget _pill(String text, {bool hot = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: hot ? null : const Color(0x88000000),
          gradient: hot ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE7A8), Color(0xFFC98F34)]) : null,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: const Color(0x40FFD98A)),
        ),
        child: Text(text, style: jost(13, FontWeight.w800, hot ? const Color(0xFF231604) : Colors.white)),
      );

  Widget _wheel() => AspectRatio(
        aspectRatio: 661 / 650,
        child: LayoutBuilder(builder: (_, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final d = w * .745;
          return Stack(children: [
            Positioned(
              left: w * .499 - d / 2,
              top: h * .543 - d / 2,
              width: d,
              height: d,
              child: AnimatedBuilder(
                animation: _spin,
                builder: (_, child) => Transform.rotate(angle: _angle * 2 * math.pi, child: child),
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _Slices())),
                  for (var i = 0; i < _seg.length; i++)
                    Positioned.fill(
                      child: Transform.rotate(
                        angle: i * 2 * math.pi / _seg.length,
                        child: Align(alignment: const Alignment(0, -.82), child: Image.asset('assets/ui/${_art[_seg[i]]}.webp', width: d * .15, height: d * .15)),
                      ),
                    ),
                ]),
              ),
            ),
            Positioned.fill(child: Image.asset('assets/ui/g-wheel77.webp', fit: BoxFit.contain)),
            Positioned(left: w * .499 - w * .045, top: h * .106, width: w * .09, height: w * .117, child: const CustomPaint(painter: _Pointer())),
          ]);
        }),
      );

  Widget _results() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0x88000000), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x55E8C47C))),
        child: Row(children: [
          Text('Last', style: cinzel(13, const Color(0xFFFFE3A0))),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 34,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final (i, h) in history.take(15).indexed)
                  Container(
                    width: 34,
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(10), border: Border.all(color: i == 0 ? const Color(0xFFFFD36B) : const Color(0x22FFFFFF))),
                    child: Image.asset('assets/ui/${_art['$h'] ?? 'g-l77'}.webp'),
                  ),
              ]),
            ),
          ),
        ]),
      );

  Widget _betCards() => Row(children: [
        for (final (n, id) in const ['seven', 'watermelon', 'mango'].indexed) ...[
          if (n > 0) const SizedBox(width: 8),
          Expanded(child: _betCard(id)),
        ],
      ]);

  Widget _betCard(String id) {
    final has = mine(id) > 0;
    final won = _winner == id && revealed;
    final gold = has || won;
    return Tap(
      onTap: () => placeBet(id),
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gold ? const [Color(0xFFFFD06A), Color(0xFFC98F34)] : const [Color(0xFFC64BFF), Color(0xFF7B1FD1)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: won ? Colors.white : const Color(0xFFFFD98A), width: 2),
            boxShadow: const [BoxShadow(color: Color(0xFF4A0F86), offset: Offset(0, 5))],
          ),
          child: Column(children: [
            FittedBox(
              child: Row(children: [
                Image.asset('assets/ui/${_art[id]}.webp', width: 36, height: 36),
                const SizedBox(width: 4),
                Text('×${_mult[id]}', style: cinzel(18, gold ? const Color(0xFF5A1A00) : const Color(0xFFFFE3A0))),
              ]),
            ),
            Text(has ? 'Your bet ${compact(mine(id))}' : 'Tap to bet', maxLines: 1, style: jost(10, FontWeight.w800, gold ? const Color(0xFF3A2404) : Colors.white)),
          ]),
        ),
        Positioned(
          top: -9,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(color: const Color(0xFF1A0634), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0x66FFD98A))),
            child: Text('All ${compact(total(id))}', style: jost(9.5, FontWeight.w800)),
          ),
        ),
      ]),
    );
  }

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
          title: const Text('Lucky 77'),
          content: const Text('Pick a chip and tap 77 (x8), Watermelon (x2) or Grapes (x2) while the timer runs. When it ends the wheel spins for everyone and stops on the winner. '
              'Win pays your bet times the multiplier. Virtual coins only — no real money.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

class _Slices extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final step = 2 * math.pi / _seg.length;
    for (var i = 0; i < _seg.length; i++) {
      final colors = _seg[i] == 'seven'
          ? const [Color(0xFFFF5A6E), Color(0xFFA30F2A)]
          : (i.isOdd ? const [Color(0xFF6A2FC4), Color(0xFF2A0A66)] : const [Color(0xFFC9B6FF), Color(0xFF8F6FE0)]);
      final a = i * step - math.pi / 2 - step / 2;
      canvas.drawArc(rect, a, step, true, Paint()..shader = RadialGradient(colors: colors).createShader(rect));
      canvas.drawArc(rect, a, step, true, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = const Color(0xFFE8C47C));
    }
    canvas.drawCircle(c, r * .22, Paint()..color = const Color(0xFF2A0A55));
    canvas.drawCircle(c, r * .22, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFE8C47C));
  }

  @override
  bool shouldRepaint(_Slices old) => false;
}

class _Pointer extends CustomPainter {
  const _Pointer();
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final p = Path()
      ..moveTo(w / 2, h)
      ..lineTo(w * .05, h * .15)
      ..quadraticBezierTo(w / 2, -h * .08, w * .95, h * .15)
      ..close();
    canvas.drawShadow(p, Colors.black, 4, false);
    canvas.drawPath(p, Paint()..shader = const LinearGradient(colors: [Color(0xFFFFF4D1), Color(0xFFE8C47C), Color(0xFF8A5F22)]).createShader(Offset.zero & s));
    canvas.drawCircle(Offset(w / 2, h * .27), w * .15, Paint()..color = const Color(0xFFC2185B));
  }

  @override
  bool shouldRepaint(_Pointer old) => false;
}
