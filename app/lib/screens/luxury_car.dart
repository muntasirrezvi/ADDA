import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show Sfx, GameHudBar, showGameTop30, TopWinnersPodium;
import 'live_round.dart';

/// Luxury Car: a live round game on a round green-and-gold board. Ten original luxury car badges, each with its
/// own multiplier (x2 … x100). Everyone bets in the same 35 s round; then a light runs round the outer ring and
/// stops on a badge. Bets on that badge pay its multiplier.
class LuxuryCar extends StatefulWidget {
  const LuxuryCar({super.key, required this.minBet});
  final int minBet;
  @override
  State<LuxuryCar> createState() => _LuxuryCarState();
}

/// The ten badges, in the order of the inner grid (left column, right column, row by row).
/// Names and emblems are Adda's own (not real car brands).
const luxCars = <LuxCar>[
  LuxCar('velora', 'Velora', 2, _Shape.circle, [Color(0xFF2B6BE0), Color(0xFF0B2A6E)], _Metal.silver, glyph: 'V'),
  LuxCar('stellan', 'Stellan', 5, _Shape.circle, [Color(0xFF3A3F4A), Color(0xFF0D0F14)], _Metal.silver, icon: Icons.star_rounded),
  LuxCar('rangemont', 'Rangemont', 8, _Shape.oval, [Color(0xFF2E8A55), Color(0xFF0B3A20)], _Metal.silver, icon: Icons.terrain),
  LuxCar('kaiser', 'Kaiser', 18, _Shape.shield, [Color(0xFFD8343A), Color(0xFF4A0A10)], _Metal.gold, glyph: 'K'),
  LuxCar('regent', 'Regent', 66, _Shape.plate, [Color(0xFF233A7A), Color(0xFF0A1434)], _Metal.silver, icon: Icons.workspace_premium),
  LuxCar('falcona', 'Falcona', 50, _Shape.shield, [Color(0xFFF2C230), Color(0xFF9A6A08)], _Metal.gold, glyph: 'F', glyphDark: true),
  LuxCar('aurion', 'Aurion', 100, _Shape.octagon, [Color(0xFFE23A4A), Color(0xFF6A0A16)], _Metal.gold, icon: Icons.diamond),
  LuxCar('lionhart', 'Lionhart', 88, _Shape.wings, [Color(0xFF6B4A1E), Color(0xFF2A1A08)], _Metal.silver, icon: Icons.pets),
  LuxCar('taurex', 'Taurex', 30, _Shape.hexagon, [Color(0xFF2A2A2A), Color(0xFF050505)], _Metal.gold, icon: Icons.bolt),
  LuxCar('mayfair', 'Mayfair', 20, _Shape.diamond, [Color(0xFF7A3AB8), Color(0xFF2A0C4A)], _Metal.silver, glyph: 'M'),
];

LuxCar luxCar(String id) => luxCars.firstWhere((c) => c.id == id, orElse: () => luxCars.first);

/// The outer ring: 24 badges round the board. Cheap badges come up more often, so they sit on more spots.
const _ring = [
  'aurion', 'stellan', 'velora', 'rangemont', 'velora', 'kaiser', 'stellan', 'velora', 'falcona', 'velora', 'mayfair', 'stellan',
  'regent', 'velora', 'rangemont', 'taurex', 'velora', 'kaiser', 'stellan', 'velora', 'lionhart', 'rangemont', 'velora', 'mayfair',
];

const _defaultChips = [1000, 10000, 100000, 1000000, 5000000, 10000000, 50000000];

/// coin amounts (set by the admin in settings: luxcar_chips), else 1K / 10K / 100K / 1M / 5M / 10M / 50M
List<int> get _chips {
  final v = App.i.settings['luxcar_chips'];
  if (v is List && v.isNotEmpty) {
    final l = [for (final x in v) if (x is num && x > 0) x.toInt()];
    if (l.isNotEmpty) return l.take(8).toList();
  }
  return _defaultChips;
}

