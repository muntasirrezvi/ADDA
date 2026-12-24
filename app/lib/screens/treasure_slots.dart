// Treasure Slots: 5 reels, 10 lines. The server draws every spin and keeps the free spins.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/game_top.dart';
import '../ui/gx.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'games_kit.dart';

typedef Rpc = Future<dynamic> Function(String fn, [Map<String, dynamic>? args]);

class TreasureSlots extends StatefulWidget {
  const TreasureSlots({super.key, this.rpc, this.wallet});
  /// only the preview test sets these
  final Rpc? rpc;
  final ValueNotifier<int>? wallet;
  @override
  State<TreasureSlots> createState() => _TreasureSlotsState();
}

const _art = ['schest', 'swild', 'scompass', 'spistol', 'sswords', 'smap'];
const _lineBets = [1000, 2000, 5000, 10000, 20000, 50000];
const _lines = [
  [1, 1, 1, 1, 1], [0, 0, 0, 0, 0], [2, 2, 2, 2, 2], [0, 1, 2, 1, 0], [2, 1, 0, 1, 2], //
  [0, 0, 1, 2, 2], [2, 2, 1, 0, 0], [1, 0, 0, 0, 1], [1, 2, 2, 2, 1], [0, 1, 1, 1, 0],
];

class _TreasureSlotsState extends State<TreasureSlots> with TickerProviderStateMixin {
  late final ValueNotifier<int> _wallet = widget.wallet ?? App.i.coins;
  late final AnimationController _reels = AnimationController(vsync: this, duration: const Duration(milliseconds: 2220));
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  Rpc get _rpc => widget.rpc ?? (String f, [Map<String, dynamic>? a]) => App.i.rpc(f, a);
  final _rnd = math.Random();

  /// symbol per cell: reel * 3 + row
  late List<int> _grid = List.generate(15, (i) => (i * 7 + i ~/ 3) % 5);
  List<List<int>> _strips = [];
  Set<int> _lit = {};
  int _bet = 0, _free = 0, _freeLine = 0, _round = 0, _won = 0;
  bool _spinning = false, _auto = false, _started = false;
  String _msg = 'Match 3 or more from the left on any of the 10 lines';
  Timer? _next;

  int get _line => _free > 0 && _freeLine > 0 ? _freeLine : _lineBets[_bet];

  @override
  void initState() {
    super.initState();
    if (widget.wallet == null) App.i.holdCoins(true);
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await _rpc('treasure_state') as Map);
      if (mounted) {
        setState(() {
          _free = (r['free'] as num).toInt();
          _freeLine = (r['line'] as num).toInt();
        });
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _reels.dispose();
    _blink.dispose();
    if (widget.wallet == null) App.i.holdCoins(false);
    super.dispose();
  }

  Future<void> _spin() async {
    if (_spinning) return;
    _next?.cancel();
    if (_free == 0 && _wallet.value < _line * 10) {
      toast(context, 'Not enough coins', bad: true);
      setState(() => _auto = false);
      return;
    }
    setState(() {
      _spinning = true;
      _started = true;
      _lit = {};
      _blink.stop();
      _msg = _free > 0 ? 'Free spin!' : 'Good luck…';
    });
    try {
      final r = Map<String, dynamic>.from(await _rpc('treasure_spin', {'p_line': _line}) as Map);
      if (!mounted) return;
      final next = [for (final v in r['grid'] as List) (v as num).toInt()];
      // each reel rolls through random symbols and stops on the server's three
      _strips = [
        for (var c = 0; c < 5; c++) [..._grid.sublist(c * 3, c * 3 + 3), for (var i = 0; i < 18 + c * 5; i++) _rnd.nextInt(6), ...next.sublist(c * 3, c * 3 + 3)],
      ];
      Sfx.play('whoosh');
      setState(() => _round++);
      await _reels.forward(from: 0);
      if (!mounted) return;
      _show(r, next);
    } catch (e) {
      if (!mounted) return;
      toast(context, errText(e), bad: true);
      setState(() {
        _auto = false;
        _spinning = false;
        _strips = [];
        _msg = 'Match 3 or more from the left on any of the 10 lines';
      });
      _load();
    }
  }

