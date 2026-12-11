import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart' show CoinBurst;
import 'casino_kit.dart';
import 'games_kit.dart';

/// Greedy / Fruit Party / Car Wheel: one live round for everyone. 25 s to place chips, then the light runs
/// around the wheel and stops on the winner. Played with coins only.
class GreedyLive extends StatefulWidget {
  const GreedyLive({super.key, this.minBet = 1000, this.cfg = greedyCfg});
  final int minBet;
  final WheelCfg cfg;
  @override
  State<GreedyLive> createState() => _GreedyLiveState();
}

/// how the 8 items are laid out: a round wheel (Greedy), a square fruit-machine board (Fruit Party)
/// or a race track (Car Wheel) — each game looks like its own thing
enum WheelLayout { ring, board, track }

class WheelCfg {
  const WheelCfg({required this.game, required this.title, required this.items, required this.left, required this.right, required this.leftLabel, required this.rightLabel, required this.bg, required this.help, this.layout = WheelLayout.ring, this.hub = const [Color(0xFFFFE9A8), Color(0xFFE9A92A), Color(0xFF9A5A0A)], this.pick = 'food'});
  final WheelLayout layout;
  /// gold rim colours of the centre timer
  final List<Color> hub;
  /// what the player picks ("food", "fruit", "car") for the hint line
  final String pick;
  final String game;
  final String title;
  final List<_Food> items;
  final _Food left;
  final _Food right;
  final String leftLabel;
  final String rightLabel;
  final List<Color> bg;
  final String help;
  String artFor(String id) => [...items, left, right].firstWhere((f) => f.id == id, orElse: () => items.first).art;
}

const greedyCfg = WheelCfg(
  game: 'greedy',
  title: 'Greedy',
  items: _foods,
  left: _groupFruit,
  right: _groupPizza,
  leftLabel: 'Fruit',
  rightLabel: 'Pizza',
  bg: [Color(0xFF9A1C24), Color(0xFF560C12), Color(0xFF240407)],
  help: 'Fruit pays x1.25 if any of the four x5 foods wins. Pizza pays x4.3 if fish, burger, pizza or chicken wins.',
);

const fruitCfg = WheelCfg(
  game: 'fruit',
  title: 'Fruit Party',
  items: [
    _Food('cherry', 'fruit_cherry', 5),
    _Food('lemon', 'fruit_lemon', 5),
    _Food('orange', 'fruit_orange', 5),
    _Food('apple', 'fruit_apple', 5),
    _Food('grape', 'fruit_grape', 10),
    _Food('banana', 'fruit_banana', 15),
    _Food('strawberry', 'fruit_strawberry', 25),
    _Food('watermelon', 'fruit_watermelon', 45),
  ],
  left: _Food('g_small', 'group_fruit', 1.25),
  right: _Food('g_big', 'fruit_watermelon', 4.3),
  leftLabel: 'Small',
  rightLabel: 'Big',
  bg: [Color(0xFFFFB84D), Color(0xFFE2582A), Color(0xFF6A1430)],
  layout: WheelLayout.board,
  hub: [Color(0xFFFFF59D), Color(0xFFFF9800), Color(0xFFB71C1C)],
  pick: 'fruit',
  help: 'Small pays x1.25 if cherry, lemon, orange or apple wins. Big pays x4.3 if grape, banana, strawberry or watermelon wins.',
);

const carCfg = WheelCfg(
  game: 'carwheel',
  title: 'Car Wheel',
  items: [
    _Food('silver', 'car_silver', 5),
    _Food('red', 'car_red', 5),
    _Food('blue', 'car_blue', 5),
    _Food('white', 'car_white', 5),
    _Food('green', 'car_green', 10),
    _Food('orange', 'car_orange', 15),
    _Food('black', 'car_black', 25),
    _Food('gold', 'car_gold', 45),
  ],
  left: _Food('g_small', 'car_silver', 1.25),
  right: _Food('g_big', 'car_gold', 4.3),
  leftLabel: 'Small',
  rightLabel: 'Big',
  bg: [Color(0xFF3A4A5E), Color(0xFF1C2532), Color(0xFF0A0F16)],
  layout: WheelLayout.track,
  hub: [Color(0xFFE0E0E0), Color(0xFF9E9E9E), Color(0xFF424242)],
  pick: 'car',
  help: 'Small pays x1.25 if the silver, red, blue or white car wins. Big pays x4.3 if the green, orange, black or gold car wins.',
);

class _Food {
  const _Food(this.id, this.art, this.mult);
  final String id;
  final String art;
  final num mult;
}

// clockwise from the top, same order as the server
const _foods = [
  _Food('apple', 'fruit_apple', 5),
  _Food('lemon', 'fruit_lemon', 5),
  _Food('strawberry', 'fruit_strawberry', 5),
  _Food('mango', 'food_mango', 5),
  _Food('fish', 'food_fish', 10),
  _Food('burger', 'food_burger', 15),
  _Food('pizza', 'food_pizza', 25),
  _Food('chicken', 'food_chicken', 45),
];
const _groupFruit = _Food('g_fruit', 'group_fruit', 1.25);
const _groupPizza = _Food('g_pizza', 'group_pizza', 4.3);


class _GreedyLiveState extends State<GreedyLive> with TickerProviderStateMixin {
  Map<String, dynamic>? _s;
  int _chip = 1000;
  int _offset = 0; // server clock minus phone clock (ms)
  Timer? _tick;
  Timer? _poll;
  int _fails = 0;
  DateTime _retryAt = DateTime.fromMillisecondsSinceEpoch(0);
  int? _spunRound; // round whose wheel animation already ran
  int _light = -1; // index of the lit food while the wheel runs
  bool _showPopup = false;
  final Map<String, int> _pending = {};
  final _rnd = math.Random();
  /// chips in the air: mine come up from the chip tray, other players' drop in from the top
  final List<_Fly> _flies = [];
  int _flyId = 0;

