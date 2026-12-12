import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart' show CoinBurst;
import 'casino_kit.dart';
import 'games_kit.dart';
import 'greedy_invoice.dart';

/// Greedy / Fruit Party / Car Wheel: one live round for everyone. 25 s to place chips, then the light runs
/// around the wheel and stops on the winner. Played with coins only.
class GreedyLive extends StatefulWidget {
  const GreedyLive({super.key, this.minBet = 1000, this.cfg = greedyCfg, this.preview});
  final int minBet;
  final WheelCfg cfg;
  /// fixed state for the preview test (no server, no timers)
  final Map<String, dynamic>? preview;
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
  help: 'Pick a chip and tap up to 6 foods, then tap Confirm Bet: nothing is bet until you confirm, and confirmed bets are final. Fruit pays x1.25 if apple, lemon, strawberry or orange wins. Pizza pays x4.3 if fish, burger, pizza or chicken wins. Only you can see your bets and wins; tap the invoice icon for every round you played, day by day.',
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
// each food is a full gold medallion picture (greedy_*.webp); the server's "mango" is shown as an orange
const _foods = [
  _Food('apple', 'greedy_apple', 5),
  _Food('lemon', 'greedy_lemon', 5),
  _Food('strawberry', 'greedy_strawberry', 5),
  _Food('mango', 'greedy_mango', 5),
  _Food('fish', 'greedy_fish', 10),
  _Food('burger', 'greedy_burger', 15),
  _Food('pizza', 'greedy_pizza', 25),
  _Food('chicken', 'greedy_chicken', 45),
];

/// how a food is called on screen
String greedyName(String id) => switch (id) {
      'mango' => 'Orange',
      'g_fruit' => 'Fruit group',
      'g_pizza' => 'Pizza group',
      _ => id.isEmpty ? id : '${id[0].toUpperCase()}${id.substring(1)}',
    };

/// Greedy: up to 6 foods a round
const greedyMaxFoods = 6;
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
  /// Greedy: chips picked but not confirmed yet (nothing is sent until Confirm Bet)
  final Map<String, int> _staged = {};
  final List<(String, int)> _stagedLog = [];
  bool _confirming = false;
  /// today's totals for the Daily Summary card (my own rounds only)
  Map<String, dynamic>? _today;
  final _rnd = math.Random();
  /// chips in the air: mine come up from the chip tray, other players' drop in from the top
  final List<_Fly> _flies = [];
  int _flyId = 0;

  final _pageKey = GlobalKey();
  final _wheelKey = GlobalKey();
  final Map<int, GlobalKey> _chipKeys = {};
  Map<String, int>? _last; // my bets of the last round I played, for "Repeat bet"
  late final AnimationController _spinC = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  List<Map<String, dynamic>> _winners = [];
  int _wi = 0;
  String? _tickNow; // round result line, shown first after a round
  Timer? _wt;

  /// a chip flies onto food [item] (index in cfg.items): mine from the chip tray, others from the top
  void _fly(int item, {required bool mine, int? value}) {
    if (!mounted || widget.cfg.layout != WheelLayout.ring) return;
    final page = _pageKey.currentContext?.findRenderObject() as RenderBox?;
    final wheel = _wheelKey.currentContext?.findRenderObject() as RenderBox?;
    if (page == null || wheel == null || !wheel.attached) return;
    final w = wheel.size.width;
    final a = -math.pi / 2 + item * math.pi / 4;
    final to = page.globalToLocal(wheel.localToGlobal(Offset(w * (.5 + .37 * math.cos(a)) + (_rnd.nextDouble() - .5) * w * .08, w * (.5 + .37 * math.sin(a)) + (_rnd.nextDouble() - .5) * w * .08)));
    Offset from;
    final chipBox = _chipKeys[_chip]?.currentContext?.findRenderObject() as RenderBox?;
    if (mine && chipBox != null && chipBox.attached) {
      from = page.globalToLocal(chipBox.localToGlobal(chipBox.size.center(Offset.zero)));
    } else {
      from = page.globalToLocal(wheel.localToGlobal(Offset(w * (.1 + .8 * _rnd.nextDouble()), -w * .06)));
    }
    final v = value ?? (mine ? _chip : _protoChips[_rnd.nextInt(_protoChips.length)]);
    setState(() => _flies.add(_Fly(_flyId++, from, to, v)));
  }
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  int get _now => DateTime.now().millisecondsSinceEpoch + _offset;

  /// Greedy works with pick → Confirm Bet, and shows only my own bets and wins
  bool get _confirmMode => widget.cfg.game == 'greedy';
  int get _stagedTotal => _staged.values.fold<int>(0, (a, v) => a + v);

  /// round number within today (round 1 starts at midnight Bangladesh time)
  int get _roundNo {
    final sec = _now ~/ 1000;
    final dayStart = ((sec + 21600) ~/ 86400) * 86400 - 21600;
    return _round - dayStart ~/ 35 + 1;
  }

  /// foods (not Fruit / Pizza groups) I have confirmed or picked this round
  Set<String> get _foodsPicked => {
        for (final e in ((_s?['my_bets'] as Map?) ?? const {}).entries)
          if ((e.value as num) > 0 && !'${e.key}'.startsWith('g_')) '${e.key}',
        for (final k in _staged.keys)
          if (!k.startsWith('g_')) k,
      };

