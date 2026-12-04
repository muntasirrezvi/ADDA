import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/room_screen.dart';
import '../services/active_room.dart';
import '../services/api.dart';
import 'common.dart';
import 'svga_player.dart';

/// App-wide flying banners: big gifts, lucky bags and room rockets from any room slide across the
/// top of every screen, with a "Go" button that jumps straight into that room.
class GlobalBanners extends StatefulWidget {
  const GlobalBanners({super.key, required this.navigator});
  final GlobalKey<NavigatorState> navigator;
  @override
  State<GlobalBanners> createState() => _GlobalBannersState();
}

class _GlobalBannersState extends State<GlobalBanners> with SingleTickerProviderStateMixin {
  RealtimeChannel? _ch;
  StreamSubscription<AuthState>? _auth;
  final _queue = <Map<String, dynamic>>[];
  Map<String, dynamic>? _now;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 6500));

  @override
  void initState() {
    super.initState();
    _auth = db.auth.onAuthStateChange.listen((s) {
      if (s.session != null) {
        _subscribe();
      } else {
        _unsubscribe();
      }
    });
    if (db.auth.currentSession != null) _subscribe();
    _c.addStatusListener((st) {
      if (st == AnimationStatus.completed) _next();
    });
  }

  void _subscribe() {
    if (_ch != null) return;
    _ch = db
        .channel('global_banners')
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'global_banners', callback: (p) => _add(p.newRecord))
        .subscribe();
  }

  void _unsubscribe() {
    final ch = _ch;
    _ch = null;
    if (ch != null) unawaited(db.removeChannel(ch));
  }

  void _add(Map<String, dynamic> row) {
    if (!mounted) return;
    // keep it calm: never pile up more than a few
    if (_queue.length >= 4) _queue.removeAt(0);
    _queue.add(row);
    if (_now == null) _next();
  }

  void _next() {
    if (!mounted) return;
    if (_queue.isEmpty) {
      setState(() => _now = null);
      return;
    }
    setState(() => _now = _queue.removeAt(0));
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _auth?.cancel();
    _unsubscribe();
    _c.dispose();
    super.dispose();
  }

  (List<Color>, String) _style(String kind) => switch (kind) {
        'rocket' => (const [Color(0xFFFF5A1F), Color(0xFF7A1FFF)], '🚀'),
        'rocket_soon' => (const [Color(0xFF1F8BFF), Color(0xFF7A1FFF)], '🔥'),
        'luckybag' => (const [Color(0xFFE0182F), Color(0xFFFFB020)], '🧧'),
        _ => (const [Color(0xFFB8860B), Color(0xFFFF3D8B)], '🎁'),
      };

  void _go() {
    final room = (_now?['room_id'] as num?)?.toInt();
    final ctx = widget.navigator.currentContext;
    if (room == null || ctx == null) return;
    _c.value = 1;
    openRoom(ctx, room);
  }

  /// Big-gift banner on the animated silver gift bar (svgastore.com free pack). The whole bar is the Go button.
  Widget _svgaBanner(BuildContext context, Map<String, dynamic> b, bool inRoom) {
    final w = MediaQuery.of(context).size.width;
    final canGo = b['room_id'] != null && !inRoom;
    return GestureDetector(
      onTap: canGo ? _go : null,
      child: SizedBox(
        width: w,
        height: w * 200 / 750,
        child: Stack(children: [
          const Positioned.fill(child: SvgaView(source: 'assets/svga/gift_banner.svga', loops: 0, sound: false, fit: BoxFit.contain)),
          Positioned(
            left: w * .13,
            right: w * .2,
            top: 0,
            bottom: w * .02,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${b['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Colors.white, shadows: [Shadow(color: Color(0xFF5A0A6E), blurRadius: 4)])),
                if ('${b['body'] ?? ''}'.isNotEmpty)
                  Text('${b['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.white, shadows: [Shadow(color: Color(0xFF5A0A6E), blurRadius: 4)])),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  /// Lucky Bag banner like Yari: flame-red bar, the sender's photo, the bag with its countdown, and Go.
  Widget _bagBanner(BuildContext context, Map<String, dynamic> b, bool inRoom) {
    final ends = DateTime.tryParse('${b['ends_at'] ?? ''}')?.toLocal();
    final sender = Profiles.get(b['user_id'] as String?);
    if (sender == null && b['user_id'] != null) Profiles.load([b['user_id'] as String?]).then((_) => mounted ? setState(() {}) : null);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFB020), Color(0xFFFF5A1F), Color(0xFFE0182F)]),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: const Color(0xFFFFE08A), width: 1.4),
            boxShadow: [BoxShadow(color: const Color(0xFFFF5A1F).withValues(alpha: .6), blurRadius: 16)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Avatar(profile: sender, size: 34, decor: false),
            const SizedBox(width: 6),
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${b['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Colors.white, shadows: [Shadow(color: Color(0xFF7A0A0A), blurRadius: 3)])),
                if ('${b['body'] ?? ''}'.isNotEmpty)
                  Text('${b['body']}'.replaceAll(RegExp(r' · opens in \d+s'), ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.white)),
              ]),
            ),
            const SizedBox(width: 4),
            // the bag with seconds until it opens
            SizedBox(
              width: 44,
              height: 40,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Image.asset('assets/games/luckybag.webp', width: 40, height: 40, errorBuilder: (_, __, ___) => const Text('🧧', style: TextStyle(fontSize: 26))),
                if (ends != null)
                  Positioned(
                    right: -2,
                    top: -4,
                    child: StreamBuilder<int>(
                      stream: Stream.periodic(const Duration(milliseconds: 500), (_) => ends.difference(DateTime.now()).inSeconds + 1),
                      builder: (_, snap) {
                        final left = snap.data ?? ends.difference(DateTime.now()).inSeconds + 1;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(color: const Color(0xFF7A0A0A), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white, width: 1)),
                          child: Text(left > 0 ? '$left' : 'OPEN', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
                        );
                      },
                    ),
                  ),
              ]),
            ),
            if (b['room_id'] != null && !inRoom) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: _go,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFF3B0), Color(0xFFFFC83A)]), borderRadius: BorderRadius.circular(20)),
                  child: const Text('Go', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF7A0A0A))),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _now;
    if (b == null) return const SizedBox.shrink();
    final (colors, icon) = _style('${b['kind']}');
    final inRoom = ActiveRoom.current.value?.id == (b['room_id'] as num?)?.toInt() && ActiveRoom.screenOpen.value;
    final top = MediaQuery.of(context).padding.top + 58;
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value;
          // fly in from the right, hold, fly out to the left
          final x = t < .15 ? 1 - Curves.easeOutCubic.transform(t / .15) : (t > .85 ? -Curves.easeInCubic.transform((t - .85) / .15) : 0.0);
          return FractionalTranslation(translation: Offset(x * 1.1, 0), child: child);
        },
        child: '${b['kind']}' == 'gift'
            ? _svgaBanner(context, b, inRoom)
            : '${b['kind']}' == 'luckybag'
                ? _bagBanner(context, b, inRoom)
                : Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white.withValues(alpha: .55), width: 1.2),
                boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .55), blurRadius: 16)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(icon, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${b['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Colors.white)),
                    if ('${b['body'] ?? ''}'.isNotEmpty)
                      Text('${b['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white)),
                  ]),
                ),
                if (b['room_id'] != null && !inRoom) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _go,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: Text('Go', style: TextStyle(fontWeight: FontWeight.w900, color: colors.first)),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
