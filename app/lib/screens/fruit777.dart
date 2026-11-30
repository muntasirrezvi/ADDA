import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx;
import 'live_round.dart';

/// Live fruit wheel: Watermelon x2 · 777 x8 · Mango x2. Rounds run by themselves every 35 seconds.
class Fruit777 extends StatefulWidget {
  const Fruit777({super.key, required this.minBet});
  final int minBet;
  @override
  State<Fruit777> createState() => _Fruit777State();
}

const _segs = ['seven', 'watermelon', 'mango', 'watermelon', 'mango', 'watermelon', 'mango', 'watermelon',
  'mango', 'watermelon', 'mango', 'watermelon', 'mango', 'watermelon', 'mango', 'watermelon'];
const _art = {'watermelon': 'fruit_watermelon', 'mango': 'food_mango', 'seven': 'sym_seven'};
const _mult = {'watermelon': 2, 'seven': 8, 'mango': 2};

class _Fruit777State extends State<Fruit777> with TickerProviderStateMixin, LiveRound<Fruit777> {
  @override
  String get liveGame => 'fruit777';
  @override
  int get minBet => widget.minBet;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200), animationBehavior: AnimationBehavior.preserve);
  late final _lights = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), animationBehavior: AnimationBehavior.preserve)..repeat();
  double _from = 0, _to = 0; // turns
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
    final idx = [for (var i = 0; i < _segs.length; i++) if (_segs[i] == result) i];
    final target = idx[math.Random().nextInt(idx.length)];
    _from = _to % 1;
    // wheel turns so the winning segment stops under the pointer at the top
    _to = 5 + (1 - target / _segs.length);
    _winner = null;
    var lastSeg = -1;
    void tick() {
      final seg = ((_angle * _segs.length).floor()) % _segs.length;
      if (seg != lastSeg) {
        lastSeg = seg;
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

  double get _angle => _from + (_to - _from) * Curves.easeOutQuart.transform(_spin.value);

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
                  SizedBox(
                    height: w * .92,
                    child: Stack(alignment: Alignment.center, children: [
                      if (_winner != null && revealed) const Positioned.fill(child: Rays(color: Color(0xFFFFE08A), opacity: .4, count: 16)),
                      _wheel(w * .86),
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
                        const Text("TODAY'S WIN      ", style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                        Text(grouped(todayWin), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFD54F), fontSize: 18)),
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

  Widget _wheel(double size) {
    final bet = phase == 'bet';
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          // stand
          Positioned(bottom: 0, child: Container(width: size * .5, height: size * .12, decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF6A3FD0), Color(0xFF3A1D8A)]),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(40)),
          ))),
          // rim with bulbs
          AnimatedBuilder(
            animation: _lights,
            builder: (_, __) => CustomPaint(size: Size.square(size * .96), painter: _Rim(_lights.value)),
          ),
          // spinning face
          AnimatedBuilder(
            animation: _spin,
            builder: (_, __) => Transform.rotate(
              angle: _angle * 2 * math.pi,
              child: SizedBox.square(
                dimension: size * .84,
                child: Stack(children: [
                  CustomPaint(size: Size.square(size * .84), painter: _Face()),
                  for (var i = 0; i < _segs.length; i++)
                    Align(
                      alignment: Alignment(math.sin(i * 2 * math.pi / _segs.length) * .72, -math.cos(i * 2 * math.pi / _segs.length) * .72),
                      child: Transform.rotate(angle: i * 2 * math.pi / _segs.length, child: art(_art[_segs[i]]!, size: size * (_segs[i] == 'seven' ? .14 : .12))),
                    ),
                ]),
              ),
            ),
          ),
          // pointer
          Positioned(
            top: size * .02,
            child: AnimatedBuilder(
              animation: _spin,
              builder: (_, child) {
                final frac = (_angle * _segs.length) % 1;
                final tilt = _spin.isAnimating ? -(1 - frac) * .45 * (1 - _spin.value) : 0.0;
                return Transform.rotate(angle: tilt, alignment: Alignment.topCenter, child: child);
              },
              child: CustomPaint(size: Size(size * .1, size * .1), painter: _Pointer()),
            ),
          ),
          // hub with countdown
          Pulse(
            on: bet && secondsLeft <= 5,
            radius: size * .3,
            color: const Color(0xFFFF9A3A),
            child: Container(
            width: size * .3,
            height: size * .3,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(colors: [Color(0xFFFF9A3A), Color(0xFFC0420A)]),
              border: Border.all(color: const Color(0xFFFFD36B), width: 5),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
            ),
            alignment: Alignment.center,
            child: bet
                ? Text('$secondsLeft', style: TextStyle(fontSize: size * .12, fontWeight: FontWeight.w900, color: Colors.white, shadows: const [Shadow(color: Colors.black54, blurRadius: 6)]))
                : _winner != null
                    ? art(_art[_winner]!, size: size * .17)
                    : Icon(Icons.autorenew, color: Colors.white, size: size * .1),
          ),
          ),
        ]),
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
                      art(_art['$h'] ?? 'sym_seven', size: 34),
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
                    SizedBox(height: 64, child: art(_art[id]!, size: id == 'seven' ? 70 : 62)),
                    Text('x${_mult[id]}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFFFFE08A), shadows: [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(0, 2))])),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: const BoxDecoration(color: Color(0xFF1E5FC0), borderRadius: BorderRadius.vertical(bottom: Radius.circular(10))),
                      child: Text(compact(mine(id)), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white70)),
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
          content: const Text('Pick a chip and tap Watermelon (x2), 777 (x8) or Mango (x2) while the timer runs. When it ends the wheel spins for everyone. '
              'Win pays your bet times the multiplier. Virtual coins only — no real money.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

class _Face extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    for (var i = 0; i < _segs.length; i++) {
      final a0 = -math.pi / 2 - math.pi / _segs.length + i * 2 * math.pi / _segs.length;
      final col = _segs[i] == 'seven' ? const Color(0xFFC03AD0) : (i.isEven ? const Color(0xFFFFE2A8) : const Color(0xFFFFF1D2));
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a0, 2 * math.pi / _segs.length, true, Paint()..color = col);
      canvas.drawLine(c, c + Offset(math.cos(a0), math.sin(a0)) * r, Paint()..color = const Color(0x55C9902A)..strokeWidth = 1.5);
    }
    canvas.drawCircle(c, r, Paint()..shader = RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: .18)], stops: const [.75, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
  }

  @override
  bool shouldRepaint(_Face o) => false;
}

class _Rim extends CustomPainter {
  _Rim(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(c, r, Paint()..shader = const RadialGradient(colors: [Color(0xFF3A7BE0), Color(0xFF1A3A9A)]).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(c, r * .94, Paint()..shader = const SweepGradient(colors: [Color(0xFFFFE08A), Color(0xFFC98A1E), Color(0xFFFFE08A), Color(0xFFC98A1E), Color(0xFFFFE08A)]).createShader(Rect.fromCircle(center: c, radius: r)));
    for (var i = 0; i < 24; i++) {
      final a = i * 2 * math.pi / 24;
      final on = ((i + (t * 24).floor()) % 3) == 0;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * .97;
      if (on) canvas.drawCircle(p, r * .05, Paint()..color = const Color(0xFFFFF6C8).withValues(alpha: .5)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(p, r * .022, Paint()..color = on ? Colors.white : const Color(0xFFE9C46A));
    }
  }

  @override
  bool shouldRepaint(_Rim o) => o.t != t;
}

class _Pointer extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    canvas.drawPath(p, Paint()..shader = const LinearGradient(colors: [Color(0xFFFFE08A), Color(0xFFC98A1E)]).createShader(Offset.zero & s));
    canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Pointer o) => false;
}
