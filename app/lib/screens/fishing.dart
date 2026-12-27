import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx;

/// Fishing: tap a fish to fire. Every shot costs the bet; a fish worth xM pays bet × M when caught.
class FishingGame extends StatefulWidget {
  const FishingGame({super.key, required this.minBet});
  final int minBet;
  @override
  State<FishingGame> createState() => _FishingGameState();
}

class _Kind {
  const _Kind(this.id, this.mult, this.size, this.speed, this.weight);
  final String id;
  final int mult;
  final double size; // fraction of screen width
  final double speed; // screen widths per second
  final int weight;
}

const _kinds = [
  _Kind('clown', 2, .14, .16, 30),
  _Kind('puffer', 3, .15, .12, 22),
  _Kind('angel', 5, .16, .13, 18),
  _Kind('turtle', 8, .2, .08, 12),
  _Kind('octopus', 10, .2, .07, 10),
  _Kind('ray', 15, .24, .1, 8),
  _Kind('lion', 20, .2, .1, 6),
  _Kind('shark', 30, .34, .09, 5),
  _Kind('whale', 50, .44, .05, 3),
  _Kind('golden_shark', 100, .36, .1, 2),
  _Kind('dragon', 200, .5, .06, 1),
];

const _fishBets = [10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000];

class _Fish {
  _Fish(this.id, this.kind, this.y, this.dir, this.phase, this.amp);
  final int id;
  final _Kind kind;
  double x = 0;
  final double y; // 0..1 of play height
  final int dir; // 1 = swims right
  final double phase, amp;
  double t = 0;
  bool dying = false;
  double dieT = 0;
  bool caught = false;
}

class _Shot {
  _Shot(this.from, this.to, this.fish);
  final Offset from, to;
  final _Fish fish;
  double t = 0;
}

class _Net {
  _Net(this.pos, this.big);
  final Offset pos;
  final bool big;
  double t = 0;
}

class _Catch {
  _Catch(this.id, this.pos, this.big);
  final int id;
  final Offset pos;
  final bool big;
  double t = 0;
}

class _Float {
  _Float(this.pos, this.text, this.big);
  final Offset pos;
  final String text;
  final bool big;
  double t = 0;
}

class _FishingGameState extends State<FishingGame> with SingleTickerProviderStateMixin {
  final _rnd = math.Random();
  final List<_Fish> _fish = [];
  final List<_Shot> _shots = [];
  final List<_Float> _floats = [];
  final List<_Net> _nets = [];
  final List<_Catch> _catches = [];
  double _recoil = 0;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _clock = 0, _spawnIn = 0;
  int _ids = 0;
  int _betIdx = 3;
  bool _auto = false;
  double _autoIn = 0;
  double _aim = -math.pi / 2;
  Size _size = Size.zero;
  int _today = 0;
  int _inFlight = 0;

  int get _bet => _fishBets[_betIdx];

