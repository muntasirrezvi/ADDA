// Chicken Road: hop lane by lane, the multiplier grows, cash out before a car gets you.
// The server decides where the car is; the app only shows it.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/game_top.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'games_kit.dart';

typedef Rpc = Future<dynamic> Function(String fn, [Map<String, dynamic>? args]);

class ChickenRoad extends StatefulWidget {
  const ChickenRoad({super.key, this.rpc, this.wallet});
  /// only the preview test sets these
  final Rpc? rpc;
  final ValueNotifier<int>? wallet;
  @override
  State<ChickenRoad> createState() => _ChickenRoadState();
}

const _bets = [10000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000];
// emoji, chance of getting over one lane, number of lanes, colour (same numbers as the server)
const _levels = [
  ('🔥', .86, 20, Color(0xFF3FCF5A)),
  ('🔥🔥', .76, 18, Color(0xFFFFD23F)),
  ('🔥🔥🔥', .64, 15, Color(0xFFFF8C2E)),
  ('💀', .48, 12, Color(0xFFFF3B3B)),
];

class _ChickenRoadState extends State<ChickenRoad> with SingleTickerProviderStateMixin {
  late final ValueNotifier<int> _wallet = widget.wallet ?? App.i.coins;
  late final AnimationController _car = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  Rpc get _rpc => widget.rpc ?? (String f, [Map<String, dynamic>? a]) => App.i.rpc(f, a);

  int _bet = 3, _level = 0;
  int? _game;
  int _pos = -1;
  int _carLane = -1;
  bool _busy = false, _dead = false, _hop = false;
  List<double> _history = [];
  ({String title, String sub, bool won})? _result;
  Timer? _reset;

  bool get _running => _game != null;
  int get _lanes => _levels[_level].$3;
  double _mult(int k) => (94 / math.pow(_levels[_level].$2, k + 1)).floorToDouble() / 100;