  Future<void> _loadToday() async {
    if (!_confirmMode || widget.preview != null) return;
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('greedy_invoice', {'p_day': null}) as Map);
      if (mounted) setState(() => _today = Map<String, dynamic>.from(r['summary'] as Map));
    } catch (_) {}
  }

  /// Confirm Bet: every picked chip goes to the server in one go (all or nothing)
  Future<void> _confirm() async {
    if (_staged.isEmpty || _confirming) return;
    if (_phase != 'bet') {
      _clearStaged();
      return toast(context, 'Betting is closed for this round');
    }
    setState(() => _confirming = true);
    final bets = Map<String, int>.from(_staged);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet_many', {'p_game': widget.cfg.game, 'p_bets': bets}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('coin');
      if (!mounted) return;
      setState(() {
        _s = {...?_s, 'my_bets': r['my_bets'], 'chests': r['chests']};
        _staged.clear();
        _stagedLog.clear();
      });
      toast(context, 'Bet confirmed: ${grouped(bets.values.fold<int>(0, (a, v) => a + v))} coins');
      _loadToday();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _clearStaged({String? toastText}) {
    if (_staged.isEmpty) return;
    setState(() {
      _staged.clear();
      _stagedLog.clear();
    });
    if (toastText != null && mounted) toast(context, toastText);
  }

  void _unstageLast() {
    if (_stagedLog.isEmpty) return;
    final (item, v) = _stagedLog.removeLast();
    Sfx.play('pop', volume: .5);
    setState(() {
      final left = (_staged[item] ?? 0) - v;
      if (left > 0) {
        _staged[item] = left;
      } else {
        _staged.remove(item);
      }
    });
  }
  String get _phase => '${_s?['phase'] ?? 'bet'}';
  int get _round => (_s?['round'] as num? ?? 0).toInt();

  @override
  void initState() {
    super.initState();
    _chip = casinoChips.firstWhere((c) => c >= widget.minBet, orElse: () => casinoChips.first);
    if (widget.preview != null) {
      _s = widget.preview;
      _showPopup = widget.preview!['_popup'] == true;
      _light = (widget.preview!['_light'] as num? ?? -1).toInt();
      if (!_confirmMode) {
        _winners = [
          {'username': 'alvi', 'win': 100000000000},
        ];
      }
      final st = widget.preview!['_staged'];
      if (st is Map) _staged.addAll({for (final e in st.entries) '${e.key}': (e.value as num).toInt()});
      final td = widget.preview!['_today'];
      if (td is Map) _today = Map<String, dynamic>.from(td);
      return;
    }
    App.i.holdCoins(true);
    if (!_confirmMode) _loadWinners();
    _loadToday();
    _wt = Timer.periodic(const Duration(seconds: 3), (n) {
      if (!mounted) return;
      if (n.tick % 5 == 0 && !_confirmMode) _loadWinners();
      setState(() {
        if (_tickNow != null && n.tick % 2 == 0) {
          _tickNow = null;
        } else if (_winners.length > 1) {
          _wi = (_wi + 1) % _winners.length;
        }
      });
    });
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    if (widget.preview == null) App.i.holdCoins(false);
    _tick?.cancel();
    _poll?.cancel();
    _wt?.cancel();
    _pulse.dispose();
    _spinC.dispose();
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
      if (newRound && _s != null) {
        final mine = (_s?['my_bets'] as Map?) ?? const {};
        if (mine.values.any((v) => (v as num) > 0)) _last = {for (final e in mine.entries) '${e.key}': (e.value as num).toInt()};
      }
      if (_confirmMode && _staged.isNotEmpty && (newRound || s['phase'] != 'bet')) {
        _clearStaged(toastText: 'Time is up: your picks were not confirmed, so no coins were taken');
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
    if (_phase == 'bet' && left >= 0 && left != _lastLeft && (left <= 3 || widget.cfg.layout == WheelLayout.ring)) Sfx.play('tick', volume: left <= 3 ? .45 : .12);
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
    final top = (s['top'] as List? ?? const []).cast<Map>();
    final food = widget.cfg.items[target];
    _tickNow = top.isNotEmpty ? '${top.first['username']}|${compact(top.first['win'] as num)}|${food.id}' : null;
    setState(() => _showPopup = true);
    final c = s['coins'] as num?;
    if (c != null) coinsAfterReveal(c.toInt(), delayMs: 900);
    if (me != null) _loadToday();
  }

  Future<void> _bet(String item) async {
    if (_phase != 'bet') {
      toast(context, 'Wait for the next round');
      return;
    }
    if (_confirmMode) return _stage(item);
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

  /// Greedy: a tap only picks (the chip sits on the food, marked "picked") until Confirm Bet
  void _stage(String item) {
    if (App.i.coins.value < _stagedTotal + _chip) {
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    if (!item.startsWith('g_') && !_foodsPicked.contains(item) && _foodsPicked.length >= greedyMaxFoods) {
      toast(context, 'You can pick up to $greedyMaxFoods foods in one round');
      return;
    }
    Sfx.play('g_clink', volume: .6);
    final idx = widget.cfg.items.indexWhere((f) => f.id == item);
    if (idx >= 0) _fly(idx, mine: true);
    setState(() {
      _staged[item] = (_staged[item] ?? 0) + _chip;
      _stagedLog.add((item, _chip));
    });
  }

  int get _myOpen => ((_s?['my_bets'] as Map?)?.values ?? const []).fold<int>(0, (a, v) => a + (v as num).toInt());

  Future<void> _withdraw([String? item]) async {
    if (_confirmMode) {
      if (item == null) return _clearStaged();
      if (_staged.containsKey(item)) {
        Sfx.play('pop', volume: .5);
        setState(() {
          _staged.remove(item);
          _stagedLog.removeWhere((e) => e.$1 == item);
        });
      } else if (_mine(item) > 0) {
        toast(context, 'Confirmed bets are final');
      }
      return;
    }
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
  int get _roundTotal => _myOpen + _pending.values.fold<int>(0, (a, v) => a + v) + _stagedTotal;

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

  /// confirmed + on the way (not counting picks waiting for Confirm Bet)
  int _mine(String id) => ((_s?['my_bets'] as Map?)?[id] as num? ?? 0).toInt() + (_pending[id] ?? 0);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final chests = s?['chests'] as Map<String, dynamic>?;
    final todayWin = (chests?['win'] as num? ?? 0).toInt();
    final ring = widget.cfg.layout == WheelLayout.ring;
    final panel = ring ? const Color(0xFF5A0D14) : const Color(0xFF5A2A3A);
    final myWin = ((s?['me'] as Map?)?['win'] as num? ?? 0).toInt();
    if (ring) return _proto();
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
                ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
                  _wheel(),
                  const SizedBox(height: 6),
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

  // ───────────────────────── Greedy (red stage) ─────────────────────────
  // Same look as the approved web prototype: red velvet stage, gold ferris wheel, food medallions,
  // chef hub, chip tray, chests and results, plus the live features (other players' chips, ticker,
  // winners popup, sounds, repeat / undo).

  Future<void> _loadWinners() async {
    try {
      final r = await App.i.rpc('game_top_winners', {'p_game': widget.cfg.game});
      if (mounted && r is List) setState(() => _winners = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {}
  }

  Future<void> _repeat() async {
    final last = _last;
    if (last == null || _phase != 'bet') return;
    final need = last.values.fold<int>(0, (a, v) => a + v);
    if (App.i.coins.value < need) return toast(context, 'Not enough coins to repeat ${compact(need)}', bad: true);
    if (_confirmMode) {
      Sfx.play('g_clink', volume: .6);
      setState(() {
        for (final e in last.entries) {
          _staged[e.key] = (_staged[e.key] ?? 0) + e.value;
          _stagedLog.add((e.key, e.value));
        }
      });
      for (final e in last.entries) {
        final idx = widget.cfg.items.indexWhere((f) => f.id == e.key);
        if (idx >= 0) _fly(idx, mine: true, value: e.value);
      }
      return toast(context, 'Last round\'s bets picked. Tap Confirm Bet');
    }
    var k = 0;
    for (final e in last.entries) {
      final idx = widget.cfg.items.indexWhere((f) => f.id == e.key);
      Future.delayed(Duration(milliseconds: 90 * k++), () async {
        if (!mounted || _phase != 'bet') return;
        Sfx.play('g_clink', volume: .6);
        if (idx >= 0) _fly(idx, mine: true, value: e.value);
        setState(() => _pending[e.key] = (_pending[e.key] ?? 0) + e.value);
        try {
          final r = Map<String, dynamic>.from(await App.i.rpc('wheel_bet', {'p_game': widget.cfg.game, 'p_item': e.key, 'p_amount': e.value}) as Map);
          App.i.coins.value = (r['coins'] as num).toInt();
          if (mounted) setState(() => _s = {...?_s, 'my_bets': r['my_bets'], 'chests': r['chests']});
        } catch (err) {
          if (mounted) toast(context, errText(err), bad: true);
        } finally {
          if (mounted) setState(() => _pending[e.key] = (_pending[e.key] ?? e.value) - e.value);
        }
      });
    }
  }

  Widget _proto() {
    final s = _s;
    final me = s?['me'] as Map?;
    final myWin = (me?['win'] as num? ?? 0).toInt();
    final popup = s != null && _showPopup && _phase == 'show';
    return Scaffold(
      backgroundColor: const Color(0xFF1A0306),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -.4), radius: 1.15, colors: [Color(0xFF8E1820), Color(0xFF4A0A0F), Color(0xFF2A0508)], stops: [0, .55, 1]),
        ),
        child: Stack(key: _pageKey, children: [
          const Positioned.fill(child: CustomPaint(painter: _CurtainPainter())),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: s == null
                    ? const Center(child: CircularProgressIndicator(color: _gold))
                    : ListView(padding: const EdgeInsets.only(bottom: 16), children: [
                        _topBar(),
                        _tickerBar(),
                        _protoWheel(),
                        const SizedBox(height: 4),
                        _groupRow(),
                        const SizedBox(height: 8),
                        _todayBar(),
                        _msgLine(),
                        _chipTray(),
                        if (_confirmMode) _confirmBar(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                          child: ChestBar(
                            brown: true,
                            state: s['chests'] as Map<String, dynamic>?,
                            onClaim: (lv) async {
                              final r = await claimChest(context, widget.cfg.game, lv);
                              if (r != null && mounted) setState(() => _s = {...?_s, 'chests': r});
                            },
                          ),
                        ),
                        _resultRow(),
                        if (_confirmMode) _dailySummary(),
                      ]),
              ),
            ),
          ),
          for (final f in _flies)
            TweenAnimationBuilder<double>(
              key: ValueKey('fly${f.id}'),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 350),
              curve: const Cubic(.3, .7, .4, 1),
              onEnd: () {
                if (mounted) setState(() => _flies.removeWhere((x) => x.id == f.id));
              },
              builder: (_, t, __) {
                final p = Offset.lerp(f.from, f.to, t)!;
                return Positioned(left: p.dx - 12, top: p.dy - 12, child: IgnorePointer(child: _ProtoChip(value: f.value, size: 24, label: false)));
              },
            ),
          if (popup) Positioned.fill(child: _protoPopup()),
          if (popup && myWin > 0) ...[
            Positioned.fill(child: IgnorePointer(child: CoinBurst(key: ValueKey('win$_round'), count: 30, origin: const Alignment(0, -.2), big: true))),
            Positioned.fill(child: IgnorePointer(child: _Confetti(key: ValueKey('cf$_round')))),
          ],
        ]),
      ),
    );
  }

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 12, 0),
        child: Row(children: [
          _roundBtn(Icons.arrow_back_ios_new, () => Navigator.maybePop(context), 'Back'),
          const SizedBox(width: 6),
          // balance
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .4), borderRadius: BorderRadius.circular(99), border: Border.all(color: _gold2, width: 1.5)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const _CoinDot(size: 26),
                const SizedBox(width: 8),
                Flexible(
                  child: ValueListenableBuilder<int>(
                    valueListenable: App.i.coins,
                    builder: (_, c, __) => TweenAnimationBuilder<double>(
                      tween: Tween(end: c.toDouble()),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => Text(v >= 1e9 ? compact(v.round()) : grouped(v.round()), maxLines: 1, overflow: TextOverflow.ellipsis, style: _lil(17, Colors.white)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          // players this round
          Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .4), borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, __) => Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF3DDC6F).withValues(alpha: .35 + .65 * _pulse.value), boxShadow: const [BoxShadow(color: Color(0xFF3DDC6F), blurRadius: 6)]),
                ),
              ),
              const SizedBox(width: 5),
              if (_confirmMode)
                Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Round '),
                      TextSpan(text: grouped(_roundNo), style: const TextStyle(color: _gold)),
                    ]),
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, height: 1.1),
                  ),
                  Text('${grouped(math.max(0, _roundNo - 1))} done today', style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700, height: 1.1)),
                ])
              else
                Text('${grouped((_s?['players'] as num? ?? 0))} playing', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          )))),
          if (_confirmMode) ...[
            _roundBtn(Icons.receipt_long, _openInvoice, 'My daily invoice'),
            const SizedBox(width: 6),
          ],
          _roundBtn(Icons.help_outline, _help, 'How to play'),
          const SizedBox(width: 6),
          ValueListenableBuilder<bool>(
            valueListenable: Sfx.mutedNow,
            builder: (_, m, __) => _roundBtn(m ? Icons.volume_off : Icons.volume_up, () => Sfx.setMuted(!m), m ? 'Sound off' : 'Sound on'),
          ),
        ]),
      );

  Widget _roundBtn(IconData icon, VoidCallback onTap, String label) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: .4), border: Border.all(color: _gold2, width: 1.5)),
            child: Icon(icon, color: const Color(0xFFFFE08A), size: 20),
          ),
        ),
      );

  Widget _tickerBar() {
    InlineSpan line;
    final now = _tickNow;
    if (_confirmMode) {
      // only my own results here: other players' bets and wins are private
      final t = _today;
      final net = ((t?['win'] as num?) ?? 0) - ((t?['bet'] as num?) ?? 0);
      line = t == null || (t['rounds'] as num? ?? 0) == 0
          ? const TextSpan(text: '🍀 Pick up to 6 foods, then tap Confirm Bet')
          : TextSpan(children: [
              const TextSpan(text: '🧾 Today: '),
              TextSpan(text: '${t['rounds']} rounds', style: const TextStyle(color: _gold)),
              const TextSpan(text: '  ·  won '),
              TextSpan(text: compact((t['win'] as num?) ?? 0), style: const TextStyle(color: _gold)),
              const TextSpan(text: '  ·  '),
              TextSpan(text: '${net >= 0 ? '+' : '-'}${compact(net.abs())}', style: TextStyle(color: net >= 0 ? const Color(0xFF7CF5A0) : const Color(0xFFFF9A8A))),
            ]);
    } else if (now != null) {
      final p = now.split('|');
      final food = widget.cfg.items.firstWhere((f) => f.id == p[2], orElse: () => widget.cfg.items.first);
      line = TextSpan(children: [
        const TextSpan(text: '🏆 '),
        TextSpan(text: p[0], style: const TextStyle(color: _gold)),
        const TextSpan(text: ' won '),
        TextSpan(text: p[1], style: const TextStyle(color: _gold)),
        TextSpan(text: ' on ${food.id[0].toUpperCase()}${food.id.substring(1)}'),
      ]);
    } else if (_winners.isNotEmpty) {
      final w = _winners[_wi.clamp(0, _winners.length - 1)];
      line = TextSpan(children: [
        TextSpan(text: '${const ['🥇', '🥈', '🥉'][_wi.clamp(0, 2)]} '),
        TextSpan(text: '${w['username'] ?? ''}', style: const TextStyle(color: _gold)),
        const TextSpan(text: ' won '),
        TextSpan(text: compact((w['win'] as num?) ?? 0), style: const TextStyle(color: _gold)),
        const TextSpan(text: ' today'),
      ]);
    } else {
      line = const TextSpan(text: 'Welcome! Place your bets on your favourite food');
    }
    return GestureDetector(
      onTap: () => _confirmMode ? _openInvoice() : showGameTop30(context, widget.cfg.game),
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.black.withValues(alpha: .55), Colors.black.withValues(alpha: .25)]),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: const Color(0x66F7C948)),
        ),
        alignment: Alignment.centerLeft,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          transitionBuilder: (c, a) => SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: c)),
          child: Text.rich(
            line,
            key: ValueKey('$_wi$now${_winners.length}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _protoWheel() {
    final s = _s!;
    final betUntil = (s['bet_until_ms'] as num).toInt();
    final ends = (s['ends_ms'] as num).toInt();
    final left = math.max(0, ((_phase == 'bet' ? betUntil : ends) - _now) / 1000).ceil();
    final allBets = (s['all_bets'] as Map?) ?? const {};
    final hot = _phase == 'bet' && left <= 3;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final slot = w * .23;
          final hub = w * .32;
          Offset at(int i) => Offset(w * (.5 + .37 * math.cos(-math.pi / 2 + i * math.pi / 4)), w * (.5 + .37 * math.sin(-math.pi / 2 + i * math.pi / 4)));
          return Stack(key: _wheelKey, clipBehavior: Clip.none, children: [
            Positioned.fill(child: CustomPaint(painter: _WheelFramePainter())),
            for (var i = 0; i < 8; i++)
              Positioned(
                left: at(i).dx - slot / 2,
                top: at(i).dy - slot / 2,
                width: slot,
                height: slot,
                child: GestureDetector(
                  onTap: () => _bet(widget.cfg.items[i].id),
                  onLongPress: () => _withdraw(widget.cfg.items[i].id),
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, __) => _Medallion(
                      food: widget.cfg.items[i],
                      mine: _mine(widget.cfg.items[i].id),
                      staged: _staged[widget.cfg.items[i].id] ?? 0,
                      private: _confirmMode,
                      total: math.max((allBets[widget.cfg.items[i].id] as num? ?? 0).toInt(), _mine(widget.cfg.items[i].id)),
                      lit: _light == i && !(_showPopup && _phase == 'show'),
                      winner: _phase == 'show' && _showPopup && s['result'] == widget.cfg.items[i].id,
                      dim: _phase == 'show' && _showPopup && s['result'] != widget.cfg.items[i].id,
                      pulse: _pulse.value,
                    ),
                  ),
                ),
              ),
            // hub
            Positioned(
              left: w / 2 - hub / 2,
              top: w / 2 - hub / 2,
              width: hub,
              height: hub,
              child: IgnorePointer(
                child: Container(
                  padding: EdgeInsets.all(hub * .04),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Color(0xFFFFF6C9), Color(0xFFF2B632), Color(0xFF8F5C0A)], stops: [0, .55, 1]),
                    boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 20, offset: Offset(0, 8)), BoxShadow(color: Color(0xFFFFE9A8), spreadRadius: 3)],
                  ),
                  child: ClipOval(
                    child: Stack(children: [
                      Positioned.fill(
                        child: Column(children: [
                          Expanded(child: Container(color: const Color(0xFF5FC6FF))),
                          Expanded(child: Container(color: const Color(0xFFF59A14))),
                        ]),
                      ),
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _spinC,
                          builder: (_, __) => Transform.rotate(angle: _spinC.value * 2 * math.pi, child: const CustomPaint(painter: _HubLightPainter())),
                        ),
                      ),
                      Positioned(left: hub * .2, right: hub * .2, top: hub * .02, child: const AspectRatio(aspectRatio: 100 / 70, child: CustomPaint(painter: _ChefPainter()))),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: hub * .5,
                        child: Text(
                          _phase == 'bet' ? 'Bet time' : (_showPopup ? 'Result' : 'Drawing'),
                          textAlign: TextAlign.center,
                          style: _lil(hub * .125, const Color(0xFF6B2A00), height: 1),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: hub * .64,
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (_, __) => Transform.scale(
                            scale: hot ? 1 + .2 * _pulse.value : 1,
                            child: Text(
                              _phase == 'bet'
                                  ? '${left}s'
                                  : (_showPopup && s['result'] != null ? 'x${widget.cfg.items.firstWhere((f) => f.id == s['result'], orElse: () => widget.cfg.items.first).mult}' : '...'),
                              textAlign: TextAlign.center,
                              style: _lil(hub * .24, hot ? const Color(0xFFFFE14A) : Colors.white, height: 1, shadows: const [Shadow(color: Color(0xFF9A4B00), offset: Offset(0, 2))]),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _groupRow() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Expanded(child: _groupBtn(widget.cfg.left, widget.cfg.leftLabel)),
          const SizedBox(width: 8),
          Expanded(child: _groupBtn(widget.cfg.right, widget.cfg.rightLabel)),
        ]),
      );

  Widget _groupBtn(_Food f, String label) {
    final mine = _mine(f.id);
    final picked = _staged[f.id] ?? 0;
    final win = _phase == 'show' && _showPopup && _groupWins(f);
    return GestureDetector(
      onTap: () => _bet(f.id),
      onLongPress: () => _withdraw(f.id),
      child: Stack(clipBehavior: Clip.none, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFCF3F), Color(0xFFD98A0B)]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: win ? Colors.white : const Color(0xFFFFE08A), width: 2),
            boxShadow: [if (win) const BoxShadow(color: Color(0xFFFFD84A), blurRadius: 18, spreadRadius: 2), const BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 3))],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            art(f.art, size: 34),
            const SizedBox(width: 6),
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text('$label x${f.mult}', style: _lil(16, const Color(0xFF5A2A00))))),
          ]),
        ),
        if (mine > 0) Positioned(right: -4, top: -8, child: _MeTag(mine)),
        if (picked > 0) Positioned(left: -4, top: -8, child: _PickTag(picked)),
      ]),
    );
  }

  /// whether a group bet paid this round (Fruit = one of the first four items, Pizza = one of the last four)
  bool _groupWins(_Food f) {
    final i = widget.cfg.items.indexWhere((x) => x.id == _s?['result']);
    if (i < 0) return false;
    return f.id == widget.cfg.left.id ? i < 4 : i >= 4;
  }

  Widget _todayBar() {
    final today = ((_s?['chests'] as Map?)?['win'] as num? ?? 0).toInt();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE08A), Color(0xFFB8821C)]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A0509), Color(0xFF62101A)]),
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: "TODAY'S WIN "),
              TextSpan(text: today >= 1e9 ? compact(today) : grouped(today), style: const TextStyle(color: _gold)),
            ]),
            style: _lil(20, Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _msgLine() {
    final mine = _roundTotal;
    final picked = _foodsPicked.length;
    final text = _confirmMode
        ? (_phase == 'bet'
            ? (_staged.isNotEmpty
                ? '$picked/$greedyMaxFoods foods · ${compact(_stagedTotal)} picked · tap Confirm Bet'
                : (_myOpen > 0 ? 'Confirmed this round: ${grouped(_myOpen)}  ·  $picked of $greedyMaxFoods foods' : 'Pick a chip, tap up to $greedyMaxFoods foods, then Confirm Bet'))
            : (_showPopup ? 'New round starts soon' : 'No more bets. Good luck!'))
        : _phase == 'bet'
            ? (mine > 0 ? 'Your bet this round: ${grouped(mine)}' : 'Pick a chip, then tap food to bet')
            : (_showPopup ? 'New round starts soon' : 'No more bets. Good luck!');
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      alignment: Alignment.center,
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFD98A), fontWeight: FontWeight.w800, fontSize: 14)),
    );
  }

  Widget _chipTray() {
    final canUndo = _phase == 'bet' && (_confirmMode ? _staged.isNotEmpty : _myOpen > 0);
    final canRepeat = _phase == 'bet' && !canUndo && (_last?.isNotEmpty ?? false) && !(_confirmMode && _myOpen > 0);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5A0A10), Color(0xFF2C0407)]),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFC8921F), width: 3),
      ),
      child: Row(children: [
        Expanded(
          child: SizedBox(
            height: 64,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 2), children: [
              for (final c in casinoChips.where((c) => c >= widget.minBet))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    key: _chipKeys.putIfAbsent(c, () => GlobalKey()),
                    onTap: () {
                      Sfx.play('pop', volume: .5);
                      setState(() => _chip = c);
                    },
                    child: Center(child: _ProtoChip(value: c, size: 52, selected: c == _chip)),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: canUndo ? (_confirmMode ? _unstageLast : _undo) : (canRepeat ? _repeat : null),
          onLongPress: canUndo ? () => _withdraw() : null,
          child: Opacity(
            opacity: canUndo || canRepeat ? 1 : .55,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: canUndo || canRepeat ? const [Color(0xFFFFCF3F), Color(0xFFD98A0B)] : const [Color(0xFF9A9A9A), Color(0xFF6A6A6A)],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: canUndo || canRepeat ? const Color(0xFFFFE08A) : const Color(0xFFBDBDBD), width: 2),
              ),
              child: Text(canUndo ? (_confirmMode ? 'Undo\npick' : 'Undo\nbet') : 'Repeat\nbet', textAlign: TextAlign.center, style: _lil(16, const Color(0xFF5A2A00), height: 1.05)),
            ),
          ),
        ),
      ]),
    );
  }

  void _openInvoice() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GreedyInvoiceScreen()));

  /// Greedy: the big Confirm Bet button (nothing is bet until it is tapped)
  Widget _confirmBar() {
    final ready = _phase == 'bet' && _staged.isNotEmpty && !_confirming;
    final done = _staged.isEmpty && _myOpen > 0;
    final label = _confirming
        ? 'Confirming…'
        : _staged.isNotEmpty
            ? 'CONFIRM BET  ·  ${compact(_stagedTotal)}'
            : done
                ? '✓  BET CONFIRMED  ·  ${compact(_myOpen)}'
                : (_phase == 'bet' ? 'CONFIRM BET' : 'WAIT FOR THE NEXT ROUND');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Semantics(
        button: true,
        enabled: ready,
        label: label,
        child: GestureDetector(
          onTap: ready ? _confirm : null,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Container(
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: ready
                      ? const [Color(0xFF5BE38A), Color(0xFF16924A)]
                      : done
                          ? const [Color(0xFF2F6A45), Color(0xFF1B4A2E)]
                          : const [Color(0xFF8A8A8A), Color(0xFF5A5A5A)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ready ? const Color(0xFFD8FFE6) : const Color(0x55FFFFFF), width: 2),
                boxShadow: [
                  if (ready) BoxShadow(color: const Color(0xFF3DDC6F).withValues(alpha: .35 + .35 * _pulse.value), blurRadius: 14 + 8 * _pulse.value, spreadRadius: 1),
                  const BoxShadow(color: Color(0x80000000), blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
              child: child,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(label, style: _lil(21, Colors.white, shadows: const [Shadow(color: Color(0x80000000), offset: Offset(0, 2))])),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Greedy: my totals for today (rounds, bet, won, profit) — opens the full invoice
  Widget _dailySummary() {
    final t = _today ?? const {};
    final bet = (t['bet'] as num? ?? 0).toInt();
    final win = (t['win'] as num? ?? 0).toInt();
    final net = win - bet;
    Widget cell(String label, String value, Color color) => Expanded(
          child: Column(children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: _lil(18, color))),
          ]),
        );
    return GestureDetector(
      onTap: _openInvoice,
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF4A2A0C), Color(0xFF2E1806)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x99F7C948), width: 1.5),
        ),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.receipt_long, color: _gold, size: 18),
            const SizedBox(width: 6),
            Text('Daily Summary', style: _lil(18, Colors.white)),
            const Spacer(),
            const Text('Invoice ›', style: TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            cell('ROUNDS', grouped((t['rounds'] as num? ?? 0)), Colors.white),
            cell('BET', compact(bet), Colors.white),
            cell('WON', compact(win), _gold),
            cell('PROFIT', '${net > 0 ? '+' : net < 0 ? '-' : ''}${compact(net.abs())}', net >= 0 ? const Color(0xFF7CF5A0) : const Color(0xFFFF9A8A)),
          ]),
        ]),
      ),
    );
  }

  Widget _resultRow() {
    final h = (_s?['history'] as List? ?? const []).cast<dynamic>();
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFF5E3810), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Text('Result', style: _lil(19, Colors.white)),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 40,
            child: h.isEmpty
                ? const Align(alignment: Alignment.centerLeft, child: Text('No rounds yet', style: TextStyle(color: Colors.white54)))
                : ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < h.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6, top: 8),
                        child: Stack(clipBehavior: Clip.none, children: [
                          art(widget.cfg.artFor('${h[i]}'), size: 28),
                          if (i == 0)
                            Positioned(
                              top: -9,
                              left: -2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(color: const Color(0xFFFF3B3B), borderRadius: BorderRadius.circular(6)),
                                child: Text('New', style: _lil(10, Colors.white, height: 1.2)),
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

  Widget _protoPopup() {
    final s = _s!;
    final me = s['me'] as Map?;
    final win = (me?['win'] as num? ?? 0).toInt();
    final food = widget.cfg.items.firstWhere((f) => f.id == s['result'], orElse: () => widget.cfg.items.first);
    final rows = _confirmMode ? <Map>[] : (s['top'] as List? ?? const []).cast<Map>().take(3).toList();
    final name = greedyName(food.id);
    final bet = (me?['bet'] as num? ?? 0).toInt();
    final myName = '${App.i.me.value?['username'] ?? ''}';
    final meInTop = rows.any((r) => '${r['username']}' == myName && myName.isNotEmpty);
    return GestureDetector(
      onTap: () => setState(() => _showPopup = false),
      child: Container(
        color: const Color(0x990A0002),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .6, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: const Cubic(.2, 1.4, .5, 1),
          builder: (_, v, child) => Opacity(opacity: ((v - .6) / .4).clamp(0, 1), child: Transform.scale(scale: v, child: child)),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 340),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7A1219), Color(0xFF3A0509)]),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _gold, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 50, offset: Offset(0, 20))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              art(food.art, size: 64),
              const SizedBox(height: 4),
              Text(win > 0 ? 'You won!' : '$name wins', style: _lil(26, _gold)),
              const SizedBox(height: 2),
              Text(
                win > 0 ? '+${grouped(win)} coins' : (me == null ? 'x${food.mult} this round' : 'No luck this round'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
              ),
              const SizedBox(height: 12),
              if (_confirmMode) ...[
                // my own round only: what I bet, what came back, the result
                if (me != null) ...[
                  _lbRow('', 'Your bet', compact(bet), false),
                  _lbRow('', 'You won', win > 0 ? '+${compact(win)}' : '0', win > 0),
                  _lbRow('', 'This round', '${win - bet >= 0 ? '+' : '-'}${compact((win - bet).abs())}', win - bet > 0),
                ],
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: _openInvoice,
                  child: const Text('See the full round in your invoice ›', style: TextStyle(color: _gold, fontWeight: FontWeight.w800)),
                ),
              ] else if (rows.isEmpty && win <= 0)
                _lbRow('-', 'No winners this round', '', false),
              for (var i = 0; i < rows.length; i++)
                _lbRow('${i + 1}', '${rows[i]['username'] ?? ''}', '+${compact(rows[i]['win'] as num? ?? 0)}', '${rows[i]['username']}' == myName && myName.isNotEmpty),
              if (!_confirmMode && win > 0 && !meInTop) _lbRow('-', 'You', '+${compact(win)}', true),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _lbRow(String rank, String name, String amount, bool me) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .3),
          borderRadius: BorderRadius.circular(10),
          border: me ? Border.all(color: const Color(0xFF3DDC6F), width: 2) : null,
        ),
        child: Row(children: [
          SizedBox(width: 28, child: Text(rank, textAlign: TextAlign.center, style: _lil(16, _gold))),
          const SizedBox(width: 8),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
          Text(amount, style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w800, fontSize: 14)),
        ]),
      );

  Widget _wheel() {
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


// ───────────────────────── Greedy red-stage pieces ─────────────────────────

const _gold = Color(0xFFF7C948);
const _gold2 = Color(0xFFB8821C);

/// The preview test sets this to a locally loaded font; the app uses Lilita One from Google Fonts.
String? greedyFontOverride;

TextStyle _lil(double size, Color color, {double? height, List<Shadow>? shadows}) => greedyFontOverride != null
    ? TextStyle(fontFamily: greedyFontOverride, fontSize: size, color: color, height: height, shadows: shadows, letterSpacing: .3)
    : GoogleFonts.lilitaOne(fontSize: size, color: color, height: height, shadows: shadows, letterSpacing: .3);

const _protoChips = [1000, 10000, 50000, 100000, 500000, 1000000];

Color _protoColor(int v) => switch (v) {
      1000 => const Color(0xFF2F9E44),
      5000 => const Color(0xFF1E88E5),
      10000 => const Color(0xFFE8590C),
      50000 => const Color(0xFFC92A2A),
      100000 => const Color(0xFF9C36B5),
      500000 => const Color(0xFFE0A800),
      1000000 => const Color(0xFF1C7ED6),
      _ => chipColor(v),
    };

/// how big each food sits inside its medallion, so long or flat art (lemon, fish, pizza slice)
/// looks the same size as round art (apple, burger)
const _artScale = {'fruit_lemon': .9, 'food_fish': .95, 'food_pizza': 1.1, 'food_mango': .96};

class _Fly {
  _Fly(this.id, this.from, this.to, this.value);
  final int id;
  final Offset from, to;
  final int value;
}

class _CoinDot extends StatelessWidget {
  const _CoinDot({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(center: Alignment(-.3, -.4), colors: [Color(0xFFFFF6C4), Color(0xFFF7C948), Color(0xFFA8700F)], stops: [0, .4, 1]),
          border: Border(bottom: BorderSide(color: Color(0xFF8A5A08), width: 2)),
        ),
      );
}

/// "Picked 10K": chips waiting for Confirm Bet
class _PickTag extends StatelessWidget {
  const _PickTag(this.v);
  final int v;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFB13B), Color(0xFFD9700B)]),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: const Color(0xFFFFEBC4), width: 1.5),
        ),
        child: Text('Picked ${compact(v)}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, height: 1.2)),
      );
}

