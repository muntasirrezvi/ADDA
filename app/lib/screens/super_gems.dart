import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_fx.dart';
import 'casino_kit.dart';
import 'games_kit.dart' show art, Sfx, GameHudBar;

/// Super Gems: 3x3 jewel slot with a win-multiplier reel, 5 lines, turbo and auto spin.
class SuperGems extends StatefulWidget {
  const SuperGems({super.key, required this.minBet});
  final int minBet;
  @override
  State<SuperGems> createState() => _SuperGemsState();
}

const _symArt = {'J': 'slot_J', 'Q': 'slot_Q', 'K': 'slot_K', 'A': 'slot_A', 'G': 'slot_green', 'B': 'slot_blue', 'R': 'slot_red', 'W': 'slot_wild'};
const _mults = [1, 2, 3, 5, 10, 15];
const _lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 4, 8], [6, 4, 2]];
const _gemBets = [10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000, 20000000, 50000000, 100000000, 200000000];

class _SuperGemsState extends State<SuperGems> with TickerProviderStateMixin {
  final _rnd = math.Random();
  List<String> _grid = ['A', 'R', 'J', 'Q', 'B', 'K', 'J', 'G', 'A'];
  final List<bool> _spinning = [false, false, false, false];
  int _mult = 1;
  int _betIdx = 3;
  bool _busy = false, _turbo = false, _auto = false;
  int _win = 0, _winKey = 0;
  List<Map> _wonLines = [];
  Map<String, dynamic>? _chests;
  int _today = 0;
  Timer? _blur;
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), animationBehavior: AnimationBehavior.preserve);

  int get _bet => _gemBets[_betIdx];

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    _betIdx = _gemBets.indexWhere((b) => b >= widget.minBet).clamp(0, _gemBets.length - 1);
    if (_gemBets[_betIdx] < 100000 && _gemBets.length > 3) _betIdx = math.max(_betIdx, 3);
    App.i.rpc('game_chests_info', {'p_game': 'supergems'}).then((r) {
      if (mounted) setState(() => _chests = Map<String, dynamic>.from(r as Map));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _blur?.cancel();
    _flash.dispose();
    super.dispose();
  }

  Future<void> _spin() async {
    if (_busy) return;
    if (App.i.coins.value < _bet) {
      setState(() => _auto = false);
      return toast(context, 'Not enough coins', bad: true);
    }
    setState(() {
      _busy = true;
      _win = 0;
      _wonLines = [];
      for (var i = 0; i < 4; i++) {
        _spinning[i] = true;
      }
    });
    Sfx.play('whoosh', volume: .5);
    App.i.coins.value -= _bet;
    _blur = Timer.periodic(const Duration(milliseconds: 70), (_) {
      if (!mounted) return;
      setState(() {
        for (var c = 0; c < 3; c++) {
          if (_spinning[c]) {
            for (var r = 0; r < 3; r++) {
              _grid[r * 3 + c] = _symArt.keys.elementAt(_rnd.nextInt(8));
            }
          }
        }
        if (_spinning[3]) _mult = _mults[_rnd.nextInt(6)];
      });
    });
    Map<String, dynamic>? res;
    try {
      res = Map<String, dynamic>.from(await App.i.rpc('slot_gems_spin', {'p_bet': _bet}) as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    final gap = _turbo ? 120 : 380;
    await Future.delayed(Duration(milliseconds: _turbo ? 200 : 650));
    if (res == null) {
      _blur?.cancel();
      App.i.coins.value += _bet;
      if (mounted) setState(() {
        _busy = false;
        _auto = false;
        for (var i = 0; i < 4; i++) {
          _spinning[i] = false;
        }
      });
      return;
    }
    final g = [for (final x in res['grid'] as List) '$x'];
    for (var c = 0; c < 4; c++) {
      if (!mounted) return;
      setState(() {
        _spinning[c] = false;
        if (c < 3) {
          for (var r = 0; r < 3; r++) {
            _grid[r * 3 + c] = g[r * 3 + c];
          }
        } else {
          _mult = (res!['mult'] as num).toInt();
        }
      });
      Sfx.play('tick', volume: .6);
      await Future.delayed(Duration(milliseconds: gap));
    }
    _blur?.cancel();
    final payout = (res['payout'] as num).toInt();
    if (!mounted) return;
    setState(() {
      _wonLines = List<Map>.from(res!['lines'] as List);
      _win = payout;
      _chests = Map<String, dynamic>.from(res['chests'] as Map);
      _today = (res['today'] as num? ?? 0).toInt();
      _busy = false;
    });
    if (payout > 0) {
      _flash.repeat(reverse: true);
      setState(() => _winKey++);
      Sfx.play(payout >= _bet * 10 ? 'win' : 'coin');
      coinsAfterReveal((res['coins'] as num).toInt(), delayMs: 600);
      if (payout >= _bet * 10 && mounted) await showBigWin(context, payout, _bet);
      await Future.delayed(Duration(milliseconds: _turbo ? 700 : 1500));
      if (!mounted) return;
      _flash.stop();
      _flash.value = 0;
    } else {
      App.i.coins.value = (res['coins'] as num).toInt();
    }
    if (_auto && mounted) {
      await Future.delayed(Duration(milliseconds: _turbo ? 150 : 450));
      if (_auto && mounted) unawaited(_spin());
    }
  }

  bool _cellWon(int i) => _wonLines.any((l) => _lines[(l['line'] as num).toInt()].contains(i));

  @override
  Widget build(BuildContext context) {
    const w = 400.0;
    return Scaffold(
      backgroundColor: const Color(0xFF1E120A),
      body: DesignStage(
        width: 400,
        height: 820,
        background: Stack(children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE7B46A), Color(0xFF8A5A2A), Color(0xFF3A2312), Color(0xFF1E120A)], stops: [0, .18, .45, 1]),
            ),
          ),
          const Positioned(left: 0, right: 0, top: -120, height: 420, child: Rays(color: Color(0xFFFFE9A8), opacity: .28)),
          const Positioned.fill(child: Sparkles(count: 30)),
        ]),
        child: Stack(children: [
          Column(children: [
            // top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Row(children: [
                _stoneBtn(Icons.logout, () => Navigator.pop(context)),
                const Spacer(),
                const LiveCoins(size: 17),
                const Spacer(),
                _stoneBtn(Icons.help_outline, _help),
              ]),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Align(alignment: Alignment.center, child: GameHudBar(game: 'supergems', maxText: 230))),
            // temple header
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: const GoldTitle('SUPER GEMS', size: 36),
            ),
            // machine
            Stack(children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: const LinearGradient(colors: [Color(0xFF7A5A34), Color(0xFF4A3218)]),
                border: Border.all(color: const Color(0xFF2A1A0A), width: 3),
                boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 14, offset: Offset(0, 6))],
              ),
              child: SizedBox(
                height: w * .70,
                child: Stack(children: [
                Row(children: [
                  // line markers
                  Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (final n in const [4, 1, 3]) _lineTag(n)]),
                  Expanded(
                    flex: 3,
                    child: Row(children: [
                      for (var c = 0; c < 3; c++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: c == 1 ? const Color(0xFF6A4A1A) : const Color(0xFF8C7A62),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF3A2812), width: 2),
                            ),
                            child: ReelColumn(
                              rows: 3,
                              spinning: _spinning[c],
                              cell: (r) => _cell(r * 3 + c, c == 1),
                              randomCell: (seed) => Padding(padding: const EdgeInsets.all(8), child: art(_symArt.values.elementAt((seed * 5 + c * 3) % 8), fit: BoxFit.contain)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  // multiplier reel
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(left: 4),
                      decoration: BoxDecoration(color: const Color(0xFF4A1810), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF2A0A06), width: 2)),
                      child: Column(children: [
                        const Padding(padding: EdgeInsets.only(top: 4), child: Text('WIN\nMULTIPLIER', textAlign: TextAlign.center, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFFFFD36B), height: 1))),
                        for (final m in _spinning[3] ? [_mults[(_mults.indexOf(_mult) + 1) % 6], _mult, _mults[(_mults.indexOf(_mult) + 5) % 6]] : _multWindow())
                          Expanded(child: _multCoin(m, !_spinning[3] && m == _mult)),
                      ]),
                    ),
                  ),
                ]),
                // winning lines
                if (_win > 0 && _wonLines.isNotEmpty)
                  Positioned.fill(
                    left: 16,
                    right: (w - 56) / 4,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _flash,
                        builder: (_, __) => CustomPaint(painter: _LinePainter([for (final l in _wonLines) (l['line'] as num).toInt()], _flash.value)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            Positioned.fill(left: 8, right: 8, child: Marquee(fast: _busy || _win > 0, radius: 10, spacing: 20)),
            ]),
            // GOOD LUCK / WIN
            Container(
              margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF3A2312), Color(0xFF5A3A1A), Color(0xFF3A2312)]),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF8A6A3A), width: 2),
              ),
              child: _win > 0
                  ? AnimatedBuilder(
                      animation: _flash,
                      builder: (_, __) => Transform.scale(
                        scale: 1 + _flash.value * .08,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_win >= _bet * 20 ? 'MEGA WIN  ' : _win >= _bet * 8 ? 'BIG WIN  ' : 'WIN  ', style: _gold(24)),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: _win.toDouble()),
                            duration: const Duration(milliseconds: 900),
                            builder: (_, v, __) => Text(grouped(v.round()), style: _gold(28)),
                          ),
                        ]),
                      ),
                    )
                  : Text(_busy ? 'GOOD LUCK' : 'GOOD LUCK', style: _gold(30)),
            ),
            const Spacer(),
            // controls: turbo | spin | auto, then the bet selector on its own row so nothing overlaps
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(child: _woodBtn('TURBO', Icons.flash_on, _turbo, () => setState(() => _turbo = !_turbo))),
                const SizedBox(width: 14),
                Pulse(
                  on: !_busy,
                  radius: 96,
                  child: GestureDetector(
                    onTap: _busy ? null : _spin,
                    child: AnimatedRotation(
                      turns: _busy ? 2 : 0,
                      duration: const Duration(milliseconds: 900),
                      child: Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(colors: [Color(0xFFFFE08A), Color(0xFFE08A1E), Color(0xFF8A4A0A)]),
                          border: Border.all(color: const Color(0xFF5A3A12), width: 5),
                          boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 4))],
                        ),
                        child: const Icon(Icons.autorenew, size: 58, color: Color(0xFFC0300A)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _woodBtn(_auto ? 'STOP' : 'AUTO', Icons.loop, _auto, () {
                    setState(() => _auto = !_auto);
                    if (_auto && !_busy) _spin();
                  }),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _stoneBtn(Icons.remove, _busy ? null : () => setState(() => _betIdx = math.max(0, _betIdx - 1)), red: true),
              Container(
                width: 120,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 6),
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: const Color(0xFF2A1A0A), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF8A6A3A))),
                child: Column(children: [
                  const Text('BET', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w800)),
                  FittedBox(child: Text(compact(_bet), style: _gold(20))),
                ]),
              ),
              _stoneBtn(Icons.add, _busy ? null : () => setState(() => _betIdx = math.min(_gemBets.length - 1, _betIdx + 1)), red: true),
            ]),
            const SizedBox(height: 4),
            Text("Today's win ${compact(_today)}", style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: ChestBar(state: _chests, onClaim: (lv) async {
              final r = await claimChest(context, 'supergems', lv);
              if (r != null && mounted) setState(() => _chests = r);
            })),
          ]),
          if (_winKey > 0 && _win > 0) Positioned.fill(child: CoinBurst(key: ValueKey('gw$_winKey'), count: _win >= _bet * 5 ? 40 : 22, origin: const Alignment(-.1, -.25))),
        ]),
      ),
    );
  }

  List<int> _multWindow() {
    final i = _mults.indexOf(_mult);
    return [_mults[(i + 1) % 6], _mult, _mults[(i + 5) % 6]];
  }

  Widget _cell(int i, bool gold) {
    final sym = _grid[i];
    final won = _win > 0 && _cellWon(i);
    final spinning = _spinning[i % 3];
    return AnimatedBuilder(
      animation: _flash,
      builder: (_, child) => Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          gradient: gold
              ? const LinearGradient(colors: [Color(0xFFF2B83A), Color(0xFFC98A1E)], begin: Alignment.topLeft, end: Alignment.bottomRight)
              : const LinearGradient(colors: [Color(0xFF9C8A70), Color(0xFF7A6A52)]),
          border: Border.all(color: won ? Color.lerp(const Color(0xFFFFE08A), Colors.white, _flash.value)! : const Color(0x553A2812), width: won ? 3 : 1),
          boxShadow: won ? [BoxShadow(color: const Color(0xFFFFD36B).withValues(alpha: .6 * _flash.value + .2), blurRadius: 12)] : null,
        ),
        child: child,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedSlide(
          offset: spinning ? Offset(0, (_rnd.nextDouble() - .5) * .3) : Offset.zero,
          duration: const Duration(milliseconds: 70),
          child: Opacity(opacity: spinning ? .75 : 1, child: art(_symArt[sym]!, fit: BoxFit.contain)),
        ),
      ),
    );
  }

  Widget _multCoin(int m, bool active) => Container(
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: m >= 10 ? [const Color(0xFFFF6A5A), const Color(0xFF8A0A18)] : m >= 3 ? [const Color(0xFF6A9AFF), const Color(0xFF1A3A9A)] : [const Color(0xFF9AB8D8), const Color(0xFF4A6A8A)]),
          border: Border.all(color: active ? const Color(0xFFFFE08A) : const Color(0xFFC98A1E), width: active ? 3 : 2),
          boxShadow: active ? const [BoxShadow(color: Color(0xAAFFD36B), blurRadius: 12)] : null,
        ),
        alignment: Alignment.center,
        child: FittedBox(child: Padding(padding: const EdgeInsets.all(6), child: Text('${m}x', style: _gold(20)))),
      );

  Widget _lineTag(int n) => Container(
        width: 16,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFF3A2812), borderRadius: BorderRadius.circular(3), border: Border.all(color: const Color(0xFFC98A1E))),
        child: Text('$n', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFFFFD36B))),
      );

  TextStyle _gold(double size) => TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        foreground: Paint()
          ..shader = const LinearGradient(colors: [Color(0xFFFFF1B8), Color(0xFFF2A02A), Color(0xFFC0420A)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
              .createShader(Rect.fromLTWH(0, 0, size * 6, size * 1.2)),
        shadows: const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2))],
      );

  Widget _stoneBtn(IconData icon, VoidCallback? onTap, {bool red = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(colors: red ? const [Color(0xFFC0503A), Color(0xFF7A2012)] : const [Color(0xFF9A6A3A), Color(0xFF5A3A18)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            border: Border.all(color: const Color(0xFFE9B949), width: 2),
          ),
          child: Icon(icon, color: onTap == null ? Colors.white38 : Colors.white),
        ),
      );

  Widget _woodBtn(String label, IconData icon, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(colors: on ? const [Color(0xFFF2B83A), Color(0xFFC0620A)] : const [Color(0xFF9A6A3A), Color(0xFF5A3A18)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            border: Border.all(color: const Color(0xFF3A2312), width: 2),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ]),
        ),
      );

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Super Gems'),
          content: const SingleChildScrollView(
            child: Text('3 reels, 5 lines (3 rows + 2 diagonals). Three matching symbols on a line win; WILD replaces any symbol.\n\n'
                'Pays per line (× bet/5): J 4 · Q 7 · K 11 · A 17 · Green 32 · Blue 55 · Red 110 · WILD 250.\n\n'
                'The win multiplier reel multiplies the whole spin: 1x, 2x, 3x, 5x, 10x or 15x.\n\nVirtual coins only — no real money.'),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
}