  void _show(Map<String, dynamic> r, List<int> grid) {
    final wins = [for (final w in r['wins'] as List) Map<String, dynamic>.from(w as Map)];
    final total = (r['total'] as num).toInt();
    final added = (r['free_added'] as num).toInt();
    final lit = <int>{
      for (final w in wins)
        for (var c = 0; c < (w['n'] as num).toInt(); c++) c * 3 + _lines[(w['line'] as num).toInt()][c],
      if (added > 0)
        for (var i = 0; i < 15; i++)
          if (grid[i] == 5) i,
    };
    var msg = '';
    if (total > 0) {
      msg = wins.length == 1
          ? 'Line ${(wins[0]['line'] as num).toInt() + 1} · ${wins[0]['n']} in a row · +${gameNum(total)}'
          : '${wins.length} lines · +${gameNum(total)} coins';
      Sfx.play('win');
    }
    if (added > 0) msg = '${msg.isEmpty ? '' : '$msg · '}$added free spins';
    _wallet.value = (r['coins'] as num).toInt();
    setState(() {
      _grid = grid;
      _strips = [];
      _lit = lit;
      _won = total;
      _free = (r['free'] as num).toInt();
      if (added > 0) _freeLine = (r['bet'] as num).toInt() ~/ 10;
      _msg = msg.isEmpty ? 'No win this time · try again' : msg;
      _spinning = false;
    });
    if (lit.isNotEmpty) _blink.repeat(reverse: true);
    if (_auto || _free > 0) _next = Timer(Duration(milliseconds: _free > 0 ? 1400 : 1200), _spin);
  }