  void _fly(int item, {required bool mine}) {
    if (!mounted || widget.cfg.layout != WheelLayout.ring) return;
    final c = mine ? _chip : casinoChips[_rnd.nextInt(6)];
    setState(() => _flies.add(_Fly(_flyId++, item, mine, c, _rnd.nextDouble(), _rnd.nextDouble())));
  }
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  int get _now => DateTime.now().millisecondsSinceEpoch + _offset;
  String get _phase => '${_s?['phase'] ?? 'bet'}';
  int get _round => (_s?['round'] as num? ?? 0).toInt();

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    _chip = casinoChips.firstWhere((c) => c >= widget.minBet, orElse: () => casinoChips.first);
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _tick?.cancel();
    _poll?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  bool _loading = false;
  int _lastLeft = -1;

  Future<void> _load({bool quiet = false}) async {
    if (_loading) return;
    // after a failure wait before trying again (a bad answer must not turn into a request every tick)
    if (quiet && DateTime.now().isBefore(_retryAt)) return;
    _loading = true;
    try {
      final s = Map<String, dynamic>.from(await App.i.rpc('wheel_state', {'p_game': widget.cfg.game}) as Map);
      _fails = 0;
      if (!mounted) return;
      _offset = (s['now_ms'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
      final c = s['coins'] as num?;
      // during the show the balance already includes the win: hold it until the result is shown
      if (c != null && (s['phase'] != 'show' || _showPopup)) App.i.coins.value = c.toInt();
      final newRound = (s['round'] as num).toInt() != _round;
      // other players' new chips since the last update fly onto the wheel
      if (!newRound && s['phase'] == 'bet' && _s != null) {
        final oldAll = (_s?['all_bets'] as Map?) ?? const {};
        final newAll = (s['all_bets'] as Map?) ?? const {};
        final oldMine = (_s?['my_bets'] as Map?) ?? const {};
        final newMine = (s['my_bets'] as Map?) ?? const {};
        var any = false;
        for (var i = 0; i < widget.cfg.items.length; i++) {
          final id = widget.cfg.items[i].id;
          int v(Map m) => (m[id] as num? ?? 0).toInt();
          final others = (v(newAll) - v(oldAll)) - (v(newMine) - v(oldMine));
          if (others > 0) {
            any = true;
            final n = others >= 1000000 ? 3 : (others >= 50000 ? 2 : 1);
            for (var k = 0; k < n; k++) {
              Future.delayed(Duration(milliseconds: 120 * k + _rnd.nextInt(500)), () => _fly(i, mine: false));
            }
          }
        }
        if (any) Sfx.play('g_clink', volume: .25);
      }
      setState(() {
        _s = s;
        if (newRound) {
          _showPopup = false;
          _light = -1;
          _flies.clear();
        }
      });
      if (s['phase'] == 'show' && s['result'] != null && _spunRound != _round) _spin();
    } catch (e) {
      _fails++;
      _retryAt = DateTime.now().add(Duration(seconds: _fails >= 5 ? 30 : 1 << _fails));
      if (_fails == 5 && mounted) {
        toast(context, 'This game is not available right now', bad: true);
      } else if (!quiet && mounted) {
        toast(context, errText(e), bad: true);
      }
    } finally {
      _loading = false;
    }
  }

  void _onTick() {
    final s = _s;
    if (s == null) return;
    final betUntil = (s['bet_until_ms'] as num).toInt();
    final ends = (s['ends_ms'] as num).toInt();
    if (_phase == 'bet' && _now >= betUntil) {
      _load(quiet: true); // betting closed: fetch the result
    } else if (_now >= ends + 300) {
      _load(quiet: true); // next round
    }
    final left = ((_phase == 'bet' ? betUntil : ends) - _now) ~/ 1000;
    if (_phase == 'bet' && left <= 3 && left >= 0 && left != _lastLeft) Sfx.play('tick', volume: .4);
    _lastLeft = left;
    setState(() {});
  }

  Future<void> _spin() async {
    final s = _s!;
    _spunRound = _round;
    final target = widget.cfg.items.indexWhere((f) => f.id == s['result']);
    if (target < 0) return;
    // the light runs 3 laps and slows down onto the winner
    final steps = 8 * 3 + target;
    var delay = 60;
    Sfx.play('whoosh', volume: .6);
    for (var i = 0; i <= steps; i++) {
      if (!mounted || _spunRound != _round) return;
      setState(() => _light = i % 8);
      Sfx.play('tick', volume: .35);
      final left = steps - i;
      if (left < 10) delay += 35;
      await Future.delayed(Duration(milliseconds: delay));
    }
    if (!mounted) return;
    final me = s['me'] as Map?;
    final win = (me?['win'] as num? ?? 0).toInt();
    Sfx.play(win > 0 ? 'win' : (me == null ? 'pop' : 'lose'));
    if (win > 0) Future.delayed(const Duration(milliseconds: 900), () => Sfx.play('coin'));
    setState(() => _showPopup = true);
    final c = s['coins'] as num?;
    if (c != null) coinsAfterReveal(c.toInt(), delayMs: 900);
  }

  Future<void> _bet(String item) async {
    if (_phase != 'bet') {
      toast(context, 'Wait for the next round');
      return;
    }
    if (App.i.coins.value < _chip) {
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    Sfx.play(widget.cfg.layout == WheelLayout.ring ? 'g_clink' : 'pop', volume: .6);
    final idx = widget.cfg.items.indexWhere((f) => f.id == item);
    if (idx >= 0) _fly(idx, mine: true);
    setState(() => _pending[item] = (_pending[item] ?? 0) + _chip);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet', {'p_game': widget.cfg.game, 'p_item': item, 'p_amount': _chip}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      if (!mounted) return;
      setState(() {
        _s = {...?_s, 'my_bets': r['my_bets'], 'chests': r['chests']};
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _pending[item] = (_pending[item] ?? _chip) - _chip);
    }
  }

  int get _myOpen => ((_s?['my_bets'] as Map?)?.values ?? const []).fold<int>(0, (a, v) => a + (v as num).toInt());

  Future<void> _withdraw([String? item]) async {
    if (_phase != 'bet') return toast(context, 'Betting is closed — bets can only be taken back before the timer ends');
    final total = item == null ? _myOpen : ((_s?['my_bets'] as Map?)?[item] as num? ?? 0).toInt();
    if (total <= 0) return toast(context, 'You have no bets here');
    final yes = await confirm(context, item == null ? 'Take back all your bets?' : 'Take back this bet?', '${item == null ? 'Tip: hold down on one item to take back only that bet. ' : ''}You get ${grouped(total)} coins back. Bets that opened a reward chest today take that chest back too.', yes: 'Take back');
    if (!yes || !mounted) return;
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_withdraw', {'p_game': widget.cfg.game, 'p_item': item}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('coin');
      if (!mounted) return;
      setState(() => _s = {...?_s, 'my_bets': r['my_bets'], 'chests': r['chests']});
      toast(context, '${grouped((r['refunded'] as num).toInt())} coins back');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  /// coins on the table this round, including taps still on their way to the server
  int get _roundTotal => _myOpen + _pending.values.fold<int>(0, (a, v) => a + v);

  Future<void> _undo() async {
    if (_phase != 'bet') return toast(context, 'Betting is closed — bets can only be taken back before the timer ends');
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_undo', {'p_game': widget.cfg.game}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('coin', volume: .6);
      if (!mounted) return;
      setState(() => _s = {...?_s, 'my_bets': r['my_bets'], 'chests': r['chests']});
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  int _mine(String id) => ((_s?['my_bets'] as Map?)?[id] as num? ?? 0).toInt() + (_pending[id] ?? 0);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final chests = s?['chests'] as Map<String, dynamic>?;
    final todayWin = (chests?['win'] as num? ?? 0).toInt();
    final ring = widget.cfg.layout == WheelLayout.ring;
    final panel = ring ? const Color(0xFF5A0D14) : const Color(0xFF5A2A3A);
    final myWin = ((s?['me'] as Map?)?['win'] as num? ?? 0).toInt();
    return Scaffold(
      backgroundColor: widget.cfg.bg.last,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(widget.cfg.title, maxLines: 1, overflow: TextOverflow.visible, softWrap: false),
        actions: [
          IconButton(icon: const Icon(Icons.help_outline), onPressed: _help),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: const Center(child: LiveCoins(short: true)),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(center: const Alignment(0, -.45), radius: 1.1, colors: widget.cfg.bg),
        ),
        child: s == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : Stack(children: [
                if (ring) const Positioned.fill(child: CustomPaint(painter: _CurtainPainter())),
                ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
                  _wheel(),
                  const SizedBox(height: 6),
                  if (ring)
                    _WinBar(today: todayWin, round: _roundTotal)
                  else
                  Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
                    RoundBetPill(total: _roundTotal),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Text("TODAY'S WIN  ", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12)),
                        Text(grouped(todayWin), style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w900, fontSize: 15)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  GoldPanel(
                    color: panel,
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                    child: Column(children: [
                      Text(_phase == 'bet' ? 'Choose the amount  →  Choose ${widget.cfg.pick}' : 'Round closed, the next one starts soon',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 70,
                        child: ListView(scrollDirection: Axis.horizontal, children: [
                          if (_phase == 'bet' && _myOpen > 0) UndoBetChip(onUndo: _undo, onAll: () => _withdraw()),
                          for (final c in casinoChips.where((c) => c >= widget.minBet))
                            GestureDetector(
                              onTap: () {
                                Sfx.play('pop', volume: .5);
                                setState(() => _chip = c);
                              },
                              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: PokerChip(value: c, selected: c == _chip)),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  ChestBar(state: chests, onClaim: (lv) async {
                    final r = await claimChest(context, widget.cfg.game, lv);
                    if (r != null && mounted) setState(() => _s = {...?_s, 'chests': r});
                  }),
                  const SizedBox(height: 10),
                  _history(panel),
                ]),
                if (_showPopup && _phase == 'show') Positioned.fill(child: _resultPopup()),
                if (_showPopup && _phase == 'show' && myWin > 0)
                  Positioned.fill(child: IgnorePointer(child: CoinBurst(key: ValueKey('win$_round'), count: 40, origin: const Alignment(0, -.2), big: true))),
              ]),
      ),
    );
  }

  /// Greedy: a gold ferris wheel on a red stage. Food medallions with the multiplier inside,
  /// chips on every food that has bets, a "Me / total" tag on top, and chips flying in live.
  Widget _ringWheel() {
    final s = _s!;
    final betUntil = (s['bet_until_ms'] as num).toInt();
    final ends = (s['ends_ms'] as num).toInt();
    final left = math.max(0, ((_phase == 'bet' ? betUntil : ends) - _now) / 1000).ceil();
    final allBets = (s['all_bets'] as Map?) ?? const {};
    final hot = _phase == 'bet' && left <= 3;
    return AspectRatio(
      aspectRatio: .8,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final cx = w / 2;
        final cy = w * .55;
        final r = w * .35;
        final item = w * .24;
        final hub = w * .31;
        Offset at(int i) => Offset(cx + r * math.cos(-math.pi / 2 + i * math.pi / 4), cy + r * math.sin(-math.pi / 2 + i * math.pi / 4));
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => CustomPaint(painter: _FerrisPainter(Offset(cx, cy), r, w, _pulse.value)),
            ),
          ),
          for (var i = 0; i < 8; i++)
            Positioned(
              left: at(i).dx - item / 2,
              top: at(i).dy - item / 2,
              width: item,
              height: item,
              child: GestureDetector(
                onLongPress: () => _withdraw(widget.cfg.items[i].id),
                child: _RingItem(
                  food: widget.cfg.items[i],
                  mine: _mine(widget.cfg.items[i].id),
                  total: math.max((allBets[widget.cfg.items[i].id] as num? ?? 0).toInt(), _mine(widget.cfg.items[i].id)),
                  lit: _light == i,
                  winner: _phase == 'show' && _showPopup && s['result'] == widget.cfg.items[i].id,
                  dim: _phase == 'show' && _light != i && _light >= 0,
                  onTap: () => _bet(widget.cfg.items[i].id),
                ),
              ),
            ),
          // centre hub: crown on a blue sky, orange band with the phase and the countdown
          Positioned(
            left: cx - hub / 2,
            top: cy - hub / 2,
            width: hub,
            height: hub,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (_, __) => Container(
                  padding: EdgeInsets.all(hub * .055),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const SweepGradient(colors: [Color(0xFFFFF3C4), Color(0xFFE9A92A), Color(0xFF9A5A0A), Color(0xFFFFE07A), Color(0xFFB8741A), Color(0xFFFFF3C4)]),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFFFFD54F).withValues(alpha: .3 + .3 * _pulse.value), blurRadius: 24, spreadRadius: 2),
                      const BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 6)),
                    ],
                  ),
                  child: ClipOval(
                    child: Column(children: [
                      Expanded(
                        flex: 50,
                        child: Container(
                          width: double.infinity,
                          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2F8FE0), Color(0xFF8FD6FF)])),
                          alignment: const Alignment(0, .6),
                          child: art('crown', size: hub * .34),
                        ),
                      ),
                      Expanded(
                        flex: 50,
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: _phase == 'bet' ? const [Color(0xFFFFB13B), Color(0xFFE5700A)] : const [Color(0xFFFF6A4A), Color(0xFFB3170F)],
                            ),
                          ),
                          child: Column(children: [
                            SizedBox(height: hub * .04),
                            Text(_phase == 'bet' ? 'Bet Time' : 'Show Time', style: TextStyle(color: const Color(0xFF5A1E00), fontWeight: FontWeight.w900, fontSize: hub * .11, height: 1)),
                            Transform.scale(
                              scale: hot ? 1 + .15 * _pulse.value : 1,
                              child: Text(
                                _phase == 'bet' ? '${left}s' : (_light >= 0 ? 'x${widget.cfg.items[_light].mult}' : '...'),
                                style: TextStyle(
                                  color: hot ? const Color(0xFFFFF176) : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: hub * .2,
                                  height: 1.1,
                                  shadows: const [Shadow(color: Color(0xFF8A3A00), offset: Offset(0, 2), blurRadius: 1)],
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          // chips in the air
          for (final f in _flies)
            TweenAnimationBuilder<double>(
              key: ValueKey('fly${f.id}'),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              onEnd: () => setState(() => _flies.removeWhere((x) => x.id == f.id)),
              builder: (_, t, __) {
                final to = at(f.item) + Offset((f.jx - .5) * item * .5, (f.jy - .5) * item * .35);
                final from = f.mine ? Offset(cx, h + w * .25) : Offset(w * (.1 + .8 * f.jx), -w * .05);
                final p = Offset.lerp(from, to, t)!;
                final sz = w * (f.mine ? .1 - .04 * t : .06);
                return Positioned(
                  left: p.dx - sz / 2,
                  top: p.dy - sz / 2,
                  child: IgnorePointer(child: Opacity(opacity: t > .92 ? (1 - t) * 12 : 1, child: PokerChip(value: f.value, size: sz))),
                );
              },
            ),
          // live players, top left
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF3DDC6F), shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Text('${s['players'] ?? 0} betting', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          // group bets on the stage corners, top winners / sound bar between them
          Positioned(left: 0, bottom: 0, width: w * .25, child: GestureDetector(onLongPress: () => _withdraw(widget.cfg.left.id), child: _GroupButton(food: widget.cfg.left, label: widget.cfg.leftLabel, mine: _mine(widget.cfg.left.id), onTap: () => _bet(widget.cfg.left.id)))),
          Positioned(right: 0, bottom: 0, width: w * .25, child: GestureDetector(onLongPress: () => _withdraw(widget.cfg.right.id), child: _GroupButton(food: widget.cfg.right, label: widget.cfg.rightLabel, mine: _mine(widget.cfg.right.id), onTap: () => _bet(widget.cfg.right.id)))),
          Positioned(left: w * .26, right: w * .26, bottom: w * .015, child: Center(child: GameHudBar(game: widget.cfg.game, maxText: w * .3))),
        ]);
      }),
    );
  }

  Widget _wheel() {
    if (widget.cfg.layout == WheelLayout.ring) return _ringWheel();
    final s = _s!;
    final betUntil = (s['bet_until_ms'] as num).toInt();
    final ends = (s['ends_ms'] as num).toInt();
    final left = math.max(0, ((_phase == 'bet' ? betUntil : ends) - _now) / 1000).ceil();
    final allBets = (s['all_bets'] as Map?) ?? const {};
    return AspectRatio(
      aspectRatio: .95,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final cx = w / 2;
        final cy = h * .44;
        final r = w * .34;
        final layout = widget.cfg.layout;
        final item = layout == WheelLayout.ring ? w * .25 : w * .23;
        // centre of item i (clockwise from the top / top-left, same order as the server)
        Offset at(int i) {
          switch (layout) {
            case WheelLayout.ring:
              return Offset(cx + r * math.cos(-math.pi / 2 + i * math.pi / 4), cy + r * math.sin(-math.pi / 2 + i * math.pi / 4));
            case WheelLayout.board:
              const cells = [(0, 0), (1, 0), (2, 0), (2, 1), (2, 2), (1, 2), (0, 2), (0, 1)];
              final g = w * .27;
              return Offset(cx + (cells[i].$1 - 1) * g, cy + (cells[i].$2 - 1) * g);
            case WheelLayout.track:
              final a = -math.pi / 2 + i * math.pi / 4;
              return Offset(cx + w * .38 * math.cos(a), cy + w * .3 * math.sin(a));
          }
        }

        return Stack(clipBehavior: Clip.none, children: [
          // the board under the items: spokes, a fruit-machine cabinet or a race track
          Positioned.fill(
            child: CustomPaint(
              painter: switch (layout) {
                WheelLayout.ring => _SpokePainter(Offset(cx, cy), r),
                WheelLayout.board => _BoardPainter(Offset(cx, cy), w * .27, _light, _pulse.value),
                WheelLayout.track => _TrackPainter(Offset(cx, cy), w * .38, w * .3),
              },
            ),
          ),
          for (var i = 0; i < 8; i++)
            Positioned(
              left: at(i).dx - item / 2,
              top: at(i).dy - item / 2,
              width: item,
              height: item,
              child: GestureDetector(
                onLongPress: () => _withdraw(widget.cfg.items[i].id),
                child: _FoodButton(
                food: widget.cfg.items[i],
                mine: _mine(widget.cfg.items[i].id),
                total: (allBets[widget.cfg.items[i].id] as num? ?? 0).toInt(),
                lit: _light == i,
                winner: _phase == 'show' && _showPopup && s['result'] == widget.cfg.items[i].id,
                dim: _phase == 'show' && _light != i && _light >= 0,
                onTap: () => _bet(widget.cfg.items[i].id),
              ),
              ),
            ),
          // center hub with the countdown
          Positioned(
            left: cx - w * (layout == WheelLayout.board ? .125 : .17),
            top: cy - w * (layout == WheelLayout.board ? .125 : .17),
            width: w * (layout == WheelLayout.board ? .25 : .34),
            height: w * (layout == WheelLayout.board ? .25 : .34),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => Container(
                decoration: BoxDecoration(
                  shape: layout == WheelLayout.board ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: layout == WheelLayout.board ? BorderRadius.circular(w * .04) : null,
                  gradient: RadialGradient(colors: widget.cfg.hub),
                  boxShadow: [BoxShadow(color: const Color(0xFFFFD54F).withValues(alpha: .35 + .25 * _pulse.value), blurRadius: 22, spreadRadius: 2)],
                ),
                padding: EdgeInsets.all(w * .012),
                child: Container(
                  decoration: BoxDecoration(
                    shape: layout == WheelLayout.board ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius: layout == WheelLayout.board ? BorderRadius.circular(w * .03) : null,
                    color: layout == WheelLayout.track
                        ? const Color(0xFF151515)
                        : _phase == 'bet'
                            ? const Color(0xFFD32F2F)
                            : const Color(0xFFF2B01E),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (layout == WheelLayout.track)
                      // a traffic light: red while betting, green when the race runs
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        for (final c in [const Color(0xFFFF3B30), const Color(0xFFFFCC00), const Color(0xFF34C759)])
                          Container(
                            margin: EdgeInsets.all(w * .005),
                            width: w * .04,
                            height: w * .04,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (_phase == 'bet' ? c == const Color(0xFFFF3B30) : c == const Color(0xFF34C759)) ? c : c.withValues(alpha: .18),
                              boxShadow: (_phase == 'bet' ? c == const Color(0xFFFF3B30) : c == const Color(0xFF34C759)) ? [BoxShadow(color: c, blurRadius: 8)] : null,
                            ),
                          ),
                      ])
                    else
                      art(layout == WheelLayout.board ? 'fruit_cherry' : 'crown', size: w * .1),
                    Text(layout == WheelLayout.track ? (_phase == 'bet' ? 'Place bets' : 'Racing!') : (_phase == 'bet' ? 'Bet Time' : 'Show Time'),
                        style: TextStyle(color: _phase == 'bet' || layout == WheelLayout.track ? Colors.white : const Color(0xFF5A2A00), fontWeight: FontWeight.w800, fontSize: w * .036)),
                    Text('${left}s', style: TextStyle(color: _phase == 'bet' || layout == WheelLayout.track ? Colors.white : const Color(0xFF5A2A00), fontWeight: FontWeight.w900, fontSize: w * .07, height: 1.05)),
                  ]),
                ),
              ),
            ),
          ),
          // sound / top winners bar in the empty middle between the two group bets (it used to cover the top food)
          if (hudPlacedByGame.contains(widget.cfg.game))
            Positioned(left: w * .26, right: w * .26, bottom: w * .02, child: Center(child: GameHudBar(game: widget.cfg.game, maxText: w * .3))),
          // group bets
          Positioned(left: 0, bottom: 0, width: w * .25, child: GestureDetector(onLongPress: () => _withdraw(widget.cfg.left.id), child: _GroupButton(food: widget.cfg.left, label: widget.cfg.leftLabel, mine: _mine(widget.cfg.left.id), onTap: () => _bet(widget.cfg.left.id)))),
          Positioned(right: 0, bottom: 0, width: w * .25, child: GestureDetector(onLongPress: () => _withdraw(widget.cfg.right.id), child: _GroupButton(food: widget.cfg.right, label: widget.cfg.rightLabel, mine: _mine(widget.cfg.right.id), onTap: () => _bet(widget.cfg.right.id)))),
          Positioned(
            left: 0,
            top: 0,
            child: Row(children: [
              const Icon(Icons.people_alt, color: Colors.white70, size: 16),
              const SizedBox(width: 4),
              Text('${s['players'] ?? 0} playing', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]);
      }),
    );
  }

  Widget _history(Color panel) {
    final h = (_s?['history'] as List? ?? const []).cast<dynamic>();
    return GoldPanel(
      color: panel,
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      child: Row(children: [
        const Text('Result', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 48,
            child: h.isEmpty
                ? const Align(alignment: Alignment.centerLeft, child: Text('No rounds yet', style: TextStyle(color: Colors.white54)))
                : ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < h.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Stack(clipBehavior: Clip.none, children: [
                          Container(
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(10)),
                            child: art(widget.cfg.artFor('${h[i]}')),
                          ),
                          if (i == 0)
                            Positioned(
                              top: -6,
                              left: 2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(color: const Color(0xFFFFC107), borderRadius: BorderRadius.circular(6)),
                                child: const Text('New', style: TextStyle(color: Color(0xFF5A2A00), fontSize: 9, fontWeight: FontWeight.w900)),
                              ),
                            ),
                        ]),
                      ),
                  ]),
          ),
        ),
      ]),
    );
  }

  Widget _resultPopup() {
    final s = _s!;
    final me = s['me'] as Map?;
    final win = (me?['win'] as num? ?? 0).toInt();
    final top = (s['top'] as List? ?? const []).cast<Map>();
    final result = '${s['result']}';
    final msg = me == null ? 'You did not bet in this round' : (win > 0 ? 'You won ${grouped(win)}!' : 'Better luck next round');
    return GestureDetector(
      onTap: () => setState(() => _showPopup = false),
      child: Container(
        color: Colors.black45,
        alignment: Alignment.center,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .6, end: 1),
          duration: const Duration(milliseconds: 450),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF8A0E12),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFFFC94A), width: 4),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: const BoxDecoration(color: Color(0xFFB0161B), borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
                child: Row(children: [
                  art(widget.cfg.artFor(result), size: 48),
                  Container(width: 1, height: 40, color: Colors.white38, margin: const EdgeInsets.symmetric(horizontal: 12)),
                  Expanded(child: Text(msg, style: TextStyle(color: win > 0 ? const Color(0xFFFFE07A) : Colors.white, fontSize: 18, fontWeight: FontWeight.w800))),
                ]),
              ),
              if (win > 0) SizedBox(height: 60, child: CountUp(win, size: 30)),
              if (top.isEmpty)
                const Padding(padding: EdgeInsets.all(18), child: Text('No winners this round', style: TextStyle(color: Colors.white70)))
              else
                for (var i = 0; i < top.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: Color(0x33FFFFFF)))),
                    child: Row(children: [
                      Icon(Icons.workspace_premium, size: 34, color: [const Color(0xFFFFC94A), const Color(0xFF8FD3FF), const Color(0xFFE8A07A)][i]),
                      const SizedBox(width: 12),
                      Avatar(profile: Map<String, dynamic>.from(top[i]), size: 44),
                      const SizedBox(width: 12),
                      Expanded(child: Text('${top[i]['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700))),
                      art('coin', size: 22),
                      const SizedBox(width: 4),
                      Text(compact(top[i]['win'] as num), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    ]),
                  ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
    );
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('How to play ${widget.cfg.title}', style: serif(22)),
          content: Text(
            'Everyone plays the same round.\n\n'
            '1. Pick a chip, then tap items to bet during Bet Time (25 s). Tap again to add more.\n'
            '2. Show Time: the light runs around the wheel and stops on one item.\n'
            '3. If you bet on it you win your bet × its number (x5 to x45).\n\n'
            '${widget.cfg.help}\n\n'
            'Bet more today to open the five chests. Coins only — no real money.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}

/// Fruit Party: a bright fruit-machine cabinet with a 3x3 grid and running bulbs around it.
class _BoardPainter extends CustomPainter {
  _BoardPainter(this.c, this.g, this.light, this.pulse);
  final Offset c;
  final double g;
  final int light;
  final double pulse;
  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: g * 3.55, height: g * 3.55), Radius.circular(g * .28));
    canvas.drawRRect(outer.shift(const Offset(0, 6)), Paint()..color = Colors.black.withValues(alpha: .35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawRRect(outer, Paint()..shader = const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFFF8F00), Color(0xFFC62828)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(outer.outerRect));
    final inner = outer.deflate(g * .12);
    canvas.drawRRect(inner, Paint()..color = const Color(0xFF3A0A1A));
    // cell tiles
    for (var x = -1; x <= 1; x++) {
      for (var y = -1; y <= 1; y++) {
        if (x == 0 && y == 0) continue;
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c + Offset(x * g, y * g), width: g * .92, height: g * .92), Radius.circular(g * .14));
        canvas.drawRRect(r, Paint()..shader = const RadialGradient(colors: [Color(0xFFFFF8E1), Color(0xFFFFCC80)]).createShader(r.outerRect));
      }
    }
    // bulbs chasing round the edge
    const n = 28;
    final m = outer.deflate(g * .06);
    for (var i = 0; i < n; i++) {
      final t = i / n;
      final per = (m.width + m.height) * 2;
      var d = t * per;
      Offset p;
      if (d < m.width) {
        p = Offset(m.left + d, m.top);
      } else if ((d -= m.width) < m.height) {
        p = Offset(m.right, m.top + d);
      } else if ((d -= m.height) < m.width) {
        p = Offset(m.right - d, m.bottom);
      } else {
        d -= m.width;
        p = Offset(m.left, m.bottom - d);
      }
      final on = ((i + (pulse * n).floor()) % 3) == 0;
      canvas.drawCircle(p, g * .035, Paint()..color = on ? const Color(0xFFFFFDE7) : const Color(0xFFFFB300).withValues(alpha: .5));
      if (on) canvas.drawCircle(p, g * .06, Paint()..color = const Color(0x66FFF59D)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    }
  }

  @override
  bool shouldRepaint(_BoardPainter o) => o.light != light || o.pulse != pulse || o.c != c || o.g != g;
}

