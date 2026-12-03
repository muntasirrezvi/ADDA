import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show PressButton, Sfx;

/// Carrom: 1 vs 1 inside a room, free to play.
/// White (the host) shoots from the bottom line, Black from the top line; each player sees their own line at the bottom.
/// Pocket your own colour to shoot again. Striker in a pocket is a foul: one of your coins goes back to the middle.
/// First to pocket all 9 of their colour wins.

// ---------------------------------------------------------------------- physics (board is 0..1 square)

const double kCoinR = .0225;
const double kStrikerR = .03;
const double kPocketR = .05;
const double kPocketInset = .042;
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

/// Runs one shot. Plain Dart doubles with a fixed step, so every phone gets exactly the same result.
CarromShot simulateCarrom(List<Map<String, dynamic>> coins, int player, double sx, double ang, double pow) {
  final bodies = <_Body>[
    for (final c in coins) _Body((c['i'] as num).toInt(), '${c['c']}', (c['x'] as num).toDouble(), (c['y'] as num).toDouble(), kCoinR, 1),
  ];
  final s = _Body(-1, 's', sx, strikerY(player), kStrikerR, 1.6);
  bodies.add(s);
  final speed = .35 + pow.clamp(0.0, 1.0) * 2.9;
  s.vx = math.cos(ang) * speed;
  s.vy = math.sin(ang) * speed;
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
        final d = math.sqrt(d2);
        final nx = dx / d, ny = dy / d;
        // push apart
        final over = (min - d) / (a.m + b.m);
        a.x -= nx * over * b.m;
        a.y -= ny * over * b.m;
        b.x += nx * over * a.m;
        b.y += ny * over * a.m;
        final rel = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rel >= 0) continue;
        final jj = -(1 + .9) * rel / (1 / a.m + 1 / b.m);
        a.vx -= jj * nx / a.m;
        a.vy -= jj * ny / a.m;
        b.vx += jj * nx / b.m;
        b.vy += jj * ny / b.m;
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

Future<void> startCarrom(BuildContext context, int roomId) async {
  try {
    final g = Map<String, dynamic>.from(await App.i.rpc('carrom_create', {'p_room': roomId}) as Map);
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => CarromScreen(gameId: (g['id'] as num).toInt(), initial: g)));
  } catch (e) {
    if (context.mounted) toast(context, errText(e), bad: true);
  }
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
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CarromScreen(gameId: (g['id'] as num).toInt(), initial: g))),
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
                const Text('Carrom', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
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
    _paintBoard(c, s);
    final u = s.width;
    for (final (dx, dy, col) in const [(.5, .5, 'q'), (.44, .5, 'w'), (.56, .5, 'b'), (.5, .44, 'b'), (.5, .56, 'w')]) {
      _paintCoin(c, Offset(dx * u, dy * u), kCoinR * u * 1.6, col);
    }
  }

  @override
  bool shouldRepaint(_MiniBoard o) => false;
}

// ---------------------------------------------------------------------- the game screen

class CarromScreen extends StatefulWidget {
  const CarromScreen({super.key, required this.gameId, this.initial});
  final int gameId;
  final Map<String, dynamic>? initial;
  @override
  State<CarromScreen> createState() => _CarromScreenState();
}