/// Glowing paths over the 3x3 grid for each winning line.
class _LinePainter extends CustomPainter {
  _LinePainter(this.lines, this.t);
  final List<int> lines;
  final double t;
  static const _colors = [Color(0xFFFF5A5A), Color(0xFFFFD36B), Color(0xFF5AD0FF), Color(0xFF7CF5B5), Color(0xFFE07CFF)];
  @override
  void paint(Canvas canvas, Size s) {
    final cw = s.width / 3, ch = s.height / 3;
    Offset at(int i) => Offset(cw * (i % 3) + cw / 2, ch * (i ~/ 3) + ch / 2);
    for (final l in lines) {
      final cells = _lines[l];
      final path = Path()..moveTo(at(cells[0]).dx - cw * .45, at(cells[0]).dy);
      for (final c in cells) {
        path.lineTo(at(c).dx, at(c).dy);
      }
      path.lineTo(at(cells[2]).dx + cw * .45, at(cells[2]).dy);
      final col = _colors[l % 5];
      canvas.drawPath(path, Paint()..color = col.withValues(alpha: .35 + .3 * t)..style = PaintingStyle.stroke..strokeWidth = 10..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawPath(path, Paint()..color = Color.lerp(col, Colors.white, .4 * t)!..style = PaintingStyle.stroke..strokeWidth = 3.5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.t != t || o.lines != lines;
}