/// Car Wheel: an oval race track with kerbs, a dashed centre line and a chequered start.
class _TrackPainter extends CustomPainter {
  _TrackPainter(this.c, this.rx, this.ry);
  final Offset c;
  final double rx, ry;
  @override
  void paint(Canvas canvas, Size size) {
    final track = Rect.fromCenter(center: c, width: rx * 2, height: ry * 2);
    final width = rx * .42;
    // grass
    canvas.drawOval(track.inflate(width * .9), Paint()..color = const Color(0xFF1E5E2E));
    // kerb (red / white)
    final kerb = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width + 10;
    canvas.drawOval(track, kerb..color = Colors.white);
    final dash = Path()..addOval(track);
    for (final m in dash.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 22) {
        canvas.drawPath(m.extractPath(d, d + 11), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width + 10
          ..color = const Color(0xFFD32F2F));
      }
    }
    // asphalt
    canvas.drawOval(track, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = const Color(0xFF2B2B2B));
    // dashed centre line
    for (final m in dash.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 18) {
        canvas.drawPath(m.extractPath(d, d + 9), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: .7));
      }
    }
    // infield
    canvas.drawOval(track.deflate(width / 2), Paint()..color = const Color(0xFF2E7D32));
    // chequered start line at the bottom
    final y = c.dy + ry;
    const sq = 6.0;
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < (width / sq).floor(); j++) {
        if ((i + j).isEven) {
          canvas.drawRect(Rect.fromLTWH(c.dx - sq * 2 + i * sq, y - width / 2 + j * sq, sq, sq), Paint()..color = Colors.white);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_TrackPainter o) => o.c != c || o.rx != rx || o.ry != ry;
}

