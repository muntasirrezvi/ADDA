import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart';

/// Super Gems: three reels, three rows, five lines (3 rows + 2 diagonals) and a win-multiplier reel.
/// A winning line pays total bet × symbol × multiplier. The result and every payout come from the server.
class SuperGems extends StatefulWidget {
  const SuperGems({super.key, this.minBet = 10000, this.preview});
  final int minBet;
  /// screenshot tests only: 'win' or 'big'
  final String? preview;
  @override
  State<SuperGems> createState() => _SuperGemsState();
}

// server symbol -> picture (W is the wild lion)
const _symArt = {'W': 'sg_lion', 'R': 'sg_ruby', 'B': 'sg_sapphire', 'G': 'sg_emerald', 'A': 'sg_a', 'K': 'sg_k', 'Q': 'sg_q', 'J': 'sg_j'};
// times the total bet, the same numbers as slot_gems_spin() on the server
const _pays = {'W': '×5', 'R': '×4', 'B': '×3', 'G': '×2.4', 'A': '×2', 'K': '×1.6', 'Q': '×1', 'J': '×0.4'};
const _mults = [1, 2, 3, 5, 10, 15];
const _medal = {1: 'sg_m1', 2: 'sg_m3', 3: 'sg_m2', 5: 'sg_m1', 10: 'sg_m4', 15: 'sg_m4'};
const _lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 4, 8], [6, 4, 2]];
const _bets = [10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000, 20000000, 50000000, 100000000, 200000000];
const _design = Size(390, 820);
const _cell = 87.0;