class _MeTag extends StatelessWidget {
  const _MeTag(this.v);
  final int v;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2FD36B), Color(0xFF138A3E)]),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: const Color(0xFFD6FFE3), width: 1.5),
        ),
        child: Text('Me ${compact(v)}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, height: 1.2)),
      );
}

/// Casino chip as in the prototype: glossy colour, dashed white ring, value in the middle.
class _ProtoChip extends StatelessWidget {
  const _ProtoChip({required this.value, required this.size, this.selected = false, this.label = true});
  final int value;
  final double size;
  final bool selected, label;
  @override
  Widget build(BuildContext context) {
    final c = _protoColor(value);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: size,
      height: size,
      transformAlignment: Alignment.center,
      transform: selected ? (Matrix4.translationValues(0, -3, 0)..multiply(Matrix4.diagonal3Values(1.08, 1.08, 1))) : Matrix4.identity(),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(center: const Alignment(-.2, -.4), radius: .9, colors: [const Color(0x88FFFFFF), c, Color.lerp(c, Colors.black, .4)!], stops: const [0, .45, 1]),
        boxShadow: [
          if (selected) const BoxShadow(color: Colors.white, spreadRadius: 3),
          if (selected) const BoxShadow(color: Color(0xCCFFDC5A), blurRadius: 18, spreadRadius: 5),
          const BoxShadow(color: Color(0x80000000), blurRadius: 3, offset: Offset(0, 2)),
        ],
      ),
      child: CustomPaint(
        painter: _DashRingPainter(label ? size * .096 : 0, label ? size * .058 : math.max(1.5, size * .08)),
        child: label
            ? Center(
                child: Padding(
                  padding: EdgeInsets.all(size * .14),
                  child: FittedBox(
                    child: Text(compact(value), style: _lil(size * .29, Colors.white, shadows: const [Shadow(color: Color(0x66000000), offset: Offset(0, 2))])),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _DashRingPainter extends CustomPainter {
  _DashRingPainter(this.inset, this.width);
  final double inset, width;
  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2 - inset - width / 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = Colors.white.withValues(alpha: .85);
    const n = 14;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: s.center(Offset.zero), radius: r), i * 2 * math.pi / n, 2 * math.pi / n * .55, false, p);
    }
  }

  @override
  bool shouldRepaint(_DashRingPainter o) => o.inset != inset || o.width != width;
}

/// One food medallion: gold disc, cream face, food, multiplier strip, chips, total on top and "Me" below.
class _Medallion extends StatelessWidget {
  const _Medallion({required this.food, required this.mine, required this.total, required this.lit, required this.winner, required this.dim, required this.pulse, this.staged = 0, this.private = false});
  final _Food food;
  final int mine, total;
  /// picked but not confirmed yet
  final int staged;
  /// Greedy: other players' totals are not shown
  final bool private;
  final bool lit, winner, dim;
  final double pulse;