  @override
  void initState() {
    super.initState();
    _betIdx = math.max(0, _fishBets.indexWhere((b) => b >= widget.minBet));
    for (var i = 0; i < 7; i++) {
      _spawn(scatter: true);
    }
    _ticker = createTicker(_frame)..start();
    App.i.rpc('fish_state').then((r) {
      if (mounted) setState(() => _today = ((r as Map)['today'] as num? ?? 0).toInt());
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  _Kind _pickKind() {
    final tot = _kinds.fold(0, (a, k) => a + k.weight);
    var r = _rnd.nextInt(tot);
    for (final k in _kinds) {
      r -= k.weight;
      if (r < 0) return k;
    }
    return _kinds.first;
  }

  void _spawn({bool scatter = false}) {
    final k = _pickKind();
    final f = _Fish(_ids++, k, .08 + _rnd.nextDouble() * .7, _rnd.nextBool() ? 1 : -1, _rnd.nextDouble() * 6, .02 + _rnd.nextDouble() * .04);
    f.x = scatter ? _rnd.nextDouble() : (f.dir == 1 ? -k.size : 1 + k.size);
    _fish.add(f);
  }

  void _frame(Duration d) {
    final dt = ((d - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = d;
    _clock += dt;
    _spawnIn -= dt;
    if (_spawnIn <= 0 && _fish.length < 14) {
      _spawn();
      _spawnIn = .6 + _rnd.nextDouble() * 1.2;
    }
    for (final f in _fish) {
      f.t += dt;
      if (f.dying) {
        f.dieT += dt;
      } else {
        f.x += f.dir * f.kind.speed * dt;
      }
    }
    _fish.removeWhere((f) => (f.dying && f.dieT > 1.1) || f.x < -f.kind.size * 1.6 || f.x > 1 + f.kind.size * 1.6);
    for (final s in _shots) {
      s.t += dt * 3.2;
    }
    final landed = _shots.where((s) => s.t >= 1).toList();
    _shots.removeWhere((s) => s.t >= 1);
    for (final s in landed) {
      _impact(s);
    }
    for (final fl in _floats) {
      fl.t += dt;
    }
    _floats.removeWhere((f) => f.t > 1.6);
    for (final n in _nets) {
      n.t += dt * 2.2;
    }
    _nets.removeWhere((n) => n.t >= 1);
    for (final c in _catches) {
      c.t += dt;
    }
    _catches.removeWhere((c) => c.t > 2);
    _recoil = math.max(0, _recoil - dt * 6);
    if (_auto) {
      _autoIn -= dt;
      if (_autoIn <= 0) {
        _autoIn = .55;
        final targets = _fish.where((f) => !f.dying && f.x > .05 && f.x < .95).toList();
        if (targets.isNotEmpty) _fireAt(targets[_rnd.nextInt(targets.length)]);
      }
    }
    if (mounted) setState(() {});
  }

  /// fish are sized from the smaller side so they look right on phones, tablets and landscape
  double get _unit => math.min(_size.width, _size.height * .62);

  Offset _pos(_Fish f) {
    final h = _size.height - 150;
    return Offset(f.x * _size.width, (f.y + f.amp * math.sin(f.t * 1.6 + f.phase)) * h + 20);
  }

  Offset get _cannon => Offset(_size.width / 2, _size.height - 96);

  void _tap(Offset p) {
    _Fish? hit;
    var best = double.infinity;
    for (final f in _fish) {
      if (f.dying) continue;
      final c = _pos(f);
      final r = f.kind.size * _unit * .55;
      final d = (c - p).distance;
      if (d < r && d < best) {
        best = d;
        hit = f;
      }
    }
    if (hit != null) _fireAt(hit);
  }

  void _fireAt(_Fish f) {
    if (App.i.coins.value < _bet) {
      setState(() => _auto = false);
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    if (_inFlight > 4) return;
    final to = _pos(f);
    _aim = math.atan2(to.dy - _cannon.dy, to.dx - _cannon.dx);
    _shots.add(_Shot(_cannon + Offset(math.cos(_aim), math.sin(_aim)) * 40, to, f));
    App.i.coins.value -= _bet;
    _recoil = 1;
    Sfx.play('pop', volume: .45);
  }

  Future<void> _impact(_Shot s) async {
    final f = s.fish;
    _nets.add(_Net(s.to, f.kind.mult >= 30));
    if (f.dying) {
      // someone else's shot already caught it: refund instantly, nothing was sent
      App.i.coins.value += _bet;
      return;
    }
    _inFlight++;
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('fish_shoot', {'p_bet': _bet, 'p_fish': f.kind.id}) as Map);
      if (!mounted) return;
      if (r['caught'] == true) {
        final pay = (r['payout'] as num).toInt();
        f.dying = true;
        f.caught = true;
        _floats.add(_Float(_pos(f), '+${compact(pay)}', f.kind.mult >= 30));
        _catches.add(_Catch(_ids++, _pos(f), f.kind.mult >= 20));
        if (f.kind.mult >= 50) unawaited(showBigWin(context, pay, _bet));
        _today += pay;
        Sfx.play(f.kind.mult >= 30 ? 'win' : 'coin');
        Future.delayed(const Duration(milliseconds: 700), () => App.i.coins.value = (r['coins'] as num).toInt());
      } else {
        App.i.coins.value = (r['coins'] as num).toInt();
      }
    } catch (e) {
      App.i.coins.value += _bet;
      if (mounted) toast(context, errText(e), bad: true);
      setState(() => _auto = false);
    } finally {
      _inFlight--;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF02142A),
      body: LayoutBuilder(builder: (context, box) {
        _size = Size(box.maxWidth, box.maxHeight);
        final w = box.maxWidth;
        final unit = _unit;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _tap(d.localPosition),
          // Scaffold gives the body loose constraints; expand so the sea fills the whole screen
          child: Stack(fit: StackFit.expand, children: [
            // sea
            Positioned.fill(child: CustomPaint(painter: _Sea(_clock))),
            // fish
            for (final f in _fish) _fishView(f, unit),
            // shots
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Shots(_shots, _nets, _clock)))),
            // coin bursts from caught fish
            for (final c in _catches)
              Positioned(
                left: c.pos.dx - 140,
                top: c.pos.dy - 140,
                width: 280,
                height: 280,
                child: CoinBurst(key: ValueKey('fc${c.id}'), count: c.big ? 26 : 12, big: c.big),
              ),
            // coin floats
            for (final fl in _floats)
              Positioned(
                left: fl.pos.dx - 80,
                top: fl.pos.dy - 30 - fl.t * 60,
                width: 160,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: (1.6 - fl.t).clamp(0, 1),
                    child: Transform.scale(scale: fl.big ? 1.4 : 1, child: Center(child: CoinText(fl.text, size: 20))),
                  ),
                ),
              ),
            // top bar
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  _glassBtn(Icons.arrow_back, () => Navigator.pop(context)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF4FC3F7))),
                    child: Row(children: [const LiveCoins(size: 15), const SizedBox(width: 10), Text("Today ${compact(_today)}", style: const TextStyle(color: Colors.white70, fontSize: 12))]),
                  ),
                  const Spacer(),
                  _glassBtn(Icons.help_outline, _help),
                ]),
              ),
            ),
            ),
            // cannon deck
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 120,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC021A30), Color(0xFF021226)]),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    const SizedBox(width: 10),
                    _glassBtn(Icons.remove, () => setState(() => _betIdx = math.max(0, _betIdx - 1))),
                    Container(
                      width: 74,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFFD36B))),
                      child: Column(children: [
                        const Text('SHOT', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w800)),
                        FittedBox(child: CoinText(compact(_bet), size: 15)),
                      ]),
                    ),
                    _glassBtn(Icons.add, () => setState(() => _betIdx = math.min(_fishBets.length - 1, _betIdx + 1))),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => setState(() => _auto = !_auto),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(colors: _auto ? const [Color(0xFFFFE08A), Color(0xFFE08A1E)] : const [Color(0xFF1E5A8A), Color(0xFF0A2A4A)]),
                          border: Border.all(color: const Color(0xFF4FC3F7)),
                        ),
                        child: Text(_auto ? 'AUTO ON' : 'AUTO', style: TextStyle(fontWeight: FontWeight.w900, color: _auto ? const Color(0xFF4A2A06) : Colors.white)),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ]),
                ),
              ),
            ),
            // cannon
            Positioned(
              left: w / 2 - 50,
              bottom: 18,
              width: 100,
              height: 100,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: _aim + math.pi / 2,
                  child: Transform.translate(
                    offset: Offset(0, _recoil * 10),
                    child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
                      art('cannon', size: 100),
                      if (_recoil > .3)
                        Positioned(
                          top: -14,
                          child: Opacity(
                            opacity: ((_recoil - .3) / .7).clamp(0, 1),
                            child: Container(width: 34, height: 34, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.white, Color(0xFF7FE8FF), Color(0x007FE8FF)]))),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }

  Widget _fishView(_Fish f, double w) {
    final p = _pos(f);
    final s = f.kind.size * w;
    var o = 1.0, sc = 1.0, rot = math.sin(f.t * 3) * .05;
    if (f.dying) {
      o = (1 - f.dieT).clamp(0, 1);
      sc = 1 + f.dieT * .4;
      rot = f.dieT * 8;
    }
    return Positioned(
      left: p.dx - s / 2,
      top: p.dy - s / 2,
      width: s,
      height: s,
      child: IgnorePointer(
        child: Opacity(
          opacity: o,
          child: Transform.rotate(
            angle: rot,
            child: Transform.scale(
              scaleX: (f.dir == 1 ? 1 : -1) * sc,
              scaleY: sc,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.skewY(f.dying ? 0 : math.sin(f.t * (6 + f.kind.speed * 30) + f.phase) * .07),
                child: Stack(alignment: Alignment.center, children: [
                if (f.kind.mult >= 50)
                  Container(decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: (f.kind.id == 'golden_shark' ? const Color(0xFFFFD36B) : const Color(0xFFFF5A3A)).withValues(alpha: .35), blurRadius: s * .3)])),
                art('fish_${f.kind.id}', size: s),
                if (f.caught) Opacity(opacity: (1 - f.dieT).clamp(0, 1), child: Container(decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: const Color(0xFFFFE08A).withValues(alpha: .7), blurRadius: s * .4)]))),
              ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassBtn(IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black45, border: Border.all(color: const Color(0xFF4FC3F7))),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      );

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Fishing'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tap a fish to fire. Each shot costs your shot amount. If you catch the fish you win shot × the fish value. Bigger fish are worth more but are harder to catch. AUTO fires for you.\n'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in _kinds)
                  Column(mainAxisSize: MainAxisSize.min, children: [art('fish_${k.id}', size: 44), Text('x${k.mult}', style: const TextStyle(fontWeight: FontWeight.w900, color: C.gold))]),
              ]),
              const Text('\nVirtual coins only — no real money.'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

class _Sea extends CustomPainter {
  _Sea(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0A6AA8), Color(0xFF064A82), Color(0xFF032A54), Color(0xFF021426)]).createShader(r));
    // light rays
    for (var i = 0; i < 5; i++) {
      final x = s.width * (.1 + i * .22) + math.sin(t * .3 + i) * 20;
      final p = Path()
        ..moveTo(x - 20, 0)
        ..lineTo(x + 30, 0)
        ..lineTo(x + 120, s.height * .8)
        ..lineTo(x + 30, s.height * .8)
        ..close();
      canvas.drawPath(p, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .12), Colors.transparent]).createShader(r));
    }
    // sand
    final sand = Rect.fromLTWH(0, s.height - 70, s.width, 70);
    canvas.drawRect(sand, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00C9A66B), Color(0xFF8A6A3A)]).createShader(sand));
    // bubbles
    final rnd = math.Random(5);
    for (var i = 0; i < 40; i++) {
      final x = rnd.nextDouble() * s.width + math.sin(t + i) * 6;
      final sp = 20 + rnd.nextDouble() * 50;
      final y = s.height - ((t * sp + rnd.nextDouble() * s.height) % s.height);
      final rr = 1.5 + rnd.nextDouble() * 3.5;
      canvas.drawCircle(Offset(x, y), rr, Paint()..color = Colors.white.withValues(alpha: .25)..style = PaintingStyle.stroke..strokeWidth = 1);
    }
    // seaweed
    for (var i = 0; i < 9; i++) {
      final x = s.width * (i / 8);
      final p = Path()..moveTo(x, s.height);
      for (var k = 1; k <= 6; k++) {
        p.lineTo(x + math.sin(t * 1.2 + i + k * .6) * 8, s.height - k * 18.0 - (i % 3) * 10);
      }
      canvas.drawPath(p, Paint()..color = const Color(0xFF1E8A5A).withValues(alpha: .7)..strokeWidth = 5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_Sea o) => o.t != t;
}

