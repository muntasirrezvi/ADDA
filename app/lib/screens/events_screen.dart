import 'dart:async';
import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/home_fx.dart' show PremiumCard, LightSweep, HighlightText, IdleArt, homeArtFor, noEmoji;
import '../widgets/svga_player.dart' show SvgaView;
import 'family_screen.dart';
import 'ranking_jackpot.dart';
import 'games_kit.dart' show Sfx, art, Floaty;
import 'social_vip.dart' show PremiumScreen;
import 'store_screen.dart';
import 'wallet_screen.dart';

Color _hex(String? s, Color fb) {
  final v = int.tryParse('${s ?? ''}'.replaceAll('#', ''), radix: 16);
  return v == null ? fb : Color(0xFF000000 | v);
}

/// Open what an event card points to.
void openEventAction(BuildContext context, String action) {
  Widget? w;
  if (action == 'wheel') w = const WheelScreen();
  if (action == 'tasks') w = const TasksScreen();
  if (action == 'family') w = const FamilyScreen();
  if (action == 'vip') w = const PremiumScreen();
  if (action == 'store') w = const StoreScreen();
  if (action == 'topup') w = const WalletScreen();
  if (action == 'recharge') w = const RechargeEventScreen();
  if (action == 'jackpot') w = const RankingJackpotScreen();
  if (w != null) Navigator.push(context, MaterialPageRoute(builder: (_) => w!));
}

/// Event center: an auto-sliding carousel of what's happening (set in admin → settings → event_banners).
class EventCarousel extends StatefulWidget {
  const EventCarousel({super.key, this.preview});
  /// fixed cards for the screenshot test (no network)
  final List<Map>? preview;
  @override
  State<EventCarousel> createState() => _EventCarouselState();
}