  @override
  void initState() {
    super.initState();
    if (widget.wallet == null) App.i.holdCoins(true);
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await _rpc('chicken_state') as Map);
      if (!mounted) return;
      setState(() {
        _history = [for (final h in r['history'] as List? ?? const []) ((h as Map)['mult'] as num).toDouble()];
        final g = r['game'] as Map?;
        if (g != null) {
          // a game left half way: carry on from the same lane
          _game = (g['id'] as num).toInt();
          _pos = (g['pos'] as num).toInt();
          _level = (g['level'] as num).toInt();
          final i = _bets.indexOf((g['bet'] as num).toInt());
          if (i >= 0) _bet = i;
        }
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  void dispose() {
    _reset?.cancel();
    _car.dispose();
    if (widget.wallet == null) App.i.holdCoins(false);
    super.dispose();
  }

  void _clear() {
    _reset?.cancel();
    _car.value = 0;
    _pos = -1;
    _carLane = -1;
    _dead = false;
    _result = null;
  }

  Future<void> _call(String fn, Map<String, dynamic> args, Future<void> Function(Map<String, dynamic> g) then) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _rpc(fn, args) as Map);
      if (!mounted) return;
      _wallet.value = (r['coins'] as num).toInt();
      await then(Map<String, dynamic>.from(r['game'] as Map));
    } catch (e) {
      if (mounted) {
        toast(context, errText(e), bad: true);
        _load();
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _go() async {
    if (_busy) return;
    Sfx.play('pop'); // heard on the tap, not after the server's answer
    if (!_running) {
      if (_wallet.value < _bets[_bet]) {
        toast(context, 'Not enough coins', bad: true);
        return;
      }
      setState(_clear);
      await _call('chicken_start', {'p_bet': _bets[_bet], 'p_level': _level}, (g) async {
        Sfx.play('coin');
        _game = (g['id'] as num).toInt();
      });
      if (_game == null) return;
    }
    await _call('chicken_step', {'p_game': _game}, _stepped);
  }

  Future<void> _stepped(Map<String, dynamic> g) async {
    final status = '${g['status']}';
    if (status == 'hit') {
      setState(() {
        _carLane = _pos + 1;
        _hop = !_hop;
      });
      await _car.forward(from: 0);
      if (!mounted) return;
      Sfx.play('boom');
      setState(() => _dead = true);
      _end(g, false);
      return;
    }
    setState(() {
      _pos = (g['pos'] as num).toInt();
      _hop = !_hop;
    });
    await Future<void>.delayed(const Duration(milliseconds: 430));
    if (mounted && status == 'cashed') _end(g, true);
  }

  Future<void> _cashOut() => _call('chicken_cashout', {'p_game': _game}, (g) async => _end(g, true));

  void _end(Map<String, dynamic> g, bool won) {
    final mult = won ? _mult((g['pos'] as num).toInt()) : 0.0;
    if (won) Sfx.play('win');
    setState(() {
      _game = null;
      _history = [mult, ..._history].take(8).toList();
      _result = won ? (title: '+${gameNum(g['win'] as num)}', sub: '${mult.toStringAsFixed(2)}×', won: true) : (title: 'Crash!', sub: '−${gameNum(g['bet'] as num)}', won: false);
    });
    _reset = Timer(const Duration(milliseconds: 2600), () {
      if (mounted && !_running) setState(_clear);
    });
  }

  void _rules() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Chicken Road'),
          content: const Text('Press GO to hop one lane. Each lane raises your win. Cash out any time. If a car comes, the bet is lost.\n\nGame coins only, just for fun. Winnings never become cash.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );

  Widget _stage() => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final lane = math.max(86.0, (w / 3.6).roundToDouble());
        final side = (lane * 1.25).roundToDouble(), far = (lane * 1.5).roundToDouble();
        final total = side + _lanes * lane + far;
        double cx(int k) => k < 0 ? side * .5 : (k >= _lanes ? side + _lanes * lane + lane * .75 : side + k * lane + lane / 2);
        final at = _dead || _carLane >= 0 ? _carLane : _pos;
        final off = math.max(0.0, math.min(cx(at) - w * .36, total - w));
        final chick = math.min(96.0, h * .3);
        const slide = Duration(milliseconds: 420);
        return ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: ColoredBox(
            color: const Color(0xFF2B2D31),
            child: Stack(children: [
              AnimatedPositioned(
                duration: slide,
                curve: Curves.easeOutCubic,
                left: -off,
                top: 0,
                bottom: 0,
                width: total,
                child: Stack(children: [
                  Positioned(left: 0, top: 0, bottom: 0, width: side, child: Image.asset('assets/ui/g-ck-grass.webp', fit: BoxFit.cover, alignment: Alignment.centerRight)),
                  for (var k = 0; k < _lanes; k++) Positioned(left: side + k * lane, top: 0, bottom: 0, width: lane, child: _laneView(k, lane, h)),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: far,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(child: Transform.flip(flipX: true, child: Image.asset('assets/ui/g-ck-grass.webp', fit: BoxFit.cover, alignment: Alignment.centerRight))),
                      Image.asset('assets/ui/g-ck-egg.webp', width: far * .8),
                    ]),
                  ),
                  AnimatedPositioned(
                    duration: slide,
                    curve: Curves.easeOutCubic,
                    left: cx(_dead ? _carLane : _pos) - chick / 2,
                    top: h * .52 - chick * (_dead ? .7 : .92),
                    width: chick,
                    height: chick,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(_hop),
                      tween: Tween(begin: 0, end: 1),
                      duration: slide,
                      builder: (_, t, child) => Transform.translate(offset: Offset(0, -26 * math.sin(math.pi * t)), child: child),
                      child: Image.asset('assets/ui/g-ck-${_dead ? 'ko' : 'idle'}.webp'),
                    ),
                  ),
                ]),
              ),
              if (_result != null) Positioned.fill(child: _banner()),
            ]),
          ),
        );
      });

  Widget _laneView(int k, double lane, double h) {
    final past = k <= _pos;
    final next = _running && k == _pos + 1;
    final coin = lane * .74;
    return ClipRect(
      child: Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(image: DecorationImage(image: AssetImage('assets/ui/g-ck-lane.webp'), fit: BoxFit.fitWidth, repeat: ImageRepeat.repeatY, alignment: Alignment.topLeft)),
          ),
        ),
        Positioned(
          left: (lane - coin) / 2,
          top: h * .52 - coin / 2,
          width: coin,
          height: coin,
          child: Stack(alignment: Alignment.center, children: [
            Image.asset('assets/ui/g-ck-${past ? 'coin' : 'lock'}.webp'),
            Positioned(
              bottom: coin * .1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: past ? const Color(0xFFD88B10) : (next ? const Color(0xFF16A52C) : const Color(0xCC000000)), borderRadius: BorderRadius.circular(99)),
                child: Text('${_mult(k).toStringAsFixed(2)}×', style: jost(13, FontWeight.w900, past ? const Color(0xFF2A1600) : Colors.white)),
              ),
            ),
          ]),
        ),
        if (k < _pos) Positioned(left: lane * .08, right: lane * .08, top: h * .06, child: Image.asset('assets/ui/g-ck-bar.webp')),
        if (k == _carLane)
          AnimatedBuilder(
            animation: _car,
            builder: (_, child) {
              final t = Curves.easeIn.transform(((_car.value - .32) / .68).clamp(0.0, 1.0));
              return Positioned(left: lane * .21, width: lane * .58, top: h * (-.4 + .74 * t), child: child!);
            },
            child: Image.asset('assets/ui/g-ck-car.webp'),
          ),
      ]),
    );
  }

  Widget _banner() {
    final r = _result!;
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -.62),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xDD000000), borderRadius: BorderRadius.circular(20), border: Border.all(color: r.won ? U.gold : const Color(0xFFFF3B3B), width: 2)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(r.title, style: jost(26, FontWeight.w900, r.won ? const Color(0xFFFFE27A) : const Color(0xFFFF8C8C))),
            Text(r.sub, style: jost(13, FontWeight.w700)),
          ]),
        ),
      ),
    );
  }

  Widget _round(String art, String label, VoidCallback? onTap) => Semantics(
        button: true,
        label: label,
        child: Tap(onTap: onTap, child: Opacity(opacity: onTap == null ? .4 : 1, child: Image.asset('assets/ui/g-$art.webp', width: 38, height: 38))),
      );

  Widget _big(String art, String label, List<Color> colors, Color edge, Color ink, VoidCallback? onTap) => Tap(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .55 : 1,
          child: Container(
            height: 52,
            margin: const EdgeInsets.only(bottom: 5),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 5))],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/ui/g-$art.webp', width: 38, height: 38),
                const SizedBox(width: 8),
                Text(label, style: jost(21, FontWeight.w900, ink)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF071407),
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment.topCenter, radius: 1.2, colors: [Color(0xFF2F6B2A), Color(0xFF123012), Color(0xFF071407)], stops: [0, .55, 1])),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(children: [
                    ValueListenableBuilder<int>(
                      valueListenable: _wallet,
                      builder: (_, c, __) => GameTop(coins: c, onWinners: () => showGameTop30(context, 'chicken'), onRules: _rules),
                    ),
                    const SizedBox(height: 8),
                    Expanded(child: _stage()),
                    const SizedBox(height: 8),
                    Container(
                      height: 40,
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(color: const Color(0x88000000), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x44FFD98A))),
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final m in _history)
                          Center(
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: m > 0 ? const Color(0xFF2FBF4A) : const Color(0xFFD84A4A), width: 2)),
                              child: Text(m > 0 ? '${m.toStringAsFixed(2)}×' : '✖', style: jost(13, FontWeight.w900, m > 0 ? const Color(0xFF8DFF8A) : const Color(0xFFFF8C8C))),
                            ),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    _controls(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _controls() => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0x55FFD98A))),
        child: Column(children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x55FFD98A))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _round('ui-minus', 'Less', _running || _bet == 0 ? null : () => setState(() => _bet--)),
                const SizedBox(width: 4),
                Image.asset('assets/ui/g-ui-coins.webp', width: 26, height: 26),
                SizedBox(width: 48, child: Text(gameShort(_bets[_bet]), textAlign: TextAlign.center, style: jost(16, FontWeight.w900, const Color(0xFFFFE3A0)))),
                _round('ui-plus', 'More', _running || _bet == _bets.length - 1 ? null : () => setState(() => _bet++)),
              ]),
            ),
            const SizedBox(width: 8),
            for (var i = 0; i < _levels.length; i++)
              Expanded(
                child: Tap(
                  onTap: _running
                      ? null
                      : () => setState(() {
                            _clear();
                            _level = i;
                          }),
                  child: Opacity(
                    opacity: _running && i != _level ? .35 : 1,
                    child: Container(
                      height: 44,
                      margin: const EdgeInsets.only(left: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == _level ? _levels[i].$4.withValues(alpha: .3) : const Color(0x99000000),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: i == _level ? _levels[i].$4 : const Color(0x22FFFFFF), width: 2),
                      ),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(_levels[i].$1, style: const TextStyle(fontSize: 13))),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            if (_running) ...[
              Expanded(
                child: _big('ui-cash', _pos >= 0 ? gameNum((_bets[_bet] * _mult(_pos)).floor()) : gameShort(_bets[_bet]),
                    const [Color(0xFFFFE57E), Color(0xFFD88B10)], const Color(0xFF8A5208), const Color(0xFF3A1F00), _pos >= 0 && !_busy ? _cashOut : null),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(child: _big(_running ? 'ck-run' : 'ui-play', 'GO', const [Color(0xFF63F46F), Color(0xFF16A52C)], const Color(0xFF0B6A1B), Colors.white, _busy ? null : _go)),
          ]),
        ]),
      );
}