  @override
  Widget build(BuildContext context) => food.art.startsWith('greedy_') ? _coin() : _classic();

  /// the food's own gold medallion picture, with the multiplier on a ribbon
  Widget _coin() => LayoutBuilder(builder: (context, box) {
        final s = box.maxWidth;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: AnimatedScale(
              scale: lit ? 1.08 : (winner ? 1 + .05 * pulse : 1),
              duration: const Duration(milliseconds: 120),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    if (lit) const BoxShadow(color: Color(0xFFFF3B3B), spreadRadius: 4),
                    if (lit) const BoxShadow(color: Color(0xD9FF503C), blurRadius: 26, spreadRadius: 8),
                    if (winner) BoxShadow(color: Colors.white.withValues(alpha: pulse), spreadRadius: 5 * pulse),
                    if (winner) BoxShadow(color: const Color(0xFFFFD84A).withValues(alpha: .6 + .4 * pulse), blurRadius: 26 + 14 * pulse, spreadRadius: 6 + 8 * pulse),
                    if (staged > 0 && !lit && !winner) const BoxShadow(color: Color(0xCCFF9A1E), spreadRadius: 3, blurRadius: 10),
                    const BoxShadow(color: Color(0x80000000), blurRadius: 12, offset: Offset(0, 6)),
                  ],
                ),
                child: ClipOval(child: art(food.art, fit: BoxFit.cover)),
              ),
            ),
          ),
          // a few of my chips on the medallion (picked = orange ring, confirmed = normal)
          if (mine + staged > 0)
            for (final (i, v) in _chipsFor(mine + staged).indexed)
              Positioned(
                left: s * (.62 + (i % 2) * .1),
                top: s * (.5 - i * .07),
                child: IgnorePointer(child: _ProtoChip(value: v, size: s * .24, label: false)),
              ),
          // multiplier ribbon
          Positioned(
            left: s * .2,
            right: s * .2,
            bottom: -s * .02,
            child: IgnorePointer(
              child: Container(
                padding: EdgeInsets.symmetric(vertical: s * .01),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFC81E2A), Color(0xFF7A0A12)]),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFFFFE08A), width: 1.5),
                  boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 2))],
                ),
                child: Text('x${food.mult}', textAlign: TextAlign.center, style: _lil(s * .17, const Color(0xFFFFE9A8), height: 1.1, shadows: const [Shadow(color: Color(0xFF4A0006), offset: Offset(0, 1.5))])),
              ),
            ),
          ),
          if (dim) Positioned.fill(child: IgnorePointer(child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x80000000))))),
          // other players' total only where it is not private
          if (!private)
            Positioned(
              left: -s * .3,
              right: -s * .3,
              top: -s * .09,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xD9280408), borderRadius: BorderRadius.circular(99), border: Border.all(color: _gold2)),
                  child: Text(compact(total), style: const TextStyle(color: Color(0xFFFFE08A), fontSize: 11, fontWeight: FontWeight.w900, height: 1.2)),
                ),
              ),
            ),
          if (staged > 0) Positioned(left: -s * .3, right: -s * .3, top: -s * .1, child: Center(child: _PickTag(staged))),
          if (mine > 0) Positioned(left: -s * .3, right: -s * .3, bottom: -s * .2, child: Center(child: _MeTag(mine))),
        ]);
      });

  /// up to 3 chip colours that add up roughly to the amount (just for looks)
  static List<int> _chipsFor(int v) {
    final out = <int>[];
    for (final c in _protoChips.reversed) {
      while (v >= c && out.length < 3) {
        out.add(c);
        v -= c;
      }
    }
    if (out.isEmpty) out.add(_protoChips.first);
    return out;
  }

  Widget _classic() => LayoutBuilder(builder: (context, box) {
        final s = box.maxWidth;
        final n = total <= 0 ? 0 : math.min(10, 1 + (math.log(total / 1000 + 1) / math.ln10 * 2).floor());
        final rnd = math.Random(food.id.hashCode);
        final chips = List.generate(n, (_) {
          final r = s * (.24 + rnd.nextDouble() * .18);
          final a = rnd.nextDouble() * 2 * math.pi;
          return (Offset(s / 2 + r * math.cos(a), s / 2 + r * math.sin(a)), _protoChips[rnd.nextInt(_protoChips.length)]);
        });
        final fs = s * .44 * (_artScale[food.art] ?? 1);
        return Stack(clipBehavior: Clip.none, children: [
          // gold disc
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(center: Alignment(0, -.3), colors: [Color(0xFFFFF3B8), Color(0xFFF7C948), Color(0xFFD49A22), Color(0xFF8F5F0C)], stops: [0, .35, .7, 1]),
                boxShadow: [
                  if (lit) const BoxShadow(color: Color(0xFFFF3B3B), spreadRadius: 4),
                  if (lit) const BoxShadow(color: Color(0xD9FF503C), blurRadius: 26, spreadRadius: 8),
                  if (winner) BoxShadow(color: Colors.white.withValues(alpha: pulse), spreadRadius: 5 * pulse),
                  if (winner) BoxShadow(color: const Color(0xFFFFD84A).withValues(alpha: .6 + .4 * pulse), blurRadius: 26 + 14 * pulse, spreadRadius: 6 + 8 * pulse),
                  const BoxShadow(color: Color(0x80000000), blurRadius: 12, offset: Offset(0, 6)),
                ],
              ),
              foregroundDecoration: const BoxDecoration(), // keeps the bevel below on top of the gradient
              child: const CustomPaint(painter: _BevelPainter()),
            ),
          ),
          // cream face
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(s * .07),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(center: Alignment(0, -.4), colors: [Color(0xFFFFFBE8), Color(0xFFFFE7A3), Color(0xFFF1C45A)], stops: [0, .6, 1]),
                  border: Border.all(color: const Color(0x55966400), width: 1),
                ),
              ),
            ),
          ),
          for (final c in chips) Positioned(left: c.$1.dx - s * .14, top: c.$1.dy - s * .14, child: IgnorePointer(child: _ProtoChip(value: c.$2, size: s * .28, label: false))),
          Positioned(left: (s - fs) / 2, top: s * .39 - fs / 2, width: fs, height: fs, child: IgnorePointer(child: art(food.art))),
          Positioned(
            left: s * .14,
            right: s * .14,
            bottom: s * .11,
            child: Container(
              padding: const EdgeInsets.only(top: 2),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x80A0640A), width: 2))),
              child: Text('x${food.mult}', textAlign: TextAlign.center, style: _lil(s * .19, const Color(0xFF5A2A00), height: 1.1, shadows: const [Shadow(color: Color(0xFFFFF6D0), offset: Offset(0, 1))])),
            ),
          ),
          if (dim) Positioned.fill(child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x73000000)))),
          Positioned(
            left: -s * .3,
            right: -s * .3,
            top: -s * .09,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: const Color(0xD9280408), borderRadius: BorderRadius.circular(99), border: Border.all(color: _gold2)),
                child: Text(compact(total), style: const TextStyle(color: Color(0xFFFFE08A), fontSize: 11, fontWeight: FontWeight.w900, height: 1.2)),
              ),
            ),
          ),
          if (mine > 0) Positioned(left: -s * .3, right: -s * .3, bottom: -s * .09, child: Center(child: _MeTag(mine))),
        ]);
      });
}