class _EventCarouselState extends State<EventCarousel> {
  List<Map> _items = [];
  final _pc = PageController(viewportFraction: .9);
  Timer? _t;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) {
      _items = widget.preview!;
      return;
    }
    App.i.rpc('event_banners').then((v) {
      if (mounted && v is List) setState(() => _items = List<Map>.from(v));
    }).catchError((_) {});
    _t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_items.length < 2 || !_pc.hasClients) return;
      _pc.animateToPage((_page + 1) % _items.length, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      const SizedBox(height: 8),
      SizedBox(
        height: 90,
        child: PageView.builder(
          controller: _pc,
          itemCount: _items.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) {
            final e = _items[i];
            final cols = List.from(e['colors'] as List? ?? const []);
            final a = _hex(cols.isNotEmpty ? '${cols[0]}' : null, const Color(0xFF5A1F8F));
            final b = _hex(cols.length > 1 ? '${cols[1]}' : null, const Color(0xFF243B8F));
            final act = '${e['action'] ?? ''}';
            final art = homeArtFor(act, '${e['title'] ?? ''}');
            return GestureDetector(
              onTap: () {
                if (act == 'rooms') {
                  toast(context, 'Join any room and send gifts to take part!');
                } else {
                  openEventAction(context, act);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: PremiumCard(
                  radius: 18,
                  colors: [Color.lerp(a, Colors.black, .2)!, Color.lerp(b, Colors.black, .3)!],
                  glow: const Alignment(-.8, -1),
                  shadow: a,
                  child: Stack(children: [
                    if (act == 'wheel') LightSweep(period: 3.5, offset: i.toDouble(), radius: 18),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                      child: Row(children: [
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(noEmoji('${e['title'] ?? ''}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -.2)),
                            const SizedBox(height: 3),
                            HighlightText('${e['sub'] ?? ''}', maxLines: 2, style: const TextStyle(fontSize: 12, color: Colors.white70)),
                          ]),
                        ),
                        if (art != null)
                          SizedBox(
                            width: 66,
                            height: 66,
                            child: act == 'wheel'
                                ? Stack(alignment: Alignment.center, children: [
                                    IdleArt(spin: true, child: Image.asset(art, width: 60, height: 60, filterQuality: FilterQuality.medium)),
                                    Positioned(top: 0, child: Image.asset('assets/games/wheel_pointer.webp', width: 16, height: 16)),
                                  ])
                                : IdleArt(phase: i.toDouble(), child: Image.asset(art, fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
                          )
                        else
                          const Icon(Icons.chevron_right, color: Colors.white),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < _items.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            width: i == _page ? 14 : 5,
            height: 5,
            decoration: BoxDecoration(color: i == _page ? C.gold : Colors.white24, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    ]);
  }
}

/// Daily tasks → activity points.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  Map<String, dynamic>? _d, _ci, _chests;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('daily_tasks') as Map);
      final ci = Map<String, dynamic>.from(await App.i.rpc('checkin_status') as Map);
      final ch = Map<String, dynamic>.from(await App.i.rpc('points_chests') as Map);
      if (mounted) setState(() {
        _d = d;
        _ci = ci;
        _chests = ch;
      });
    } catch (_) {}
  }

  Future<void> _claim(String key) async {
    if (await attempt(context, () => App.i.rpc('task_claim', {'p_task': key}))) {
      Sfx.play('coin', always: true);
      await _load();
    }
  }

  Future<void> _checkin() async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('daily_checkin') as Map);
      if (r['ok'] != true) throw Exception(r['error'] ?? 'Come back tomorrow');
      Sfx.play('coin', always: true);
      unawaited(App.i.refreshWallet());
      if (mounted) toast(context, '+${grouped(r['reward'] as num)} coins');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openChest(int tier) async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('points_chest_open', {'p_tier': tier}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('win', always: true);
      if (mounted) toast(context, 'Chest opened: +${grouped(r['got'] as num)} coins 🎉');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  String _resetIn(String? at) {
    final t = DateTime.tryParse(at ?? '')?.toLocal();
    if (t == null) return '';
    final d = t.difference(DateTime.now());
    if (d.isNegative) return '00:00:00';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  Widget _card({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF1E2A3A), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white10)),
        child: child,
      );

  Widget _checkinCard() {
    final ci = _ci!;
    final days = [for (final e in (ci['days'] as List)) Map<String, dynamic>.from(e as Map)];
    final claimed = ci['claimed_today'] == true;
    final streak = (ci['day'] as num?)?.toInt() ?? 1;
    final vip = vipLevelOf(App.i.me.value);
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: art('coins_pile', size: 48)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Daily check-in', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('Streak $streak', style: const TextStyle(color: C.mute)),
            ]),
          ),
          const Icon(Icons.timer_outlined, size: 16, color: C.mute),
          const SizedBox(width: 4),
          Text('Resets in ${_resetIn('${ci['next_at']}')}', style: const TextStyle(color: C.mute, fontSize: 12)),
        ]),
        if (vip > 0)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: C.gold.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
            child: const Text('👑 VIP check-in bonus +20%', style: TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        const SizedBox(height: 10),
        Row(children: [
          for (final d in days)
            Expanded(
              flex: d['day'] == days.length ? 13 : 10,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E5A5A).withValues(alpha: d['state'] == 'upcoming' ? .35 : .8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: d['state'] == 'today' ? C.gold : Colors.transparent, width: 1.5),
                ),
                child: Column(children: [
                  Text('Day ${d['day']}', style: const TextStyle(fontSize: 10.5)),
                  const SizedBox(height: 4),
                  Stack(alignment: Alignment.center, children: [
                    art(d['day'] == days.length ? 'chest_5' : 'chest_1', size: d['day'] == days.length ? 34 : 26),
                    if (d['state'] == 'claimed') const Icon(Icons.check_circle, size: 16, color: Color(0xFF3FD07A)),
                  ]),
                  const SizedBox(height: 4),
                  Text(compact(d['amount'] as num), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: claimed || _busy ? null : _checkin,
            child: Text(claimed ? 'Checked in today' : 'Check in · Day $streak'),
          ),
        ),
      ]),
    );
  }

  Widget _chestCard() {
    final c = _chests!;
    final today = (c['today'] as num).toInt();
    final chests = [for (final e in (c['chests'] as List)) Map<String, dynamic>.from(e as Map)];
    final maxNeed = chests.isEmpty ? 1 : (chests.last['need'] as num).toInt();
    return _card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('⭐', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("Today's points: $today", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const Text('Open chests with points', style: TextStyle(color: C.mute, fontSize: 12)),
            ]),
          ),
          const Icon(Icons.timer_outlined, size: 16, color: C.mute),
          const SizedBox(width: 4),
          Text('Resets in ${_resetIn('${c['resets_at']}')}', style: const TextStyle(color: C.mute, fontSize: 12)),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: (today / maxNeed).clamp(0.0, 1.0), minHeight: 6, backgroundColor: Colors.white10, color: C.gold),
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final ch in chests)
            Expanded(
              child: GestureDetector(
                onTap: ch['claimed'] == true
                    ? null
                    : today >= (ch['need'] as num)
                        ? () => _openChest((ch['tier'] as num).toInt())
                        : () => toast(context, 'Earn ${ch['need']} points today to open it — it gives ${grouped(ch['coins'] as num)} coins'),
                child: Column(children: [
                  Opacity(
                    opacity: ch['claimed'] == true ? .4 : 1,
                    child: today >= (ch['need'] as num) && ch['claimed'] != true
                        ? Floaty(amp: 4, child: art('chest_${(ch['tier'] as num).toInt() + 2}', size: 54))
                        : art('chest_${(ch['tier'] as num).toInt() + 2}', size: 54),
                  ),
                  const SizedBox(height: 4),
                  Text(ch['claimed'] == true ? 'Opened' : '${ch['need']} point${ch['need'] == 1 ? '' : 's'}', style: const TextStyle(fontSize: 13)),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final tasks = List<Map>.from(d?['tasks'] as List? ?? const []);
    final pts = (d?['points'] as num?) ?? 0;
    final cost = (d?['wheel_cost'] as num?) ?? 100;
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks & rewards')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 30), children: [
                if (_ci != null) _checkinCard(),
                if (_chests != null) _chestCard(),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1F8BFF), Color(0xFF00C2A8)]), borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    const Text('⭐', style: TextStyle(fontSize: 36)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$pts points', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                        Text('$cost points = 1 wheel spin', style: const TextStyle(color: Colors.white)),
                      ]),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0E5FBF)),
                      onPressed: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => const WheelScreen()));
                        _load();
                      },
                      child: const Text('Spin 🎡'),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                const Text('Daily tasks', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final t in tasks) _task(t),
                const SizedBox(height: 10),
                const Text('Tasks reset every day at 12 AM (Bangladesh time).', style: TextStyle(color: C.mute, fontSize: 12)),
              ]),
            ),
    );
  }

  Widget _task(Map t) {
    final need = (t['need'] as num?) ?? 1;
    final have = (t['progress'] as num?) ?? 0;
    final done = have >= need;
    final claimed = t['claimed'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: (have / (need == 0 ? 1 : need)).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: Colors.white10, color: C.gold),
              ),
              const SizedBox(height: 4),
              Text('${compact(have)} / ${compact(need)}  ·  +${t['points']} points', style: const TextStyle(color: C.mute, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 10),
          claimed
              ? const Text('Done ✓', style: TextStyle(color: C.mute, fontWeight: FontWeight.w800))
              : FilledButton(onPressed: done ? () => _claim('${t['key']}') : null, child: Text(done ? 'Claim' : 'Go')),
        ]),
      ),
    );
  }
}