class _SpokePainter extends CustomPainter {
  _SpokePainter(this.c, this.r);
  final Offset c;
  final double r;
  @override
  void paint(Canvas canvas, Size size) {
    // light beams under the wheel
    final beam = Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .12), Colors.transparent]).createShader(Offset.zero & size);
    final path = Path()
      ..moveTo(c.dx - r * .25, c.dy)
      ..lineTo(c.dx - r * 1.1, size.height)
      ..lineTo(c.dx + r * 1.1, size.height)
      ..lineTo(c.dx + r * .25, c.dy)
      ..close();
    canvas.drawPath(path, beam);
    final p = Paint()
      ..color = const Color(0xFFB8741A)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r, p);
    }
    canvas.drawCircle(c, r, Paint()..color = const Color(0x55FFD54F)..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_SpokePainter o) => o.c != c || o.r != r;
}

class _FoodButton extends StatelessWidget {
  const _FoodButton({required this.food, required this.mine, required this.total, required this.lit, required this.winner, required this.dim, required this.onTap});
  final _Food food;
  final int mine;
  final int total;
  final bool lit;
  final bool winner;
  final bool dim;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth;
          return Stack(clipBehavior: Clip.none, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: lit || winner ? const [Color(0xFFFFFFFF), Color(0xFFFFE07A)] : const [Color(0xFFFFE9A0), Color(0xFFF2B01E)]),
                border: Border.all(color: lit || winner ? Colors.white : const Color(0xFFE08A00), width: s * .045),
                boxShadow: [
                  if (lit || winner) BoxShadow(color: const Color(0xFFFFF59D).withValues(alpha: .9), blurRadius: s * .35, spreadRadius: s * .05),
                  const BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
              foregroundDecoration: dim ? const BoxDecoration(shape: BoxShape.circle, color: Color(0x66000000)) : null,
              child: Column(children: [
                SizedBox(height: s * .08),
                SizedBox(height: s * .56, child: art(food.art)),
                Text('x${food.mult}', style: TextStyle(color: const Color(0xFF7A3B00), fontWeight: FontWeight.w900, fontSize: s * .17, height: 1)),
              ]),
            ),
            if (mine > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFF2E9D3A), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                  child: Text(compact(mine), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                ),
              ),
            if (total > 0 && total != mine)
              Positioned(
                left: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                  child: Text(compact(total), style: const TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w800)),
                ),
              ),
          ]);
        }),
      );
}