/// light top edge and dark bottom edge on the gold disc (the prototype's inset shadows)
class _BevelPainter extends CustomPainter {
  const _BevelPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(c + Offset(0, r * .055), r, Paint()..style = PaintingStyle.stroke..strokeWidth = r * .06..color = Colors.white.withValues(alpha: .6));
    canvas.drawCircle(c - Offset(0, r * .09), r, Paint()..style = PaintingStyle.stroke..strokeWidth = r * .1..color = const Color(0x99784600));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BevelPainter o) => false;
}

/// Stand legs, gold ring and the eight spokes under the medallions.
class _WheelFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, w / 2);
    // legs: a 50% x 50% box under the centre, cut to a trapezoid, with two gold bars
    final box = Rect.fromLTWH(w * .25, w * .5, w * .5, w * .5);
    canvas.save();
    canvas.clipPath(Path()
      ..moveTo(box.left + box.width * .36, box.top)
      ..lineTo(box.left + box.width * .64, box.top)
      ..lineTo(box.right, box.bottom)
      ..lineTo(box.left, box.bottom)
      ..close());
    final leg = Paint()..color = const Color(0xFFC8921F).withValues(alpha: .8);
    canvas.drawRect(Rect.fromLTRB(box.left + box.width * .16, box.top, box.left + box.width * .25, box.bottom), leg);
    canvas.drawRect(Rect.fromLTRB(box.left + box.width * .75, box.top, box.left + box.width * .84, box.bottom), leg);
    canvas.restore();
    // ring: 74% wide, 5px gold border with a light inner line
    final rr = w * .37;
    canvas.drawCircle(c, rr - 2.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0x80000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    canvas.drawCircle(c, rr - 2.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xFFC8921F));
    canvas.drawCircle(c, rr - 6, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFFFE08A));
    // spokes
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final e = c + Offset(math.cos(a), math.sin(a)) * w * .37;
      canvas.drawLine(
        c,
        e,
        Paint()
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(c, e, const [Color(0xFFFFE08A), Color(0xFF9B6A12)]),
      );
    }
  }

  @override
  bool shouldRepaint(_WheelFramePainter o) => false;
}