class _SuperGemsState extends State<SuperGems> with TickerProviderStateMixin {
  final _rnd = math.Random();
  int _betIx = 0;
  bool _busy = false, _waiting = false, _turbo = false, _auto = false;
  bool _payTable = false, _big = false;
  int _win = 0;
  List<String> _grid = ['G', 'R', 'R', 'J', 'R', 'W', 'B', 'W', 'J'];
  List<int> _column = [1, 2, 10]; // multiplier reel: above, picked, below
  List<Map> _won = [];
  Set<int>? _chestSeen;
  // reels 0..2 are the symbols, reel 3 is the multiplier
  late final List<List<Object>> _strips = [for (var c = 0; c < 4; c++) _shown(c)];
  late final List<AnimationController> _reels = List.generate(4, (_) => AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve));
  late final AnimationController _show = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), animationBehavior: AnimationBehavior.preserve);

  int get _bet => _bets[_betIx];

  List<Object> _shown(int c) => c < 3 ? [_grid[c], _grid[3 + c], _grid[6 + c]] : [..._column];

  Object _random(int c) => c < 3 ? _symArt.keys.elementAt(_rnd.nextInt(8)) : _mults[_rnd.nextInt(_mults.length)];

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    Sfx.loadMuted();
    _betIx = _bets.indexWhere((b) => b >= widget.minBet).clamp(0, _bets.length - 1);
    if (widget.preview == 'win' || widget.preview == 'big') {
      _grid = ['Q', 'R', 'G', 'R', 'W', 'W', 'B', 'J', 'K'];
      _column = [5, 3, 2];
      _won = [{'line': 1}];
      _win = 120000;
      if (widget.preview == 'big') {
        _win = 450000;
        _big = true;
        _show.value = 1;
      }
    } else if (widget.preview == null) {
      _chestInfo();
    }
  }

  Future<void> _chestInfo() async {
    try {
      final r = await App.i.rpc('game_chests_info', {'p_game': 'supergems'});
      _chests(Map<String, dynamic>.from(r as Map));
    } catch (_) {}
  }

  /// reward chests open by themselves on the server; show the pop when a new one opens
  void _chests(Map<String, dynamic> s) {
    final opened = {for (final o in (s['opened'] as List? ?? const [])) (o as num).toInt()};
    final seen = _chestSeen;
    _chestSeen = opened;
    if (seen == null || !mounted) return;
    final rewards = [for (final r in (s['rewards'] as List? ?? const [])) (r as num).toInt()];
    for (final lv in opened.difference(seen)) {
      showChestPop(context, lv, lv - 1 < rewards.length ? rewards[lv - 1] : 0);
    }
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _auto = false;
    for (final r in _reels) {
      r.dispose();
    }
    _show.dispose();
    super.dispose();
  }

  Future<void> _spin() async {
    if (_busy) return;
    if (App.i.coins.value < _bet) {
      setState(() => _auto = false);
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    setState(() {
      _busy = true;
      _waiting = true;
      _big = false;
      _won = [];
      _win = 0;
    });
    App.i.coins.value -= _bet;
    Sfx.play('whoosh', volume: .5);
    // the reels start at once and loop until the server answers
    for (var c = 0; c < 4; c++) {
      final now = _strips[c].take(3).toList();
      _strips[c] = [...now, for (var i = 0; i < 6; i++) _random(c), ...now];
      _reels[c]
        ..duration = Duration(milliseconds: _turbo ? 260 : 420)
        ..value = 0
        ..repeat();
    }
    Map<String, dynamic> r;
    try {
      r = Map<String, dynamic>.from(await App.i.rpc('slot_gems_spin', {'p_bet': _bet}) as Map);
    } catch (e) {
      App.i.coins.value += _bet;
      if (!mounted) return;
      for (var c = 0; c < 4; c++) {
        _reels[c].value = 0;
        _strips[c] = _strips[c].take(3).toList();
      }
      toast(context, errText(e), bad: true);
      setState(() {
        _busy = false;
        _waiting = false;
        _auto = false;
      });
      return;
    }
    if (!mounted) return;
    final grid = [for (final s in r['grid'] as List) '$s'];
    final mult = (r['mult'] as num).toInt();
    final ix = _mults.indexOf(mult);
    final column = [_mults[(ix + _mults.length - 1) % _mults.length], mult, _mults[(ix + 1) % _mults.length]];
    final stops = <Future>[];
    for (var c = 0; c < 4; c++) {
      // what is showing now, some blur, then what the server picked
      _strips[c] = [
        ..._strips[c].take(3),
        for (var i = 0; i < (_turbo ? 5 : 14) + c * (_turbo ? 2 : 5); i++) _random(c),
        ...(c < 3 ? [grid[c], grid[3 + c], grid[6 + c]] : column),
      ];
      _reels[c]
        ..stop()
        ..duration = Duration(milliseconds: _turbo ? 280 + c * 90 : 850 + c * 330)
        ..value = 0;
      stops.add(_reels[c].forward().then((_) => Sfx.play('tick', volume: .6)));
    }
    setState(() => _waiting = false);
    await Future.wait(stops);
    if (!mounted) return;
    final payout = (r['payout'] as num).toInt();
    final big = payout >= _bet * 10;
    setState(() {
      _grid = grid;
      _column = column;
      for (var c = 0; c < 4; c++) {
        _strips[c] = _shown(c);
        _reels[c].value = 0;
      }
      _won = (r['lines'] as List).cast<Map>();
      _win = payout;
      _busy = false;
    });
    _chests(Map<String, dynamic>.from(r['chests'] as Map));
    if (payout > 0) {
      Sfx.play(big ? 'win' : 'coin');
    }
    coinsAfterReveal((r['coins'] as num).toInt(), delayMs: big ? 1600 : (payout > 0 ? 600 : 0));
    if (big) {
      setState(() => _big = true);
      await _show.forward(from: 0).orCancel.catchError((_) {});
      if (!mounted) return;
      setState(() => _big = false);
    }
    if (_auto && mounted) {
      await Future.delayed(Duration(milliseconds: payout > 0 ? (_turbo ? 600 : 1200) : (_turbo ? 150 : 400)));
      if (_auto && mounted && !_busy) unawaited(_spin());
    }
  }

  void _toggleAuto() {
    setState(() => _auto = !_auto);
    if (_auto && !_busy) _spin();
  }

  // ------------------------------------------------------------------ layout

  /// drawn at one design size and scaled to fit, so it lines up the same on every phone
  Widget _fit(List<Widget> children) => SafeArea(
        child: SizedBox.expand(
          child: FittedBox(alignment: Alignment.center, child: SizedBox.fromSize(size: _design, child: Stack(clipBehavior: Clip.none, children: children))),
        ),
      );

  static Widget _at(double x, double y, double w, double h, Widget child) => Positioned(left: x, top: y, width: w, height: h, child: child);

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0B1030),
        body: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Jost', fontWeight: FontWeight.w800, color: Colors.white),
          child: Stack(children: [
            Positioned.fill(child: art('sg_bg', fit: BoxFit.cover)),
            Positioned.fill(child: _fit(_machine())),
            if (_payTable) Positioned.fill(child: _payOverlay()),
            if (_big) Positioned.fill(child: _bigOverlay()),
          ]),
        ),
      );

  List<Widget> _machine() => [
        _at(14, 16, 46, 46, _Btn(label: 'Close', onTap: () => Navigator.maybePop(context), child: _ico(Icons.close))),
        _at(
          66,
          16,
          46,
          46,
          ValueListenableBuilder<bool>(
            valueListenable: Sfx.mutedNow,
            builder: (_, off, __) => _Btn(label: 'Sound', onTap: () => Sfx.setMuted(!off), child: _ico(off ? Icons.music_off : Icons.music_note)),
          ),
        ),
        _at(276, 16, 46, 46, _Btn(label: 'My spins', onTap: _history, child: _ico(Icons.history))),
        _at(328, 16, 46, 46, _Btn(label: 'How to play', onTap: () => setState(() => _payTable = true), child: _ico(Icons.question_mark))),
        _at(0, 178, 390, 46, const Center(child: _Gold('SUPER GEMS', 34, serif: true, spacing: 2))),
        _at(8, 230, 374, 296, const DecoratedBox(decoration: _frame)),
        _at(288, 236, 92, 24, const Center(child: FittedBox(fit: BoxFit.scaleDown, child: _Gold('WIN MULTIPLIER', 10)))),
        for (var c = 0; c < 3; c++) _at(30 + c * _cell, 262, 86, 260, _reel(c)),
        for (final (n, y) in const [(4, 268.0), (2, 305.0), (1, 392.0), (3, 479.0), (5, 516.0)])
          _at(
            11,
            y - 10,
            17,
            19,
            Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFF7A4A0C), borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFE8B84A))),
              child: Text('$n', style: const TextStyle(fontSize: 11, height: 1)),
            ),
          ),
        _at(294, 262, 80, 258, const DecoratedBox(decoration: BoxDecoration(color: Color(0xFF090D28), borderRadius: BorderRadius.all(Radius.circular(10))))),
        // the chosen multiplier's glow lies under the medals, only its gold edge on top
        _at(291, 347, 86, 90, const DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(12)), boxShadow: [BoxShadow(color: Color(0x88FFC53A), blurRadius: 14, blurStyle: BlurStyle.outer)]))),
        _at(295, 265, 78, 252, _multReel()),
        _at(
          291,
          347,
          86,
          90,
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFFD45A), width: 3)),
            ),
          ),
        ),
        if (_win > 0 && _won.isNotEmpty) ...[
          _at(30, 262, 260, 260, IgnorePointer(child: CustomPaint(painter: _LinePainter([for (final l in _won) (l['line'] as num).toInt()])))),
          _at(98, 370, 122, 44, Container(decoration: _frame, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6), child: FittedBox(fit: BoxFit.scaleDown, child: _Gold(grouped(_win), 26)))),
        ],
        _at(
          18,
          538,
          354,
          54,
          Container(
            decoration: _frame,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(fit: BoxFit.scaleDown, child: _Gold(_win > 0 ? '+ ${grouped(_win)}' : 'GOOD LUCK', 28, serif: true)),
          ),
        ),
        _at(82, 608, 48, 48, _Btn(label: 'Less bet', onTap: _busy || _auto || _betIx == 0 ? null : () => setState(() => _betIx--), child: _ico(Icons.remove, size: 30, color: Colors.white))),
        _at(
          138,
          610,
          114,
          44,
          Container(
            decoration: _frame,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [art('sg_coins', size: 24), const SizedBox(width: 6), _Gold(compact(_bet), 22)])),
          ),
        ),
        _at(260, 608, 48, 48, _Btn(label: 'More bet', onTap: _busy || _auto || _betIx == _bets.length - 1 ? null : () => setState(() => _betIx++), child: _ico(Icons.add, size: 30, color: Colors.white))),
        _at(
          131,
          668,
          128,
          128,
          Semantics(
            button: true,
            label: 'Spin',
            child: GestureDetector(
              onTap: _busy || _auto ? null : _spin,
              child: AnimatedRotation(turns: _busy ? 1 : 0, duration: Duration(milliseconds: _busy ? 900 : 0), child: art('sg_spin')),
            ),
          ),
        ),
        _at(268, 680, 108, 46, _Btn(label: 'Turbo', on: _turbo, onTap: () => setState(() => _turbo = !_turbo), child: _word(Icons.flash_on, 'TURBO'))),
        _at(268, 740, 108, 46, _Btn(label: 'Auto spin', on: _auto, onTap: _toggleAuto, child: _word(_auto ? Icons.stop : Icons.play_arrow, _auto ? 'STOP' : 'AUTO'))),
        _at(
          12,
          700,
          110,
          70,
          Container(
            decoration: _frame,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              art('sg_coins', size: 28),
              const SizedBox(height: 2),
              ValueListenableBuilder<int>(
                valueListenable: App.i.coins,
                builder: (_, c, __) => TweenAnimationBuilder<double>(
                  tween: Tween(end: c.toDouble()),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => SizedBox(height: 26, child: FittedBox(fit: BoxFit.scaleDown, child: _Gold(grouped(v.round()), 19))),
                ),
              ),
            ]),
          ),
        ),
      ];

  static Widget _ico(IconData i, {double size = 24, Color color = const Color(0xFFFFE08A)}) => Icon(i, size: size, color: color);

  static Widget _word(IconData i, String t) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [_ico(i, size: 19), const SizedBox(width: 3), Text(t, style: const TextStyle(fontSize: 17, color: Color(0xFFFFE08A)))]),
      );

  /// a column of the strip, sliding while it spins
  Widget _strip(int c, double cell, double size, Widget Function(Object value, int row, bool still) draw) => AnimatedBuilder(
        animation: _reels[c],
        builder: (_, __) {
          final strip = _strips[c];
          final moving = _reels[c].isAnimating || _reels[c].value > 0;
          final y = moving ? -(strip.length - 3) * cell * (_waiting ? _reels[c].value : Curves.easeOutCubic.transform(_reels[c].value)) : 0.0;
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Transform.translate(
                offset: Offset(0, y),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < strip.length; i++) SizedBox(height: cell, width: size, child: Align(alignment: Alignment.topCenter, child: draw(strip[i], i, !moving))),
                ]),
              ),
            ),
          );
        },
      );

  Widget _reel(int c) => _strip(c, _cell, 86, (v, row, still) {
        final dim = still && _won.isNotEmpty && !_won.any((l) => _lines[(l['line'] as num).toInt()].contains(row * 3 + c));
        return art(_symArt[v]!, size: 86).dimmed(dim);
      });

  Widget _multReel() => _strip(3, _cell, 78, (v, row, still) => SizedBox(
        width: 78,
        height: 78,
        child: Stack(alignment: Alignment.center, children: [
          art(_medal[v]!, size: 78),
          _Gold('${v}x', 28, outline: true),
        ]),
      ));

  // ------------------------------------------------------------------ overlays

  Widget _payOverlay() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _payTable = false),
        child: ColoredBox(
          color: const Color(0xBB000000),
          child: _fit([
            _at(12, 100, 366, 650, const DecoratedBox(decoration: _frame)),
            _at(0, 112, 390, 34, const Center(child: _Gold('SYMBOL WINS', 24, serif: true))),
            _at(330, 108, 38, 38, _Btn(label: 'Close pay table', onTap: () => setState(() => _payTable = false), child: _ico(Icons.close, size: 20))),
            for (final (i, s) in _pays.keys.indexed) ...[
              _at(30 + (i ~/ 4) * 178.0, 160 + (i % 4) * 84.0, 72, 72, art(_symArt[s]!)),
              _at(114 + (i ~/ 4) * 178.0, 160 + (i % 4) * 84.0, 80, 72, Align(alignment: Alignment.centerLeft, child: _Gold(_pays[s]!, 24))),
            ],
            _at(30, 498, 330, 40, const FittedBox(fit: BoxFit.scaleDown, child: Text('Lion is WILD. It replaces any symbol.\nWin = total bet × symbol × multiplier reel', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFFCFD6FF))))),
            _at(0, 544, 390, 28, const Center(child: _Gold('PAY LINES', 19, serif: true))),
            for (var i = 0; i < 5; i++) ...[
              for (var r = 0; r < 3; r++)
                for (var c = 0; c < 3; c++)
                  _at(
                    48 + (i % 3) * 110.0 + c * 25,
                    580 + (i ~/ 3) * 76.0 + r * 17,
                    23,
                    15,
                    DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: _inLine(i, r, c) ? const Color(0xFFFF5348) : const Color(0xFF34407E))),
                  ),
              // line 1 is the middle row, 2 the top, 3 the bottom, 4 and 5 the diagonals
              _at(48 + (i % 3) * 110.0, 632 + (i ~/ 3) * 76.0, 73, 20, Center(child: _Gold('${i + 1}', 13))),
            ],
          ]),
        ),
      );

  static bool _inLine(int i, int r, int c) => const [[1, 1, 1], [0, 0, 0], [2, 2, 2], [0, 1, 2], [2, 1, 0]][i][c] == r;

  Widget _bigOverlay() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        // a tap closes the celebration early
        onTap: () => _show.value = 1,
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.1), radius: 1.2, colors: [Color(0xEE8A5A10), Color(0xF2060A22)], stops: [0, .7])),
          child: AnimatedBuilder(
            animation: _show,
            builder: (_, __) {
              final t = _show.value;
              final pop = .4 + .6 * Curves.elasticOut.transform((t * 2.2).clamp(0.0, 1.0));
              return _fit([
                _at(105, 170, 180, 180, Transform.scale(scale: pop, child: art('sg_lion'))),
                _at(0, 370, 390, 150, Transform.scale(scale: pop, child: const Column(children: [_Gold('MEGA', 62, serif: true, height: 1.1), _Gold('WIN', 62, serif: true, height: 1.1)]))),
                _at(
                  60,
                  530,
                  270,
                  66,
                  Container(
                    decoration: _frame,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: FittedBox(fit: BoxFit.scaleDown, child: _Gold(grouped((_win * Curves.easeOutCubic.transform((t * 1.8).clamp(0.0, 1.0))).round()), 38)),
                  ),
                ),
                // a still pile of coins (nothing falls or flies)
                for (final (x, y, s) in const [(40.0, 640.0, 70.0), (92.0, 628.0, 88.0), (165.0, 645.0, 66.0), (215.0, 626.0, 92.0), (285.0, 642.0, 72.0), (128.0, 668.0, 80.0), (245.0, 670.0, 70.0)])
                  _at(x, y, s, s, art('sg_coins')),
              ]);
            },
          ),
        ),
      );

  Future<void> _history() async {
    final me = db.auth.currentUser?.id;
    if (me == null) return;
    final load = db.from('game_plays').select('bet, payout').eq('user_id', me).eq('game', 'supergems').order('id', ascending: false).limit(30);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0D1235),
      builder: (_) => SizedBox(
        height: 420,
        child: FutureBuilder(
          future: load,
          builder: (_, snap) {
            if (snap.hasError) return Center(child: Text(errText(snap.error!)));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final rows = snap.data!;
            if (rows.isEmpty) return const Center(child: Text('No spins yet'));
            return ListView(padding: const EdgeInsets.all(14), children: [
              Text('My last spins', style: serif(20)),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Row(children: [
                    Expanded(child: Text('Bet ${grouped(r['bet'] as num)}', style: const TextStyle(color: Color(0xFFCFD6FF)))),
                    Text((r['payout'] as num) > 0 ? '+${grouped(r['payout'] as num)}' : '0',
                        style: TextStyle(color: (r['payout'] as num) > 0 ? const Color(0xFFFFCF4D) : Colors.white38, fontWeight: FontWeight.w900)),
                  ]),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

extension on Widget {
  /// symbols that are not on a winning line are darkened
  Widget dimmed(bool on) => on ? ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x8C000000), BlendMode.srcATop), child: this) : this;
}

const _frame = BoxDecoration(
  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF21B2560), Color(0xF20D1235)]),
  borderRadius: BorderRadius.all(Radius.circular(14)),
  border: Border.fromBorderSide(BorderSide(color: Color(0xFFD9A63D), width: 2)),
  boxShadow: [BoxShadow(color: Color(0xFF5A3A0A), spreadRadius: 2), BoxShadow(color: Color(0x88000000), blurRadius: 20, offset: Offset(0, 8))],
);