class _GroupButton extends StatelessWidget {
  const _GroupButton({required this.food, required this.label, required this.mine, required this.onTap});
  final _Food food;
  final String label;
  final int mine;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(aspectRatio: 1.05, child: art(food.art)),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFE07A), Color(0xFFE9A92A)]),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF8A5A0A)),
              ),
              child: Text('$label x${food.mult}', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF5A2A00), fontWeight: FontWeight.w900, fontSize: 13)),
            ),
          ]),
          if (mine > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFF2E9D3A), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                child: Text(compact(mine), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ),
        ]),
      );
}

class _Fly {
  _Fly(this.id, this.item, this.mine, this.value, this.jx, this.jy);
  final int id, item;
  final bool mine;
  final int value;
  final double jx, jy;
}

/// how big each food sits inside its medallion, so long or flat art (lemon, fish, pizza slice)
/// looks the same size as round art (apple, burger)
const _artScale = {'fruit_lemon': .86, 'food_fish': .9, 'food_pizza': 1.08, 'food_chicken': .96, 'food_mango': .94};

/// One Greedy medallion: gold bevelled ring, cream inner disc, food on top, multiplier in a strip inside,
/// chips sitting on it, and a "Me 10K | 1.2M" tag above it.
class _RingItem extends StatelessWidget {
  const _RingItem({required this.food, required this.mine, required this.total, required this.lit, required this.winner, required this.dim, required this.onTap});
  final _Food food;
  final int mine, total;
  final bool lit, winner, dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth;
          final glow = lit || winner;
          // a few chips per food, more when more coins are on it
          final n = total <= 0 ? 0 : math.min(8, 1 + (math.log(total / 1000 + 1) / math.ln10 * 1.6).floor());
          final rnd = math.Random(food.id.hashCode);
          final chips = List.generate(n, (i) {
            // around the upper rim and the sides, never over the multiplier strip
            final a = -math.pi * 1.15 + rnd.nextDouble() * math.pi * 1.3;
            final d = s * (.3 + rnd.nextDouble() * .12);
            return (Offset(s / 2 + d * math.cos(a), s / 2 + d * math.sin(a)), casinoChips[rnd.nextInt(6)]);
          });
          return Stack(clipBehavior: Clip.none, children: [
            // gold ring
            AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: glow
                      ? const [Color(0xFFFFFFFF), Color(0xFFFFE07A), Color(0xFFFFFFFF), Color(0xFFFFE07A), Color(0xFFFFFFFF)]
                      : const [Color(0xFFFFF0B0), Color(0xFFE9A92A), Color(0xFF8F5C0A), Color(0xFFF7C948), Color(0xFFB8741A), Color(0xFFFFF0B0)],
                ),
                boxShadow: [
                  if (lit) BoxShadow(color: const Color(0xFFFF3B30).withValues(alpha: .95), blurRadius: s * .3, spreadRadius: s * .06),
                  if (winner) BoxShadow(color: const Color(0xFFFFF59D).withValues(alpha: .95), blurRadius: s * .4, spreadRadius: s * .08),
                  const BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 4)),
                ],
              ),
              padding: EdgeInsets.all(s * .065),
              // cream inner disc
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(center: Alignment(0, -.35), radius: .9, colors: [Color(0xFFFFFCEB), Color(0xFFFFE8A6), Color(0xFFF0BE4E)], stops: [0, .7, 1]),
                  boxShadow: [BoxShadow(color: Color(0x668A5200), blurRadius: 4, spreadRadius: -1)],
                ),
              ),
            ),
            for (final c in chips) Positioned(left: c.$1.dx - s * .1, top: c.$1.dy - s * .1, child: IgnorePointer(child: PokerChip(value: c.$2, size: s * .2))),
            // food
            Positioned(
              left: s * .17,
              right: s * .17,
              top: s * .1,
              height: s * .5,
              child: IgnorePointer(child: Transform.scale(scale: _artScale[food.art] ?? 1, child: art(food.art))),
            ),
            // multiplier strip inside the disc
            Positioned(
              left: s * .2,
              right: s * .2,
              top: s * .63,
              height: s * .21,
              child: IgnorePointer(
                child: Container(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x88A0640A), width: 1.5))),
                  alignment: Alignment.center,
                  child: FittedBox(
                    child: Text('x${food.mult}', style: const TextStyle(color: Color(0xFF6A2E00), fontWeight: FontWeight.w900, fontSize: 22, height: 1, shadows: [Shadow(color: Color(0xFFFFF6D0), offset: Offset(0, 1))])),
                  ),
                ),
              ),
            ),
            if (dim) Positioned.fill(child: IgnorePointer(child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x88000000))))),
            // "Me | total" tag above the medallion
            if (total > 0)
              Positioned(
                left: -s * .2,
                right: -s * .2,
                top: -s * .16,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(color: const Color(0xE6280406), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFB8821C))),
                      clipBehavior: Clip.antiAlias,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (mine > 0)
                          Container(
                            color: const Color(0xFF1E9E45),
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            child: Text('Me ${compact(mine)}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          child: Text(compact(total), style: const TextStyle(color: Color(0xFFFFE08A), fontSize: 10, fontWeight: FontWeight.w900)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      );
}

/// Ferris wheel frame: stand, spokes, outer rim and running bulbs.
class _FerrisPainter extends CustomPainter {
  _FerrisPainter(this.c, this.r, this.w, this.pulse);
  final Offset c;
  final double r, w, pulse;
  @override
  void paint(Canvas canvas, Size size) {
    // spotlight
    canvas.drawCircle(c, r * 1.35, Paint()..shader = RadialGradient(colors: [const Color(0xFFFF6A5A).withValues(alpha: .35), Colors.transparent]).createShader(Rect.fromCircle(center: c, radius: r * 1.35)));
    // stand: two gold legs down to the stage
    final leg = Paint()..shader = const LinearGradient(colors: [Color(0xFF8F5C0A), Color(0xFFFFE07A), Color(0xFFB8741A)]).createShader(Rect.fromLTWH(c.dx - r * .6, c.dy, r * 1.2, r));
    for (final sgn in [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(c.dx + sgn * r * .1, c.dy)
        ..lineTo(c.dx + sgn * r * .2, c.dy)
        ..lineTo(c.dx + sgn * r * .62, c.dy + r * 1.28)
        ..lineTo(c.dx + sgn * r * .44, c.dy + r * 1.28)
        ..close();
      canvas.drawPath(p, leg);
    }
    // spokes
    final spoke = Paint()
      ..color = const Color(0xFFD9A030)
      ..strokeWidth = w * .016
      ..strokeCap = StrokeCap.round;
    final shine = Paint()
      ..color = const Color(0x99FFF3C4)
      ..strokeWidth = w * .005;
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4 + math.pi / 8;
      final e = c + Offset(math.cos(a), math.sin(a)) * r * 1.02;
      canvas.drawLine(c, e, spoke);
      canvas.drawLine(c, e, shine);
    }
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * r, spoke);
    }
    // outer rim (double gold line)
    canvas.drawCircle(c, r * 1.02, Paint()..style = PaintingStyle.stroke..strokeWidth = w * .02..color = const Color(0xFFB8741A));
    canvas.drawCircle(c, r * 1.02, Paint()..style = PaintingStyle.stroke..strokeWidth = w * .006..color = const Color(0xFFFFE9A8));
    // bulbs chasing round the rim
    const n = 32;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 1.02;
      final on = (i + (pulse * 4).floor()) % 2 == 0;
      if (on) canvas.drawCircle(p, w * .014, Paint()..color = const Color(0x88FFF59D)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(p, w * .006, Paint()..color = on ? const Color(0xFFFFFDE7) : const Color(0xFFB8741A));
    }
  }

  @override
  bool shouldRepaint(_FerrisPainter o) => o.pulse != pulse || o.c != c || o.r != r;
}

