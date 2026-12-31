import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show Sfx;

const pkRed = Color(0xFFE8344E);
const pkBlue = Color(0xFF2F6BFF);

/// Live PK state for one room (polled from the server; scores come from gifts).
class PkLive {
  PkLive(this.roomId);
  final int roomId;
  final state = ValueNotifier<Map<String, dynamic>?>(null);
  Timer? _poll, _soonT;
  Duration _skew = Duration.zero;
  Listenable? _pulse;

  /// Scores change only when a gift lands, so the bar reloads on the room's gift pulse.
  /// The slow timer is just a safety net (and catches the end of the battle).
  void start() {
    refresh();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      // with no PK running, look much less often; a start arrives on the pulse anyway
      if (active || DateTime.now().second < 20) refresh();
    });
  }

  /// Listens to the room's gift / PK pulse (see [ActiveRoom.giftPulse]).
  void attach(Listenable pulse) {
    if (identical(_pulse, pulse)) return;
    _pulse?.removeListener(_soon);
    _pulse = pulse..addListener(_soon);
  }

  void _soon() {
    _soonT?.cancel();
    _soonT = Timer(const Duration(milliseconds: 800), refresh);
  }

  void dispose() {
    _poll?.cancel();
    _soonT?.cancel();
    _pulse?.removeListener(_soon);
    state.dispose();
  }

  Future<void> refresh() async {
    try {
      final r = await App.i.rpc('pk_state', {'p_room': roomId});
      final m = r == null ? null : Map<String, dynamic>.from(r as Map);
      final now = DateTime.tryParse('${m?['now']}');
      if (now != null) _skew = now.difference(DateTime.now());
      state.value = m;
    } catch (_) {}
  }

  Duration get left {
    final end = DateTime.tryParse('${state.value?['ends_at']}');
    if (end == null) return Duration.zero;
    final d = end.difference(DateTime.now().add(_skew));
    return d.isNegative ? Duration.zero : d;
  }

  bool get active => state.value != null;
  bool get team => state.value?['mode'] == 'team';

  /// 'red', 'blue' or null for someone in the battle
  String? sideOf(String? uid) {
    final s = state.value;
    if (s == null || uid == null) return null;
    if ((s['red']['users'] as List? ?? const []).contains(uid)) return 'red';
    if ((s['blue']['users'] as List? ?? const []).contains(uid)) return 'blue';
    return null;
  }
}

/// The PK timer and scores. A 1 vs 1 gets the full-width split bar above the seats; a team battle
/// ([mid]) gets one line under the host, right between the two sides: supporters, red score, timer,
/// blue score, supporters. Each place shows only its own kind, so the room holds both.
class PkBar extends StatefulWidget {
  const PkBar({super.key, required this.pk, this.onStop, this.onBoost, this.mid = false});
  final bool mid;
  final PkLive pk;
  final VoidCallback? onStop;
  /// send a gift to this person (the first one on the side you boost)
  final ValueChanged<String>? onBoost;
  @override
  State<PkBar> createState() => _PkBarState();
}