/// Lucky wheel: spend activity points, win coins.
class WheelScreen extends StatefulWidget {
  const WheelScreen({super.key});
  @override
  State<WheelScreen> createState() => _WheelScreenState();
}

class _WheelScreenState extends State<WheelScreen> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _d;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));
  double _from = 0, _to = 0;
  bool _spinning = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('wheel_info') as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  String _label(Map p) => p['coins'] != null ? compact(p['coins'] as num) : '+${p['points']}⭐';

  Future<void> _spin() async {
    if (_spinning) return;
    setState(() => _spinning = true);
    Map? r;
    try {
      r = await App.i.rpc('wheel_spin') as Map?;
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
      if (mounted) setState(() => _spinning = false);
      return;
    }
    final n = List.from(_d?['prizes'] as List? ?? const []).length;
    final idx = (r?['index'] as num?)?.toInt() ?? 0;
    final seg = 2 * pi / max(n, 1);
    // pointer is at the top: rotate so the middle of segment idx lands under it
    final target = -(idx * seg + seg / 2);
    _from = _to % (2 * pi);
    _to = target - 2 * pi * 6;
    while (_to > _from - 2 * pi * 5) {
      _to -= 2 * pi;
    }
    Sfx.play('tick', always: true);
    await _c.forward(from: 0);
    if (!mounted) return;
    final p = Map.from(r?['prize'] as Map? ?? const {});
    Sfx.play('win', always: true);
    await App.i.refreshWallet();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('You won! 🎉', textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          // gift box bursting open (svgastore.com free pack)
          const SizedBox(width: 180, height: 180, child: SvgaView(source: 'assets/svga/charge_open.svga', sound: false, fit: BoxFit.contain)),
          Text(p['coins'] != null ? '${grouped(p['coins'] as num)} coins' : '${p['points']} bonus points', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: C.gold)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Nice'))],
      ),
    );
    await _load();
    if (mounted) setState(() => _spinning = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final prizes = List<Map>.from(d?['prizes'] as List? ?? const []);
    final pts = (d?['points'] as num?) ?? 0;
    final cost = (d?['cost'] as num?) ?? 100;
    final recent = List<Map>.from(d?['recent'] as List? ?? const []);
    return Scaffold(
      appBar: AppBar(title: const Text('Lucky Wheel')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Center(child: Text('$pts points', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: C.gold))),
              const SizedBox(height: 14),
              AspectRatio(
                aspectRatio: 1,
                child: Stack(alignment: Alignment.center, children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) {
                      final a = _from + (_to - _from) * Curves.easeOutQuart.transform(_c.value);
                      return Transform.rotate(angle: a, child: CustomPaint(size: Size.infinite, painter: _WheelPainter([for (final p in prizes) _label(p)])));
                    },
                  ),
                  Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: C.goldGrad, boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)]),
                    child: const Center(child: Text('🎡', style: TextStyle(fontSize: 30))),
                  ),
                  const Positioned(top: 0, child: Icon(Icons.arrow_drop_down, size: 54, color: Colors.white)),
                ]),
              ),
              const SizedBox(height: 18),
              GoldButton(label: _spinning ? 'Spinning…' : 'Spin for $cost points', icon: Icons.casino, onTap: _spinning || pts < cost ? null : _spin),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TasksScreen())),
                child: const Text('Earn more points with daily tasks ›'),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text('Big wins', style: TextStyle(fontWeight: FontWeight.w900)),
                for (final r in recent)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text('🎉 ${r['username']} won ${compact(((r['prize'] as Map?)?['coins'] as num?) ?? 0)} coins', style: const TextStyle(color: C.mute)),
                  ),
              ],
            ]),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.labels);
  final List<String> labels;
  static const _cols = [Color(0xFFFF4E6A), Color(0xFFFFB020), Color(0xFF3DDC84), Color(0xFF1F8BFF), Color(0xFF9B4DFF), Color(0xFFFF7A2B), Color(0xFF00C2A8), Color(0xFFE0182F)];

  @override
  void paint(Canvas c, Size s) {
    final n = labels.length;
    if (n == 0) return;
    final r = min(s.width, s.height) / 2 - 6;
    final center = Offset(s.width / 2, s.height / 2);
    final seg = 2 * pi / n;
    c.drawCircle(center, r + 6, Paint()..color = const Color(0xFFFFD36B));
    for (var i = 0; i < n; i++) {
      final start = -pi / 2 + i * seg;
      c.drawArc(Rect.fromCircle(center: center, radius: r), start, seg, true, Paint()..color = _cols[i % _cols.length]);
      c.drawArc(Rect.fromCircle(center: center, radius: r), start, seg, true, Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white54
        ..strokeWidth = 2);
      c.save();
      c.translate(center.dx, center.dy);
      c.rotate(start + seg / 2);
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 3)])),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(r * .55 - tp.width / 2, -tp.height / 2));
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.labels.join() != labels.join();
}


