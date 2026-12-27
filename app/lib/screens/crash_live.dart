import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/game_top.dart';
import '../ui/gx.dart' show showGxSheet;
import '../ui/q4.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'casino_kit.dart';
import 'games_kit.dart';
import 'live_round.dart' show liveRpcForTests;

/// Rocket: live crash rounds for everyone. Bet in the 7 s window, the rocket takes off and the
/// multiplier climbs. Cash out before it explodes. Coins only.
class CrashLive extends StatefulWidget {
  const CrashLive({super.key, this.minBet = 10000});
  final int minBet;
  @override
  State<CrashLive> createState() => _CrashLiveState();
}

class _CrashLiveState extends State<CrashLive> {
  Map<String, dynamic>? _s;
  int _offset = 0;
  int _amount = 100000;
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
    _amount = math.max(widget.minBet, 100000);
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
      final s = Map<String, dynamic>.from(await (liveRpcForTests?.call('crash_state') ?? App.i.rpc('crash_state')) as Map);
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
      final r = Map<String, dynamic>.from(await (liveRpcForTests?.call('crash_podium') ?? App.i.rpc('crash_podium')) as Map);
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

  static const _cans = [(100000, 0), (1000000, 1), (5000000, 2), (10000000, 3)];

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final history = (s?['history'] as List? ?? const []);
    return Q4Screen(bg: 'g-bg-rocket', children: [
      ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, coins, __) => GameTop(coins: coins, onHistory: _records, onWinners: () => showGameTop30(context, 'crash'), onRules: _help),
      ),
      const SizedBox(height: 6),
      Expanded(child: s == null ? const Center(child: CircularProgressIndicator(color: Color(0xFFFFD36A))) : _sky()),
      const SizedBox(height: 6),
      Q4History(items: [for (final v in history.take(12)) _pill((v as num).toDouble())]),
      const SizedBox(height: 6),
      ChestBar(state: s?['chests'] as Map<String, dynamic>?, onClaim: (lv) async {
        final r = await claimChest(context, 'crash', lv);
        if (r != null && mounted) setState(() => _s = {...?_s, 'chests': r});
      }),
      const SizedBox(height: 6),
      _controls(),
    ]);
  }

  Widget _pill(double v) {
    final (ink, edge, fill) = v >= 10
        ? (const Color(0xFFFFE27A), const Color(0xFFE8B33A), const Color(0xCC2B1D02))
        : (v >= 2 ? (const Color(0xFF8DFF8A), const Color(0xFF2FBF4A), const Color(0xCC06240E)) : (const Color(0xFF9FD2FF), const Color(0xFF4A8FD8), const Color(0xCC0A1A33)));
    return Container(
      height: 32,
      constraints: const BoxConstraints(minWidth: 50),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(99), border: Border.all(color: edge, width: 2)),
      child: Text('${v.toStringAsFixed(2)}×', style: jost(14, FontWeight.w900, ink, 1)),
    );
  }

  Widget _art(String name) => Image.asset('assets/ui/g-rk-$name.webp', fit: BoxFit.contain);

  Widget _sky() {
    final phase = _phase;
    final m = _mult;
    final flyMs = ((_s!['fly_ms'] as num?) ?? 0).toInt();
    final wait = math.max(0, (flyMs - _now) / 1000).ceil();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0x449FD2FF))),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        // where the rocket is, in the design's percentages (left, from the bottom)
        final p = phase == 'bet' ? 0.0 : (math.log(math.max(1.0, m)) / math.log(3.2)).clamp(0.0, 1.0);
        final x = .17 + .67 * p, y = .10 + .70 * math.pow(p, 1.6);
        final rw = (h * .16).clamp(54.0, 100.0);
        final mid = math.min(w * .46, h * .42);
        final timer = math.min(w * .34, h * .30);
        return Stack(clipBehavior: Clip.hardEdge, children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeInOut,
            left: -w * .08,
            width: w * 1.16,
            bottom: phase == 'fly' ? -h * .45 : -h * .06,
            child: IgnorePointer(child: _art('earth')),
          ),
          if (phase == 'fly') Positioned.fill(child: CustomPaint(painter: _TrailPainter(p))),
          if (phase != 'bet')
            Positioned(
              left: w * .33 - mid / 2,
              top: h * .38 - mid / 2,
              width: mid,
              height: mid,
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(child: _art('moon')),
                FittedBox(
                  child: Text('${m.toStringAsFixed(2)}×',
                      style: jost(math.min(56.0, w * .14), FontWeight.w900, phase == 'crashed' ? const Color(0xFFFF6262) : const Color(0xFFFFF8D8), 1).copyWith(shadows: [
                        Shadow(color: phase == 'crashed' ? const Color(0xFF5A0000) : const Color(0xFF7A3C00), offset: const Offset(0, 4)),
                        Shadow(color: phase == 'crashed' ? const Color(0xFFFF0000) : const Color(0xFFFF9A00), blurRadius: 18),
                      ])),
                ),
              ]),
            ),
          if (phase == 'bet')
            Positioned(
              left: (w - timer) / 2,
              top: h * .36 - timer / 2,
              width: timer,
              child: Column(children: [
                Q4Timer(left: wait, total: 7),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) SizedBox(width: 28, height: 36, child: _art('can$i'))]),
              ]),
            ),
          if (phase != 'crashed')
            Positioned(left: w * x - rw / 2, bottom: h * y - rw / 2, width: rw, child: IgnorePointer(child: _art(phase == 'fly' ? 'fly' : 'rocket'))),
          if (phase == 'crashed') Positioned(left: w * x - rw, bottom: h * y - rw, width: rw * 2, child: _art('boom')),
          if (phase == 'crashed')
            Positioned(
              left: 0,
              right: 0,
              bottom: 10,
              child: Center(child: Text('FLEW AWAY!', style: jost(20, FontWeight.w900, const Color(0xFFFF6262)))),
            ),
          Positioned(
            right: 10,
            top: 10,
            child: Semantics(
              button: true,
              label: 'Players',
              child: GestureDetector(
                onTap: () => showGxSheet(context, 'This round', ListView(padding: const EdgeInsets.all(12), children: [_players(), const SizedBox(height: 10), _podiumCard()])),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x66FFD98A))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.groups_rounded, size: 18, color: Color(0xFFFFE3A0)),
                    const SizedBox(width: 5),
                    Text('${_s!['count'] ?? 0}', style: jost(13, FontWeight.w900, const Color(0xFFFFE3A0))),
                  ]),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _round(String art, String label, VoidCallback? onTap) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(onTap: onTap, child: Opacity(opacity: onTap == null ? .45 : 1, child: Image.asset('assets/ui/g-ui-$art.webp', width: 26, height: 26))),
      );

  Widget _controls() {
    final me = _me;
    final phase = _phase;
    final canEdit = me == null;
    var colors = const [Color(0xFF63F46F), Color(0xFF16A52C)];
    var icon = 'ui-play';
    var label = gameShort(_amount);
    var ink = Colors.white;
    VoidCallback? tap;
    if (me == null && phase == 'bet') {
      tap = _busy ? null : _bet;
    } else if (me == null) {
      colors = const [Color(0xFF59606E), Color(0xFF2C303A)];
      icon = 'rk-rocket';
      label = 'Next round';
    } else if (me['cashed'] != null) {
      colors = const [Color(0xFF2E7D3A), Color(0xFF174D20)];
      icon = 'ui-coins';
      label = '+${gameShort(me['win'] as num)}';
    } else if (phase == 'fly') {
      colors = const [Color(0xFFFFE57E), Color(0xFFD88B10)];
      icon = 'ui-cash';
      ink = const Color(0xFF3A1F00);
      label = gameNum((me['amount'] as num) * _mult);
      tap = _busy ? null : _cashout;
    } else if (phase == 'bet') {
      colors = const [Color(0xFF2E7D3A), Color(0xFF174D20)];
      icon = 'ui-coins';
      label = '✓ ${gameShort(me['amount'] as num)}';
    } else {
      colors = const [Color(0xFF59606E), Color(0xFF2C303A)];
      icon = 'rk-rocket';
      label = 'Lost ${gameShort(me['amount'] as num)}';
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x16FFFFFF), Color(0xC0000000)]),
        border: Border.all(color: const Color(0x559FD2FF)),
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final (v, can) in _cans.where((c) => c.$1 >= widget.minBet))
            Semantics(
              button: true,
              selected: v == _amount,
              label: 'Bet ${gameShort(v)}',
              child: GestureDetector(
                key: ValueKey('can-$v'),
                onTap: canEdit ? () => setState(() => _amount = v) : null,
                child: AnimatedScale(
                  scale: v == _amount ? 1.12 : 1,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    width: 66,
                    height: 62,
                    decoration: v == _amount
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFFE7A8), width: 2),
                            boxShadow: const [BoxShadow(color: Color(0xFFFFD98A), blurRadius: 14, blurStyle: BlurStyle.outer)],
                          )
                        : null,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(child: _art('can$can')),
                      Align(alignment: const Alignment(0, .35), child: Text(gameShort(v), style: jost(14, FontWeight.w900, const Color(0xFF2A1A00), 1))),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _autoOn ? const Color(0xFFFFB02E) : const Color(0x22FFFFFF), width: 2),
            ),
            child: Row(children: [
              Semantics(
                button: true,
                toggled: _autoOn,
                label: 'Auto cash out',
                child: GestureDetector(
                  onTap: canEdit ? () => setState(() => _autoOn = !_autoOn) : null,
                  child: Opacity(opacity: _autoOn ? 1 : .5, child: Image.asset('assets/ui/g-ui-auto.webp', width: 40, height: 40)),
                ),
              ),
              const SizedBox(width: 4),
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${_auto.toStringAsFixed(1)}×', style: jost(15, FontWeight.w900, const Color(0xFFFFE27A), 1.2)),
                Row(children: [
                  _round('minus', 'Less', canEdit ? () => setState(() => _auto = math.max(1.1, ((_auto - (_auto > 3 ? .5 : .1)) * 10).round() / 10)) : null),
                  const SizedBox(width: 4),
                  _round('plus', 'More', canEdit ? () => setState(() => _auto = math.min(50, ((_auto + (_auto >= 3 ? .5 : .1)) * 10).round() / 10)) : null),
                ]),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              label: phase == 'fly' && me != null && me['cashed'] == null ? 'Cash out' : 'Bet',
              child: GestureDetector(
                key: const ValueKey('rocket-go'),
                onTap: tap,
                child: Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
                    boxShadow: const [BoxShadow(color: Color(0x88000000), offset: Offset(0, 5))],
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Image.asset('assets/ui/g-$icon.webp', width: 44, height: 44),
                      const SizedBox(width: 8),
                      Text(label, style: jost(24, FontWeight.w900, ink, 1)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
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

  void _help() => showQ4Rules(context, 'Rocket', const [
        (['g-rk-can1', 'g-ui-play'], 'Pick a fuel can (your coins), then tap the green button before take-off'),
        (['g-rk-fly'], 'Everyone flies together. The number keeps growing'),
        (['g-ui-cash'], 'Tap the gold button any time. You get your coins × the number'),
        (['g-rk-boom'], 'If the rocket blows up first, those coins are lost'),
        (['g-ui-auto'], 'Lightning: takes your coins by itself at the number you set'),
      ]);
}

/// the dashed gold path behind the rocket
class _TrailPainter extends CustomPainter {
  _TrailPainter(this.p);
  final double p;
  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double q) => Offset(size.width * (.17 + .67 * q), size.height * (.9 - .7 * math.pow(q, 1.6)));
    final paint = Paint()
      ..color = const Color(0xFFFFD36A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const n = 36;
    for (var i = 0; i < n; i += 2) {
      canvas.drawLine(at(p * i / n), at(p * (i + 1) / n), paint);
    }
  }

  @override
  bool shouldRepaint(_TrailPainter old) => old.p != p;
}
