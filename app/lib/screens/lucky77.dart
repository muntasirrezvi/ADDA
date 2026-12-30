import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart';

/// Lucky 77: a slot machine with three reels, three rows and five lines (3 rows + 2 diagonals).
/// The result and every payout come from the server. Coins only.
class Lucky77 extends StatefulWidget {
  const Lucky77({super.key, this.minBet = 10000, this.previewBig = false});
  final int minBet;
  /// screenshot tests only: opens on a finished big win
  final bool previewBig;
  @override
  State<Lucky77> createState() => _Lucky77State();
}

// server symbol -> picture ('bar' is drawn as the diamond and 'lemon' as the mango)
const _symArt = {
  'seven': 'l77_seven',
  'bell': 'l77_bell',
  'bar': 'l77_diamond',
  'melon': 'l77_melon',
  'grape': 'l77_grape',
  'lemon': 'l77_mango',
  'cherry': 'l77_cherry',
};
const _syms = ['seven', 'bell', 'bar', 'melon', 'grape', 'lemon', 'cherry'];
// times the line bet (total bet / 5); the same numbers as _slot_syms() on the server
const _pays = {'seven': 1000, 'bell': 300, 'bar': 100, 'melon': 50, 'grape': 30, 'lemon': 15, 'cherry': 5};
const _twoCherry = 3;
const _bets = [10000, 50000, 100000, 500000, 1000000, 5000000, 10000000, 50000000, 100000000, 500000000, 1000000000, 5000000000, 10000000000];
const _lineColors = [Color(0xFFFF4D5E), Color(0xFF31C46A), Color(0xFF2E9BFF), Color(0xFFFFA11F), Color(0xFFB04DFF)];
const _design = Size(390, 790);

LinearGradient _v(List<Color> c, [List<double>? s]) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c, stops: s);
final _gold = _v(const [Color(0xFFFFF3B0), Color(0xFFF0B429), Color(0xFFA96A06)], const [0, .55, 1]);
const _amber = Color(0xFFFFD54F);
const _pink = Color(0xFFF7CFE6);