  void _rules() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Treasure Slots'),
          content: const Text('Set your coin per line with − and +. You always play 10 lines, so the total bet is 10 times that.\n\n'
              'Match 3, 4 or 5 from the left. Times your coin per line:\nChest, Wild: 8 · 40 · 250\nCompass: 3 · 15 · 80\nPistol: 2 · 8 · 40\nSwords: 1 · 5 · 30\n\n'
              'Wild stands for any symbol. 3, 4 or 5 maps give 5, 8 or 12 free spins.\n\nGame coins only, just for fun. Winnings never become cash.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );

  Widget _cell(int symbol, bool lit) {
    final img = Image.asset('assets/ui/g-${_art[symbol]}.webp');
    if (!lit) return Padding(padding: const EdgeInsets.all(1), child: img);
    return AnimatedBuilder(
      animation: _blink,
      builder: (_, __) => Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFFD700), width: 2.5),
          boxShadow: [BoxShadow(color: const Color(0xFFFFD700).withValues(alpha: .3 + .5 * _blink.value), blurRadius: 12)],
        ),
        child: Transform.scale(scale: 1 + .08 * _blink.value, child: img),
      ),
    );
  }

  Widget _reel(int c) => LayoutBuilder(builder: (_, box) {
        final ch = box.maxHeight / 3;
        if (_strips.isEmpty) {
          return Column(children: [for (var row = 0; row < 3; row++) SizedBox(height: ch, width: box.maxWidth, child: _cell(_grid[c * 3 + row], _lit.contains(c * 3 + row)))]);
        }
        final strip = _strips[c];
        return ClipRect(
          child: AnimatedBuilder(
            animation: _reels,
            builder: (_, __) {
              final end = (1.1 + c * .28) / 2.22;
              final t = const Cubic(.3, .05, .2, 1.03).transform((_reels.value / end).clamp(0.0, 1.0));
              final y = t * (strip.length - 3) * ch;
              final first = (y / ch).floor().clamp(0, strip.length - 3);
              return Stack(children: [
                for (var i = first; i < math.min(first + 4, strip.length); i++) Positioned(top: i * ch - y, left: 0, right: 0, height: ch, child: _cell(strip[i], false)),
              ]);
            },
          ),
        );
      });

  Widget _machine() => AspectRatio(
        aspectRatio: 900 / 645,
        child: LayoutBuilder(builder: (_, box) {
          final w = box.maxWidth, h = box.maxHeight;
          return Stack(children: [
            Positioned(
              left: w * .169,
              top: h * .307,
              width: w * .629,
              height: h * .423,
              child: DecoratedBox(
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF6EAD2), Color(0xFFE6D2AC), Color(0xFFF6EAD2)])),
                child: Row(children: [for (var c = 0; c < 5; c++) Expanded(child: _reel(c))]),
              ),
            ),
            Positioned.fill(child: IgnorePointer(child: Image.asset('assets/ui/g-slotframe.webp', fit: BoxFit.fill))),
            if (!_started)
              Positioned(
                left: w * .169,
                top: h * .307,
                width: w * .629,
                height: h * .423,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xBB000000), borderRadius: BorderRadius.circular(6)),
                    child: Text('SPIN TO START', style: jost(13, FontWeight.w800)),
                  ),
                ),
              ),
            Positioned(right: w * .04, top: h * .06, width: w * .1, height: h * .44, child: Semantics(button: true, label: 'Pull lever', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _spin))),
          ]);
        }),
      );

  Widget _box(String label, Widget value, {bool blue = false}) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: blue ? null : const Color(0x77000000),
          gradient: blue ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A4FA8), Color(0xFF0A2A66)]) : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: blue ? const Color(0xFFFFD98A) : const Color(0x33FFD98A)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label, style: jost(9.5, FontWeight.w800, blue ? const Color(0xFFFFE3A0) : const Color(0xFF7FD3FF))),
          FittedBox(fit: BoxFit.scaleDown, child: value),
        ]),
      );

  Widget _step(String art, String label, VoidCallback? onTap) => Semantics(
        button: true,
        label: label,
        child: Tap(onTap: onTap, child: Opacity(opacity: onTap == null ? .4 : 1, child: Image.asset('assets/ui/g-$art.webp', width: 28, height: 28))),
      );

  Widget _pill(String text) => Expanded(
        child: Container(
          height: 36,
          margin: const EdgeInsets.only(left: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x88000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x40FFD98A))),
          child: Text(text, style: jost(13, FontWeight.w800)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final locked = _spinning || _free > 0;
    return Scaffold(
      backgroundColor: const Color(0xFF0D0603),
      body: DecoratedBox(
        decoration: const BoxDecoration(image: DecorationImage(image: AssetImage('assets/ui/g-bg-slots.webp'), fit: BoxFit.cover)),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 20), children: [
                GxTop(logo: 'g-logoslots', onRules: _rules),
                const SizedBox(height: 10),
                ValueListenableBuilder<int>(
                  valueListenable: _wallet,
                  builder: (_, c, __) => GxRow(coins: c, mid: '10 lines', state: 'Round $_round', hot: false),
                ),
                const SizedBox(height: 8),
                _machine(),
                const SizedBox(height: 6),
                Text(_msg, textAlign: TextAlign.center, style: jost(13, FontWeight.w800, const Color(0xFFFFE3A0))),
                const SizedBox(height: 10),
                const GxOptions(game: 'treasure', title: 'Treasure Slots'),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: const Color(0xAA1A0C04), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xAAE8C47C), width: 1.5)),
                  child: Row(children: [
                    Expanded(
                      flex: 13,
                      child: _box(
                        'COIN / LINE',
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          _step('ui-minus', 'Less', locked || _bet == 0 ? null : () => setState(() => _bet--)),
                          SizedBox(width: 42, child: Text(gameShort(_line), textAlign: TextAlign.center, style: jost(15, FontWeight.w800))),
                          _step('ui-plus', 'More', locked || _bet == _lineBets.length - 1 ? null : () => setState(() => _bet++)),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(flex: 9, child: _box('TOTAL BET', Text(gameShort(_line * 10), style: jost(15, FontWeight.w800)))),
                    const SizedBox(width: 6),
                    Expanded(flex: 9, child: _box('TOTAL WIN', Text(gameShort(_won), style: jost(15, FontWeight.w800)), blue: true)),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 10,
                      child: Tap(
                        onTap: _spinning ? null : _spin,
                        child: Opacity(
                          opacity: _spinning ? .55 : 1,
                          child: Container(
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7DFF9A), Color(0xFF22B04A), Color(0xFF0F6A28)]),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFFFD98A), width: 2),
                              boxShadow: const [BoxShadow(color: Color(0xFF0A4018), offset: Offset(0, 4))],
                            ),
                            child: Text('SPIN', style: cinzel(19, Colors.white)),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Text('Free spins: ', style: jost(13, FontWeight.w700)),
                  Text('$_free', style: jost(14, FontWeight.w900, const Color(0xFFFFE3A0))),
                  const Spacer(),
                  Tap(
                    onTap: () {
                      setState(() => _auto = !_auto);
                      if (_auto) _spin();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(color: _auto ? const Color(0xFFD88B10) : const Color(0x99000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x66FFD98A))),
                      child: Text(_auto ? 'Stop auto' : 'Auto spin', style: jost(13, FontWeight.w800)),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Text('Game coins only · just for fun · winnings never become cash', textAlign: TextAlign.center, style: jost(11, FontWeight.w400, const Color(0xFFD8CDBE))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
