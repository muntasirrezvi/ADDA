import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/home_fx.dart' show PremiumCard;
import 'family_screen.dart';
import 'profile_screen.dart';
import 'room_screen.dart';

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

/// The prototype's Ranking page: Gifters / Stars / Rooms / Families, a podium, the rest, and my place.
class _LeaderboardScreenState extends State<LeaderboardScreen> {
  static const _kinds = ['wealth', 'charm', 'rooms', 'families'];
  static const _labels = ['Gifters', 'Stars', 'Rooms', 'Families'];
  static const _periods = [('day', 'Daily'), ('week', 'Weekly'), ('month', 'Monthly'), ('all', 'All time')];
  late String _kind = widget.kind;
  String _period = 'week';
  Future<List<Map<String, dynamic>>>? _f;

  bool get _people => _kind == 'wealth' || _kind == 'charm';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Map<String, dynamic>>> _fetch() async {
    if (_people) return fetchLeaderboard(_kind, _period, limit: 100);
    final r = await App.i.rpc('group_board', {'p_kind': _kind, 'p_period': _period, 'p_limit': 50});
    return List<Map<String, dynamic>>.from(r as List);
  }

  void _load() => setState(() {
        _f = _fetch();
      });

  /// Time left in the current day, week or month, Dhaka time.
  String get _resets {
    if (_period == 'all') return 'Never resets';
    final now = DateTime.now().toUtc().add(const Duration(hours: 6));
    final today = DateTime.utc(now.year, now.month, now.day);
    final end = switch (_period) {
      'day' => today.add(const Duration(days: 1)),
      'week' => today.add(Duration(days: 8 - now.weekday)),
      _ => DateTime.utc(now.year, now.month + 1, 1),
    };
    final left = end.difference(now);
    return left.inDays > 0 ? 'Resets in ${left.inDays}d ${left.inHours % 24}h' : 'Resets in ${left.inHours}h ${left.inMinutes % 60}m';
  }

  String get _title {
    final what = const {'wealth': 'Top gifters', 'charm': 'Top stars', 'rooms': 'Top rooms', 'families': 'Top families'}[_kind]!;
    return '$what · ${_periods.firstWhere((p) => p.$1 == _period).$2}';
  }

  String _name(Map<String, dynamic> r) => '${r[_people ? 'username' : 'name']}';