class _LuxuryCarState extends State<LuxuryCar> with TickerProviderStateMixin, LiveRound<LuxuryCar> {
  @override
  String get liveGame => 'luxcar';
  @override
  int get minBet => 1000;

  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 5600), animationBehavior: AnimationBehavior.preserve);
  late final _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400), animationBehavior: AnimationBehavior.preserve)..repeat(reverse: true);
  int _lit = -1; // ring slot that is lit
  String? _winner;
  bool _popup = false;

  // auto play: the same bets again every round until it is switched off
  bool _auto = false;
  Map<String, int> _lastBets = {};
  int _autoRound = -1;

  @override
  void initState() {
    super.initState();
    startLive();
    chip = _chips.first;
  }

  @override
  void dispose() {
    stopLive();
    _spin.dispose();
    _glow.dispose();
    super.dispose();
  }

  /// "Round 2056 of Today": rounds are numbered from midnight Bangladesh time.
  int get _roundOfDay {
    final nowSec = (nowMs / 1000).floor();
    final dayStart = ((nowSec + 21600) ~/ 86400) * 86400 - 21600;
    return round - dayStart ~/ 35 + 1;
  }

  int get _todayBet => (chests?['bet'] as num? ?? 0).toInt();
  int get _profit => todayWin - _todayBet;

  Map<String, int> get _myBets => {
        for (final c in luxCars)
          if (mine(c.id) > 0) c.id: mine(c.id),
      };

  @override
  Future<void> onResult(String result) async {
    _winner = null;
    _popup = false;
    // remember this round's bets for auto play
    final b = _myBets;
    if (b.isNotEmpty) _lastBets = b;
    final spots = [for (var i = 0; i < _ring.length; i++) if (_ring[i] == result) i];
    final end = spots[math.Random(round).nextInt(spots.length)];
    final start = _lit < 0 ? 0 : _lit;
    final steps = _ring.length * 3 + ((end - start) % _ring.length + _ring.length) % _ring.length;
    var last = -1;
    void tick() {
      final step = (Curves.easeOutQuart.transform(_spin.value) * steps).floor();
      if (step != last) {
        last = step;
        setState(() => _lit = (start + step) % _ring.length);
        Sfx.play('tick', volume: .22);
      }
    }

    Sfx.play('whoosh', volume: .5);
    _spin.addListener(tick);
    await _spin.forward(from: 0);
    _spin.removeListener(tick);
    if (!mounted) return;
    setState(() {
      _winner = result;
      _popup = true;
    });
    finishReveal();
    Future.delayed(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _popup = false);
    });
  }

  /// Auto play: when a new betting window opens, put last round's bets on again.
  Future<void> _autoBet() async {
    if (!_auto || phase != 'bet' || _autoRound == round || _lastBets.isEmpty) return;
    _autoRound = round;
    final need = _lastBets.values.fold<int>(0, (a, v) => a + v);
    if (App.i.coins.value < need) {
      setState(() => _auto = false);
      return toast(context, 'Auto play stopped: not enough coins', bad: true);
    }
    // all of last round's bets in one request
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet_many', {'p_game': liveGame, 'p_bets': _lastBets}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      if (mounted) setState(() => live = {...?live, 'my_bets': r['my_bets'], 'chests': r['chests']});
    } catch (err) {
      if (mounted) {
        setState(() => _auto = false);
        toast(context, 'Auto play stopped: ${errText(err)}', bad: true);
      }
      return;
    }
    Sfx.play('coin', volume: .5);
  }

  @override
  Widget build(BuildContext context) {
    if (_auto && phase == 'bet' && secondsLeft > 2 && _autoRound != round) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoBet());
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0E0A08),
      body: DesignStage(
        width: 400,
        height: 840,
        background: Stack(children: [
          Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(center: Alignment(0, -.2), radius: 1.1, colors: [Color(0xFF3A1A12), Color(0xFF1C0C08), Color(0xFF080404)]),
            ),
          ),
          const Positioned.fill(child: Sparkles(count: 26, color: Color(0xFFFFE3A0))),
        ]),
        child: live == null
            ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD36B)))
            : Stack(children: [
                ListView(padding: const EdgeInsets.only(bottom: 16), children: [
                  _topBar(),
                  _balanceBar(),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Align(alignment: Alignment.centerLeft, child: GameHudBar(game: 'luxcar', maxText: 230)),
                  ),
                  SizedBox(height: 400, child: _boardArea()),
                  const SizedBox(height: 6),
                  _chipBar(),
                  const SizedBox(height: 8),
                  _historyStrip(),
                  const SizedBox(height: 8),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: chestRow()),
                ]),
                if (_popup && _winner != null) Positioned.fill(child: _resultPopup()),
                if (_popup && revealed && myWin > 0) Positioned.fill(child: IgnorePointer(child: CoinBurst(key: ValueKey('lc$round'), count: 40, origin: const Alignment(0, -.2), big: myWin >= myBetTotal * 10))),
              ]),
      ),
    );
  }

  // ---------- top ----------
  Widget _roundBtn(IconData i, VoidCallback onTap, {String? tip}) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE08A), Color(0xFFE09A1E)]),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 2))],
            border: Border.all(color: const Color(0xFFFFF3C4), width: 1.2),
          ),
          child: Icon(i, size: 20, color: const Color(0xFF5A2A06)),
        ),
      );

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        child: Row(children: [
          _roundBtn(Icons.menu, _menu),
          const SizedBox(width: 8),
          _roundBtn(Icons.question_mark, _help),
          Expanded(
            child: Center(
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Round '),
                  TextSpan(text: '$_roundOfDay', style: const TextStyle(color: Color(0xFFFFD36B))),
                  const TextSpan(text: ' of Today'),
                ]),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
          ),
          _roundBtn(Icons.close, () => Navigator.maybePop(context)),
        ]),
      );

  Widget _balanceBar() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 22),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF7A1E14), Color(0xFF5A120C)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x66FFD36B)),
        ),
        child: Row(children: [
          const Text('Balance: ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          const _Coin(),
          const SizedBox(width: 3),
          Flexible(
            child: ValueListenableBuilder<int>(
              valueListenable: App.i.coins,
              builder: (_, c, __) => Text(compact(c), maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
          const Spacer(),
          const Text('Profit: ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          const _Coin(),
          const SizedBox(width: 3),
          Text('${_profit > 0 ? '+' : _profit < 0 ? '-' : ''}${compact(_profit.abs())}',
              style: TextStyle(fontWeight: FontWeight.w800, color: _profit > 0 ? const Color(0xFF7CF5B5) : _profit < 0 ? const Color(0xFFFF9A8A) : Colors.white)),
        ]),
      );

  // ---------- board ----------
  Widget _boardArea() {
    final bet = phase == 'bet';
    return Stack(clipBehavior: Clip.none, children: [
      Center(child: SizedBox.square(dimension: 380, child: _board())),
      // countdown alarm clock (top left corner, outside the round board)
      Positioned(
        left: 4,
        top: 2,
        child: Pulse(
          on: bet && secondsLeft <= 5,
          radius: 30,
          color: const Color(0xFFFF9A3A),
          child: _Clock(seconds: secondsLeft, betting: bet),
        ),
      ),
      // rank (top right corner)
      Positioned(
        right: 6,
        top: 4,
        child: GestureDetector(
          onTap: () => showGameTop30(context, 'luxcar'),
          child: const Column(children: [
            Icon(Icons.emoji_events, size: 40, color: Color(0xFFFFC233), shadows: [Shadow(color: Colors.black54, blurRadius: 6)]),
            Text('Rank', style: TextStyle(color: Color(0xFFFFD36B), fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
      ),
      // your bet this round (bottom left corner) and auto play (bottom right corner)
      Positioned(left: 6, bottom: 4, child: _yourBet()),
      Positioned(right: 6, bottom: 4, child: _autoBtn()),
    ]);
  }

  Widget _board() {
    const size = 380.0;
    const ringR = size / 2 * .865; // where the ring badges sit
    return Stack(clipBehavior: Clip.none, children: [
      // gold rim + green outer band
      Positioned.fill(child: CustomPaint(painter: _BoardPainter())),
      // outer ring badges with the running light
      for (var i = 0; i < _ring.length; i++)
        Builder(builder: (_) {
          final a = -math.pi / 2 + i * 2 * math.pi / _ring.length;
          final c = Offset(size / 2 + ringR * math.cos(a), size / 2 + ringR * math.sin(a));
          const s = 34.0;
          final lit = i == _lit;
          final win = lit && _winner != null;
          return Positioned(
            left: c.dx - s / 2,
            top: c.dy - s / 2,
            width: s,
            height: s,
            child: AnimatedBuilder(
              animation: _glow,
              builder: (_, child) => Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: lit ? [BoxShadow(color: const Color(0xFFFFF0A0).withValues(alpha: win ? .6 + _glow.value * .4 : .9), blurRadius: win ? 14 + _glow.value * 10 : 14, spreadRadius: win ? 3 : 2)] : null,
                ),
                child: child,
              ),
              child: AnimatedScale(
                scale: lit ? 1.3 : 1,
                duration: const Duration(milliseconds: 120),
                child: Opacity(opacity: _lit < 0 || lit || phase == 'bet' ? 1.0 : .55, child: CarBadge(luxCar(_ring[i]), size: s)),
              ),
            ),
          );
        }),
      // inner felt with the 10 bet spots
      Center(
        child: Container(
          width: size * .7,
          height: size * .7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [Color(0xFF5FB07A), Color(0xFF2F7A4C), Color(0xFF1E5A36)], stops: [0, .7, 1]),
            border: Border.all(color: const Color(0xFFFFD36B), width: 2.5),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, spreadRadius: 1)],
          ),
          child: ClipOval(child: _grid(size * .7)),
        ),
      ),
    ]);
  }

  Widget _grid(double d) {
    return Column(children: [
      for (var row = 0; row < 5; row++)
        Expanded(
          child: Container(
            decoration: BoxDecoration(border: row == 0 ? null : const Border(top: BorderSide(color: Color(0x55FFFFFF), width: 1))),
            child: Row(children: [
              Expanded(child: _cell(luxCars[row * 2], left: true)),
              Container(width: 1.2, color: const Color(0x66FFFFFF)),
              Expanded(child: _cell(luxCars[row * 2 + 1], left: false)),
            ]),
          ),
        ),
    ]);
  }

  Widget _cell(LuxCar c, {required bool left}) {
    final m = mine(c.id);
    final win = _winner == c.id && revealed;
    final bet = phase == 'bet';
    final badge = CarBadge(c, size: 26);
    // the car itself, facing into the board
    final car = Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(left ? -1 : 1, 1, 1),
      child: CarPicture(c, width: 50, height: 32),
    );
    final mult = Text('X${c.mult}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFEFFFF2), shadows: [Shadow(color: Colors.black54, blurRadius: 3)]));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => placeBet(c.id),
      onLongPress: () => withdrawBets(c.id),
      child: AnimatedBuilder(
        animation: _glow,
        builder: (_, child) => Container(
          decoration: BoxDecoration(
            gradient: win
                ? LinearGradient(colors: [const Color(0xFFFFE08A).withValues(alpha: .55 + _glow.value * .3), const Color(0xFFE0A020).withValues(alpha: .35)])
                : m > 0
                    ? const LinearGradient(colors: [Color(0x33FFF3C4), Color(0x11FFF3C4)])
                    : null,
          ),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Opacity(
            opacity: bet || win ? 1.0 : .85,
            child: Row(mainAxisAlignment: left ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
              if (left) ...[badge, const SizedBox(width: 2), Expanded(child: car), mult]
              else ...[mult, Expanded(child: car), const SizedBox(width: 2), badge],
            ]),
          ),
        ),
      ),
    ).withBetTag(m, left: left);
  }

  Widget _yourBet() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14), border: Border.all(color: roundBet > 0 ? const Color(0xAAFFD36B) : Colors.white24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('YOUR BET', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white60, letterSpacing: .5)),
          TweenAnimationBuilder<double>(
            tween: Tween(end: roundBet.toDouble()),
            duration: const Duration(milliseconds: 400),
            builder: (_, v, __) => Row(mainAxisSize: MainAxisSize.min, children: [
              const _Coin(size: 13),
              const SizedBox(width: 3),
              Text(compact(v.round()), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFFFFD54F))),
            ]),
          ),
        ]),
      );

  Widget _autoBtn() => GestureDetector(
        onTap: () {
          setState(() => _auto = !_auto);
          if (_auto && _lastBets.isEmpty && _myBets.isNotEmpty) _lastBets = _myBets;
          toast(context, _auto ? (_lastBets.isEmpty ? 'Auto play on: place your bets once, they repeat every round' : 'Auto play on: your bets repeat every round') : 'Auto play off');
          if (_auto) _autoRound = phase == 'bet' && _myBets.isNotEmpty ? round : -1;
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: _auto ? const [Color(0xFF3DDC84), Color(0xFF128A4A)] : const [Color(0xFF4A4A4A), Color(0xFF242424)]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _auto ? const Color(0xFFB8FFD6) : Colors.white24),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(_auto ? Icons.autorenew : Icons.play_circle_outline, size: 16, color: Colors.white),
            const SizedBox(width: 4),
            Text(_auto ? 'AUTO ON' : 'AUTO', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
          ]),
        ),
      );

  // ---------- chips ----------
  Widget _chipBar() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8A1E2A), Color(0xFF4A0A12)]),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x88FFD36B), width: 1.5),
        ),
        child: Row(children: [
          if (phase == 'bet' && myOpenBets > 0) UndoBetChip(onUndo: undoBet, onAll: withdrawBets),
          Expanded(
            child: SizedBox(
              height: 70,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 2), children: [
                for (final c in _chips)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: GestureDetector(
                      onTap: () {
                        Sfx.play('pop', volume: .5);
                        setState(() => chip = c);
                      },
                      child: Center(child: LuxCoin(value: c, selected: c == chip)),
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      );

  // ---------- history ----------
  Widget _historyStrip() => GestureDetector(
        onTap: _historySheet,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: BoxDecoration(color: const Color(0xFF2A1410), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x66FFD36B))),
          child: Row(children: [
            const Text('Results', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white70)),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 42,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final (i, r) in history.take(12).indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                        Padding(padding: const EdgeInsets.only(top: 4), child: CarBadge(luxCar('$r'), size: 34)),
                        if (i == 0)
                          Positioned(
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(color: const Color(0xFF7A3AE0), borderRadius: BorderRadius.circular(4)),
                              child: const Text('New', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white)),
                            ),
                          ),
                      ]),
                    ),
                ]),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white54),
          ]),
        ),
      );

  void _historySheet() {
    final h = history.take(20).map((e) => '$e').toList();
    final counts = <String, int>{for (final c in luxCars) c.id: h.where((r) => r == c.id).length};
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A0E0A),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Win history (last 20 rounds)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final r in h) CarBadge(luxCar(r), size: 36)]),
            const SizedBox(height: 14),
            const Text('How often each car came up', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final c in luxCars)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  CarBadge(c, size: 22),
                  const SizedBox(width: 8),
                  SizedBox(width: 80, child: Text(c.name, style: const TextStyle(fontSize: 12.5))),
                  SizedBox(width: 40, child: Text('X${c.mult}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFFFD36B), fontWeight: FontWeight.w800))),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: h.isEmpty ? 0 : counts[c.id]! / h.length, minHeight: 7, color: const Color(0xFF3DDC84), backgroundColor: Colors.white10),
                    ),
                  ),
                  SizedBox(width: 28, child: Text('${counts[c.id]}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  // ---------- result ----------
  Widget _resultPopup() {
    final c = luxCar(_winner!);
    final won = revealed && myWin > 0;
    final played = myBetTotal > 0;
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .4, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: Container(
            width: 270,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2E7A4C), Color(0xFF0E3A22)]),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFFFD36B), width: 2.5),
              boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 24)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('ROUND $_roundOfDay RESULT', style: const TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800, color: Color(0xFFFFE9A8))),
              const SizedBox(height: 10),
              Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                const SizedBox(width: 220, height: 120, child: Rays(color: Color(0xFFFFE08A), opacity: .5, count: 14)),
                CarPicture(c, width: 210, height: 120),
                Positioned(right: -6, top: -8, child: CarBadge(c, size: 52)),
              ]),
              const SizedBox(height: 6),
              Text('${c.name}  X${c.mult}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 8),
              if (won) ...[
                const Text('YOU WIN', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 3, color: Color(0xFFFFE9A8))),
                CoinText('+${grouped(myWin)}', size: 24),
              ] else
                Text(played ? 'No luck this time, try the next round!' : 'Place a bet for the next round', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              if (revealed && (live?['top'] as List? ?? const []).isNotEmpty) ...[
                const SizedBox(height: 10),
                TopWinnersPodium((live?['top'] as List).whereType<Map>().toList(), accent: const Color(0xFFFFD36B)),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  void _menu() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF1A0E0A),
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ValueListenableBuilder<bool>(
              valueListenable: Sfx.mutedNow,
              builder: (_, m, __) => ListTile(
                leading: Icon(m ? Icons.volume_off : Icons.volume_up, color: const Color(0xFFFFD36B)),
                title: Text(m ? 'Sound off' : 'Sound on'),
                onTap: () => Sfx.setMuted(!m),
              ),
            ),
            ListTile(leading: const Icon(Icons.emoji_events, color: Color(0xFFFFD36B)), title: const Text('Daily ranking'), onTap: () {
              Navigator.pop(ctx);
              showGameTop30(context, 'luxcar');
            }),
            ListTile(leading: const Icon(Icons.history, color: Color(0xFFFFD36B)), title: const Text('Win history'), onTap: () {
              Navigator.pop(ctx);
              _historySheet();
            }),
            ListTile(leading: const Icon(Icons.help_outline, color: Color(0xFFFFD36B)), title: const Text('How to play'), onTap: () {
              Navigator.pop(ctx);
              _help();
            }),
          ]),
        ),
      );

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Luxury Car'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('1. Pick a coin (1K, 10K, 100K, 1M, 5M, 10M or 50M).\n'
                  '2. Tap a car in the middle of the board to bet on it. Tap again to add more. Hold a car to take that bet back, or tap Undo.\n'
                  '3. When the clock reaches 0, the light runs round the outer ring and stops on a car.\n'
                  '4. Bets on that car pay its multiplier. A new round starts by itself every 35 seconds.\n'
                  '5. AUTO repeats your bets every round until you switch it off.\n\n'
                  'Coins are virtual and only for fun inside Adda. Car names and badges are Adda\'s own.'),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 8, children: [
                for (final c in luxCars)
                  Row(mainAxisSize: MainAxisSize.min, children: [CarBadge(c, size: 22), const SizedBox(width: 4), Text('X${c.mult}', style: const TextStyle(fontWeight: FontWeight.w800))]),
              ]),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