class _Lucky77State extends State<Lucky77> with TickerProviderStateMixin {
  final _rnd = math.Random();
  int _betIx = 0;
  bool _spinning = false;
  /// reels are looping while the server picks the result
  bool _waiting = false;
  bool _auto = false;
  int _lastWin = 0;
  bool _bigShown = false;
  bool _payTable = false;
  Map<String, dynamic>? _info;
  Map<String, dynamic>? _chests;
  List<String> _grid = ['bell', 'cherry', 'grape', 'seven', 'seven', 'seven', 'lemon', 'bar', 'melon'];
  List<Map> _lines = [];
  late final List<List<String>> _strips = List.generate(3, (c) => [_grid[c], _grid[3 + c], _grid[6 + c]]);
  late final List<AnimationController> _reels = List.generate(3, (_) => AnimationController(vsync: this, duration: const Duration(milliseconds: 1200), animationBehavior: AnimationBehavior.preserve));
  late final AnimationController _big = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800), animationBehavior: AnimationBehavior.preserve);
  Timer? _infoTimer;

  int get _bet => _bets[_betIx];

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    _betIx = _bets.indexWhere((b) => b >= widget.minBet).clamp(0, _bets.length - 1);
    if (widget.previewBig) {
      _grid = ['cherry', 'cherry', 'lemon', 'lemon', 'lemon', 'lemon', 'lemon', 'grape', 'bar'];
      for (var c = 0; c < 3; c++) {
        _strips[c] = [_grid[c], _grid[3 + c], _grid[6 + c]];
      }
      _lines = [{'line': 0}, {'line': 1}, {'line': 4}];
      _lastWin = 66000;
      _bigShown = true;
      _big.value = .8;
    }
    _loadInfo();
    _infoTimer = Timer.periodic(const Duration(seconds: 15), (_) => _loadInfo());
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _auto = false;
    _infoTimer?.cancel();
    for (final r in _reels) {
      r.dispose();
    }
    _big.dispose();
    super.dispose();
  }

  Future<void> _loadInfo() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('slot_info') as Map);
      if (!mounted) return;
      final c = r['coins'] as num?;
      if (c != null && !_spinning) App.i.coins.value = c.toInt();
      setState(() {
        _info = r;
        _chests = Map<String, dynamic>.from(r['chests'] as Map);
      });
    } catch (_) {}
  }

  Future<void> _spin() async {
    if (_spinning) return;
    if (App.i.coins.value < _bet) {
      setState(() => _auto = false);
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    setState(() {
      _spinning = true;
      _bigShown = false;
      _lines = [];
      _lastWin = 0;
    });
    App.i.coins.value -= _bet;
    Sfx.play('whoosh', volume: .6);
    // the reels start at once and loop until the server answers
    for (var c = 0; c < 3; c++) {
      final now = _strips[c].take(3).toList();
      _strips[c] = [...now, for (var i = 0; i < 6; i++) _syms[_rnd.nextInt(_syms.length)], ...now];
      _reels[c]
        ..duration = const Duration(milliseconds: 420)
        ..value = 0
        ..repeat();
    }
    setState(() => _waiting = true);
    Map<String, dynamic> r;
    try {
      r = Map<String, dynamic>.from(await App.i.rpc('slot_spin', {'p_bet': _bet}) as Map);
    } catch (e) {
      App.i.coins.value += _bet;
      if (mounted) {
        for (var c = 0; c < 3; c++) {
          _reels[c].value = 0;
          _strips[c] = _strips[c].take(3).toList();
        }
        _waiting = false;
        toast(context, errText(e), bad: true);
        setState(() {
          _spinning = false;
          _auto = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final grid = [for (final s in r['grid'] as List) '$s'];
    // each reel: what is showing now, some blur, then the three symbols the server picked
    for (var c = 0; c < 3; c++) {
      _strips[c] = [..._strips[c].take(3), for (var i = 0; i < 16 + c * 6; i++) _syms[_rnd.nextInt(_syms.length)], grid[c], grid[3 + c], grid[6 + c]];
    }
    final stops = <Future>[];
    for (var c = 0; c < 3; c++) {
      _reels[c]
        ..stop()
        ..duration = Duration(milliseconds: 900 + c * 350)
        ..value = 0;
      stops.add(_reels[c].forward().then((_) => Sfx.play('tick', volume: .7)));
    }
    setState(() => _waiting = false);
    await Future.wait(stops);
    if (!mounted) return;
    final payout = (r['payout'] as num).toInt();
    final big = r['big'] == true;
    setState(() {
      _grid = grid;
      for (var c = 0; c < 3; c++) {
        _strips[c] = [grid[c], grid[3 + c], grid[6 + c]];
        _reels[c].value = 0;
      }
      _lines = (r['lines'] as List).cast<Map>();
      _lastWin = payout;
      _chests = Map<String, dynamic>.from(r['chests'] as Map);
      _spinning = false;
    });
    if (payout > 0) {
      Sfx.play('win');
      Future.delayed(const Duration(milliseconds: 800), () => Sfx.play('coin'));
    }
    coinsAfterReveal((r['coins'] as num).toInt(), delayMs: big ? 1800 : (payout > 0 ? 800 : 0));
    if (big) {
      setState(() => _bigShown = true);
      _loadInfo();
      await _big.forward(from: 0).orCancel.catchError((_) {});
      if (!mounted) return;
      setState(() => _bigShown = false);
    }
    if (_auto && mounted) {
      await Future.delayed(Duration(milliseconds: payout > 0 ? 900 : 350));
      if (_auto && mounted) _spin();
    }
  }

  void _toggleAuto() {
    setState(() => _auto = !_auto);
    if (_auto && !_spinning) _spin();
  }

  // ------------------------------------------------------------------ layout

  /// the screen is drawn at one design size and scaled to fit, so it lines up the same on every phone
  Widget _fit(Widget child, {Alignment align = Alignment.topCenter}) => SafeArea(
        child: SizedBox.expand(
          child: FittedBox(alignment: align, child: SizedBox(width: _design.width, height: _design.height, child: child)),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF220519),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(0, -.64), radius: 1.35, colors: [Color(0xFF8D1D66), Color(0xFF4A0B39), Color(0xFF220519)], stops: [0, .45, 1]),
          ),
          child: Stack(children: [
            Positioned.fill(
              child: _fit(Column(children: [
                _topBar(),
                const SizedBox(height: 10),
                const _Title('LUCKY 77', 38),
                const SizedBox(height: 10),
                _winners(),
                const SizedBox(height: 10),
                _cabinet(),
                const SizedBox(height: 11),
                _leds(),
                const SizedBox(height: 11),
                _buttons(),
                const SizedBox(height: 15),
                _chestRow(),
              ])),
            ),
            if (_payTable) Positioned.fill(child: _payOverlay()),
            if (_bigShown) Positioned.fill(child: _bigOverlay()),
          ]),
        ),
      );

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(gradient: _gold, borderRadius: BorderRadius.circular(30)),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                  decoration: BoxDecoration(gradient: _v(const [Color(0xFF4B1250), Color(0xFF2A0730)]), borderRadius: BorderRadius.circular(30)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    art('l77_coin', size: 26),
                    const SizedBox(width: 6),
                    Flexible(
                      child: ValueListenableBuilder<int>(
                        valueListenable: App.i.coins,
                        builder: (_, c, __) => TweenAnimationBuilder<double>(
                          tween: Tween(end: c.toDouble()),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => FittedBox(fit: BoxFit.scaleDown, child: Text(grouped(v.round()), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18))),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          _Round(icon: Icons.info_outline, label: 'Pay table', onTap: () => setState(() => _payTable = true)),
          _Round(icon: Icons.history, label: 'My spins', onTap: _history),
          ValueListenableBuilder<bool>(
            valueListenable: Sfx.mutedNow,
            builder: (_, off, __) => _Round(icon: off ? Icons.volume_off : Icons.volume_up, label: 'Sound', onTap: () => Sfx.setMuted(!off)),
          ),
          _Round(icon: Icons.question_mark, label: 'How to play', onTap: _help),
          _Round(icon: Icons.close, label: 'Close', onTap: () => Navigator.maybePop(context)),
        ]),
      );

  Widget _winners() {
    final wins = (_info?['big_wins'] as List? ?? const []).cast<Map>();
    final count = (_info?['winners_today'] as num? ?? 0).toInt();
    Widget cell(Widget top, String name, String amount) => SizedBox(
          width: 70,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            top,
            if (name.isNotEmpty) Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            Text(amount, style: const TextStyle(color: _amber, fontSize: 12, fontWeight: FontWeight.w900)),
          ]),
        );
    return Container(
      height: 76,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(gradient: _gold, borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(gradient: _v(const [Color(0xFF7C1456), Color(0xFF4D0937)]), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          cell(art('l77_trophy', size: 42), '', count > 99 ? '99+' : '$count'),
          if (wins.isEmpty)
            const Expanded(child: Center(child: Text('Big wins show here', style: TextStyle(color: Colors.white54, fontSize: 13))))
          else
            for (final w in wins.take(3)) cell(Avatar(profile: Map<String, dynamic>.from(w), size: 36), '${w['username'] ?? ''}', compact(w['payout'] as num)),
          SizedBox(
            width: 70,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.circle, color: Color(0xFF6BE675), size: 8),
                SizedBox(width: 4),
                Text('Online', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
              ]),
              Text('${_info?['online'] ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
            ]),
          ),
        ]),
      ),
    );
  }

  static const _cellH = 101.0;

  Widget _cabinet() {
    // line number tags: the three rows, then the two diagonals at the corners
    Widget tag(int line, {double? left, double? right, required double top}) => Positioned(
          left: left,
          right: right,
          top: top,
          child: Container(
            width: 20,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _lineColors[line], borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 2))]),
            child: Text('${line + 1}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
          ),
        );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: _gold,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 14)), BoxShadow(color: Color(0x44FFB52B), blurRadius: 26)],
      ),
      child: Container(
        height: 330,
        decoration: BoxDecoration(gradient: _v(const [Color(0xFFB4257F), Color(0xFF5D0A45)]), borderRadius: BorderRadius.circular(22)),
        child: Stack(children: [
          for (var i = 0; i < 9; i++) ...[
            Positioned(left: 30 + i * 37, top: 1.5, child: _Bulb(on: _spinning ? i.isEven : true)),
            Positioned(left: 30 + i * 37, bottom: 1.5, child: _Bulb(on: _spinning ? i.isOdd : true)),
          ],
          Positioned(
            left: 27,
            right: 27,
            top: 9,
            bottom: 9,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(gradient: _gold, borderRadius: BorderRadius.circular(14)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(children: [
                  Row(children: [
                    for (var c = 0; c < 3; c++) ...[
                      if (c > 0) Container(width: 3, color: const Color(0xFFD99A14)),
                      Expanded(child: _reel(c)),
                    ],
                  ]),
                  Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _LinePainter([for (final l in _lines) (l['line'] as num).toInt()])))),
                ]),
              ),
            ),
          ),
          tag(3, left: 4, top: 9),
          tag(4, right: 4, top: 9),
          for (var i = 0; i < 3; i++) ...[
            tag(i, left: 4, top: 13 + _cellH * i + _cellH / 2 - 11),
            tag(i, right: 4, top: 13 + _cellH * i + _cellH / 2 - 11),
          ],
          tag(4, left: 4, top: 299),
          tag(3, right: 4, top: 299),
        ]),
      ),
    );
  }

  Widget _reel(int c) => DecoratedBox(
        decoration: BoxDecoration(gradient: _v(const [Color(0xFFC9B79C), Color(0xFFFFFAF0), Color(0xFFFFFFFF), Color(0xFFFFFAF0), Color(0xFFC9B79C)], const [0, .24, .5, .76, 1])),
        child: SizedBox(
          height: _cellH * 3,
          child: AnimatedBuilder(
            animation: _reels[c],
            builder: (_, __) {
              final strip = _strips[c];
              final moving = _reels[c].isAnimating || _reels[c].value > 0;
              final y = moving ? -(strip.length - 3) * _cellH * (_waiting ? _reels[c].value : Curves.easeOutCubic.transform(_reels[c].value)) : 0.0;
              final blur = _reels[c].isAnimating && (_waiting || _reels[c].value < .85);
              return ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Transform.translate(
                    offset: Offset(0, y),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final s in strip)
                        SizedBox(height: _cellH, child: Center(child: Opacity(opacity: blur ? .75 : 1, child: art(_symArt[s] ?? 'l77_coin', size: 80)))),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _leds() {
    Widget led(String label, String value, Color color) => Expanded(
          child: Column(children: [
            Text(label, style: const TextStyle(color: _pink, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .5)),
            const SizedBox(height: 3),
            Container(
              height: 36,
              width: double.infinity,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(color: const Color(0xFF1D0415), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF8A3A6C), width: 2)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w900))),
            ),
          ]),
        );
    final today = (_chests?['win'] as num? ?? 0).toInt();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        led('TOTAL BET', grouped(_bet), Colors.white),
        const SizedBox(width: 8),
        led("TODAY'S WIN", grouped(today), _amber),
        const SizedBox(width: 8),
        led('WIN', _lastWin > 0 ? grouped(_lastWin) : '', _amber),
      ]),
    );
  }

  Widget _buttons() {
    final locked = _spinning || _auto;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        Expanded(flex: 10, child: _Press(look: _Look.teal, label: 'BET', sign: '−', onTap: locked || _betIx == 0 ? null : () => setState(() => _betIx--))),
        const SizedBox(width: 9),
        Expanded(flex: 10, child: _Press(look: _Look.teal, label: 'BET', sign: '+', onTap: locked || _betIx == _bets.length - 1 ? null : () => setState(() => _betIx++))),
        const SizedBox(width: 9),
        Expanded(flex: 10, child: _Press(look: _Look.violet, label: _auto ? 'STOP' : 'AUTO', onTap: _toggleAuto)),
        const SizedBox(width: 9),
        Expanded(flex: 18, child: _Press(look: _Look.spin, label: 'SPIN', onTap: locked ? null : _spin)),
      ]),
    );
  }

  Widget _chestRow() {
    final s = _chests;
    final bet = (s?['bet'] as num? ?? 0).toInt();
    final levels = [for (final l in (s?['levels'] as List? ?? const [5000000, 50000000, 250000000, 500000000, 2500000000])) (l as num).toInt()];
    final rewards = [for (final r in (s?['rewards'] as List? ?? const [])) (r as num).toInt()];
    final opened = {for (final o in (s?['opened'] as List? ?? const [])) (o as num).toInt()};
    var progress = 0.0;
    for (var i = 0; i < levels.length; i++) {
      final lo = i == 0 ? 0 : levels[i - 1];
      if (bet >= levels[i]) {
        progress = (i + 1) / levels.length;
      } else {
        progress += ((bet - lo) / (levels[i] - lo)).clamp(0.0, 1.0) / levels.length;
        break;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: SizedBox(
        height: 80,
        child: Stack(children: [
          Positioned(
            left: 14,
            right: 14,
            top: 46,
            child: Container(
              height: 8,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: const Color(0xFF1D0415), borderRadius: BorderRadius.circular(6)),
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: const LinearGradient(colors: [_amber, Color(0xFFFF8A00)]))),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < levels.length && i < 5; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  if (opened.contains(i + 1)) {
                    toast(context, 'Already collected today');
                  } else if (bet >= levels[i]) {
                    final r = await claimChest(context, 'slots777', i + 1);
                    if (r != null && mounted) setState(() => _chests = r);
                  } else {
                    toast(context, 'Play ${compact(levels[i] - bet)} more today to open it${i < rewards.length ? ' (+${compact(rewards[i])} coins)' : ''}');
                  }
                },
                child: SizedBox(
                  width: 62,
                  child: Column(children: [
                    Container(
                      decoration: bet >= levels[i] && !opened.contains(i + 1) ? const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0xAAFFE07A), blurRadius: 16)]) : null,
                      child: Stack(alignment: Alignment.center, children: [
                        Opacity(opacity: opened.contains(i + 1) ? .45 : 1, child: art('l77_chest${i + 1}', size: 58)),
                        if (opened.contains(i + 1)) const Icon(Icons.check_circle, color: Color(0xFF6BE675), size: 22),
                      ]),
                    ),
                    const SizedBox(height: 4),
                    Text(compact(levels[i]), style: const TextStyle(color: _amber, fontSize: 12, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ overlays

  Widget _payOverlay() {
    int amount(int pay) => _bet ~/ 5 * pay;
    Widget row(String sym, int copies, int pay) => Container(
          height: 56,
          margin: const EdgeInsets.only(top: 7),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(13), border: Border.all(color: const Color(0x33FFD76A))),
          child: Row(children: [
            for (var i = 0; i < copies; i++) Padding(padding: const EdgeInsets.only(right: 6), child: art(_symArt[sym]!, size: 42)),
            if (copies == 2) const Padding(padding: EdgeInsets.only(left: 6), child: Text('ANY', style: TextStyle(color: _pink, fontSize: 16, fontWeight: FontWeight.w900))),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(children: [
                    art('l77_coin', size: 20),
                    const SizedBox(width: 6),
                    Text(grouped(amount(pay)), style: const TextStyle(color: _amber, fontSize: 18, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
            ),
          ]),
        );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _payTable = false),
      child: ColoredBox(
        color: const Color(0xCC0B0008),
        child: _fit(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(gradient: _gold, borderRadius: BorderRadius.circular(24)),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(gradient: _v(const [Color(0xFF6D104E), Color(0xFF2B0520)]), borderRadius: BorderRadius.circular(21)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const _Title('PAY TABLE', 25),
                    const SizedBox(height: 6),
                    Text('Total bet ${grouped(_bet)} · 5 lines: 3 rows + 2 diagonals', textAlign: TextAlign.center, style: const TextStyle(color: _pink, fontSize: 13, fontWeight: FontWeight.w700)),
                    for (final s in _syms) row(s, 3, _pays[s]!),
                    row('cherry', 2, _twoCherry),
                  ]),
                ),
              ),
            ),
          ),
          align: Alignment.center,
        ),
      ),
    );
  }

  Widget _bigOverlay() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        // a tap closes the celebration early
        onTap: () => _big.value = 1,
        child: AnimatedBuilder(
          animation: _big,
          builder: (_, __) {
            final t = _big.value;
            final pop = .3 + .7 * Curves.elasticOut.transform((t * 2.2).clamp(0.0, 1.0));
            return ColoredBox(
              color: const Color(0xD00B0008),
              child: _fit(
                Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
                  Positioned(top: 30, child: Transform.rotate(angle: t * .9, child: const CustomPaint(size: Size(760, 760), painter: _Rays()))),
                  Positioned(top: 130, child: Transform.scale(scale: pop, child: art('l77_trophy', size: 200))),
                  Positioned(top: 330, child: Transform.scale(scale: pop, child: const _Title('BIG WIN', 58))),
                  Positioned(
                    top: 416,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(gradient: _gold, borderRadius: BorderRadius.circular(40)),
                      child: Container(
                        width: 280,
                        height: 66,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(gradient: _v(const [Color(0xFF5A0C40), Color(0xFF26041C)]), borderRadius: BorderRadius.circular(38)),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [
                            art('l77_coin', size: 40),
                            const SizedBox(width: 10),
                            Text(grouped((_lastWin * Curves.easeOutCubic.transform((t * 1.8).clamp(0.0, 1.0))).round()), style: const TextStyle(color: _amber, fontSize: 40, fontWeight: FontWeight.w900)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  // a still pile of coins (nothing falls or flies)
                  for (final (x, y, s) in const [(52.0, 512.0, 58.0), (100.0, 528.0, 66.0), (158.0, 536.0, 74.0), (226.0, 528.0, 66.0), (282.0, 512.0, 58.0), (128.0, 502.0, 56.0), (214.0, 502.0, 56.0), (171.0, 504.0, 52.0)])
                    Positioned(left: x, top: y, child: Transform.scale(scaleY: .82, child: art('l77_coin', size: s))),
                ]),
              ),
            );
          },
        ),
      );

  Future<void> _history() async {
    final me = db.auth.currentUser?.id;
    if (me == null) return;
    final load = db.from('game_plays').select('bet, payout').eq('user_id', me).eq('game', 'slots777').order('id', ascending: false).limit(30);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF3A0A2A),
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
                    Expanded(child: Text('Bet ${grouped(r['bet'] as num)}', style: const TextStyle(color: _pink))),
                    Text((r['payout'] as num) > 0 ? '+${grouped(r['payout'] as num)}' : '0',
                        style: TextStyle(color: (r['payout'] as num) > 0 ? _amber : Colors.white38, fontWeight: FontWeight.w900)),
                  ]),
                ),
            ]);
          },
        ),
      ),
    );
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Lucky 77', style: serif(22)),
          content: const Text('1. Set your bet with BET − and BET +.\n'
              '2. Press SPIN, or AUTO to keep spinning.\n'
              '3. Five lines are checked: the three rows and the two diagonals.\n'
              '4. Three of a kind on a line wins. Cherry, cherry, any also wins.\n'
              '5. The pay table is under the i button.\n\n'
              'Coins only — no real money.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.lines);
  final List<int> lines;
  @override
  void paint(Canvas canvas, Size s) {
    Offset p(double x, double y) => Offset(s.width * x / 3, s.height * y / 3);
    for (final l in lines) {
      final (a, b) = switch (l) {
        0 => (p(0, .5), p(3, .5)),
        1 => (p(0, 1.5), p(3, 1.5)),
        2 => (p(0, 2.5), p(3, 2.5)),
        3 => (p(.1, .1), p(2.9, 2.9)),
        _ => (p(.1, 2.9), p(2.9, .1)),
      };
      final color = _lineColors[l % 5];
      canvas.drawLine(a, b, Paint()
        ..color = color.withValues(alpha: .6)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawLine(a, b, Paint()
        ..color = color.withValues(alpha: .9)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.lines.join() != lines.join();
}

class _Rays extends CustomPainter {
  const _Rays();
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: s.width / 2);
    final p = Paint()..shader = const RadialGradient(colors: [Color(0x55FFD34D), Color(0x33FFD34D), Color(0x00FFD34D)], stops: [0, .4, .75]).createShader(rect);
    for (var i = 0; i < 20; i++) {
      canvas.drawArc(rect, i * math.pi / 10, math.pi / 26, true, p);
    }
  }

  @override
  bool shouldRepaint(_Rays o) => false;
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.size);
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: 'Cinzel', fontSize: size, fontWeight: FontWeight.w800, height: 1.1, letterSpacing: 2, decoration: TextDecoration.none);
    return Stack(children: [
      Text(text, style: style.copyWith(color: const Color(0xFF4A0430), shadows: const [Shadow(color: Color(0x88FF4FB0), blurRadius: 14)])),
      Transform.translate(
        offset: const Offset(0, -3),
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => _v(const [Color(0xFFFFFBE0), Color(0xFFFFD34D), Color(0xFFB06C00), Color(0xFFFFE68A)], const [.1, .45, .75, 1]).createShader(r),
          child: Text(text, style: style.copyWith(color: Colors.white)),
        ),
      ),
    ]);
  }
}

