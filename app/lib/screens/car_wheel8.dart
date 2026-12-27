// Luxury Car as in the design: eight cars round a green table with the countdown in the middle.
// Uses the server game 'car8' (migration 20261224000142).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/game_top.dart';
import '../ui/gx.dart' show showMyRecords;
import '../ui/q4.dart';
import '../ui/tokens.dart';
import 'casino_kit.dart' show ChestBar, claimChest;
import 'games_kit.dart' show Sfx, showGameTop30;
import 'live_round.dart';

/// clockwise from the top
const _cars = [('yellow', 40), ('white', 4), ('red', 10), ('blue', 4), ('orange', 20), ('green', 4), ('black', 15), ('purple', 30)];
const _chips = [(100000, 'g-chgreen'), (1000000, 'g-chblue'), (5000000, 'g-chpurple'), (10000000, 'g-chred'), (50000000, 'g-chblack')];

class CarWheel8 extends StatefulWidget {
  const CarWheel8({super.key, required this.minBet});
  final int minBet;
  @override
  State<CarWheel8> createState() => _CarWheel8State();
}

class _CarWheel8State extends State<CarWheel8> with SingleTickerProviderStateMixin, LiveRound<CarWheel8> {
  @override
  String get liveGame => 'car8';
  @override
  int get minBet => widget.minBet;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200), animationBehavior: AnimationBehavior.preserve);
  int _lit = -1;
  int _winner = -1;

  @override
  void initState() {
    super.initState();
    startLive();
    chip = _chips.first.$1;
  }

  @override
  void dispose() {
    stopLive();
    _spin.dispose();
    super.dispose();
  }

  @override
  Future<void> onResult(String result) async {
    final end = _cars.indexWhere((c) => c.$1 == result);
    if (end < 0) return finishReveal();
    final start = _lit < 0 ? 0 : _lit;
    final steps = 24 + (end - start) % 8;
    var last = -1;
    void tick() {
      final step = (Curves.easeOutCubic.transform(_spin.value) * steps).floor();
      if (step == last || !mounted) return;
      last = step;
      setState(() => _lit = (start + step) % 8);
      Sfx.play('tick', volume: .25);
    }

    _spin.addListener(tick);
    await _spin.forward(from: 0);
    _spin.removeListener(tick);
    if (!mounted) return;
    setState(() {
      _lit = end;
      _winner = end;
    });
    finishReveal();
  }

  Widget _car(int i, double s) {
    final (id, mult) = _cars[i];
    final bet = mine(id);
    final lit = _lit == i && phase == 'show';
    final won = _winner == i && phase == 'show';
    final dim = _winner >= 0 && phase == 'show' && !won;
    return Semantics(
      button: true,
      label: '$id car times $mult',
      child: GestureDetector(
        key: ValueKey('car-$id'),
        onTap: () => placeBet(id),
        child: AnimatedScale(
          scale: won ? 1.14 : (lit ? 1.08 : 1),
          duration: const Duration(milliseconds: 120),
          child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(s * .04),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: lit ? const [Color(0xCCFFF3B0), Color(0xAAD8A547)] : const [Color(0x26FFFFFF), Color(0x66000000)],
                ),
                border: Border.all(color: lit ? Colors.white : (bet > 0 ? const Color(0xFFFFD36A) : const Color(0x33FFFFFF)), width: lit ? 3 : 2),
                boxShadow: [if (lit) const BoxShadow(color: Color(0xFFFFD36A), blurRadius: 22, spreadRadius: 6)],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Expanded(flex: 58, child: Image.asset('assets/ui/g-car-$id.webp', fit: BoxFit.contain)),
                Expanded(flex: 30, child: FittedBox(child: Text('×$mult', style: jost(17, FontWeight.w900, const Color(0xFFFFE27A), 1.1)))),
              ]),
            ),
            if (dim) DecoratedBox(decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(s * .04))),
            if (bet > 0) Positioned(top: -5, right: -4, child: q4Badge(gameShort(bet))),
          ]),
        ),
      ),
    );
  }

  Widget _table() => Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(builder: (_, c) {
            final s = c.maxWidth;
            final cw = s * .235, ch = s * .19;
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: Image.asset('assets/ui/g-car-board.webp', fit: BoxFit.contain)),
              Positioned(
                left: s * .365,
                top: s * .365,
                width: s * .27,
                child: Q4Timer(left: secondsLeft, total: 25, drawing: phase != 'bet'),
              ),
              for (var i = 0; i < 8; i++)
                Positioned(
                  left: s * (.5 + .33 * math.cos((-90 + i * 45) * math.pi / 180)) - cw / 2,
                  top: s * (.5 + .33 * math.sin((-90 + i * 45) * math.pi / 180)) - ch / 2,
                  width: cw,
                  height: ch,
                  child: _car(i, s),
                ),
            ]);
          }),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final past = [
      for (final r in history.take(12))
        if (_cars.any((c) => c.$1 == '$r')) 'g-car-$r',
    ];
    return Q4Screen(bg: 'g-bg-car', children: [
      ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, coins, __) => GameTop(
          coins: coins,
          onHistory: () => showMyRecords(context, liveGame),
          onWinners: () => showGameTop30(context, liveGame),
          onRules: () => showQ4Rules(context, 'Luxury Car', const [
            (['g-chgreen', 'g-car-red'], 'Tap a chip, then tap a car. Tap again to add more'),
            (['g-ui-hist'], 'Everyone plays the same round'),
            (['g-car-yellow'], 'The light runs and stops on one car'),
            (['g-ui-coins'], 'Your car? You win your coins × its number'),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Expanded(child: _table()),
      const SizedBox(height: 6),
      Q4History(items: [for (var i = 0; i < past.length; i++) q4HistPic(past[i], newest: i == 0)]),
      const SizedBox(height: 6),
      ChestBar(state: chests, onClaim: (lv) async {
        final r = await claimChest(context, liveGame, lv);
        if (r != null && mounted) setState(() => live = {...?live, 'chests': r});
      }),
      const SizedBox(height: 6),
      Q4Chips(values: _chips, selected: chip, onPick: (v) => setState(() => chip = v)),
    ]);
  }
}