extension on Widget {
  /// my coins on a bet spot, as a little gold tag
  Widget withBetTag(int amount, {required bool left}) => Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: this),
        if (amount > 0)
          Positioned(
            bottom: 2,
            left: left ? null : 6,
            right: left ? 6 : null,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFE08A), Color(0xFFE09A1E)]),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 3)],
                ),
                child: Text(compact(amount), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF4A2406))),
              ),
            ),
          ),
      ]);
}

class _Coin extends StatelessWidget {
  const _Coin({this.size = 16});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(center: Alignment(-.3, -.3), colors: [Color(0xFFFFF0A8), Color(0xFFF2B623), Color(0xFFB07A0E)]),
        ),
      );
}

/// Alarm-clock countdown.
class _Clock extends StatelessWidget {
  const _Clock({required this.seconds, required this.betting});
  final int seconds;
  final bool betting;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 70,
        height: 70,
        child: Stack(alignment: Alignment.center, children: [
          // bells
          for (final x in [-1.0, 1.0])
            Align(
              alignment: Alignment(x * .82, -.92),
              child: Transform.rotate(angle: x * .5, child: Container(width: 20, height: 12, decoration: BoxDecoration(color: const Color(0xFFE0A020), borderRadius: BorderRadius.circular(10)))),
            ),
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(colors: [Color(0xFFFFE08A), Color(0xFFE09A1E)]),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 3))],
            ),
            alignment: Alignment.center,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF7A3A10)),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(seconds.toString().padLeft(2, '0'), style: const TextStyle(fontSize: 20, height: 1, fontWeight: FontWeight.w900, color: Color(0xFFFFE9A8))),
                Text(betting ? 'BET' : 'SPIN', style: const TextStyle(fontSize: 8, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white70)),
              ]),
            ),
          ),
        ]),
      );
}