/// Gold lettering with a dark drop shadow.
class _Gold extends StatelessWidget {
  const _Gold(this.text, this.size, {this.serif = false, this.spacing = 0, this.height = 1.2, this.outline = false});
  final String text;
  final double size, spacing, height;
  final bool serif, outline;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: serif ? 'Cinzel' : 'Jost', fontWeight: FontWeight.w800, fontSize: size, letterSpacing: spacing, height: height);
    return Stack(children: [
      Text(text,
          textAlign: TextAlign.center,
          style: style.copyWith(
            color: const Color(0xFF3A1500),
            shadows: outline
                ? const [Shadow(color: Colors.black, blurRadius: 4), Shadow(color: Colors.black, offset: Offset(0, 2), blurRadius: 2)]
                : const [Shadow(color: Color(0xFF3A1500), offset: Offset(0, 2), blurRadius: 1)],
          )),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF6C4), Color(0xFFFFCF4D), Color(0xFFC9831A)], stops: [0, .45, 1]).createShader(r),
        child: Text(text, textAlign: TextAlign.center, style: style.copyWith(color: Colors.white)),
      ),
    ]);
  }
}

/// The blue, gold-rimmed button.
class _Btn extends StatelessWidget {
  const _Btn({required this.label, required this.child, required this.onTap, this.on = false});
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final bool on;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? .6 : 1,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: on ? const [Color(0xFFD9981E), Color(0xFF7A4A0C)] : const [Color(0xFF3550B8), Color(0xFF17225E)]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE8B84A), width: 2),
                boxShadow: const [BoxShadow(color: Color(0xFF0A0F2E), offset: Offset(0, 4))],
              ),
              child: child,
            ),
          ),
        ),
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.lines);
  final List<int> lines;
  @override
  void paint(Canvas canvas, Size s) {
    Offset at(int i) => Offset((i % 3) * _cell + 43, (i ~/ 3) * _cell + 43);
    for (final l in lines) {
      final cells = _lines[l];
      final a = at(cells[0]), b = at(cells[2]);
      final path = Path()
        ..moveTo(0, a.dy)
        ..lineTo(a.dx, a.dy)
        ..lineTo(at(cells[1]).dx, at(cells[1]).dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(s.width, b.dy);
      canvas.drawPath(path, Paint()..color = const Color(0xAAFF6A3A)..style = PaintingStyle.stroke..strokeWidth = 10..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      canvas.drawPath(path, Paint()..color = const Color(0xFFFF7A5A)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.lines != lines;
}