class _PkBarState extends State<PkBar> with SingleTickerProviderStateMixin {
  Timer? _tick;
  late final _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200), animationBehavior: AnimationBehavior.preserve)..repeat(reverse: true);
  String? _shownWinner;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || widget.pk.team != widget.mid) return;
      setState(() {});
      final l = widget.pk.left;
      if (widget.pk.state.value?['status'] == 'playing' && l.inSeconds == 0) widget.pk.refresh();
      if (l.inSeconds > 0 && l.inSeconds <= 5) Sfx.play('tick', volume: .35);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: widget.pk.state,
      builder: (_, s, __) {
        if (s == null || (s['mode'] == 'team') != widget.mid) return const SizedBox.shrink();
        final rs = (s['red']['score'] as num).toInt(), bs = (s['blue']['score'] as num).toInt();
        final share = rs + bs == 0 ? .5 : rs / (rs + bs);
        final left = widget.pk.left;
        final done = s['status'] == 'done';
        final winner = s['winner'] as String?;
        if (done && winner != null && _shownWinner != '${s['id']}') {
          _shownWinner = '${s['id']}';
          Sfx.play('win');
        }
        final top = List<Map>.from(s['top'] as List? ?? const []);
        final redTop = top.where((t) => t['side'] == 'red').take(3).toList();
        final blueTop = top.where((t) => t['side'] == 'blue').take(3).toList();
        final timer = _timer(done, left);
        void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => PkScreen(pk: widget.pk, onBoost: widget.onBoost)));
        if (widget.mid) {
          return GestureDetector(behavior: HitTestBehavior.opaque, onTap: open, child: _midLine(rs, bs, done ? _result(winner) : timer, redTop, blueTop));
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 26,
              width: double.infinity,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                // split bar
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: LayoutBuilder(builder: (context, box) {
                      final w = box.maxWidth;
                      return TweenAnimationBuilder<double>(
                        tween: Tween(end: share.clamp(.06, .94).toDouble()),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => Stack(children: [
                          Positioned(left: 0, top: 0, bottom: 0, width: w * v, child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFB0122B), pkRed, Color(0xFFFF7A8A)])))),
                          Positioned(right: 0, top: 0, bottom: 0, width: w * (1 - v), child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF7AA8FF), pkBlue, Color(0xFF1A3ACF)])))),
                          // spark at the meeting point
                          Positioned(
                            left: w * v - 10,
                            top: 0,
                            bottom: 0,
                            width: 20,
                            child: AnimatedBuilder(
                              animation: _glow,
                              builder: (_, __) => Container(decoration: BoxDecoration(gradient: RadialGradient(colors: [Colors.white.withValues(alpha: .6 + .4 * _glow.value), Colors.white.withValues(alpha: 0)]))),
                            ),
                          ),
                        ]),
                      );
                    }),
                  ),
                ),
                Positioned(left: 10, child: Text(compact(rs), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, shadows: [Shadow(color: Colors.black54, blurRadius: 3)]))),
                Positioned(right: 10, child: Text(compact(bs), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, shadows: [Shadow(color: Colors.black54, blurRadius: 3)]))),
                timer,
              ]),
            ),
            if (redTop.isNotEmpty || blueTop.isNotEmpty || done)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  for (final (i, t) in redTop.indexed) Padding(padding: const EdgeInsets.only(right: 3), child: _supporter(t, pkRed, i)),
                  Expanded(
                    child: done
                        ? Center(child: _result(winner))
                        : const SizedBox.shrink(),
                  ),
                  for (final (i, t) in blueTop.reversed.indexed) Padding(padding: const EdgeInsets.only(left: 3), child: _supporter(t, pkBlue, blueTop.length - 1 - i)),
                ]),
              ),
          ]),
        ),
        );
      },
    );
  }

  Widget _timer(bool done, Duration left) => GestureDetector(
        onLongPress: widget.onStop,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .65),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFFD36B), width: 1.2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [pkRed, Color(0xFFFFD36B), pkBlue]).createShader(r),
              child: const Text('PK', style: TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: 14, color: Colors.white)),
            ),
            const SizedBox(width: 5),
            Text(
              done ? 'END' : '${left.inMinutes.toString().padLeft(2, '0')}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: !done && left.inSeconds <= 10 ? const Color(0xFFFF8A80) : Colors.white),
            ),
          ]),
        ),
      );

  /// The team battle's line. The middle item sits exactly on the split between the sides.
  Widget _midLine(int rs, int bs, Widget middle, List<Map> redTop, List<Map> blueTop) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        child: LayoutBuilder(builder: (context, box) {
          // a narrow phone keeps only each side's best supporter
          final most = box.maxWidth < 370 ? 1 : 3;
          Widget score(int v, Color c, Alignment at) => Expanded(
                child: Align(
                  alignment: at,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10)),
                    child: Text(compact(v), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white)),
                  ),
                ),
              );
          return SizedBox(
            height: 26,
            child: Row(children: [
              SizedBox(
                width: most * 25,
                child: Row(children: [for (final (i, t) in redTop.take(most).indexed) Padding(padding: const EdgeInsets.only(right: 3), child: _supporter(t, pkRed, i))]),
              ),
              score(rs, pkRed, Alignment.centerRight),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: middle),
              score(bs, pkBlue, Alignment.centerLeft),
              SizedBox(
                width: most * 25,
                child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [for (final (i, t) in blueTop.take(most).toList().reversed.indexed) Padding(padding: const EdgeInsets.only(left: 3), child: _supporter(t, pkBlue, blueTop.take(most).length - 1 - i))]),
              ),
            ]),
          );
        }),
      );

  Widget _supporter(Map t, Color c, int rank) => Stack(clipBehavior: Clip.none, children: [
        Avatar(profile: Profiles.get(t['user_id'] as String?), size: 22, ring: c),
        Positioned(
          bottom: -3,
          right: -3,
          child: Container(
            width: 12,
            height: 12,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1)),
            child: Text('${rank + 1}', style: const TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900)),
          ),
        ),
      ]);

  Widget _result(String? w) {
    final label = w == 'draw' ? 'DRAW 🤝' : w == 'red' ? 'RED WINS 🏆' : 'BLUE WINS 🏆';
    final col = w == 'red' ? pkRed : w == 'blue' ? pkBlue : C.gold;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .3, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: BoxDecoration(gradient: LinearGradient(colors: [col, Color.lerp(col, Colors.black, .4)!]), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFFD36B))),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1)),
      ),
    );
  }
}