/// Gold rim, green band and the gold line round the inner felt.
class _BoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    // drop shadow
    canvas.drawCircle(c + const Offset(0, 6), r, Paint()..color = Colors.black54..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    // gold rim (3D: light top, dark bottom)
    canvas.drawCircle(c, r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3B0), Color(0xFFE8B830), Color(0xFF9A6A10), Color(0xFFF5D060)], stops: [0, .35, .7, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(c, r * .955, Paint()..shader = const LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xFFFFE9A0), Color(0xFFB8860B)]).createShader(Rect.fromCircle(center: c, radius: r)));
    // green outer band
    canvas.drawCircle(c, r * .935, Paint()..shader = const RadialGradient(colors: [Color(0xFF1F6A3E), Color(0xFF14532F), Color(0xFF0A3A1E)], stops: [.6, .85, 1]).createShader(Rect.fromCircle(center: c, radius: r * .935)));
    // thin gold line inside the band
    canvas.drawCircle(c, r * .79, Paint()..color = const Color(0xAAFFD36B)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    // tiny bulbs on the rim
    final bulb = Paint()..color = const Color(0xFFFFF8D0);
    for (var i = 0; i < 48; i++) {
      final a = i * 2 * math.pi / 48;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r * .978), 1.6, bulb);
    }
  }

  @override
  bool shouldRepaint(_BoardPainter o) => false;
}