class _Bulb extends StatelessWidget {
  const _Bulb({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? const Color(0xFFFFF6C2) : const Color(0xFFB98A2A),
          boxShadow: on ? const [BoxShadow(color: Color(0xFFFFD34D), blurRadius: 8, spreadRadius: 1)] : null,
        ),
      );
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.only(left: 7),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: _gold),
            child: DecoratedBox(
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(center: Alignment(-.3, -.5), colors: [Color(0xFF8A2B90), Color(0xFF35093C)])),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
          ),
        ),
      );
}

enum _Look { teal, violet, spin }

class _Press extends StatefulWidget {
  const _Press({required this.look, required this.label, required this.onTap, this.sign});
  final _Look look;
  final String label;
  final String? sign;
  final VoidCallback? onTap;
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final off = widget.onTap == null;
    final spin = widget.look == _Look.spin;
    final (List<Color> face, Color lip) = switch (widget.look) {
      _Look.teal => (const [Color(0xFF5EE6E0), Color(0xFF139A9D), Color(0xFF0A6A72)], const Color(0xFF05444B)),
      _Look.violet => (const [Color(0xFFD59BFF), Color(0xFF8A35D6), Color(0xFF5B169A)], const Color(0xFF39095F)),
      _Look.spin => (const [Color(0xFFFFE98A), Color(0xFFFF9D12), Color(0xFFD65A00)], const Color(0xFF8A3200)),
    };
    const shadow = [Shadow(color: Color(0x77000000), blurRadius: 2, offset: Offset(0, 2))];
    return GestureDetector(
      onTapDown: off ? null : (_) => setState(() => _down = true),
      onTapUp: off
          ? null
          : (_) {
              setState(() => _down = false);
              Sfx.play('pop', volume: .5);
              widget.onTap!();
            },
      onTapCancel: () => setState(() => _down = false),
      child: Opacity(
        opacity: off ? .55 : 1,
        child: Container(
          height: 66,
          margin: EdgeInsets.only(top: _down ? 6 : 0, bottom: _down ? 0 : 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: _v(face, const [0, .55, 1]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x55FFFFFF), width: 2),
            boxShadow: [
              if (!_down) BoxShadow(color: lip, offset: const Offset(0, 6)),
              if (spin && !off) const BoxShadow(color: Color(0x88FFAE2E), blurRadius: 22),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.label,
                style: TextStyle(color: Colors.white, fontSize: spin ? 30 : (widget.sign == null ? 18 : 13), fontWeight: FontWeight.w900, fontStyle: spin ? FontStyle.italic : FontStyle.normal, height: 1.1, shadows: shadow)),
            if (widget.sign != null) Text(widget.sign!, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, height: 1, shadows: shadow)),
          ]),
        ),
      ),
    );
  }
}