class _CarromScreenState extends State<CarromScreen> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _g;
  RealtimeChannel? _ch;
  Timer? _clock;
  bool _busy = false;
  bool _celebrated = false;

  // aiming
  double _slider = .5; // striker position on my line, 0..1 from my left
  Offset? _drag; // finger position in board units while pulling back
  // animation of a shot
  late final Ticker _ticker = createTicker(_onTick);
  CarromShot? _anim;
  Duration _animStart = Duration.zero;
  int _frame = 0;
  int _shownSeq = -1; // last shot already animated
  VoidCallback? _afterAnim;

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
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _ticker.dispose();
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

  Future<void> _apply(Map<String, dynamic> row) async {
    if (row.isEmpty) return;
    await Profiles.load([row['host_id'] as String?, row['winner'] as String?, ...List<String>.from(row['players'] as List? ?? const [])]);
    if (!mounted) return;
    final last = ((row['state'] as Map?)?['last']) as Map?;
    final seq = (last?['seq'] as num?)?.toInt() ?? -1;
    void show() {
      if (!mounted) return;
      setState(() => _g = row);
      if (row['status'] == 'done' && !_celebrated) {
        _celebrated = true;
        Sfx.play(row['winner'] == myId ? 'win' : 'lose');
      }
    }

    // someone else's shot: replay it on this phone first, then take the server's board
    if (last != null && seq > _shownSeq && last['by'] != _me) {
      _shownSeq = seq;
      final from = List<Map<String, dynamic>>.from((last['from'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      final shot = simulateCarrom(from, (last['by'] as num).toInt(), (last['sx'] as num).toDouble(), (last['ang'] as num).toDouble(), (last['pow'] as num).toDouble());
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

  void _play(CarromShot shot, List<Map<String, dynamic>> from, VoidCallback done) {
    Sfx.play('pop', volume: .7);
    setState(() {
      _animFrom = from;
      _anim = shot;
      _frame = 0;
      _afterAnim = done;
    });
    _animStart = Duration.zero;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  void _onTick(Duration el) {
    final shot = _anim;
    if (shot == null) return;
    if (_animStart == Duration.zero) _animStart = el;
    final f = ((el - _animStart).inMicroseconds / 16667).floor();
    if (f >= shot.frames.length) {
      _ticker.stop();
      for (var i = 0; i < shot.potted.length; i++) {
        Future.delayed(Duration(milliseconds: 80 * i), () => Sfx.play('coin', volume: .6));
      }
      if (shot.foul) Sfx.play('lose', volume: .5);
      final after = _afterAnim;
      setState(() {
        _anim = null;
        _afterAnim = null;
      });
      after?.call();
      return;
    }
    if (f != _frame) setState(() => _frame = f);
  }

  double get _sx {
    final s = kLineFrom + (kLineTo - kLineFrom) * _slider;
    return _flip ? 1 - s : s;
  }

  Offset _toBoard(Offset local, double size) {
    final p = Offset(local.dx / size, local.dy / size);
    return _flip ? Offset(1 - p.dx, 1 - p.dy) : p;
  }

  Future<void> _shoot(double ang, double pow) async {
    if (!_myTurn || _busy) return;
    final seq = (_st['seq'] as num?)?.toInt() ?? 0;
    final before = _coins;
    final shot = simulateCarrom(before, _me, _sx, ang, pow);
    _shownSeq = seq;
    final done = Completer<void>();
    _play(shot, before, done.complete);
    setState(() => _busy = true);
    Map<String, dynamic>? res;
    String? err;
    try {
      res = Map<String, dynamic>.from(await App.i.rpc('carrom_move', {
        'p_id': widget.gameId,
        'p_move': {'action': 'shot', 'seq': seq, 'sx': _sx, 'ang': ang, 'pow': pow, 'coins': shot.coins, 'potted': shot.potted, 'foul': shot.foul},
      }) as Map);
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
      await _apply(res);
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

  @override
  Widget build(BuildContext context) {
    final g = _g;
    if (g == null) return const Scaffold(body: Center(child: CircularProgressIndicator(color: C.gold)));
    final status = '${g['status']}';
    return Scaffold(
      backgroundColor: const Color(0xFF1C0F07),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Carrom'),
        actions: [IconButton(icon: const Icon(Icons.help_outline), onPressed: _help)],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.2), radius: 1.1, colors: [Color(0xFF5A3418), Color(0xFF1C0F07)])),
        child: SafeArea(
          child: switch (status) {
            'waiting' => _lobby(g),
            'cancelled' => const Center(child: Text('This table was closed.', style: TextStyle(color: C.mute))),
            _ => _table(g),
          },
        ),
      ),
    );
  }

  Widget _lobby(Map<String, dynamic> g) {
    final host = g['host_id'] == myId;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 170, height: 170, child: CustomPaint(painter: _MiniBoard())),
        const SizedBox(height: 18),
        Text(host ? 'Waiting for a player 1/2' : '${Profiles.get(g['host_id'] as String?)?['username'] ?? 'Someone'} wants to play Carrom', style: serif(19), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        const Text('1 vs 1 · free to play', style: TextStyle(color: C.mute)),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 50),
          child: host
              ? PressButton(label: 'CLOSE TABLE', color: C.ruby, busy: _busy, onTap: () async {
                  await _rpc('carrom_leave', {'p_id': widget.gameId});
                  if (mounted) Navigator.pop(context);
                })
              : PressButton(label: 'JOIN', busy: _busy, onTap: () => _rpc('carrom_join', {'p_id': widget.gameId})),
        ),
      ]),
    );
  }

  Widget _table(Map<String, dynamic> g) {
    final st = _st;
    final score = List<num>.from((st['score'] as List?) ?? const [0, 0]);
    final players = _players;
    final done = g['status'] == 'done';
    final updated = DateTime.tryParse('${g['updated_at']}')?.toLocal();
    final idle = updated == null ? 0 : DateTime.now().difference(updated).inSeconds;
    final canSkip = !done && _me >= 0 && _turn != _me && idle > 40 && _anim == null;
    // top of the screen = the opponent (or Black for people watching)
    final top = _flip ? 0 : 1, bottom = _flip ? 1 : 0;
    return Stack(children: [
      Column(children: [
        _playerBar(players, top, score, st),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: AspectRatio(aspectRatio: 1, child: LayoutBuilder(builder: (_, box) => _board(box.maxWidth))),
            ),
          ),
        ),
        _playerBar(players, bottom, score, st),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: _myTurn
              ? Row(children: [
                  const Icon(Icons.swap_horiz, color: C.gold),
                  Expanded(
                    child: Slider(
                      value: _slider,
                      activeColor: C.gold,
                      onChanged: (v) => setState(() => _slider = v),
                    ),
                  ),
                ])
              : const SizedBox(height: 48),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            done
                ? ''
                : _anim != null
                    ? ''
                    : _myTurn
                        ? 'Your turn: move the striker, then pull back and let go to shoot'
                        : _me < 0
                            ? "${_name(players.length > _turn ? players[_turn] : null)}'s turn"
                            : "${_name(players.length > _turn ? players[_turn] : null)} is aiming… (${math.max(0, 40 - idle)}s)",
            textAlign: TextAlign.center,
            style: TextStyle(color: _myTurn ? C.gold : Colors.white70, fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Row(children: [
            if (_me >= 0 && !done)
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () async {
                        final sure = await confirm(context, 'Leave the game?', 'Leaving a running game counts as a loss.', yes: 'Leave', danger: true);
                        if (!sure) return;
                        await _rpc('carrom_leave', {'p_id': widget.gameId});
                        if (mounted) Navigator.pop(context);
                      },
                icon: const Icon(Icons.logout, size: 18, color: C.mute),
                label: const Text('Leave', style: TextStyle(color: C.mute)),
              ),
            const Spacer(),
            if (canSkip)
              TextButton.icon(
                onPressed: _busy ? null : () => _rpc('carrom_move', {'p_id': widget.gameId, 'p_move': {'action': 'timeout'}}),
                icon: const Icon(Icons.timer_off, size: 18, color: C.gold),
                label: const Text('Skip their turn', style: TextStyle(color: C.gold)),
              ),
          ]),
        ),
      ]),
      if (done && _anim == null) Positioned.fill(child: _doneOverlay(g)),
    ]);
  }

  String _name(String? id) => id == myId ? 'You' : '${Profiles.get(id)?['username'] ?? 'Player'}';

  Widget _playerBar(List<String> players, int i, List<num> score, Map<String, dynamic> st) {
    if (i >= players.length) return const SizedBox(height: 56);
    final active = _turn == i && _g?['status'] == 'playing';
    final queen = (st['queen'] as num?)?.toInt() == i;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: active ? [BoxShadow(color: C.gold.withValues(alpha: .9), blurRadius: 14, spreadRadius: 1)] : null),
          child: Avatar(profile: Profiles.get(players[i]), size: 40, decor: false),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(_name(players[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: active ? C.gold : Colors.white))),
        if (queen) const Padding(padding: EdgeInsets.only(right: 6), child: SizedBox(width: 18, height: 18, child: CustomPaint(painter: _CoinIcon('q')))),
        SizedBox(width: 20, height: 20, child: CustomPaint(painter: _CoinIcon(i == 0 ? 'w' : 'b'))),
        const SizedBox(width: 6),
        Text('${score.length > i ? score[i] : 0}/9', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      ]),
    );
  }

  Widget _board(double size) {
    final shot = _anim;
    List<(Offset, String)> pieces;
    Offset? striker;
    if (shot != null) {
      final fr = shot.frames[_frame.clamp(0, shot.frames.length - 1)];
      final ids = _animCoins;
      pieces = [for (var i = 0; i < ids.length && i < fr.length - 1; i++) if (fr[i] != null) (fr[i]!, ids[i])];
      striker = fr.last;
    } else {
      pieces = [for (final c in _coins) (Offset((c['x'] as num).toDouble(), (c['y'] as num).toDouble()), '${c['c']}')];
      striker = _myTurn ? Offset(_sx, strikerY(_me)) : null;
    }
    double? aimAng, aimPow;
    if (_myTurn && _drag != null) {
      final s = Offset(_sx, strikerY(_me));
      final v = s - _drag!;
      aimPow = (v.distance / .32).clamp(0.0, 1.0);
      aimAng = math.atan2(v.dy, v.dx);
    }
    return GestureDetector(
      onPanStart: _myTurn
          ? (d) {
              final p = _toBoard(d.localPosition, size);
              final s = Offset(_sx, strikerY(_me));
              // pull back from near the striker
              if ((p - s).distance < .12) setState(() => _drag = p);
            }
          : null,
      onPanUpdate: _myTurn ? (d) => setState(() => _drag = _drag == null ? null : _toBoard(d.localPosition, size)) : null,
      onPanEnd: _myTurn
          ? (_) {
              final s = Offset(_sx, strikerY(_me));
              final d = _drag;
              setState(() => _drag = null);
              if (d == null) return;
              final v = s - d;
              final pow = (v.distance / .32).clamp(0.0, 1.0);
              if (pow < .06) return;
              _shoot(math.atan2(v.dy, v.dx), pow);
            }
          : null,
      child: Transform.rotate(
        angle: _flip ? math.pi : 0,
        child: CustomPaint(
          size: Size.square(size),
          painter: _BoardPainter(pieces, striker, aimAng, aimPow, _flip),
        ),
      ),
    );
  }

  // colours of the coins in the order the simulation uses them (the board when the shot started)
  List<String> get _animCoins => _animFrom.map((c) => '${c['c']}').toList();
  List<Map<String, dynamic>> _animFrom = const [];

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Carrom'),
          content: const Text('White shoots first. Move the striker along your line with the slider, then put your finger on the striker, pull back and let go — the further you pull, the harder the shot.\n\n'
              '• Pocket one of your own coins (or the red queen) and you shoot again.\n'
              '• Pocket the other colour and it counts for them.\n'
              '• Striker in a pocket is a foul: your turn ends and one of your coins goes back to the middle.\n'
              '• First to pocket all 9 of their colour wins.\n\n'
              'If the other player does not shoot for 40 seconds you can skip their turn.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );

  Widget _doneOverlay(Map<String, dynamic> g) {
    final won = g['winner'] == myId;
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Avatar(profile: Profiles.get(g['winner'] as String?), size: 80, decor: false),
        const SizedBox(height: 10),
        Text(won ? 'You win! 🏆' : '${_name(g['winner'] as String?)} wins 🏆', style: serif(26)),
        const SizedBox(height: 18),
        PressButton(label: 'BACK TO ROOM', onTap: () => Navigator.pop(context)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------- drawing

void _paintBoard(Canvas c, Size s) {
  final u = s.width;
  final outer = Offset.zero & s;
  // dark wood frame
  c.drawRRect(RRect.fromRectAndRadius(outer, Radius.circular(u * .04)), Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A1A08), Color(0xFF6B3514), Color(0xFF2A1206)]).createShader(outer));
  // play surface: light maple with grain
  final inner = outer.deflate(u * .045);
  final scale = inner.width;
  c.save();
  c.translate(inner.left, inner.top);
  final surf = Offset.zero & Size.square(scale);
  c.drawRect(surf, Paint()..shader = const RadialGradient(center: Alignment(-.2, -.3), radius: 1.1, colors: [Color(0xFFF6DDA8), Color(0xFFE2B978), Color(0xFFCB9A55)]).createShader(surf));
  final grain = Paint()
    ..color = const Color(0x18A0682A)
    ..strokeWidth = 1;
  final r = math.Random(4);
  for (var i = 0; i < 40; i++) {
    final y = r.nextDouble() * scale;
    final path = Path()..moveTo(0, y);
    for (var x = 0.0; x <= scale; x += scale / 8) {
      path.lineTo(x, y + math.sin(x / scale * 6 + i) * scale * .006);
    }
    c.drawPath(path, grain..style = PaintingStyle.stroke);
  }
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..color = const Color(0xFF2A1408)
    ..strokeWidth = math.max(1, scale * .004);
  final red = Paint()..color = const Color(0xFFB01818);
  // base lines on all four sides (double lines with red circles at the ends)
  for (var k = 0; k < 4; k++) {
    c.save();
    c.translate(scale / 2, scale / 2);
    c.rotate(k * math.pi / 2);
    c.translate(-scale / 2, -scale / 2);
    final y1 = scale * (kBaseline - .025), y2 = scale * (kBaseline + .025);
    c.drawLine(Offset(scale * kLineFrom, y1), Offset(scale * kLineTo, y1), line);
    c.drawLine(Offset(scale * kLineFrom, y2), Offset(scale * kLineTo, y2), line);
    for (final x in [kLineFrom, kLineTo]) {
      c.drawCircle(Offset(scale * x, scale * kBaseline), scale * .025, red);
      c.drawCircle(Offset(scale * x, scale * kBaseline), scale * .025, line);
    }
    // corner arrow towards the pocket
    c.drawLine(Offset(scale * .3, scale * .7), Offset(scale * .13, scale * .87), line);
    c.restore();
  }
  // centre circles and star
  final cc = Offset(scale / 2, scale / 2);
  c.drawCircle(cc, scale * .15, line);
  c.drawCircle(cc, scale * .055, line);
  final star = Path();
  for (var i = 0; i < 16; i++) {
    final a = i * math.pi / 8;
    final rr = i.isEven ? scale * .14 : scale * .06;
    final p = cc + Offset(math.cos(a) * rr, math.sin(a) * rr);
    i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
  }
  star.close();
  c.drawPath(star, Paint()..color = const Color(0x33B01818));
  c.drawPath(star, line);
  // pockets
  for (final p in _pockets) {
    final o = Offset(p.dx * scale, p.dy * scale);
    c.drawCircle(o, kPocketR * scale * 1.05, Paint()..shader = RadialGradient(colors: const [Color(0xFF000000), Color(0xFF1A0E06), Color(0xFF3A2410)], stops: const [.6, .9, 1]).createShader(Rect.fromCircle(center: o, radius: kPocketR * scale * 1.05)));
  }
  c.restore();
  // inner shadow of the frame
  c.drawRect(inner, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = u * .01
    ..color = Colors.black.withValues(alpha: .35)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
}

void _paintCoin(Canvas c, Offset o, double r, String kind) {
  final (List<Color> cols, Color ring) = switch (kind) {
    'w' => (const [Color(0xFFFFFDF2), Color(0xFFF0E2C0), Color(0xFFC9B48A)], const Color(0xFFB09A6E)),
    'b' => (const [Color(0xFF5A4A40), Color(0xFF2A1E18), Color(0xFF0E0806)], const Color(0xFF6A5A4A)),
    'q' => (const [Color(0xFFFF7A7A), Color(0xFFD01A2A), Color(0xFF7A0A12)], const Color(0xFFFFB0B0)),
    _ => (const [Color(0xFFEAF6FF), Color(0xFF9FC8F0), Color(0xFF3A6AA0)], const Color(0xFFFFFFFF)), // striker
  };
  c.drawCircle(o + Offset(r * .12, r * .18), r, Paint()
    ..color = Colors.black.withValues(alpha: .35)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .25));
  c.drawCircle(o, r, Paint()..shader = RadialGradient(center: const Alignment(-.35, -.4), radius: 1.1, colors: cols).createShader(Rect.fromCircle(center: o, radius: r)));
  c.drawCircle(o, r * .68, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * .1
    ..color = ring.withValues(alpha: .8));
  c.drawCircle(o, r * .32, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * .08
    ..color = ring.withValues(alpha: .6));
  c.drawCircle(o + Offset(-r * .35, -r * .38), r * .22, Paint()..color = Colors.white.withValues(alpha: kind == 'b' ? .18 : .45));
}

