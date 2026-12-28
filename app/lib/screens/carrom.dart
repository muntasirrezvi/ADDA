import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/carrom_view.dart';
import '../widgets/common.dart';
import 'games.dart' show gamesGate;
import 'games_kit.dart' show PressButton, Sfx;

/// Carrom: 1 vs 1 inside a room, free or for coins (both stakes are held until the end; the winner takes the pot minus a fee).
/// Shots are worked out on the server (edge function carrom-shot); phones replay the same shot.
/// White (the host) shoots from the bottom line, Black from the top line; each player sees their own line at the bottom.
/// Pocket your own colour to shoot again. Striker in a pocket is a foul: one of your coins goes back to the middle.
/// First to pocket all 9 of their colour wins.

// ---------------------------------------------------------------------- physics (board is 0..1 square)

const double kCoinR = .027;
const double kStrikerR = .036;
const double kPocketR = .043;
const double kPocketInset = .047;
const double kBaseline = .845; // White's line; Black's is 1 - this
const double kLineFrom = .22, kLineTo = .78;
const _pockets = [Offset(kPocketInset, kPocketInset), Offset(1 - kPocketInset, kPocketInset), Offset(kPocketInset, 1 - kPocketInset), Offset(1 - kPocketInset, 1 - kPocketInset)];

class _Body {
  _Body(this.id, this.c, this.x, this.y, this.r, this.m);
  final int id; // -1 = striker
  final String c;
  double x, y, vx = 0, vy = 0;
  final double r, m;
  bool on = true;
}

class CarromShot {
  CarromShot(this.frames, this.coins, this.potted, this.foul);
  /// positions 60 times a second: for each frame, one Offset per body (null = in a pocket); the striker is last
  final List<List<Offset?>> frames;
  final List<Map<String, dynamic>> coins; // what is left on the board
  final List<int> potted;
  final bool foul;
}

double strikerY(int player) => player == 0 ? kBaseline : 1 - kBaseline;

/// Striker speed for an aim angle and a pull (0..1).
(double, double) shotVelocity(double ang, double pow) {
  final speed = .35 + pow.clamp(0.0, 1.0) * 2.9;
  return (math.cos(ang) * speed, math.sin(ang) * speed);
}