/// Red theatre curtain folds behind the Greedy wheel.
class _CurtainPainter extends CustomPainter {
  const _CurtainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height * .55;
    final fold = size.width / 14;
    for (var i = 0; i < 15; i++) {
      final x = i * fold;
      final r = Rect.fromLTWH(x - fold / 2, 0, fold, h);
      canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(colors: [Colors.black.withValues(alpha: .28), Colors.white.withValues(alpha: .05), Colors.black.withValues(alpha: .22)]).createShader(r),
      );
    }
    // fade the folds into the stage
    final fade = Rect.fromLTWH(0, h * .45, size.width, h * .55);
    canvas.drawRect(fade, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, const Color(0xFF560C12)]).createShader(fade));
    // valance at the top
    final top = Rect.fromLTWH(0, 0, size.width, 10);
    canvas.drawRect(top, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A0508), Color(0x00000000)]).createShader(top));
  }

  @override
  bool shouldRepaint(_CurtainPainter o) => false;
}

/// "TODAY'S WIN" bar in a gold frame, with this round's bet on the left.
class _WinBar extends StatelessWidget {
  const _WinBar({required this.today, required this.round});
  final int today, round;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE9A8), Color(0xFFB8741A)]),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6A1018), Color(0xFF3A0509)]),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(children: [
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('THIS ROUND ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12)),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(compact(round), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)))),
              ]),
            ),
            Container(width: 1, height: 20, color: Colors.white24),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text("TODAY'S WIN ", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(compact(today), style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w900, fontSize: 18)))),
              ]),
            ),
          ]),
        ),
      );
}