  void _open(Map<String, dynamic> r) {
    if (_people) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: r['user_id'] as String)));
    } else if (_kind == 'rooms') {
      openRoom(context, (r['id'] as num).toInt());
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen()));
    }
  }

  Widget _face(Map<String, dynamic> r, double size) {
    if (_people) {
      return Avatar(profile: {'username': r['username'], 'avatar_url': r['avatar_url'], 'avatar_preset': r['avatar_preset']}, size: size, decor: false);
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7A3FE0), Color(0xFF2A1258)])),
      child: Text(_name(r).isEmpty ? '?' : _name(r).characters.first.toUpperCase(), style: serif(size * .42)),
    );
  }

  Widget _score(Map<String, dynamic> r, Color c, double size) => Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset('assets/ui/x-gems.webp', width: size + 3, height: size + 3),
        const SizedBox(width: 3),
        Text(compact(r['score'] as num), style: jost(size, FontWeight.w900, c)),
      ]);

  Widget _tabs(List<String> labels, int index, ValueChanged<int> onTap, {bool small = false}) => Row(children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: i == index ? U.gg : null, color: i == index ? null : const Color(0xCC15101A), border: Border.all(color: const Color(0x18FFFFFF))),
                child: Text(labels[i], style: jost(12, FontWeight.w800, i == index ? U.dark : U.mute)),
              ),
            ),
          ),
      ]);

  /// The podium picture with the three frames standing on it, placed as in the prototype.
  Widget _podium(List<Map<String, dynamic>> top) => AspectRatio(
        aspectRatio: 1000 / 700,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          Widget frame(int i, double x, double width, double bottom) => Positioned(
                left: w * (x - width / 2),
                bottom: h * bottom,
                width: w * width,
                height: w * width,
                child: i >= top.length
                    ? const SizedBox()
                    : GestureDetector(
                        onTap: () => _open(top[i]),
                        child: Stack(alignment: Alignment.center, children: [
                          _face(top[i], w * width * .6),
                          IgnorePointer(child: Image.asset('assets/ui/rk-f${i + 1}.webp', fit: BoxFit.contain)),
                        ]),
                      ),
              );
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 0, right: 0, bottom: 0, child: Image.asset('assets/ui/rk-podium.webp', fit: BoxFit.fitWidth)),
            frame(1, .174, .275, .42),
            frame(2, .824, .275, .36),
            frame(0, .5, .34, .525),
          ]);
        }),
      );

  Widget _nameCard(List<Map<String, dynamic>> top, int i) => Expanded(
        child: i >= top.length
            ? const SizedBox()
            : GestureDetector(
                onTap: () => _open(top[i]),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xB315101A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: i == 0 ? const Color(0x99E8C47C) : const Color(0x30FFFFFF)),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_name(top[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w800)),
                    FittedBox(child: _score(top[i], const Color(0xFF7FF0CF), 11.5)),
                  ]),
                ),
              ),
      );

  Widget _hero(List<Map<String, dynamic>> top) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: cssGradient(160, const [Color(0xE63B1D5E), Color(0xE6140D1A)], const [0, 1]),
          border: Border.all(color: const Color(0x18FFFFFF)),
        ),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(_title, style: jost(14, FontWeight.w800))),
            Text(_resets, style: jost(11, FontWeight.w500, U.mute)),
          ]),
          if (top.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 34), child: Text('No gifts yet. Send one to get on the board.', textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute)))
          else ...[
            _podium(top),
            const SizedBox(height: 8),
            Row(children: [_nameCard(top, 1), _nameCard(top, 0), _nameCard(top, 2)]),
          ],
        ]),
      );

  Widget _row(Map<String, dynamic> r) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(r),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            SizedBox(width: 30, child: Text('${r['rank']}', textAlign: TextAlign.center, style: jost(14, FontWeight.w800, U.mute))),
            const SizedBox(width: 8),
            _face(r, 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(_name(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700)),
                const SizedBox(height: 2),
                _people ? LevelBadge(levelOf(r)) : Text('${r['sub']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w500, U.mute)),
              ]),
            ),
            _score(r, const Color(0xFFFFE3A0), 13),
          ]),
        ),
      );

  /// My own place, pinned at the bottom (people boards only).
  Widget? _mine(List<Map<String, dynamic>> rows) {
    if (!_people) return null;
    final i = rows.indexWhere((r) => r['user_id'] == myId);
    var note = 'Send a gift to get on the board';
    if (_kind == 'charm') note = 'Receive a gift to get on the board';
    if (i >= 0) {
      final rank = i + 1;
      // the next round place above me: top 1, 3, 10, 20, 30 ...
      final goal = rank <= 1 ? 0 : (rank <= 3 ? 1 : (rank <= 10 ? 3 : ((rank - 1) ~/ 10) * 10));
      if (goal == 0) {
        note = 'You are number one';
      } else {
        final more = (rows[goal - 1]['score'] as num) - (rows[i]['score'] as num) + 1;
        note = '${_kind == 'charm' ? 'Get' : 'Send'} ${compact(more)} more to reach Top $goal';
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xF23A2410), Color(0xF21C1520)]),
        border: Border.all(color: const Color(0x66E8C47C)),
      ),
      child: Row(children: [
        Text(i >= 0 ? '#${i + 1}' : '—', style: jost(14, FontWeight.w800, U.gold)),
        const SizedBox(width: 12),
        Avatar(profile: App.i.profile.value, size: 40, decor: false),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('You', style: jost(13.5, FontWeight.w800)),
            Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w500, U.mute)),
          ]),
        ),
        if (i >= 0) _score(rows[i], const Color(0xFFFFE3A0), 13),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, snap) {
          final done = snap.connectionState == ConnectionState.done;
          final rows = done ? snap.data ?? const <Map<String, dynamic>>[] : const <Map<String, dynamic>>[];
          return PageShell(
            title: 'Ranking',
            bottom: done && !snap.hasError ? _mine(rows) : null,
            children: [
              AuthSeg(labels: _labels, index: _kinds.indexOf(_kind).clamp(0, 3), gold: true, onChanged: (i) {
                _kind = _kinds[i];
                _load();
              }),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _tabs([for (final p in _periods) p.$2], _periods.indexWhere((p) => p.$1 == _period), (i) {
                  _period = _periods[i].$1;
                  _load();
                }, small: true),
              ),
              if (!done)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
              else if (snap.hasError)
                Padding(padding: const EdgeInsets.all(40), child: Text(errText(snap.error!), textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute)))
              else ...[
                _hero(rows.take(3).toList()),
                if (rows.length > 3)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: panel(22),
                    child: Column(children: [for (final r in rows.skip(3)) _row(r)]),
                  ),
              ],
            ],
          );
        },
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