/// Recharge Event (like Yari): open up to 3 Daily Jackpot chests by how many coins you bought today,
/// see this week's top rechargers, and how long is left.
class RechargeEventScreen extends StatefulWidget {
  const RechargeEventScreen({super.key});
  @override
  State<RechargeEventScreen> createState() => _RechargeEventScreenState();
}

class _RechargeEventScreenState extends State<RechargeEventScreen> {
  Map<String, dynamic>? _d;
  Timer? _tick;
  int _left = 0, _weekLeft = 0;
  int? _opening;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_left > 0) _left--;
        if (_weekLeft > 0) _weekLeft--;
      });
      if (_left == 0 && _d != null) _load();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('recharge_event');
      if (!mounted || r is! Map) return;
      setState(() {
        _d = Map<String, dynamic>.from(r);
        _left = (_d!['ends_in'] as num?)?.toInt() ?? 0;
        _weekLeft = (_d!['week_ends_in'] as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  Future<void> _open(int tier) async {
    setState(() => _opening = tier);
    try {
      final r = await App.i.rpc('recharge_claim', {'p_tier': tier});
      Sfx.play('win');
      if (mounted && r is Map) {
        final item = r['item'];
        toast(context, 'Opened! +${compact(r['coins'] as num? ?? 0)} coins${item is List ? ' and a ${item[1]}-day gift' : ''}');
      }
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  String _hms(int s) {
    final d = s ~/ 86400, h = (s % 86400) ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return d > 0 ? '${d}d ${two(h)}:${two(m)}:${two(x)}' : '${two(h)}:${two(m)}:${two(x)}';
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    const gold = Color(0xFFFFD36B);
    return Scaffold(
      backgroundColor: const Color(0xFF2A0A0A),
      appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('Recharge Event')),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
                // banner
                Container(
                  height: 120,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(colors: [Color(0xFF8A1A0A), Color(0xFFB8860B), Color(0xFF5A0A0A)]),
                    border: Border.all(color: gold, width: 1.5),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .3), blurRadius: 16)],
                  ),
                  child: Stack(children: [
                    const LightSweep(period: 3, radius: 18),
                    Positioned(right: 6, bottom: 0, top: 0, child: Image.asset('assets/home/coins.webp', width: 110, errorBuilder: (_, __, ___) => const SizedBox())),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Text('Daily Jackpot', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: gold, letterSpacing: .5)),
                        const SizedBox(height: 4),
                        const Text('Recharge today, open the chests for free coins', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 8),
                        Text('Ends in ${_hms(_left)}', style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                Text('Bought today: ${compact(d['today'] as num? ?? 0)} coins', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(children: [
                  for (final t in ((d['tiers'] as List?) ?? const []).whereType<Map>()) Expanded(child: _chest(t, (d['today'] as num? ?? 0).toInt())),
                ]),
                const SizedBox(height: 14),
                GoldButton(label: 'Recharge now', icon: Icons.add_card, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())).then((_) => _load())),
                const SizedBox(height: 22),
                Row(children: [
                  const Text('Weekly Ranking', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: gold)),
                  const Spacer(),
                  Text('Ends in ${_hms(_weekLeft)}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                ]),
                if ('${d['weekly_note'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${d['weekly_note']}', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                const SizedBox(height: 8),
                ...[
                  for (final (i, u) in ((d['week'] as List?) ?? const []).whereType<Map>().indexed)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: u['user_id'] == myId ? gold.withValues(alpha: .15) : Colors.white.withValues(alpha: .05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: i < 3 ? gold.withValues(alpha: .6) : Colors.white12),
                      ),
                      child: Row(children: [
                        SizedBox(width: 28, child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                        Avatar(profile: Map<String, dynamic>.from(u), size: 34, decor: false),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${u['username'] ?? 'Someone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                        Image.asset('assets/games/coin.webp', width: 16),
                        const SizedBox(width: 4),
                        Text(compact(u['coins'] as num? ?? 0), style: const TextStyle(fontWeight: FontWeight.w900, color: gold)),
                      ]),
                    ),
                ],
                if (((d['week'] as List?) ?? const []).isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('No one has recharged this week yet. Be the first!', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60))),
                const SizedBox(height: 6),
                Text('Your total this week: ${compact(d['my_week'] as num? ?? 0)} coins', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
    );
  }

  Widget _chest(Map t, int today) {
    final need = (t['need'] as num? ?? 1).toInt();
    final tier = (t['tier'] as num? ?? 0).toInt();
    final claimed = t['claimed'] == true;
    final ready = today >= need && !claimed;
    final item = t['item'];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ready ? const Color(0xFFFFD36B) : Colors.white12, width: ready ? 1.6 : 1),
      ),
      child: Column(children: [
        Opacity(opacity: claimed ? .45 : 1, child: Image.asset('assets/games/chest_${const [1, 3, 5][tier.clamp(0, 2)]}.webp', height: 58)),
        const SizedBox(height: 6),
        Text('+${compact(t['coins'] as num? ?? 0)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFD36B))),
        if (item is List) Text('+ ${item[1]}-day gift', style: const TextStyle(fontSize: 10, color: Colors.white70)),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: (today / need).clamp(0.0, 1.0), minHeight: 5, backgroundColor: Colors.white12, valueColor: const AlwaysStoppedAnimation(Color(0xFFFFB020))),
        ),
        const SizedBox(height: 3),
        Text('${compact(today.clamp(0, need))}/${compact(need)}', style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
        const SizedBox(height: 6),
        SizedBox(
          height: 30,
          width: double.infinity,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ready ? const Color(0xFFFFC94A) : Colors.white12,
              foregroundColor: const Color(0xFF3A1A00),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: ready && _opening == null ? () => _open(tier) : null,
            child: _opening == tier
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(claimed ? 'Opened' : 'Get', style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
        ),
      ]),
    );
  }
}