/// running white dots round the inside edge of the hub
class _HubLightPainter extends CustomPainter {
  const _HubLightPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2 * .69;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width / 2 * .05
      ..color = Colors.white.withValues(alpha: .5);
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a, math.pi / 60, false, p);
    }
  }

  @override
  bool shouldRepaint(_HubLightPainter o) => false;
}

/// The chef mascot from the prototype (100 x 70 drawing).
class _ChefPainter extends CustomPainter {
  const _ChefPainter();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 100, s.height / 70);
    final hat = Path()
      ..moveTo(22, 38)
      ..relativeCubicTo(-6, -2, -8, -14, 2, -17)
      ..relativeCubicTo(1, -10, 16, -13, 22, -6)
      ..relativeCubicTo(6, -9, 22, -6, 22, 5)
      ..relativeCubicTo(10, 2, 9, 16, 1, 18)
      ..relativeLineTo(0, 10)
      ..lineTo(22, 48)
      ..close();
    canvas.drawPath(hat, Paint()..color = Colors.white);
    canvas.drawPath(hat, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFD9D9D9));
    final band = RRect.fromRectAndRadius(const Rect.fromLTWH(22, 44, 56, 9), const Radius.circular(2));
    canvas.drawRRect(band, Paint()..color = const Color(0xFFF2F2F2));
    canvas.drawRRect(band, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0xFFCCCCCC));
    canvas.drawCircle(const Offset(50, 63), 16, Paint()..color = const Color(0xFFFFCF7A));
    final eye = Paint()..color = const Color(0xFF3A1D00);
    canvas.drawCircle(const Offset(44, 61), 2.6, eye);
    canvas.drawCircle(const Offset(56, 61), 2.6, eye);
    canvas.drawPath(
      Path()
        ..moveTo(45, 67)
        ..relativeQuadraticBezierTo(5, 4, 10, 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF3A1D00),
    );
  }

  @override
  bool shouldRepaint(_ChefPainter o) => false;
}

