import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/home_fx.dart' show PremiumCard, LightSweep, HighlightText, IdleArt, homeArtFor, noEmoji;
import '../widgets/svga_player.dart' show SvgaView;
import 'family_screen.dart';
import 'games_kit.dart' show Sfx;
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
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('daily_tasks') as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  Future<void> _claim(String key) async {
    if (await attempt(context, () => App.i.rpc('task_claim', {'p_task': key}))) {
      Sfx.play('coin', always: true);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final tasks = List<Map>.from(d?['tasks'] as List? ?? const []);
    final pts = (d?['points'] as num?) ?? 0;
    final cost = (d?['wheel_cost'] as num?) ?? 100;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily tasks')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 30), children: [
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