// ================= badges =================

enum _Shape { circle, oval, shield, plate, octagon, hexagon, diamond, wings }

enum _Metal { gold, silver }

class LuxCar {
  const LuxCar(this.id, this.name, this.mult, this.shape, this.enamel, this.metal, {this.glyph, this.icon, this.glyphDark = false});
  final String id, name;
  final int mult;
  final _Shape shape;
  final List<Color> enamel;
  final _Metal metal;
  final String? glyph;
  final IconData? icon;
  final bool glyphDark;
}

/// An original luxury car badge: metal bezel, enamel face and a monogram or symbol.
class CarBadge extends StatelessWidget {
  const CarBadge(this.car, {super.key, this.size = 32});
  final LuxCar car;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/games/lux_logo_${car.id}.webp',
        width: size * 1.1,
        height: size * 1.1,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _drawn(),
      );

  Widget _drawn() {
    final w = car.shape == _Shape.oval || car.shape == _Shape.plate || car.shape == _Shape.wings ? size * 1.0 : size;
    final h = switch (car.shape) { _Shape.oval => size * .66, _Shape.plate => size * .78, _Shape.wings => size * .62, _ => size };
    final ink = car.glyphDark ? const Color(0xFF2A1A02) : (car.metal == _Metal.gold ? const Color(0xFFFFE9A0) : const Color(0xFFF2F4F8));
    final face = car.icon != null
        ? Icon(car.icon, size: h * .5, color: ink, shadows: const [Shadow(color: Colors.black54, blurRadius: 2, offset: Offset(0, 1))])
        : Text(car.glyph ?? '', style: TextStyle(fontSize: h * .48, height: 1, fontWeight: FontWeight.w900, color: ink, fontFamily: 'serif', shadows: const [Shadow(color: Colors.black54, blurRadius: 2, offset: Offset(0, 1))]));
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: _BadgePainter(car),
        child: Center(child: Padding(padding: EdgeInsets.only(top: car.shape == _Shape.shield ? h * .04 : 0), child: face)),
      ),
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter(this.car);
  final LuxCar car;

  Path _path(Rect r) {
    final p = Path();
    final c = r.center;
    switch (car.shape) {
      case _Shape.circle:
        p.addOval(r);
      case _Shape.oval:
        p.addOval(r);
      case _Shape.plate:
        p.addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height * .18)));
      case _Shape.shield:
        p
          ..moveTo(r.left, r.top + r.height * .08)
          ..quadraticBezierTo(c.dx, r.top - r.height * .04, r.right, r.top + r.height * .08)
          ..lineTo(r.right, r.top + r.height * .5)
          ..quadraticBezierTo(r.right, r.bottom - r.height * .12, c.dx, r.bottom)
          ..quadraticBezierTo(r.left, r.bottom - r.height * .12, r.left, r.top + r.height * .5)
          ..close();
      case _Shape.octagon:
      case _Shape.hexagon:
        final n = car.shape == _Shape.octagon ? 8 : 6;
        for (var i = 0; i < n; i++) {
          final a = (car.shape == _Shape.octagon ? math.pi / 8 : 0) + i * 2 * math.pi / n;
          final pt = c + Offset(math.cos(a) * r.width / 2, math.sin(a) * r.height / 2);
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        p.close();
      case _Shape.diamond:
        p
          ..moveTo(c.dx, r.top)
          ..lineTo(r.right, c.dy)
          ..lineTo(c.dx, r.bottom)
          ..lineTo(r.left, c.dy)
          ..close();
      case _Shape.wings:
        // round centre with swept wings either side
        p.addOval(Rect.fromCircle(center: c, radius: r.height * .46));
        for (final s in [-1.0, 1.0]) {
          final w = Path()
            ..moveTo(c.dx + s * r.height * .3, c.dy - r.height * .3)
            ..quadraticBezierTo(c.dx + s * r.width * .42, r.top, c.dx + s * r.width * .5, c.dy - r.height * .12)
            ..quadraticBezierTo(c.dx + s * r.width * .36, c.dy + r.height * .05, c.dx + s * r.width * .46, c.dy + r.height * .1)
            ..quadraticBezierTo(c.dx + s * r.width * .3, c.dy + r.height * .3, c.dx + s * r.height * .3, c.dy + r.height * .3)
            ..close();
          p.addPath(w, Offset.zero);
        }
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size s) {
    final outer = Offset.zero & s;
    final metal = car.metal == _Metal.gold
        ? const [Color(0xFFFFF6C8), Color(0xFFE8B830), Color(0xFF8A5A08), Color(0xFFF2D070)]
        : const [Color(0xFFFFFFFF), Color(0xFFC8CDD6), Color(0xFF6A707C), Color(0xFFE4E8EE)];
    final op = _path(outer);
    canvas.drawShadow(op, Colors.black, 2.5, false);
    canvas.drawPath(op, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: metal, stops: const [0, .35, .7, 1]).createShader(outer));
    final inset = s.shortestSide * .11;
    final inner = outer.deflate(inset);
    final ip = _path(inner);
    canvas.drawPath(ip, Paint()..shader = RadialGradient(center: const Alignment(-.3, -.4), radius: 1.1, colors: [Color.lerp(car.enamel[0], Colors.white, .18)!, car.enamel[0], car.enamel[1]], stops: const [0, .45, 1]).createShader(inner));
    // glossy highlight across the top half
    canvas.save();
    canvas.clipPath(ip);
    canvas.drawOval(Rect.fromLTWH(inner.left - inner.width * .2, inner.top - inner.height * .55, inner.width * 1.4, inner.height * .95), Paint()..color = Colors.white.withValues(alpha: .16));
    canvas.restore();
    // fine inner bezel line
    canvas.drawPath(ip, Paint()..color = metal[1].withValues(alpha: .9)..style = PaintingStyle.stroke..strokeWidth = math.max(.8, s.shortestSide * .03));
  }

  @override
  bool shouldRepaint(_BadgePainter o) => o.car != car;
}