class _Shots extends CustomPainter {
  _Shots(this.shots, this.nets, this.t);
  final List<_Shot> shots;
  final List<_Net> nets;
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    for (final n in nets) {
      final r = (n.big ? 70 : 46) * Curves.easeOutBack.transform(n.t.clamp(0, 1));
      final a = (1 - n.t).clamp(0.0, 1.0);
      final line = Paint()
        ..color = const Color(0xFFBFF4FF).withValues(alpha: a * .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(n.pos, r, Paint()..color = const Color(0xFF7FE8FF).withValues(alpha: a * .18));
      canvas.drawCircle(n.pos, r, line..strokeWidth = 3);
      line.strokeWidth = 1.3;
      for (var i = 0; i < 8; i++) {
        final ang = i * math.pi / 8;
        final d = Offset(math.cos(ang), math.sin(ang)) * r;
        canvas.drawLine(n.pos - d, n.pos + d, line);
      }
      canvas.drawCircle(n.pos, r * .5, line);
    }
    for (final sh in shots) {
      final p = Offset.lerp(sh.from, sh.to, sh.t)!;
      final tail = Offset.lerp(sh.from, sh.to, math.max(0, sh.t - .12))!;
      canvas.drawLine(tail, p, Paint()..shader = LinearGradient(colors: [Colors.transparent, const Color(0xFF7FE8FF)]).createShader(Rect.fromPoints(tail, p))..strokeWidth = 6..strokeCap = StrokeCap.round);
      canvas.drawCircle(p, 9, Paint()..color = const Color(0xFF7FE8FF).withValues(alpha: .4));
      canvas.drawCircle(p, 5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Shots o) => true;
}
