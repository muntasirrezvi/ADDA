// Fruit Party as in the design: a lit cabinet with eight fruits round a countdown; the light runs and stops.
// The server's eight items keep their odds (x5 x5 x5 x5 x10 x15 x25 x45); only their pictures are the design's.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/game_top.dart';
import '../ui/gx.dart' show showMyRecords;
import '../ui/q4.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart' show toast;
import 'casino_kit.dart' show ChestBar, claimChest;
import 'games_kit.dart' show Sfx, showGameTop30;
import 'live_round.dart';

typedef _Fruit = ({String id, String art, int mult, Color top, Color bottom});

/// the eight tiles in the order the light visits them (clockwise from the top left)
const _ring = <_Fruit>[
  (id: 'cherry', art: 'g-fr-apple', mult: 5, top: Color(0xFF5B93E6), bottom: Color(0xFF2F5FB3)),
  (id: 'watermelon', art: 'g-fr-kiwi', mult: 45, top: Color(0xFFB9775F), bottom: Color(0xFF7A4532)),
  (id: 'lemon', art: 'g-fr-lemon', mult: 5, top: Color(0xFF8BC34A), bottom: Color(0xFF4F8A1E)),
  (id: 'banana', art: 'g-fr-cherry', mult: 15, top: Color(0xFF6A5CC8), bottom: Color(0xFF3D2F94)),
  (id: 'orange', art: 'g-fr-grape', mult: 5, top: Color(0xFFA77BE0), bottom: Color(0xFF6A3FB0)),
  (id: 'strawberry', art: 'g-fr-melon', mult: 25, top: Color(0xFFE8C35A), bottom: Color(0xFFB88A1F)),
  (id: 'apple', art: 'g-fr-orange', mult: 5, top: Color(0xFF33A060), bottom: Color(0xFF1C6B3C)),
  (id: 'grape', art: 'g-fr-straw', mult: 10, top: Color(0xFFC2606F), bottom: Color(0xFF8A3443)),
];

/// where each ring position sits in the 3x3 grid (the middle holds the timer)
const _cell = [0, 1, 2, 5, 8, 7, 6, 3];
const _chips = [(100000, 'g-chgreen'), (1000000, 'g-chblue'), (5000000, 'g-chpurple'), (10000000, 'g-chred')];

class FruitParty extends StatefulWidget {
  const FruitParty({super.key, required this.minBet});
  final int minBet;
  @override
  State<FruitParty> createState() => _FruitPartyState();
}