/// Runs one shot. Plain Dart doubles with a fixed step, so every phone gets exactly the same result.
/// The server runs a line-for-line copy (supabase/functions/carrom-shot/physics.ts): keep both in step.
CarromShot simulateCarrom(List<Map<String, dynamic>> coins, int player, double sx, double vx, double vy) {
  final bodies = <_Body>[
    for (final c in coins) _Body((c['i'] as num).toInt(), '${c['c']}', (c['x'] as num).toDouble(), (c['y'] as num).toDouble(), kCoinR, 1),
  ];
  final s = _Body(-1, 's', sx, strikerY(player), kStrikerR, 1.6);
  bodies.add(s);
  s.vx = vx;
  s.vy = vy;
  const dt = 1 / 240;
  final frames = <List<Offset?>>[];
  final potted = <int>[];
  var foul = false;
  for (var step = 0; step < 240 * 12; step++) {
    var moving = false;
    for (final b in bodies) {
      if (!b.on) continue;
      final v = math.sqrt(b.vx * b.vx + b.vy * b.vy);
      if (v < .004) {
        b.vx = 0;
        b.vy = 0;
        continue;
      }
      moving = true;
      // rolling friction: a constant slow-down plus a little drag
      final nv = math.max(0.0, v - .45 * dt) * (1 - .25 * dt);
      b.vx *= nv / v;
      b.vy *= nv / v;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
    }
    // pockets
    for (final b in bodies) {
      if (!b.on) continue;
      for (final p in _pockets) {
        final dx = b.x - p.dx, dy = b.y - p.dy;
        if (dx * dx + dy * dy < kPocketR * kPocketR) {
          b.on = false;
          if (b.id < 0) {
            foul = true;
          } else {
            potted.add(b.id);
          }
          break;
        }
      }
    }
    // cushions
    for (final b in bodies) {
      if (!b.on) continue;
      if (b.x < b.r) {
        b.x = b.r;
        b.vx = -b.vx * .72;
      } else if (b.x > 1 - b.r) {
        b.x = 1 - b.r;
        b.vx = -b.vx * .72;
      }
      if (b.y < b.r) {
        b.y = b.r;
        b.vy = -b.vy * .72;
      } else if (b.y > 1 - b.r) {
        b.y = 1 - b.r;
        b.vy = -b.vy * .72;
      }
    }
    // coins hitting each other
    for (var i = 0; i < bodies.length; i++) {
      final a = bodies[i];
      if (!a.on) continue;
      for (var j = i + 1; j < bodies.length; j++) {
        final b = bodies[j];
        if (!b.on) continue;
        final dx = b.x - a.x, dy = b.y - a.y;
        final min = a.r + b.r;
        final d2 = dx * dx + dy * dy;
        if (d2 >= min * min || d2 == 0) continue;
        // go back to the instant they touched, bounce there, then play out the rest of the step
        final wx = b.vx - a.vx, wy = b.vy - a.vy;
        final ww = wx * wx + wy * wy, dw = dx * wx + dy * wy;
        var back = 0.0;
        if (dw < 0 && ww > 0) {
          back = (dw + math.sqrt(dw * dw - ww * (d2 - min * min))) / ww;
          if (back < 0 || back > dt) back = 0;
        }
        a.x -= a.vx * back;
        a.y -= a.vy * back;
        b.x -= b.vx * back;
        b.y -= b.vy * back;
        final cx = b.x - a.x, cy = b.y - a.y;
        final d = math.sqrt(cx * cx + cy * cy);
        final nx = cx / d, ny = cy / d;
        final rel = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rel < 0) {
          final jj = -(1 + .9) * rel / (1 / a.m + 1 / b.m);
          a.vx -= jj * nx / a.m;
          a.vy -= jj * ny / a.m;
          b.vx += jj * nx / b.m;
          b.vy += jj * ny / b.m;
        }
        a.x += a.vx * back;
        a.y += a.vy * back;
        b.x += b.vx * back;
        b.y += b.vy * back;
        // still overlapping (a coin was put back on top of another): push apart
        final ex = b.x - a.x, ey = b.y - a.y;
        final e = math.sqrt(ex * ex + ey * ey);
        if (e > 0 && e < min) {
          final over = (min - e) / (a.m + b.m) / e;
          a.x -= ex * over * b.m;
          a.y -= ey * over * b.m;
          b.x += ex * over * a.m;
          b.y += ey * over * a.m;
        }
        moving = true;
      }
    }
    if (step % 4 == 0) frames.add([for (final b in bodies) b.on ? Offset(b.x, b.y) : null]);
    if (!moving && step > 10) break;
  }
  frames.add([for (final b in bodies) b.on ? Offset(b.x, b.y) : null]);
  return CarromShot(
    frames,
    [
      for (final b in bodies)
        if (b.id >= 0 && b.on) {'i': b.id, 'c': b.c, 'x': double.parse(b.x.toStringAsFixed(5)), 'y': double.parse(b.y.toStringAsFixed(5))},
    ],
    potted,
    foul,
  );
}

// ---------------------------------------------------------------------- open / join from the room

/// The table that is open in the room right now. The room shows it over its lower half.
class CarromOpen {
  CarromOpen(this.roomId, this.game);
  final int roomId;
  final Map<String, dynamic> game;
  int get id => (game['id'] as num).toInt();
}

final ValueNotifier<CarromOpen?> carromDock = ValueNotifier(null);

void showCarrom(int roomId, Map<String, dynamic> game) => carromDock.value = CarromOpen(roomId, game);

/// Bottom part of the room: the board, with the room still visible and usable above it.
class CarromPanel extends StatelessWidget {
  const CarromPanel({super.key, required this.roomId});
  final int roomId;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<CarromOpen?>(
        valueListenable: carromDock,
        builder: (context, open, _) {
          if (open == null || open.roomId != roomId) return const SizedBox.shrink();
          final mq = MediaQuery.of(context);
          final height = math.min(mq.size.width * kCarromH / kCarromW, (mq.size.height - mq.padding.top) * .72);
          // the back button puts the board away; the game goes on and the room chip opens it again
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) carromDock.value = null;
            },
            child: Align(
            alignment: Alignment.bottomCenter,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(open.id),
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => FractionalTranslation(translation: Offset(0, v), child: child),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                  child: ColoredBox(
                    color: const Color(0xFF540F05),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: mq.padding.bottom),
                      child: SizedBox(
                        width: double.infinity,
                        height: height,
                        child: CarromTable(key: ValueKey(open.id), gameId: open.id, initial: open.game, onClose: () => carromDock.value = null),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          );
        },
      );
}

Future<void> startCarrom(BuildContext context, int roomId) async {
  try {
    final info = Map<String, dynamic>.from(await App.i.rpc('carrom_info') as Map);
    if (!context.mounted) return;
    final bet = await _pickStake(context, info);
    if (bet == null || !context.mounted) return;
    if (bet > 0 && await gamesGate(context) == null) return;
    if (!context.mounted) return;
    final g = Map<String, dynamic>.from(await App.i.rpc('carrom_open', {'p_room': roomId, 'p_bet': bet}) as Map);
    if (!context.mounted) return;
    showCarrom(roomId, g);
  } catch (e) {
    if (context.mounted) toast(context, errText(e), bad: true);
  }
}

