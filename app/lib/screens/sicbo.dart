import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart';
import 'live_round.dart';

/// Dice: live Sic Bo. Everyone bets on the same three dice; a new roll every 35 seconds. Coins only.
class SicBoGame extends StatefulWidget {
  const SicBoGame({super.key, this.minBet = 1000});
  final int minBet;
  @override
  State<SicBoGame> createState() => _SicBoGameState();
}

const _totalPays = {4: '68', 5: '34', 6: '20', 7: '13.5', 8: '9.8', 9: '8.2', 10: '7.6', 11: '7.6', 12: '8.2', 13: '9.8', 14: '13.5', 15: '20', 16: '34', 17: '68'};

/// does bet [k] win on dice [d]?
bool sicboWins(String k, List<int> d) {
  final s = d.fold(0, (a, b) => a + b);
  final tr = d[0] == d[1] && d[1] == d[2];
  if (k == 'big') return !tr && s >= 11;
  if (k == 'small') return !tr && s <= 10;
  if (k == 'odd') return !tr && s.isOdd;
  if (k == 'even') return !tr && s.isEven;
  if (k == 'any_triple') return tr;
  if (k.startsWith('total_')) return int.parse(k.substring(6)) == s;
  if (k.startsWith('single_')) return d.contains(int.parse(k.substring(7)));
  return false;
}

class _SicBoGameState extends State<SicBoGame> with LiveRound<SicBoGame> {
  @override
  String get liveGame => 'sicbo';
  @override
  int get minBet => widget.minBet;