/// Red/blue halves behind the seat grid during a team PK.
class PkSeatTint extends StatelessWidget {
  const PkSeatTint({super.key, required this.pk});
  final PkLive pk;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: pk.state,
        builder: (_, s, __) {
          if (s == null || s['mode'] != 'team') return const SizedBox.shrink();
          // Yari-style battle field: deep red half and deep blue half, a glowing split line and a VS badge
          return IgnorePointer(
            child: Stack(children: [
              Row(children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [pkRed.withValues(alpha: .62), const Color(0xFF8A1A6A).withValues(alpha: .42)]),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(16)),
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [pkBlue.withValues(alpha: .62), const Color(0xFF3A2AAF).withValues(alpha: .42)]),
                    ),
                  ),
                ),
              ]),
              Center(
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.white, Colors.transparent]),
                    boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: .7), blurRadius: 10)],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [pkRed, pkBlue]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFFD36B), width: 1.4),
                  ),
                  child: const Text('VS', style: TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: 12, color: Colors.white)),
                ),
              ),
            ]),
          );
        },
      );
}

/// Choose team PK or 1 vs 1 and the length.
Future<Map<String, dynamic>?> showPkSetup(BuildContext context, List<String> seated) {
  var mode = 'team';
  var mins = 5;
  final pick = <String>[];
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget modeCard(String id, String title, String sub, IconData icon) => Expanded(
            child: GestureDetector(
              onTap: () => set(() => mode = id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: mode == id ? const LinearGradient(colors: [pkRed, pkBlue]) : null,
                  color: mode == id ? null : C.card,
                  border: Border.all(color: mode == id ? const Color(0xFFFFD36B) : C.line),
                ),
                child: Column(children: [
                  Icon(icon, color: Colors.white),
                  const SizedBox(height: 4),
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                ]),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Start a PK', style: serif(22), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            const Text('Gifts received during the battle are the score. The side with more wins.', textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 12)),
            const SizedBox(height: 12),
            Row(children: [
              modeCard('team', 'Team PK', 'Left seats red\nvs right seats blue', Icons.groups),
              const SizedBox(width: 10),
              modeCard('solo', '1 vs 1', 'Pick two people\non the mic', Icons.person),
            ]),
            if (mode == 'solo') ...[
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                for (final id in seated)
                  GestureDetector(
                    onTap: () => set(() {
                      if (pick.contains(id)) {
                        pick.remove(id);
                      } else if (pick.length < 2) {
                        pick.add(id);
                      }
                    }),
                    child: Column(children: [
                      Avatar(profile: Profiles.get(id), size: 50, ring: pick.contains(id) ? (pick.indexOf(id) == 0 ? pkRed : pkBlue) : null),
                      SizedBox(width: 62, child: Text('${Profiles.get(id)?['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))),
                    ]),
                  ),
              ]),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
              for (final m in const [1, 3, 5, 10, 15])
                ChoiceChip(label: Text('$m min'), selected: mins == m, selectedColor: C.gold, onSelected: (_) => set(() => mins = m)),
            ]),
            const SizedBox(height: 14),
            GoldButton(
              label: 'START PK',
              icon: Icons.bolt,
              onTap: mode == 'solo' && pick.length < 2
                  ? () => toast(ctx, 'Pick two people', bad: true)
                  : () => Navigator.pop(ctx, {'mode': mode, 'minutes': mins, if (mode == 'solo') 'a': pick[0], if (mode == 'solo') 'b': pick[1]}),
            ),
          ]),
        ),
      );
    }),
  );
}


/// The prototype's PK page: Team Blue against Team Pink, the time left, the score bar,
/// each side's top gifters and a Boost button for each side.
class PkScreen extends StatefulWidget {
  const PkScreen({super.key, required this.pk, this.onBoost});
  final PkLive pk;
  final ValueChanged<String>? onBoost;
  @override
  State<PkScreen> createState() => _PkScreenState();
}