/// Curtain folds over the top 60% of the screen, fading out downwards.
class _CurtainPainter extends CustomPainter {
  const _CurtainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height * .6);
    canvas.saveLayer(rect, Paint());
    for (var x = 0.0; x < size.width; x += 44) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 14, rect.height), Paint()..color = const Color(0x47000000));
      canvas.drawRect(Rect.fromLTWH(x + 14, 0, 16, rect.height), Paint()..color = const Color(0x0AFFFFFF));
      canvas.drawRect(Rect.fromLTWH(x + 30, 0, 14, rect.height), Paint()..color = const Color(0x33000000));
    }
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black, Colors.black, Colors.transparent], stops: [0, .4, 1]).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CurtainPainter o) => false;
}

/// Paper confetti falling over the screen when you win.
class _Confetti extends StatefulWidget {
  const _Confetti({super.key});
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000))..forward();
  final _p = List.generate(40, (i) {
    final r = math.Random(i * 7919);
    return [r.nextDouble(), r.nextDouble() * .6, 1.4 + r.nextDouble(), r.nextInt(5).toDouble()];
  });
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _ConfettiPainter(_c.value * 3, _p)));
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.p);
  final double t;
  final List<List<double>> p;
  static const _colors = [Color(0xFFFFD84A), Color(0xFFFF3B3B), Color(0xFF3DDC6F), Color(0xFF5FC6FF), Colors.white];
  @override
  void paint(Canvas canvas, Size s) {
    for (final q in p) {
      final k = ((t - q[1]) / q[2]).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      canvas.save();
      canvas.translate(q[0] * s.width, -10 + k * (s.height * 1.1));
      canvas.rotate(k * 4 * math.pi);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -7, 8, 14), const Radius.circular(2)), Paint()..color = _colors[q[3].toInt()]);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}