  final _rnd = math.Random();
  List<int> _dice = [1, 2, 3];
  Set<String> _winKeys = {};
  bool _rolling = false;
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    startLive();
  }

  @override
  void dispose() {
    stopLive();
    super.dispose();
  }

  @override
  Future<void> onResult(String result) async {
    setState(() {
      _rolling = true;
      _winKeys = {};
    });
    Sfx.play('dice');
    final anim = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (mounted) setState(() => _frame = _rnd.nextInt(8));
    });
    await Future.delayed(const Duration(milliseconds: 1800));
    anim.cancel();
    if (!mounted) return;
    final d = [for (final c in result.split('')) int.parse(c)];
    final bets = (live?['my_bets'] as Map?)?.keys.map((e) => '$e') ?? const <String>[];
    setState(() {
      _dice = d;
      _rolling = false;
      _winKeys = {for (final k in [...bets, 'big', 'small', 'odd', 'even', 'any_triple', for (var t = 4; t <= 17; t++) 'total_$t', for (var n = 1; n <= 6; n++) 'single_$n']) if (sicboWins(k, d)) k};
    });
    finishReveal();
  }

  void _place(String k) => placeBet(k);

  int get _total => [for (final k in ['big', 'small', 'odd', 'even', 'any_triple', for (var t = 4; t <= 17; t++) 'total_$t', for (var n = 1; n <= 6; n++) 'single_$n']) mine(k)].fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    final sum = _dice.fold(0, (a, b) => a + b);
    final triple = _dice[0] == _dice[1] && _dice[1] == _dice[2];
    return Scaffold(
      backgroundColor: const Color(0xFF07301C),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Sic Bo'),
        actions: [
          IconButton(icon: const Icon(Icons.help_outline), onPressed: _help),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: const Center(child: LiveCoins()),
          ),
        ],
      ),
      body: DesignStage(
        width: 400,
        height: 820,
        background: Stack(children: [
          Container(decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.6), radius: 1.2, colors: [Color(0xFF1F8A4C), Color(0xFF0D5A30), Color(0xFF052414)]))),
          const Positioned.fill(child: Sparkles(count: 22, color: Color(0xFFFFE9A8))),
        ]),
        child: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(10, 0, 10, 16), children: [
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Align(alignment: Alignment.centerLeft, child: GameHudBar(game: 'sicbo', maxText: 230))),
          // dice bowl with shaking cup
          SizedBox(
            height: 150,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              if (revealed && !_rolling && _winKeys.isNotEmpty) const Positioned.fill(child: Rays(opacity: .3, count: 14)),
          Container(
            height: 130,
            margin: const EdgeInsets.symmetric(horizontal: 30),
            decoration: BoxDecoration(
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.circular(70),
              gradient: const RadialGradient(colors: [Color(0xFFF5E6C8), Color(0xFFC9A66B), Color(0xFF7A5A28)]),
              border: Border.all(color: const Color(0xFFE9B949), width: 4),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 6))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _rolling
                      ? Transform.rotate(angle: (_frame + i) * .7, child: art('die_roll_${(_frame + i * 3) % 8}', size: 66))
                      : TweenAnimationBuilder<double>(
                          key: ValueKey('d$i${_dice.join()}${history.length}'),
                          tween: Tween(begin: 0, end: 1),
                          duration: Duration(milliseconds: 500 + i * 120),
                          curve: Curves.elasticOut,
                          builder: (_, t, child) => Transform.scale(scale: .6 + .4 * t, child: child),
                          child: art('die_${_dice[i]}', size: 66),
                        ),
                ),
            ]),
          ),
              // the cup: covers the bowl and shakes while rolling, then lifts away
              AnimatedSlide(
                offset: _rolling ? Offset.zero : const Offset(0, -1.5),
                duration: Duration(milliseconds: _rolling ? 250 : 650),
                curve: _rolling ? Curves.easeIn : Curves.easeOutBack,
                child: AnimatedOpacity(
                  opacity: _rolling ? 1 : 0,
                  duration: Duration(milliseconds: _rolling ? 150 : 500),
                  child: Transform.translate(
                    offset: _rolling ? Offset(((_frame % 3) - 1) * 6.0, ((_frame % 2) * 2 - 1) * 3.0) : Offset.zero,
                    child: Transform.rotate(angle: _rolling ? ((_frame % 3) - 1) * .05 : 0, child: const _Cup()),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE9B949))),
              child: Text(
                live == null
                    ? 'Connecting…'
                    : phase == 'bet'
                        ? 'Place your bets · $secondsLeft s'
                        : _rolling
                            ? 'Rolling…'
                            : (triple ? 'Triple $sum' : '$sum · ${sum >= 11 ? 'BIG' : 'SMALL'} · ${sum.isOdd ? 'ODD' : 'EVEN'}  ·  next in $secondsLeft s'),
                style: TextStyle(color: phase == 'bet' && secondsLeft <= 5 ? const Color(0xFFFF8A80) : Colors.white, fontWeight: FontWeight.w900, fontSize: 17),
              ),
            ),
          ),
          // clear result for this round: what I bet, what came back, and the real profit or loss
          if (revealed && myBetTotal > 0)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: (myWin > 0 ? const Color(0xFF1E8C4E) : const Color(0xFF8A1E28)).withValues(alpha: .85),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: myWin > 0 ? const Color(0xFF7CF5B5) : const Color(0xFFFF8A80)),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                    myWin > 0 ? 'YOU WON ${grouped(myWin)} 🎉' : 'NO WIN THIS ROUND',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Colors.white),
                  ),
                  Text(
                    myWin > 0
                        ? 'bet ${compact(myBetTotal)} · ${myWin >= myBetTotal ? 'profit +${compact(myWin - myBetTotal)}' : 'net -${compact(myBetTotal - myWin)}'}'
                        : 'bet ${compact(myBetTotal)}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: Colors.white70),
                  ),
                ]),
              ),
            ),
          if (live != null) Center(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text("Today's win ${grouped(todayWin)}  ·  ${live?['players'] ?? 0} playing", style: const TextStyle(color: Colors.white70, fontSize: 12)))),
          const SizedBox(height: 8),
          // table
          Row(children: [
            Expanded(child: _cell('small', 'SMALL', '4–10 · x2', h: 70)),
            Expanded(child: _cell('any_triple', 'ANY TRIPLE', 'x34', h: 70)),
            Expanded(child: _cell('big', 'BIG', '11–17 · x2', h: 70)),
          ]),
          Row(children: [
            Expanded(child: _cell('odd', 'ODD', 'x2')),
            Expanded(child: _cell('even', 'EVEN', 'x2')),
          ]),
          for (final row in const [[4, 5, 6, 7, 8, 9, 10], [11, 12, 13, 14, 15, 16, 17]])
            Row(children: [for (final t in row) Expanded(child: _cell('total_$t', '$t', 'x${_totalPays[t]}', h: 58, small: true))]),
          Row(children: [
            for (var n = 1; n <= 6; n++)
              Expanded(child: _cell('single_$n', '', 'x2–12', h: 64, small: true, icon: 'die_$n')),
          ]),
          const SizedBox(height: 10),
          chipRow(),
          Center(child: Text(_total > 0 ? 'Your bets this round: ${compact(_total)}' : 'Tap the table to bet with the chosen chip', style: const TextStyle(color: Colors.white70, fontSize: 12))),
          const SizedBox(height: 10),
          chestRow(),
          if (history.isNotEmpty) ...[
            const SizedBox(height: 10),
            GoldPanel(
              color: const Color(0xFF0D4A2A),
              child: Row(children: [
                const Text('Last', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 30,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final h in history)
                        Builder(builder: (_) {
                          final s = '$h'.split('').fold(0, (a, c) => a + (int.tryParse(c) ?? 0));
                          return Container(
                            margin: const EdgeInsets.only(right: 5),
                            width: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: s >= 11 ? const Color(0xFFC62828) : const Color(0xFF1565C0)),
                            child: Text('$s', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                          );
                        }),
                    ]),
                  ),
                ),
              ]),
            ),
          ],
        ]),
        if (revealed && myWin > 0) Positioned.fill(child: CoinBurst(key: ValueKey('sw${history.length}$myWin'), count: 34, origin: const Alignment(0, -.6), big: myWin >= myBetTotal * 5)),
        ]),
      ),
    );
  }

  Widget _cell(String k, String title, String sub, {double h = 52, bool small = false, String? icon}) {
    final mine = this.mine(k);
    final won = _winKeys.contains(k) && revealed;
    return GestureDetector(
      onTap: () => _place(k),
      onLongPress: () => withdrawBets(k),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: h,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: won ? const Color(0xFFFFD54F).withValues(alpha: .35) : const Color(0x22000000),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: won ? const Color(0xFFFFE07A) : const Color(0xFFE9B949).withValues(alpha: .7), width: won ? 2.5 : 1.2),
        ),
        child: Stack(alignment: Alignment.center, children: [
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) art(icon, size: 28),
            if (title.isNotEmpty) Text(title, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: small ? 15 : 16)),
            Text(sub, style: TextStyle(color: const Color(0xFFFFE07A), fontSize: small ? 9 : 11, fontWeight: FontWeight.w700)),
          ]),
          if (mine > 0) Positioned(right: 2, top: 2, child: PokerChip(value: mine, size: small ? 22 : 28)),
        ]),
      ),
    );
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Sic Bo', style: serif(22)),
          content: const SingleChildScrollView(
            child: Text(
              'Live table: pick a chip and tap the table while the timer runs. When betting closes three dice are rolled for everyone; a new round starts every 35 seconds.\n\n'
              '• Small (4–10) / Big (11–17): x2. Lose on any triple.\n'
              '• Odd / Even: x2. Lose on any triple.\n'
              '• Any triple (all three the same): x34.\n'
              '• Total: x7.6 to x68 if the three dice add up to it.\n'
              '• Single number: x2 if one die shows it, x3 for two, x12 for all three.\n\n'
              'Tip: betting on many boxes at once means some of them always lose — you get coins back on the winning boxes, but the round can still end below what you bet.\n\n'
              'Numbers include your bet. Coins only — no real money.',
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}

/// Golden dice cup used to cover the bowl while the dice roll.
class _Cup extends StatelessWidget {
  const _Cup();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 230,
        height: 140,
        child: Stack(alignment: Alignment.bottomCenter, children: [
          Container(
            width: 220,
            height: 132,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(110), bottom: Radius.circular(18)),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE85A4A), Color(0xFF9A1420), Color(0xFF5A0A12)]),
              border: Border.all(color: const Color(0xFFFFD36B), width: 4),
              boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 18, offset: Offset(0, 8))],
            ),
          ),
          // shine
          Positioned(top: 18, left: 52, child: Container(width: 40, height: 60, decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), gradient: LinearGradient(colors: [Colors.white.withValues(alpha: .45), Colors.white.withValues(alpha: 0)], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
          // band
          Positioned(
            bottom: 18,
            child: Container(
              width: 214,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFC98A1E), Color(0xFFFFE9A8), Color(0xFFC98A1E)])),
              child: const Text('SIC  BO', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 4, color: Color(0xFF5A0A12))),
            ),
          ),
          // knob
          Positioned(top: -2, child: Container(width: 34, height: 18, decoration: BoxDecoration(color: const Color(0xFFFFD36B), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF8A5A12), width: 2)))),
        ]),
      );
}
