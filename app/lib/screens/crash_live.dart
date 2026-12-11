import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart';

/// Rocket: live crash rounds for everyone. Bet in the 7 s window, the rocket takes off and the
/// multiplier climbs. Cash out before it explodes. Coins only.
class CrashLive extends StatefulWidget {
  const CrashLive({super.key, this.minBet = 1000});
  final int minBet;
  @override
  State<CrashLive> createState() => _CrashLiveState();
}

class _CrashLiveState extends State<CrashLive> {
  Map<String, dynamic>? _s;
  int _offset = 0;
  int _amount = 10000;
  bool _autoOn = false;
  double _auto = 2.0;
  bool _busy = false;
  bool _loading = false;
  int? _boomRound;
  Map<String, dynamic>? _podium;
  Timer? _frame;
  Timer? _poll;

  int get _now => DateTime.now().millisecondsSinceEpoch + _offset;
  String get _phase => '${_s?['phase'] ?? 'bet'}';
  double get _k => (_s?['k'] as num? ?? .09).toDouble();
  double get _t => math.max(0, (_now - ((_s?['fly_ms'] as num?) ?? _now).toInt()) / 1000);
  double get _mult => _phase == 'crashed' ? (_s?['crash'] as num? ?? 1).toDouble() : (_phase == 'fly' ? (math.exp(_k * _t) * 100).floor() / 100 : 1.0);
  Map? get _me => _s?['me'] as Map?;