class _FruitPartyState extends State<FruitParty> with SingleTickerProviderStateMixin, LiveRound<FruitParty> {
  @override
  String get liveGame => 'fruit';
  @override
  int get minBet => widget.minBet;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200), animationBehavior: AnimationBehavior.preserve);
  int _lit = -1;
  int _winner = -1;
  int _lastWin = 0;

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
    var end = _ring.indexWhere((f) => f.id == result);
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
      if (myWin > 0) _lastWin = myWin;
    });
    finishReveal();
  }

  void _tap(_Fruit f) {
    final picked = _ring.where((x) => mine(x.id) > 0).length;
    if (mine(f.id) == 0 && picked >= 6) return toast(context, 'Up to 6 fruits each round');
    placeBet(f.id);
  }

  Widget _tile(int i) {
    final f = _ring[i];
    final bet = mine(f.id);
    final lit = _lit == i && phase == 'show';
    final won = _winner == i && phase == 'show';
    final dim = _winner >= 0 && phase == 'show' && !won;
    return Semantics(
      button: true,
      label: '${f.art.split('-').last} times ${f.mult}',
      child: GestureDetector(
        key: ValueKey('fr-${f.id}'),
        onTap: () => _tap(f),
        child: AnimatedScale(
          scale: won ? 1.1 : (lit ? 1.06 : 1),
          duration: const Duration(milliseconds: 120),
          child: LayoutBuilder(builder: (_, c) {
            return Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(c.maxWidth * .14),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [f.top, f.bottom]),
                  border: Border.all(color: lit ? const Color(0xFFFFF7C2) : const Color(0x55FFFFFF), width: lit ? 3 : 1),
                  boxShadow: [
                    if (lit) const BoxShadow(color: Color(0xFFFFD36A), blurRadius: 18, spreadRadius: 4),
                    const BoxShadow(color: Color(0x88000000), blurRadius: 6, offset: Offset(0, 3)),
                  ],
                ),
                child: FittedBox(
                  child: SizedBox(
                    width: 80,
                    height: 80,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Image.asset('assets/ui/${f.art}.webp', height: 46, fit: BoxFit.contain),
                      Text('×${f.mult}', style: jost(17, FontWeight.w900, Colors.white, 1.1).copyWith(shadows: const [Shadow(color: Color(0x88000000), offset: Offset(0, 2))])),
                    ]),
                  ),
                ),
              ),
              if (dim) DecoratedBox(decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(c.maxWidth * .14))),
              if (bet > 0) Positioned(top: -5, right: -5, child: q4Badge(gameShort(bet))),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _pill(String art, String value, Color color, double w) => Container(
        padding: EdgeInsets.fromLTRB(w * .01, w * .006, w * .03, w * .006),
        decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/ui/$art.webp', width: w * .074, height: w * .074),
          SizedBox(width: w * .014),
          Text(value, style: jost(w * .044, FontWeight.w900, color, 1.2)),
        ]),
      );

  /// the cabinet art is 0.5915 wide for 1 high; everything sits on it by the design's percentages
  Widget _cabinet() => Center(
        child: AspectRatio(
          aspectRatio: .5915,
          child: LayoutBuilder(builder: (_, c) {
            final w = c.maxWidth, h = c.maxHeight;
            final gap = w * .024;
            final tw = (w * .708 - 2 * gap) / 3, th = (h * .584 - 2 * gap) / 3;
            Widget at(int cell, Widget child) => Positioned(
                  left: w * .146 + (cell % 3) * (tw + gap),
                  top: h * .159 + (cell ~/ 3) * (th + gap),
                  width: tw,
                  height: th,
                  child: child,
                );
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: Image.asset('assets/ui/g-fr-frame.webp', fit: BoxFit.fill)),
              at(
                4,
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(w * .032),
                    color: const Color(0xFF14050A),
                    border: Border.all(color: const Color(0x55FF3B5C), width: 3),
                  ),
                  alignment: Alignment.center,
                  child: FractionallySizedBox(widthFactor: .84, child: Q4Timer(left: secondsLeft, total: 25, drawing: phase != 'bet')),
                ),
              ),
              for (var i = 0; i < 8; i++)
                if (i != _lit) at(_cell[i], _tile(i)),
              if (_lit >= 0) at(_cell[_lit], _tile(_lit)),
              Positioned(
                left: w * .14,
                right: w * .14,
                top: h * .766,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  _pill('g-ui-coins', gameShort(roundTotal), const Color(0xFFFFE3A0), w),
                  _pill('g-ui-trophy', gameShort(_lastWin), const Color(0xFF7DFF6A), w),
                ]),
              ),
            ]);
          }),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final past = [
      for (final r in history.take(12))
        for (final f in _ring)
          if (f.id == '$r') f.art,
    ];
    return Q4Screen(bg: 'g-bg-lucky', children: [
      ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, coins, __) => GameTop(
          coins: coins,
          onHistory: () => showMyRecords(context, liveGame),
          onWinners: () => showGameTop30(context, liveGame),
          onRules: () => showQ4Rules(context, 'Fruit Party', const [
            (['g-chgreen', 'g-fr-apple'], 'Tap a chip, then tap a fruit. Tap again to add more'),
            (['g-ui-hist'], 'Everyone plays the same round. Up to 6 fruits each round'),
            (['g-fr-kiwi'], 'The light runs and stops on one fruit'),
            (['g-ui-coins'], 'Your fruit? You win your coins × its number'),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Expanded(child: _cabinet()),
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