/// The car picture of an option (AI-drawn 3D render), or the badge if the picture is missing.
class CarPicture extends StatelessWidget {
  const CarPicture(this.car, {super.key, required this.width, required this.height});
  final LuxCar car;
  final double width, height;
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/games/lux_car_${car.id}.webp',
        width: width,
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => SizedBox(width: width, height: height, child: Center(child: CarBadge(car, size: height * .8))),
      );
}

/// A premium 3D gold coin for choosing the bet amount: ridged gold rim, coloured enamel face, clear amount.
/// The picked coin lifts up and glows.
class LuxCoin extends StatelessWidget {
  const LuxCoin({super.key, required this.value, this.selected = false, this.size = 52});
  final int value;
  final bool selected;
  final double size;

  static Color faceFor(int v) => v >= 50000000
      ? const Color(0xFF1A1A1A)
      : v >= 10000000
          ? const Color(0xFF6A1FB8)
          : v >= 5000000
              ? const Color(0xFFC2185B)
              : v >= 1000000
                  ? const Color(0xFFD84315)
                  : v >= 100000
                      ? const Color(0xFF1565C0)
                      : v >= 10000
                          ? const Color(0xFF00897B)
                          : const Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final s = selected ? size * 1.14 : size;
    final face = faceFor(value);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: s,
      height: s,
      transform: Matrix4.translationValues(0, selected ? -4 : 0, 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          if (selected) const BoxShadow(color: Color(0xDDFFE07A), blurRadius: 16, spreadRadius: 3),
          const BoxShadow(color: Colors.black87, blurRadius: 5, offset: Offset(0, 4)),
        ],
      ),
      child: CustomPaint(
        painter: _CoinPainter(face, selected),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(s * .24),
            child: FittedBox(
              child: Text(
                compact(value),
                style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -.3, shadows: [
                  Shadow(color: Colors.black87, blurRadius: 2, offset: Offset(0, 1.2)),
                  Shadow(color: Color(0x66FFE9A0), blurRadius: 6),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoinPainter extends CustomPainter {
  _CoinPainter(this.face, this.selected);
  final Color face;
  final bool selected;
  @override
  void paint(Canvas canvas, Size sz) {
    final c = sz.center(Offset.zero);
    final r = sz.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    // thick gold rim: light at the top, dark at the bottom (3D)
    canvas.drawCircle(c, r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF4C2), Color(0xFFF2C230), Color(0xFF9A6A08), Color(0xFFE8B830)], stops: [0, .35, .75, 1]).createShader(rect));
    // ridges round the rim
    final ridge = Paint()..color = const Color(0x66704A00)..strokeWidth = math.max(1, r * .045);
    for (var i = 0; i < 36; i++) {
      final a = i * math.pi * 2 / 36;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r * .86), c + Offset(math.cos(a), math.sin(a)) * (r * .98), ridge);
    }
    // inner bevel
    canvas.drawCircle(c, r * .8, Paint()..shader = const LinearGradient(begin: Alignment.bottomRight, end: Alignment.topLeft, colors: [Color(0xFFFFF0B0), Color(0xFFB8860B)]).createShader(rect));
    // enamel face
    final fr = Rect.fromCircle(center: c, radius: r * .72);
    canvas.drawCircle(c, r * .72, Paint()..shader = RadialGradient(center: const Alignment(-.35, -.45), radius: 1.1, colors: [Color.lerp(face, Colors.white, .35)!, face, Color.lerp(face, Colors.black, .45)!], stops: const [0, .5, 1]).createShader(fr));
    // gloss
    canvas.save();
    canvas.clipPath(Path()..addOval(fr));
    canvas.drawOval(Rect.fromLTWH(fr.left - fr.width * .1, fr.top - fr.height * .45, fr.width * 1.2, fr.height * .8), Paint()..color = Colors.white.withValues(alpha: .18));
    canvas.restore();
    if (selected) canvas.drawCircle(c, r * .98, Paint()..color = const Color(0xFFFFF6D0)..style = PaintingStyle.stroke..strokeWidth = r * .07);
  }

  @override
  bool shouldRepaint(_CoinPainter o) => o.face != face || o.selected != selected;
}