  @override
  void initState() {
    super.initState();
    App.i.holdCoins(true);
    _amount = math.max(widget.minBet, 10000);
    _load();
    _loadPodium();
    _frame = Timer.periodic(const Duration(milliseconds: 50), (_) => _onFrame());
    _poll = Timer.periodic(const Duration(milliseconds: 900), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    App.i.holdCoins(false);
    _frame?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_loading) return;
    _loading = true;
    try {
      final s = Map<String, dynamic>.from(await App.i.rpc('crash_state') as Map);
      if (!mounted) return;
      _offset = (s['now_ms'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
      final c = s['coins'] as num?;
      if (c != null && !_busy) App.i.coins.value = c.toInt();
      if (s['phase'] == 'crashed' && _boomRound != s['round']) {
        _boomRound = (s['round'] as num).toInt();
        final me = s['me'] as Map?;
        if (me != null && me['cashed'] == null) Sfx.play('boom');
        if (me != null && me['cashed'] != null && (me['auto'] != null)) Sfx.play('coin');
        _loadPodium();
      }
      setState(() => _s = s);
    } catch (e) {
      if (!quiet && mounted) toast(context, errText(e), bad: true);
    } finally {
      _loading = false;
    }
  }

  void _onFrame() {
    if (_s == null) return;
    if (_phase == 'fly') {
      final me = _me;
      // auto cash out is done by the server; show it the moment the multiplier passes the target
      if (me != null && me['cashed'] == null && me['auto'] != null && _mult >= (me['auto'] as num).toDouble()) {
        Sfx.play('coin');
        setState(() => _s = {..._s!, 'me': {...me, 'cashed': me['auto'], 'win': ((me['amount'] as num) * (me['auto'] as num)).floor()}});
        return;
      }
    }
    setState(() {});
  }

  Future<void> _bet() async {
    if (_busy) return;
    if (App.i.coins.value < _amount) {
      toast(context, 'Not enough coins', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('crash_bet', {'p_amount': _amount, 'p_auto': _autoOn ? _auto : null}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('pop');
      await _load(quiet: true);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cashout() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('crash_cashout') as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('win');
      Future.delayed(const Duration(milliseconds: 200), () => Sfx.play('coin'));
      if (mounted) {
        setState(() => _s = {...?_s, 'me': {...?_me, 'cashed': r['cashed'], 'win': r['win']}, 'chests': r['chests']});
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
      _load(quiet: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loadPodium() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('crash_podium') as Map);
      if (mounted) setState(() => _podium = r);
    } catch (_) {}
  }

  /// my last 30 rockets
  Future<void> _records() async {
    List<Map<String, dynamic>>? rows;
    try {
      rows = (await App.i.rpc('crash_my_records') as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
      return;
    }
    if (!mounted) return;
    final list = rows;
    final won = list.fold<num>(0, (a, r) => a + ((r['win'] as num?) ?? 0));
    final spent = list.fold<num>(0, (a, r) => a + ((r['amount'] as num?) ?? 0));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141019),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * .7,
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('My records', style: serif(20))),
            Text('Last ${list.length} rounds · bet ${compact(spent)} · won ${compact(won)}', style: const TextStyle(color: C.mute, fontSize: 12)),
            const Divider(color: Colors.white10),
            Expanded(
              child: list.isEmpty
                  ? const EmptyState('No rockets yet — place a bet!', icon: Icons.rocket_launch)
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                      itemBuilder: (_, i) {
                        final r = list[i];
                        final cashed = r['cashed'] as num?;
                        final win = (r['win'] as num?) ?? 0;
                        final crash = r['crash'] as num?;
                        return ListTile(
                          dense: true,
                          leading: Icon(win > 0 ? Icons.check_circle : Icons.cancel, color: win > 0 ? C.emerald : const Color(0xFFFF5252)),
                          title: Text('Round ${r['round']} · bet ${compact(r['amount'] as num? ?? 0)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            '${cashed != null ? 'Cashed at ${cashed.toStringAsFixed(2)}x' : 'Did not cash out'}${crash != null ? ' · flew away at ${crash.toStringAsFixed(2)}x' : ''}',
                            style: const TextStyle(color: C.mute, fontSize: 12),
                          ),
                          trailing: Text(win > 0 ? '+${compact(win)}' : '-${compact(r['amount'] as num? ?? 0)}',
                              style: TextStyle(color: win > 0 ? C.emerald : const Color(0xFFFF8A80), fontWeight: FontWeight.w900)),
                        );
                      },
                    ),
            ),
          ]),
        ),
      ),
    );
  }

  /// Top 3 winners of the last round, on a little podium.
  Widget _podiumCard() {
    final top = (_podium?['top'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    Widget place(int i, double h) {
      if (i >= top.length) return const Expanded(child: SizedBox());
      final p = top[i];
      const medals = ['🥇', '🥈', '🥉'];
      const colors = [Color(0xFFFFC83D), Color(0xFFCFD8DC), Color(0xFFD7894A)];
      return Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text(medals[i], style: const TextStyle(fontSize: 18)),
          Avatar(profile: p, size: i == 0 ? 50 : 40),
          const SizedBox(height: 3),
          Text('${p['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          Text('${((p['cashed'] as num?) ?? 0).toStringAsFixed(2)}x', style: const TextStyle(color: C.mute, fontSize: 11)),
          const SizedBox(height: 3),
          Container(
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
              gradient: LinearGradient(colors: [colors[i], colors[i].withValues(alpha: .35)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            ),
            child: Text('+${compact(p['win'] as num? ?? 0)}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12)),
          ),
        ]),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10)),
      child: Column(children: [
        Row(children: [
          const SizedBox(width: 6),
          Text('Last round top 3', style: serif(15)),
          const Spacer(),
          if (_podium?['crash'] != null) Text('flew at ${((_podium!['crash'] as num)).toStringAsFixed(2)}x', style: const TextStyle(color: C.mute, fontSize: 12)),
          const SizedBox(width: 6),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 150,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [place(1, 34), place(0, 50), place(2, 24)]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0820),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Rocket'),
        actions: [
          IconButton(tooltip: 'Leaderboard', icon: const Icon(Icons.emoji_events, color: C.gold), onPressed: () => showGameTop30(context, 'crash')),
          IconButton(tooltip: 'My records', icon: const Icon(Icons.receipt_long), onPressed: _records),
          IconButton(icon: const Icon(Icons.help_outline), onPressed: _help),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: const Center(child: LiveCoins()),
          ),
        ],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Align(alignment: Alignment.centerLeft, child: GameHudBar(game: 'crash', maxText: 230))),
              _historyRow(),
              const SizedBox(height: 8),
              _sky(),
              const SizedBox(height: 10),
              _betPanel(),
              const SizedBox(height: 10),
              ChestBar(state: s['chests'] as Map<String, dynamic>?, onClaim: (lv) async {
                final r = await claimChest(context, 'crash', lv);
                if (r != null && mounted) setState(() => _s = {...?_s, 'chests': r});
              }),
              const SizedBox(height: 10),
              _podiumCard(),
              if ((_podium?['top'] as List? ?? const []).isNotEmpty) const SizedBox(height: 10),
              _players(),
            ]),
    );
  }

  Color _cpColor(num v) => v >= 10 ? const Color(0xFFE040FB) : (v >= 2 ? const Color(0xFF7C4DFF) : const Color(0xFF29B6F6));

  Widget _historyRow() {
    final h = (_s?['history'] as List? ?? const []);
    return SizedBox(
      height: 30,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final v in h)
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(15)),
            child: Text('${(v as num).toStringAsFixed(2)}x', style: TextStyle(color: _cpColor(v), fontWeight: FontWeight.w900)),
          ),
      ]),
    );
  }

  Widget _sky() {
    final phase = _phase;
    final m = _mult;
    final flyMs = ((_s!['fly_ms'] as num?) ?? 0).toInt();
    final wait = math.max(0, (flyMs - _now) / 1000);
    final nextMs = (_s!['next_ms'] as num?)?.toInt();
    return AspectRatio(
      aspectRatio: 1.25,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const RadialGradient(center: Alignment(-.6, .9), radius: 1.4, colors: [Color(0xFF3B1E7A), Color(0xFF160E3A), Color(0xFF0A0620)]),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final t = phase == 'fly' ? _t : (phase == 'crashed' ? math.log(m) / _k : 0.0);
          final tMax = math.max(8.0, t * 1.15);
          final mMax = math.max(2.0, math.exp(_k * t) * 1.2);
          Offset pt(double tt) => Offset(w * .06 + (w * .86) * (tt / tMax), h * .9 - (h * .78) * ((math.exp(_k * tt) - 1) / (mMax - 1)));
          final tip = pt(t);
          final before = pt(math.max(0, t - .3));
          final ang = math.atan2(tip.dy - before.dy, tip.dx - before.dx);
          return Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _SkyPainter(t: t, pt: pt, crashed: phase == 'crashed', show: phase != 'bet'))),
            // the moon comes closer as the multiplier climbs (reach 10x = "to the moon")
            Builder(builder: (_) {
              final near = phase == 'bet' ? 0.0 : (math.log(math.max(1.0, m)) / math.log(10)).clamp(0.0, 1.0);
              final ms = 34 + 76 * near;
              return Positioned(
                right: 14 + 20 * (1 - near),
                top: 28 + 10 * (1 - near),
                width: ms,
                height: ms,
                child: CustomPaint(painter: _MoonPainter(glow: near)),
              );
            }),
            if (phase != 'bet' && m >= 10)
              Positioned(
                left: 0,
                right: 0,
                top: 34,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(colors: [Color(0xFFFFE27A), Color(0xFFFFB02E)])),
                    child: const Text('🌕 TO THE MOON!', style: TextStyle(color: Color(0xFF2A1400), fontWeight: FontWeight.w900, letterSpacing: 1)),
                  ),
                ),
              ),
            if (phase == 'bet')
              Positioned(
                left: w * .06 - 6,
                top: h * .9 - 78,
                width: 70,
                height: 70,
                child: Floaty(amp: 2, period: 900, tilt: .01, child: Transform.rotate(angle: -math.pi / 4 + .2, child: art('rocket'))),
              ),
            if (phase != 'bet' && phase != 'crashed') ...[
              Positioned(
                left: tip.dx - 26 - math.cos(ang) * 30,
                top: tip.dy - 26 - math.sin(ang) * 30,
                width: 52,
                height: 52,
                child: CustomPaint(painter: _FlamePainter(ang, _now)),
              ),
              Positioned(
                left: tip.dx - 32,
                top: tip.dy - 32,
                width: 64,
                height: 64,
                child: Transform.rotate(angle: ang + math.pi / 4 + .2, child: art('rocket')),
              ),
            ],
            if (phase == 'crashed')
              Positioned(left: tip.dx - 40, top: tip.dy - 40, width: 80, height: 80, child: art('bomb')),
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (phase == 'bet') ...[
                  const Text('Next round in', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  Text('${wait.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  SizedBox(width: w * .5, child: LinearProgressIndicator(value: (wait / 7).clamp(0.0, 1.0), color: C.gold, backgroundColor: Colors.white12)),
                ] else if (phase == 'crashed') ...[
                  const Text('FLEW AWAY!', style: TextStyle(color: Color(0xFFFF5252), fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2)),
                  Text('${m.toStringAsFixed(2)}x', style: const TextStyle(color: Color(0xFFFF5252), fontSize: 54, fontWeight: FontWeight.w900)),
                  if (nextMs != null) Text('Next round in ${math.max(0, (nextMs - _now) / 1000).toStringAsFixed(0)}s', style: const TextStyle(color: Colors.white54)),
                ] else
                  Text('${m.toStringAsFixed(2)}x', style: const TextStyle(color: Colors.white, fontSize: 60, fontWeight: FontWeight.w900, shadows: [Shadow(color: Color(0xFF7C4DFF), blurRadius: 24)])),
              ]),
            ),
            Positioned(
              right: 10,
              top: 8,
              child: Row(children: [
                const Icon(Icons.people_alt, size: 15, color: Colors.white60),
                const SizedBox(width: 4),
                Text('${_s!['count'] ?? 0}', style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _betPanel() {
    final me = _me;
    final phase = _phase;
    Widget button;
    if (me == null) {
      button = PressButton(
        label: phase == 'bet' ? 'BET ${compact(_amount)}' : 'Wait for the next round',
        color: const Color(0xFF2E9D3A),
        busy: _busy,
        onTap: phase == 'bet' ? _bet : null,
      );
    } else if (me['cashed'] != null) {
      button = PressButton(label: 'WON ${compact(me['win'] as num)} at ${(me['cashed'] as num).toStringAsFixed(2)}x', color: const Color(0xFF2E9D3A), onTap: null);
    } else if (phase == 'fly') {
      button = PressButton(label: 'CASH OUT ${compact(((me['amount'] as num) * _mult).floor())}', color: const Color(0xFFFF8F00), busy: _busy, onTap: _cashout);
    } else if (phase == 'bet') {
      button = PressButton(label: 'BET PLACED · ${compact(me['amount'] as num)}', color: const Color(0xFF455A64), onTap: null);
    } else {
      button = PressButton(label: 'LOST ${compact(me['amount'] as num)}', color: const Color(0xFFC62828), onTap: null);
    }
    final canEdit = me == null;
    return GoldPanel(
      color: const Color(0xFF1C1440),
      child: Column(children: [
        Row(children: [
          _Step(icon: Icons.remove, onTap: canEdit ? () => setState(() => _amount = math.max(widget.minBet, _amount ~/ 2)) : null),
          Expanded(
            child: Column(children: [
              const Text('Bet', style: TextStyle(color: Colors.white54, fontSize: 12)),
              Text(grouped(_amount), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            ]),
          ),
          _Step(icon: Icons.add, onTap: canEdit ? () => setState(() => _amount = _amount * 2) : null),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final c in casinoChips.where((c) => c >= widget.minBet))
              GestureDetector(
                onTap: canEdit ? () => setState(() => _amount = c) : null,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: PokerChip(value: c, size: 42, selected: c == _amount)),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Switch(value: _autoOn, activeThumbColor: C.gold, onChanged: canEdit ? (v) => setState(() => _autoOn = v) : null),
          const Text('Auto cash out', style: TextStyle(color: Colors.white)),
          const Spacer(),
          _Step(icon: Icons.remove, small: true, onTap: canEdit && _autoOn ? () => setState(() => _auto = math.max(1.1, ((_auto - (_auto > 5 ? 1 : .1)) * 10).round() / 10)) : null),
          SizedBox(width: 64, child: Text('${_auto.toStringAsFixed(1)}x', textAlign: TextAlign.center, style: TextStyle(color: _autoOn ? C.gold : Colors.white38, fontWeight: FontWeight.w900, fontSize: 16))),
          _Step(icon: Icons.add, small: true, onTap: canEdit && _autoOn ? () => setState(() => _auto = math.min(1000, ((_auto + (_auto >= 5 ? 1 : .1)) * 10).round() / 10)) : null),
        ]),
        const SizedBox(height: 6),
        button,
      ]),
    );
  }

  Widget _players() {
    final ps = (_s?['players'] as List? ?? const []).cast<Map>();
    return GoldPanel(
      color: const Color(0xFF1C1440),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Players this round (${_s?['count'] ?? 0})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        if (ps.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No bets yet — be the first', style: TextStyle(color: Colors.white54))),
        for (final p in ps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Avatar(profile: Map<String, dynamic>.from(p), size: 30),
              const SizedBox(width: 8),
              Expanded(child: Text('${p['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white))),
              Text(compact(p['amount'] as num), style: const TextStyle(color: Colors.white70)),
              const SizedBox(width: 10),
              SizedBox(
                width: 92,
                child: Text(
                  p['cashed'] != null ? '${(p['cashed'] as num).toStringAsFixed(2)}x  +${compact(p['win'] as num)}' : (_phase == 'crashed' ? 'lost' : '—'),
                  textAlign: TextAlign.right,
                  style: TextStyle(color: p['cashed'] != null ? const Color(0xFF6BE675) : Colors.white38, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('How to play Rocket', style: serif(22)),
          content: const Text(
            'Everyone plays the same flight.\n\n'
            '1. Place your bet in the 7 second window before take-off.\n'
            '2. The rocket climbs and the multiplier grows: 1.5x, 2x, 10x, 100x…\n'
            '3. Tap CASH OUT any time to win your bet × the multiplier.\n'
            '4. If the rocket explodes before you cash out, the bet is lost.\n\n'
            'Auto cash out takes your winnings for you at the multiplier you set.\n\n'
            'Coins only — no real money.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.onTap, this.small = false});
  final IconData icon;
  final VoidCallback? onTap;
  final bool small;
  @override
  Widget build(BuildContext context) => Material(
        color: onTap == null ? Colors.white10 : const Color(0xFF3A2C7A),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: EdgeInsets.all(small ? 6 : 10), child: Icon(icon, color: Colors.white, size: small ? 16 : 22)),
        ),
      );
}

class _SkyPainter extends CustomPainter {
  _SkyPainter({required this.t, required this.pt, required this.crashed, required this.show});
  final double t;
  final Offset Function(double) pt;
  final bool crashed;
  final bool show;
  static final _stars = List.generate(50, (i) => Offset(math.Random(i).nextDouble(), math.Random(i * 7 + 1).nextDouble()));
  @override
  void paint(Canvas canvas, Size s) {
    final sp = Paint()..color = Colors.white24;
    for (final o in _stars) {
      canvas.drawCircle(Offset(o.dx * s.width, o.dy * s.height), 1.2, sp);
    }
    final grid = Paint()..color = Colors.white10..strokeWidth = 1;
    for (var i = 1; i < 5; i++) {
      canvas.drawLine(Offset(0, s.height * i / 5), Offset(s.width, s.height * i / 5), grid);
    }
    if (!show || t <= 0) return;
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    const n = 60;
    for (var i = 1; i <= n; i++) {
      final p = pt(t * i / n);
      path.lineTo(p.dx, p.dy);
    }
    final fill = Path.from(path)
      ..lineTo(pt(t).dx, pt(0).dy)
      ..close();
    final col = crashed ? const Color(0xFFFF5252) : const Color(0xFFE040FB);
    canvas.drawPath(fill, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col.withValues(alpha: .45), col.withValues(alpha: .02)]).createShader(Offset.zero & s));
    canvas.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SkyPainter o) => true;
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.ang, this.t);
  final double ang;
  final int t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final flick = .8 + .2 * math.sin(t / 40);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(ang + math.pi);
    final len = s.width * .9 * flick;
    final path = Path()
      ..moveTo(0, -s.height * .16)
      ..quadraticBezierTo(len * .6, -s.height * .2, len, 0)
      ..quadraticBezierTo(len * .6, s.height * .2, 0, s.height * .16)
      ..close();
    canvas.drawPath(path, Paint()..shader = const RadialGradient(center: Alignment(-1, 0), radius: 1.2, colors: [Colors.white, Color(0xFFFFE07A), Color(0xFFFF6D00), Color(0x00FF3D00)]).createShader(Rect.fromLTWH(0, -s.height / 2, len, s.height))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlamePainter o) => true;
}


class _MoonPainter extends CustomPainter {
  _MoonPainter({required this.glow});
  final double glow;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    canvas.drawCircle(c, r * (1.2 + .5 * glow), Paint()..color = const Color(0xFFFFF3C4).withValues(alpha: .08 + .22 * glow)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    canvas.drawCircle(
      c,
      r,
      Paint()..shader = const RadialGradient(center: Alignment(-.3, -.3), colors: [Color(0xFFFFF8E1), Color(0xFFE6D9A8), Color(0xFFB8A878)]).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final crater = Paint()..color = const Color(0x33806A3A);
    canvas.drawCircle(c + Offset(-r * .3, -r * .15), r * .2, crater);
    canvas.drawCircle(c + Offset(r * .3, r * .25), r * .14, crater);
    canvas.drawCircle(c + Offset(r * .05, r * .5), r * .09, crater);
    canvas.drawCircle(c + Offset(r * .4, -r * .35), r * .08, crater);
  }

  @override
  bool shouldRepaint(_MoonPainter o) => o.glow != glow;
}