String _coinsText(num n) => n >= 10000 ? compact(n) : '$n';

/// Pot for the winner: both stakes minus the fee.
int carromPot(num bet, num fee) => (bet * 2 * (1 - fee)).floor();

Future<int?> _pickStake(BuildContext context, Map<String, dynamic> info) {
  final bets = List<num>.from((info['bets'] as List?) ?? const [0]);
  final fee = (info['fee'] as num?) ?? .05;
  final left = (info['daily_left'] as num?) ?? 0;
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: const Color(0xFF1C0F07),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Carrom · pick the stake', style: serif(20), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            bets.length > 1 ? 'Both players put in the same coins. Winner takes the pot (${(fee * 100).round()}% fee).\nYou can still stake ${_coinsText(left)} coins today.' : 'Carrom for coins is off right now.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.mute, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final b in bets)
              GestureDetector(
                onTap: b > left ? null : () => Navigator.pop(ctx, b.toInt()),
                child: Opacity(
                  opacity: b > left ? .35 : 1,
                  child: Container(
                    width: 96,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: b == 0 ? null : C.goldGrad,
                      color: b == 0 ? const Color(0xFF2A9D7F) : null,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(children: [
                      Text(b == 0 ? 'FREE' : '🪙 ${_coinsText(b)}', style: TextStyle(fontWeight: FontWeight.w900, color: b == 0 ? Colors.white : const Color(0xFF1A1206))),
                      Text(b == 0 ? 'just for fun' : 'win ${_coinsText(carromPot(b, fee))}', style: TextStyle(fontSize: 10, color: b == 0 ? Colors.white70 : const Color(0xAA1A1206))),
                    ]),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
}

/// Small "Carrom · Join" chips on the side of the room for open tables.
class CarromChips extends StatefulWidget {
  const CarromChips({super.key, required this.roomId});
  final int roomId;
  @override
  State<CarromChips> createState() => _CarromChipsState();
}

class _CarromChipsState extends State<CarromChips> {
  final Map<int, Map<String, dynamic>> _g = {};
  RealtimeChannel? _ch;
  Timer? _tidy;

  @override
  void initState() {
    super.initState();
    _load();
    _ch = db
        .channel('carrom:${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'carrom_games',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'room_id', value: widget.roomId),
          callback: (p) => _row(p.newRecord),
        )
        .subscribe();
    _tidy = Timer.periodic(const Duration(minutes: 1), (_) => App.i.rpc('carrom_tidy', {'p_room': widget.roomId}).catchError((_) => null));
  }

  @override
  void dispose() {
    _tidy?.cancel();
    if (_ch != null) db.removeChannel(_ch!);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await App.i.rpc('carrom_tidy', {'p_room': widget.roomId});
      final rows = await db.from('carrom_games').select().eq('room_id', widget.roomId).inFilter('status', ['waiting', 'playing']).order('id', ascending: false).limit(3);
      for (final r in rows) {
        _g[(r['id'] as num).toInt()] = Map<String, dynamic>.from(r);
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _row(Map<String, dynamic> r) {
    if (r.isEmpty || !mounted) return;
    final id = (r['id'] as num).toInt();
    setState(() {
      if (r['status'] == 'waiting' || r['status'] == 'playing') {
        _g[id] = r;
      } else {
        _g.remove(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final g in _g.values)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: GestureDetector(
            onTap: () => showCarrom(widget.roomId, g),
            child: Container(
              width: 86,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g['status'] == 'waiting' ? C.gold : Colors.white24, width: g['status'] == 'waiting' ? 1.5 : 1),
              ),
              child: Column(children: [
                const SizedBox(width: 40, height: 40, child: CustomPaint(painter: _MiniBoard())),
                Text(((g['bet'] as num?) ?? 0) > 0 ? '🪙 ${_coinsText(g['bet'] as num)}' : 'Carrom', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(gradient: g['status'] == 'waiting' ? C.goldGrad : null, color: g['status'] == 'waiting' ? null : const Color(0xFF2A9D7F), borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    g['status'] == 'waiting' ? (List.from(g['players'] as List).contains(myId) ? 'Waiting 1/2' : 'Join') : (List.from(g['players'] as List).contains(myId) ? 'Your game' : 'Watch'),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: g['status'] == 'waiting' ? const Color(0xFF1A1206) : Colors.white),
                  ),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _MiniBoard extends CustomPainter {
  const _MiniBoard();
  @override
  void paint(Canvas c, Size s) {
    const CarromBoardPainter().paint(c, s);
    final u = s.width;
    for (final (dx, dy, col) in const [(.5, .5, 'q'), (.41, .5, 'w'), (.59, .5, 'b'), (.5, .41, 'b'), (.5, .59, 'w')]) {
      paintCarromCoin(c, Offset(dx * u, dy * u), u * .048, col);
    }
  }

  @override
  bool shouldRepaint(_MiniBoard o) => false;
}

// ---------------------------------------------------------------------- the game screen

class CarromTable extends StatefulWidget {
  const CarromTable({super.key, required this.gameId, this.initial, required this.onClose});
  final int gameId;
  final Map<String, dynamic>? initial;
  final VoidCallback onClose;
  @override
  State<CarromTable> createState() => _CarromTableState();
}

class _CarromTableState extends State<CarromTable> with TickerProviderStateMixin {
  Map<String, dynamic>? _g;
  RealtimeChannel? _ch;
  Timer? _clock;
  bool _busy = false;
  bool _celebrated = false;

  // aiming
  double _slider = .5; // striker position on my line, 0..1 from my left
  Offset? _drag; // finger position in board units while pulling back
  Offset _down = Offset.zero;
  bool _moved = false; // has used the slider this turn
  String? _note; // short message under the board (foul, queen)
  Timer? _noteTimer;
  final ValueNotifier<CarromScene> _sceneNow = ValueNotifier(const CarromScene());
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  double _t = 0; // position in the replay, in frames (1/60 s), with the part between two frames
  int _sunk = 0; // coins already heard dropping
  // animation of a shot
  late final Ticker _ticker = createTicker(_onTick);
  CarromShot? _anim;
  Duration _animStart = Duration.zero;
  int _shownSeq = -1; // last shot already animated
  VoidCallback? _afterAnim;
  // turn clock: when the current turn runs out, on this phone's clock
  DateTime? _deadline;
  int _deadlineSeq = -1;
  int _timeoutTried = -1;
  DateTime _timeoutAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _notedSeq = -1;

  @override
  void initState() {
    super.initState();
    _g = widget.initial;
    if (_g != null) _shownSeq = ((_st['last'] as Map?)?['seq'] as num?)?.toInt() ?? -1;
    _refresh(first: true);
    _ch = db
        .channel('carrom-game:${widget.gameId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'carrom_games',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: widget.gameId),
          callback: (p) => _apply(p.newRecord),
        )
        .subscribe();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _autoTimeout();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _noteTimer?.cancel();
    _ticker.dispose();
    _spin.dispose();
    _sceneNow.dispose();
    if (_ch != null) db.removeChannel(_ch!);
    super.dispose();
  }

  Map<String, dynamic> get _st => Map<String, dynamic>.from((_g?['state'] as Map?) ?? const {});
  List<String> get _players => List<String>.from((_g?['players'] as List?) ?? const []);
  int get _me => _players.indexOf(myId ?? '');
  bool get _flip => _me == 1; // Black sees the board turned round
  int get _turn => (_st['turn'] as num?)?.toInt() ?? 0;
  bool get _myTurn => _g?['status'] == 'playing' && _me >= 0 && _turn == _me && _anim == null;
  List<Map<String, dynamic>> get _coins => List<Map<String, dynamic>>.from(((_st['coins'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));

  Future<void> _refresh({bool first = false}) async {
    try {
      final r = await db.from('carrom_games').select().eq('id', widget.gameId).single();
      if (first && _g == null) _shownSeq = ((((r['state'] as Map?)?['last']) as Map?)?['seq'] as num?)?.toInt() ?? -1;
      await _apply(Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  Future<void> _apply(Map<String, dynamic> row, {DateTime? received}) async {
    if (row.isEmpty) return;
    final got = received ?? DateTime.now();
    await Profiles.load([row['host_id'] as String?, row['winner'] as String?, ...List<String>.from(row['players'] as List? ?? const [])]);
    if (!mounted) return;
    final last = ((row['state'] as Map?)?['last']) as Map?;
    final seq = (last?['seq'] as num?)?.toInt() ?? -1;
    void show() {
      if (!mounted) return;
      _setDeadline(row, got);
      final note = last?['note'] as String?;
      if (note != null && seq > _notedSeq && row['status'] == 'playing') {
        _notedSeq = seq;
        _say(switch (note) {
          'foul' => 'Foul! Striker in the pocket',
          'queen covered' => 'Queen covered',
          'cover the queen' => 'Queen in! Now cover it',
          'queen back' => 'Queen not covered, back to middle',
          _ => 'Cover the queen before your last coin',
        });
      }
      final newTurn = (row['state'] as Map?)?['seq'] != _st['seq'];
      setState(() {
        _g = row;
        if (newTurn) {
          _drag = null;
          _moved = false;
        }
      });
      if (row['status'] == 'done' && !_celebrated) {
        _celebrated = true;
        Sfx.play(row['winner'] == myId ? 'win' : 'lose');
      }
    }

    // someone else's shot: replay it on this phone first, then take the server's board
    if (last != null && seq > _shownSeq && last['by'] != _me) {
      _shownSeq = seq;
      final from = List<Map<String, dynamic>>.from((last['from'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      final (vx, vy) = last['vx'] != null
          ? ((last['vx'] as num).toDouble(), (last['vy'] as num).toDouble())
          : shotVelocity((last['ang'] as num).toDouble(), (last['pow'] as num).toDouble());
      final shot = simulateCarrom(from, (last['by'] as num).toInt(), (last['sx'] as num).toDouble(), vx, vy);
      _play(shot, from, show);
      return;
    }
    if (seq > _shownSeq) _shownSeq = seq;
    if (_anim != null) {
      final before = _afterAnim;
      _afterAnim = () {
        before?.call();
        show();
      };
    } else {
      show();
    }
  }

  int get _turnSeconds => 30;

  /// The server keeps `until` (when the turn runs out). Measured from the row's own time, so phone clocks don't matter.
  void _setDeadline(Map<String, dynamic> row, DateTime received) {
    final st = (row['state'] as Map?) ?? const {};
    final seq = (st['seq'] as num?)?.toInt() ?? 0;
    if (seq == _deadlineSeq && _deadline != null) return;
    _deadlineSeq = seq;
    final until = (st['until'] as num?)?.toDouble();
    final at = DateTime.tryParse('${row['updated_at']}');
    if (until == null || at == null) {
      _deadline = received.add(Duration(seconds: _turnSeconds));
      return;
    }
    // counted from when the row reached this phone (the shot's replay time is already inside `until`)
    _deadline = received.add(Duration(milliseconds: math.max(0, (until * 1000 - at.millisecondsSinceEpoch).round())));
  }

  int get _secondsLeft => _deadline == null ? _turnSeconds : math.max(0, (_deadline!.difference(DateTime.now()).inMilliseconds / 1000).ceil());

  /// The other player has run out of time: tell the server (it checks the clock itself).
  Future<void> _autoTimeout() async {
    final g = _g;
    if (g == null || g['status'] != 'playing' || _me < 0 || _turn == _me || _anim != null || _busy || _deadline == null) return;
    if (DateTime.now().isBefore(_deadline!.add(const Duration(milliseconds: 1500)))) return;
    final seq = (_st['seq'] as num?)?.toInt() ?? 0;
    if (_timeoutTried == seq && DateTime.now().isBefore(_timeoutAt.add(const Duration(seconds: 3)))) return;
    _timeoutTried = seq;
    _timeoutAt = DateTime.now();
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('carrom_move', {'p_id': widget.gameId, 'p_move': {'action': 'timeout'}}) as Map);
      await _apply(r);
    } catch (_) {
      // not yet on the server's clock, or someone else already did it: try again in a moment
    }
  }

  void _say(String text) {
    _noteTimer?.cancel();
    setState(() => _note = text);
    _noteTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _note = null);
    });
  }

  void _play(CarromShot shot, List<Map<String, dynamic>> from, VoidCallback done) {
    Sfx.play('pop', volume: .7);
    setState(() {
      _animFrom = from;
      _anim = shot;
      _t = 0;
      _sunk = 0;
      _sinkAt = _pocketTimes(shot);
      _afterAnim = done;
    });
    _animStart = Duration.zero;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  static const _sinkFrames = 14.0;

  /// For every body, the frame in which it first is gone (dropped into a pocket), or null.
  List<int?> _pocketTimes(CarromShot shot) => [
        for (var i = 0; i < shot.frames.first.length; i++)
          () {
            final k = shot.frames.indexWhere((f) => f[i] == null);
            return k < 0 ? null : k;
          }()
      ];
  List<int?> _sinkAt = const [];

  void _onTick(Duration el) {
    final shot = _anim;
    if (shot == null) return;
    if (_animStart == Duration.zero) _animStart = el;
    // follows the screen's own refresh rate (60, 90 or 120 a second) by sliding between physics frames
    _t = (el - _animStart).inMicroseconds / 16667;
    final dropped = _sinkAt.where((k) => k != null && k <= _t).length;
    if (dropped > _sunk) {
      _sunk = dropped;
      Sfx.play('coin', volume: .6);
    }
    if (_t >= shot.frames.length - 1 + _sinkFrames) {
      _ticker.stop();
      if (shot.foul) Sfx.play('lose', volume: .5);
      final after = _afterAnim;
      setState(() {
        _anim = null;
        _afterAnim = null;
      });
      after?.call();
      return;
    }
    _sceneNow.value = _scene();
  }

  /// Where the striker stands: the chosen place, or the nearest one on my line that is not on top of a coin.
  double get _sx {
    final s = kLineFrom + (kLineTo - kLineFrom) * _slider;
    final want = _flip ? 1 - s : s;
    final y = strikerY(_me);
    final coins = _coins;
    bool free(double x) => coins.every((c) => (Offset(x, y) - Offset((c['x'] as num).toDouble(), (c['y'] as num).toDouble())).distance >= kStrikerR + kCoinR + .001);
    if (free(want)) return want;
    for (var d = .003; d <= kLineTo - kLineFrom; d += .003) {
      if (want - d >= kLineFrom && free(want - d)) return want - d;
      if (want + d <= kLineTo && free(want + d)) return want + d;
    }
    return want;
  }

  void _slide(double v) {
    if (!_myTurn) return;
    setState(() {
      _slider = v;
      _moved = true;
    });
  }

  /// Board point under the finger, as the server sees the board (Black's screen is turned round).
  Offset _seen(Offset p) => _flip ? Offset(1 - p.dx, 1 - p.dy) : p;

  void _release() {
    final d = _drag;
    if (d == null) return;
    setState(() => _drag = null);
    final v = Offset(_sx, strikerY(_me)) - d;
    final pow = (v.distance / .32).clamp(0.0, 1.0);
    if (pow < .06) return; // brought back to where it started: no shot
    _shoot(math.atan2(v.dy, v.dx), pow);
  }

  Future<void> _shoot(double ang, double pow) async {
    if (!_myTurn || _busy) return;
    final seq = (_st['seq'] as num?)?.toInt() ?? 0;
    final before = _coins;
    final (vx, vy) = shotVelocity(ang, pow);
    final sx = _sx;
    final shot = simulateCarrom(before, _me, sx, vx, vy);
    _drag = null;
    _shownSeq = seq;
    final done = Completer<void>();
    final sentAt = DateTime.now();
    _play(shot, before, done.complete);
    setState(() => _busy = true);
    Map<String, dynamic>? res;
    String? err;
    try {
      // the server works the shot out itself; this phone only plays it while waiting
      res = Map<String, dynamic>.from(await App.i.fn('carrom-shot', {'id': widget.gameId, 'seq': seq, 'sx': sx, 'vx': vx, 'vy': vy}) as Map);
    } catch (e) {
      err = errText(e);
    }
    await done.future;
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      toast(context, err, bad: true);
      await _refresh();
    } else if (res != null) {
      await _apply(res, received: sentAt);
    }
  }

  Future<void> _rpc(String fn, Map<String, dynamic> p) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc(fn, p) as Map);
      await _apply(r);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  // colours of the coins in the order the simulation uses them (the board when the shot started)
  List<Map<String, dynamic>> _animFrom = const [];

  /// What is on the board at this instant.
  CarromScene _scene() {
    final shot = _anim;
    if (shot != null) {
      final last = shot.frames.length - 1;
      final i = math.min(_t.floor(), last), j = math.min(i + 1, last);
      final f = (_t - i).clamp(0.0, 1.0);
      (Offset?, double) body(int k) {
        final a = shot.frames[i][k], b = shot.frames[j][k];
        if (a != null) return (b == null ? a : Offset.lerp(a, b, f), 0);
        // gone: slide into the nearest pocket and shrink
        final gone = _sinkAt[k]!;
        final from = shot.frames[math.max(0, gone - 1)][k]!;
        var pocket = _pockets.first;
        for (final p in _pockets) {
          if ((p - from).distanceSquared < (pocket - from).distanceSquared) pocket = p;
        }
        final u = ((_t - gone) / _sinkFrames).clamp(0.0, 1.0);
        return (Offset.lerp(from, pocket, Curves.easeOut.transform(u)), u);
      }

      final bodies = shot.frames.first.length;
      final pieces = <CarromPiece>[];
      for (var k = 0; k < bodies - 1 && k < _animFrom.length; k++) {
        final (p, sink) = body(k);
        if (p != null && sink < 1) pieces.add(CarromPiece(p, '${_animFrom[k]['c']}', sink));
      }
      final (s, sink) = body(bodies - 1);
      return CarromScene(pieces: pieces, striker: s, strikerSink: sink, flip: _flip, coinR: kCoinR, strikerR: kStrikerR);
    }
    final playing = _g?['status'] == 'playing';
    final waiting = _g?['status'] == 'waiting';
    final coins = waiting ? _rack : _coins;
    Offset? striker;
    if (playing) striker = _myTurn ? Offset(_sx, strikerY(_me)) : Offset(.5, strikerY(_turn));
    double? ang, pow;
    if (_myTurn && _drag != null) {
      final v = Offset(_sx, strikerY(_me)) - _drag!;
      pow = (v.distance / .32).clamp(0.0, 1.0);
      ang = math.atan2(v.dy, v.dx);
    }
    return CarromScene(
      pieces: [for (final c in coins) CarromPiece(Offset((c['x'] as num).toDouble(), (c['y'] as num).toDouble()), '${c['c']}')],
      striker: striker,
      glow: playing,
      aimAng: ang,
      aimPow: pow,
      flip: _flip,
      coinR: kCoinR,
      strikerR: kStrikerR,
    );
  }

  /// The opening layout, shown while waiting for the second player (the server makes the real one).
  static final List<Map<String, dynamic>> _rack = () {
    final out = <Map<String, dynamic>>[{'c': 'q', 'x': .5, 'y': .5}];
    void at(double r, double deg, String c) => out.add({'c': c, 'x': .5 + r * kCoinR * math.cos(deg * math.pi / 180), 'y': .5 + r * kCoinR * math.sin(deg * math.pi / 180)});
    for (var k = 0; k < 6; k++) {
      at(2.04, 16.0 + k * 60, k.isEven ? 'b' : 'w');
    }
    for (var k = 0; k < 12; k++) {
      at(k.isEven ? 4.08 : 3.56, 16.0 + k * 30, k.isEven ? 'w' : 'b');
    }
    return out;
  }();

  @override
  Widget build(BuildContext context) {
    final g = _g;
    if (g == null) return const Center(child: CircularProgressIndicator(color: C.gold));
    _sceneNow.value = _scene();
    final st = _st;
    final players = _players;
    final status = '${g['status']}';
    final score = List<num>.from((st['score'] as List?) ?? const [0, 0]);
    final misses = List<num>.from((st['misses'] as List?) ?? const [0, 0]);
    final myMisses = _me >= 0 && misses.length > _me ? misses[_me].toInt() : 0;
    // my own picture and score on the left; people watching see White on the left
    final leftI = _me < 0 ? 0 : _me, rightI = 1 - leftI;
    CarromSeat? seat(int i) {
      if (i >= players.length) return null;
      return CarromSeat(
        face: Avatar(profile: Profiles.get(players[i]), size: 130, decor: false),
        name: _name(players[i]),
        coin: i == 0 ? 'w' : 'b',
        score: score.length > i ? score[i].toInt() : 0,
        queen: (st['queen'] as num?)?.toInt() == i,
      );
    }

    final left = _secondsLeft;
    return Material(
      type: MaterialType.transparency,
      child: CarromView(
        scene: _sceneNow,
        spin: _spin,
        left: seat(leftI),
        right: seat(rightI),
        turnSide: status == 'playing' && _anim == null ? (_turn == leftI ? 0 : 1) : null,
        turnKey: (st['seq'] as num?)?.toInt() ?? 0,
        turnFrom: left / _turnSeconds,
        turnLeft: Duration(seconds: left),
        slider: _slider,
        onSlide: _myTurn && !_busy ? _slide : null,
        tip: !_myTurn || _drag != null
            ? null
            : myMisses > 0
                ? 'Missed $myMisses/3 turns'
                : _moved
                    ? 'Pull back and let go'
                    : 'Slide to move Striker',
        note: _note,
        overlay: status == 'waiting'
            ? _lobby(g)
            : status == 'cancelled'
                ? _card([const Text('This table was closed.', style: TextStyle(color: Colors.white)), const SizedBox(height: 12), PressButton(label: 'OK', onTap: widget.onClose)])
                : status == 'done' && _anim == null
                    ? _doneCard(g)
                    : null,
        onMenu: _menu,
        onDown: _myTurn && !_busy ? (p) => _down = _seen(p) : null,
        // pull back from anywhere on the board: the further the finger travels, the harder the shot
        onDrag: _myTurn && !_busy ? (p) => setState(() => _drag = Offset(_sx, strikerY(_me)) + (_seen(p) - _down)) : null,
        onRelease: _myTurn && !_busy ? _release : null,
      ),
    );
  }

  String _name(String? id) => id == myId ? 'You' : '${Profiles.get(id)?['username'] ?? 'Player'}';

  /// A card in the middle of the board, sized in screen pixels so buttons stay easy to tap.
  Widget _card(List<Widget> children) => Container(
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 960,
            child: FittedBox(
              child: Container(
                width: 280,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xEE2A0C05), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFFF6A08), width: 2)),
                child: Column(mainAxisSize: MainAxisSize.min, children: children),
              ),
            ),
          ),
        ),
      );

  Widget _lobby(Map<String, dynamic> g) {
    final host = g['host_id'] == myId;
    final bet = (g['bet'] as num?) ?? 0;
    return _card([
      Text(host ? 'Waiting for a player 1/2' : '${Profiles.get(g['host_id'] as String?)?['username'] ?? 'Someone'} wants to play', style: serif(18), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text(bet > 0 ? '1 vs 1 · 🪙 ${_coinsText(bet)} each · winner gets ${_coinsText(carromPot(bet, .05))}' : '1 vs 1 · free to play', style: const TextStyle(color: Colors.white70, fontSize: 12), textAlign: TextAlign.center),
      if (host && bet > 0) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Your stake comes back if nobody joins', style: TextStyle(color: Colors.white54, fontSize: 11))),
      const SizedBox(height: 14),
      host
          ? PressButton(label: 'CLOSE TABLE', color: C.ruby, busy: _busy, onTap: () async {
              await _rpc('carrom_leave', {'p_id': widget.gameId});
              widget.onClose();
            })
          : PressButton(
              label: bet > 0 ? 'JOIN · 🪙 ${_coinsText(bet)}' : 'JOIN',
              busy: _busy,
              onTap: () async {
                if (bet > 0) {
                  if (await gamesGate(context) == null || !mounted) return;
                  final sure = await confirm(context, 'Play for coins?', '${_coinsText(bet)} coins are held until the game ends. Win and you get ${_coinsText(carromPot(bet, .05))}.', yes: 'Play');
                  if (!sure) return;
                }
                await _rpc('carrom_join', {'p_id': widget.gameId});
              },
            ),
    ]);
  }

  Widget _doneCard(Map<String, dynamic> g) {
    final won = g['winner'] == myId;
    final st = (g['state'] as Map?) ?? const {};
    final pot = st['pot'] as num?;
    return _card([
      Avatar(profile: Profiles.get(g['winner'] as String?), size: 72, decor: false),
      const SizedBox(height: 8),
      Text(won ? 'You win! 🏆' : '${_name(g['winner'] as String?)} wins 🏆', style: serif(22), textAlign: TextAlign.center),
      if (pot != null) Text(won ? '+${_coinsText(pot)} coins' : 'Pot ${_coinsText(pot)} coins', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900, fontSize: 16)),
      if (st['why'] == 'time' || st['why'] == 'gone') const Text('The other player ran out of time', style: TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 14),
      PressButton(label: 'BACK TO ROOM', onTap: widget.onClose),
    ]);
  }

  Future<void> _menu() async {
    final g = _g;
    if (g == null) return;
    final bet = (g['bet'] as num?) ?? 0;
    final canLeave = _me >= 0 && g['status'] == 'playing';
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF2A0C05),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (bet > 0) ListTile(title: Text('Pot 🪙 ${_coinsText(carromPot(bet, .05))}', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900))),
          ListTile(leading: const Icon(Icons.help_outline, color: C.gold), title: const Text('How to play'), onTap: () => Navigator.pop(ctx, 'help')),
          ListTile(leading: const Icon(Icons.keyboard_arrow_down, color: C.gold), title: const Text('Hide board'), onTap: () => Navigator.pop(ctx, 'hide')),
          if (canLeave) ListTile(leading: const Icon(Icons.logout, color: C.ruby), title: const Text('Leave game'), onTap: () => Navigator.pop(ctx, 'leave')),
        ]),
      ),
    );
    if (!mounted) return;
    if (pick == 'help') _help();
    if (pick == 'hide') widget.onClose();
    if (pick == 'leave') {
      final sure = await confirm(context, 'Leave the game?', bet > 0 ? 'Leaving a running game counts as a loss — the other player gets the pot.' : 'Leaving a running game counts as a loss.', yes: 'Leave', danger: true);
      if (!sure || !mounted) return;
      await _rpc('carrom_leave', {'p_id': widget.gameId});
      widget.onClose();
    }
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Carrom'),
          content: const SingleChildScrollView(
            child: Text('White shoots first. Slide the bar to place the striker, then put your finger on the board, pull back and let go (the further you pull, the harder the shot).\n\n'
                '• Pocket one of your own coins (or the red queen) and you shoot again.\n'
                '• Pocket the other colour and it counts for them.\n'
                '• Queen: pocket one of your own coins in the same shot or the next one to cover it, or it goes back to the middle.\n'
                '• Your last coin only counts after the queen is covered.\n'
                '• Striker in a pocket is a foul: your turn ends, your coins from that shot come back, plus one more.\n'
                '• First to pocket all 9 of their colour wins.\n\n'
                'Each turn has a time limit. Miss 3 turns in a row and you lose.\n'
                'Playing for coins: both stakes are held until the end; the winner gets both minus a 5% fee. Leaving counts as a loss.'),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}
