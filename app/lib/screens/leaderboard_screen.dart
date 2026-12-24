import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../widgets/common.dart';
import '../widgets/home_fx.dart' show PremiumCard;
import 'profile_screen.dart';

Future<List<Map<String, dynamic>>> fetchLeaderboard(String kind, String period, {int limit = 50}) async {
  final r = await App.i.rpc('leaderboard', {'p_kind': kind, 'p_period': period, 'p_limit': limit});
  return List<Map<String, dynamic>>.from(r as List);
}

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.kind = 'wealth'});
  final String kind;
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late String _kind = widget.kind;
  String _period = 'week';
  Future<List<Map<String, dynamic>>>? _f;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() {
        _f = fetchLeaderboard(_kind, _period);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2A1452), C.bg], begin: Alignment.topCenter, end: Alignment.center)),
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              const BackButton(),
              Expanded(child: Text('Leaderboard', style: serif(24))),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'wealth', label: Text('Top gifters'), icon: Icon(Icons.workspace_premium)),
                  ButtonSegment(value: 'charm', label: Text('Top stars'), icon: Icon(Icons.favorite)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) {
                  _kind = s.first;
                  _load();
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final p in const [('day', 'Today'), ('week', 'This week'), ('all', 'All time')])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(label: Text(p.$2), selected: _period == p.$1, onSelected: (_) {
                    _period = p.$1;
                    _load();
                  }),
                ),
            ]),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _f,
                builder: (context, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: C.gold));
                  final rows = snap.data!;
                  if (rows.isEmpty) return const EmptyState('No gifts yet in this period. Send a gift to get on the board!', icon: Icons.emoji_events);
                  final top = rows.take(3).toList();
                  final rest = rows.skip(3).toList();
                  return ListView(padding: const EdgeInsets.only(bottom: 30), children: [
                    _Podium(top: top, kind: _kind),
                    for (final r in rest) _Row(r: r),
                  ]);
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.kind});
  final List<Map<String, dynamic>> top;
  final String kind;
  @override
  Widget build(BuildContext context) {
    // first in the middle and higher, second on the left, third on the right
    Widget spot(int i, double lift, double size, Color c, String frame) {
      if (i >= top.length) return const Expanded(child: SizedBox());
      final r = top[i];
      return Expanded(
        child: GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: r['user_id'] as String))),
          child: Padding(
            padding: EdgeInsets.only(bottom: lift),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: size * 1.45,
                height: size * 1.45,
                child: Stack(alignment: Alignment.center, children: [
                  Avatar(profile: {'username': r['username'], 'avatar_url': r['avatar_url'], 'avatar_preset': r['avatar_preset']}, size: size, ring: c, decor: false),
                  IgnorePointer(child: Image.asset('assets/ui/$frame.webp', fit: BoxFit.contain)),
                ]),
              ),
              const SizedBox(height: 4),
              Text('${r['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              CoinText(compact(r['score'] as num), size: 12),
            ]),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          spot(1, 0, 62, const Color(0xFFC0C6D0), 'rk-f2'),
          spot(0, 28, 76, C.gold, 'rk-f1'),
          spot(2, 0, 62, const Color(0xFFCD8B5A), 'rk-f3'),
        ]),
        Image.asset('assets/ui/rk-podium.webp', fit: BoxFit.contain, height: 80),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.r});
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        decoration: panel(18),
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: r['user_id'] as String))),
        leading: SizedBox(
          width: 86,
          child: Row(children: [
            SizedBox(width: 30, child: Text('${r['rank']}', style: serif(18, color: C.mute))),
            Avatar(profile: {'username': r['username'], 'avatar_url': r['avatar_url'], 'avatar_preset': r['avatar_preset']}, size: 44),
          ]),
        ),
        title: Row(children: [
          Flexible(child: Text('${r['username']}', overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          LevelBadge(levelOf(r)),
        ]),
        trailing: CoinText(compact(r['score'] as num), size: 13),
          ),
        ),
      );
}

/// Compact "Top gifters this week" card for the home screen.
class LeaderboardStrip extends StatefulWidget {
  const LeaderboardStrip({super.key, this.preview});
  /// fixed rows for the screenshot test (no network): [gifters, stars]
  final List<List<Map<String, dynamic>>>? preview;
  @override
  State<LeaderboardStrip> createState() => _LeaderboardStripState();
}

class _LeaderboardStripState extends State<LeaderboardStrip> {
  List<Map<String, dynamic>> _w = [];
  List<Map<String, dynamic>> _c = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) {
      _w = widget.preview![0];
      _c = widget.preview![1];
      return;
    }
    try {
      final w = await fetchLeaderboard('wealth', 'week', limit: 3);
      final c = await fetchLeaderboard('charm', 'week', limit: 3);
      if (mounted) {
        setState(() {
          _w = w;
          _c = c;
        });
      }
    } catch (_) {}
  }

  Widget _face(Map<String, dynamic> r, double size, Color ring) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(ring, Colors.white, .5)!, ring, Color.lerp(ring, Colors.black, .35)!]),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Avatar(profile: {'username': r['username'], 'avatar_url': r['avatar_url'], 'avatar_preset': r['avatar_preset']}, size: size, decor: false),
      );

  /// #2 and #3 small on the sides, #1 bigger in the middle with a little crown.
  Widget _podium(List<Map<String, dynamic>> rows) {
    const gold = Color(0xFFF2C14E), silver = Color(0xFFCFD6E0), bronze = Color(0xFFC98A52);
    Widget side(int i, Color ring) => i < rows.length ? _face(rows[i], 32, ring) : const SizedBox(width: 36);
    return SizedBox(
      height: 62,
      child: Stack(alignment: Alignment.bottomCenter, clipBehavior: Clip.none, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Transform.translate(offset: const Offset(8, 0), child: side(1, silver)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            _face(rows[0], 40, gold),
          ]),
          Transform.translate(offset: const Offset(-8, 0), child: side(2, bronze)),
        ]),
      ]),
    );
  }

  Widget _card(String title, String icon, List<Map<String, dynamic>> rows, String kind, List<Color> g) => Expanded(
        child: GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LeaderboardScreen(kind: kind))),
          child: SizedBox(
            height: 104,
            child: PremiumCard(
              radius: 18,
              rays: true,
              colors: g,
              glow: const Alignment(0, -1),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Image.asset(icon, width: 20, height: 20, fit: BoxFit.contain),
                    const SizedBox(width: 5),
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                    const Icon(Icons.chevron_right, size: 16, color: Colors.white70),
                  ]),
                  const Spacer(),
                  rows.isEmpty
                      ? const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Be the first!', style: TextStyle(fontSize: 12, color: Colors.white70)))
                      : Center(child: _podium(rows)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          _card('Top gifters', 'assets/games/crown.webp', _w, 'wealth', const [Color(0xFF7A5A22), Color(0xFF2A1C0A)]),
          const SizedBox(width: 10),
          _card('Top stars', 'assets/home/ruby_star.webp', _c, 'charm', const [Color(0xFFB03A5B), Color(0xFF2E0814)]),
        ]),
      );
}
