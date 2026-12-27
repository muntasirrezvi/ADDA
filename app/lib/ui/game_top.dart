// The top bar every coin game of the design shares: back, balance, sound, history, winners, rules.
import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx;
import 'tokens.dart';

String gameNum(num v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
String gameShort(num v) => v >= 1000000000 ? '${_trim(v / 1000000000)}B' : v >= 1000000 ? '${_trim(v / 1000000)}M' : (v >= 1000 ? '${_trim(v / 1000)}K' : '${v.round()}');
String _trim(double d) => d == d.roundToDouble() ? '${d.round()}' : d.toStringAsFixed(1);

class GameTop extends StatefulWidget {
  const GameTop({super.key, required this.coins, this.onHistory, this.onWinners, this.onRules});
  final int coins;
  final VoidCallback? onHistory, onWinners, onRules;
  @override
  State<GameTop> createState() => _GameTopState();
}

class _GameTopState extends State<GameTop> {
  Widget _btn(String art, String label, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Semantics(button: true, label: label, child: Tap(onTap: onTap, child: Image.asset('assets/ui/g-$art.webp', width: 40, height: 40))),
      );

  @override
  Widget build(BuildContext context) => Row(children: [
        Semantics(
          button: true,
          label: 'Back',
          child: Tap(
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gbtn),
              child: const Icon(Icons.chevron_left_rounded, color: Color(0xFF3A1F00), size: 28),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
              decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x66FFD98A))),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/ui/g-ui-coins.webp', width: 30, height: 30),
                  const SizedBox(width: 4),
                  Text(gameNum(widget.coins), style: jost(17, FontWeight.w900, const Color(0xFFFFE3A0))),
                ]),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(valueListenable: Sfx.mutedNow, builder: (_, m, __) => _btn(m ? 'ui-mute' : 'ui-snd', 'Sound', () => Sfx.setMuted(!m))),
        if (widget.onHistory != null) _btn('ui-hist', 'My bets', widget.onHistory),
        if (widget.onWinners != null) _btn('ui-trophy', 'Top winners', widget.onWinners),
        if (widget.onRules != null) _btn('ui-rules', 'How to play', widget.onRules),
      ]);
}