class _PkScreenState extends State<PkScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String get _clock {
    final l = widget.pk.left;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.inMinutes)}:${two(l.inSeconds % 60)}';
  }

  Widget _team(List users, String label, List<Color> ring) {
    final uid = users.isEmpty ? null : '${users.first}';
    final p = Profiles.get(uid);
    return Expanded(
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: ring)),
          child: Avatar(profile: p, size: 84, decor: false),
        ),
        const SizedBox(height: 8),
        Text(users.length > 1 ? '${p?['username'] ?? '…'} +${users.length - 1}' : '${p?['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(fontSize: 11, color: C.mute)),
      ]),
    );
  }

  Widget _column(List<Map> rows) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x14FFFFFF))),
          child: Column(children: [
            if (rows.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('No gifts yet', style: TextStyle(color: C.mute, fontSize: 12))),
            for (final (i, t) in rows.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(children: [
                  SizedBox(width: 16, child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
                  const SizedBox(width: 6),
                  Avatar(profile: Profiles.get('${t['user_id']}'), size: 30, decor: false),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${Profiles.get('${t['user_id']}')?['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                      Row(children: [
                        Image.asset('assets/ui/x-coin.webp', width: 11, height: 11),
                        const SizedBox(width: 3),
                        Text(compact((t['total'] as num).toInt()), style: const TextStyle(fontSize: 11, color: C.mute)),
                      ]),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      );

  Widget _boost(String label, String art, List<Color> colors, String? uid) => Expanded(
        child: GestureDetector(
          onTap: uid == null || widget.onBoost == null
              ? null
              : () {
                  Navigator.pop(context);
                  widget.onBoost!(uid);
                },
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/ui/$art.webp', width: 26, height: 26),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0B0712),
        body: ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: widget.pk.state,
          builder: (_, s, __) {
            if (s == null) return const Center(child: Text('The PK has ended', style: TextStyle(color: C.mute)));
            final blue = List.from(s['blue']['users'] as List? ?? const []), red = List.from(s['red']['users'] as List? ?? const []);
            unawaited(Profiles.load([...blue, ...red, for (final t in (s['top'] as List? ?? const [])) (t as Map)['user_id']].map((e) => '$e').toList()));
            final bs = (s['blue']['score'] as num).toInt(), rs = (s['red']['score'] as num).toInt();
            final share = rs + bs == 0 ? .5 : bs / (rs + bs);
            final top = List<Map>.from(s['top'] as List? ?? const []);
            final done = s['status'] == 'done';
            return Stack(children: [
              Positioned.fill(
                child: Row(children: [
                  Expanded(child: Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1F3F9A), Color(0xFF0B0712)])))),
                  Expanded(child: Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF9A1F4F), Color(0xFF0B0712)])))),
                ]),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  child: Column(children: [
                    Row(children: [
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.chevron_left_rounded, size: 30)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(color: const Color(0x88000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x33FFFFFF))),
                        child: Text(done ? 'Ended' : _clock, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                      ),
                      const Spacer(),
                      Image.asset('assets/ui/x-trophy.webp', width: 30, height: 30),
                      const SizedBox(width: 10),
                    ]),
                    const SizedBox(height: 18),
                    Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      _team(blue, 'Team Blue', const [Color(0xFFD8F3FF), Color(0xFF3FA9FF), Color(0xFF123A8A)]),
                      Image.asset('assets/ui/x-swords.webp', width: 70, height: 70),
                      _team(red, 'Team Pink', const [Color(0xFFFFC2EC), Color(0xFFFF4F7B), Color(0xFF7A0F2C)]),
                    ]),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: SizedBox(
                        height: 34,
                        child: Row(children: [
                          Expanded(
                            flex: (share * 1000).round().clamp(150, 850),
                            child: Container(
                              color: const Color(0xFF3F7BFF),
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.only(left: 14),
                              child: Text(grouped(bs), style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ),
                          Expanded(
                            flex: 1000 - (share * 1000).round().clamp(150, 850),
                            child: Container(
                              color: const Color(0xFFFF4F7B),
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 14),
                              child: Text(grouped(rs), style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _column(top.where((t) => t['side'] == 'blue').take(3).toList()),
                          const SizedBox(width: 10),
                          _column(top.where((t) => t['side'] == 'red').take(3).toList()),
                        ]),
                      ),
                    ),
                    if (!done)
                      Row(children: [
                        _boost('Boost Blue', 'x-rocket', const [Color(0xFF1F4FD6), Color(0xFF7FD3FF)], blue.isEmpty ? null : '${blue.first}'),
                        const SizedBox(width: 10),
                        _boost('Boost Pink', 'me-rose', const [Color(0xFFFF8AA5), Color(0xFFE0144E)], red.isEmpty ? null : '${red.first}'),
                      ]),
                  ]),
                ),
              ),
            ]);
          },
        ),
      );
}