class _CoinIcon extends CustomPainter {
  const _CoinIcon(this.kind);
  final String kind;
  @override
  void paint(Canvas c, Size s) => _paintCoin(c, s.center(Offset.zero), s.width / 2 * .9, kind);
  @override
  bool shouldRepaint(_CoinIcon o) => o.kind != kind;
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.pieces, this.striker, this.aimAng, this.aimPow, this.flip);
  final List<(Offset, String)> pieces;
  final Offset? striker;
  final double? aimAng, aimPow;
  final bool flip;

  @override
  void paint(Canvas c, Size s) {
    _paintBoard(c, s);
    final inset = s.width * .045;
    final scale = s.width - inset * 2;
    Offset at(Offset p) => Offset(inset + p.dx * scale, inset + p.dy * scale);
    for (final (p, k) in pieces) {
      _paintCoin(c, at(p), kCoinR * scale, k);
    }
    if (striker != null) {
      final o = at(striker!);
      if (aimAng != null && aimPow != null) {
        // aim line forwards, power shown by its length and colour
        final dir = Offset(math.cos(aimAng!), math.sin(aimAng!));
        final len = scale * (.15 + .55 * aimPow!);
        final col = Color.lerp(const Color(0xFF7CF5B5), const Color(0xFFFF4A3A), aimPow!)!;
        for (var d = kStrikerR * scale * 1.3; d < len; d += scale * .03) {
          c.drawCircle(o + dir * d, scale * .006, Paint()..color = col.withValues(alpha: 1 - d / len * .6));
        }
        c.drawCircle(o, kStrikerR * scale * (1.4 + aimPow! * .6), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = col);
      }
      _paintCoin(c, o, kStrikerR * scale, 's');
    }
  }

  @override
  bool shouldRepaint(_BoardPainter o) => true;
}
