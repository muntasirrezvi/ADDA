import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../services/active_room.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/level_up.dart';
import 'create_room.dart';
import 'games_tab.dart';
import 'home_screen.dart';
import 'inbox_screen.dart';
import 'post_create.dart';
import 'profile_screen.dart';
import 'reel_create.dart';
import 'moments_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  bool _fabWide = true;
  StreamSubscription<Map<String, dynamic>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = App.i.notifications.stream.listen((n) {
      if (!mounted) return;
      final type = (n['data'] as Map?)?['type'];
      if (type == 'call') return; // the call screen handles this
      // level up: the big celebration with what this level gave
      if (type == 'level') {
        final lv = ((n['data'] as Map)['level'] as num?)?.toInt();
        if (lv != null) showLevelUp(context, lv);
        return;
      }
      if (type == 'level_reward' && (n['data'] as Map)['kind'] == 'level') return; // shown inside the celebration
      // gifts sent to you inside the room you are in already show in the room chat: no extra pop-up
      if (type == 'gift' && ActiveRoom.screenOpen.value) return;
      _topToast(n);
    });
  }

  OverlayEntry? _toast;
  Timer? _toastTimer;

  /// A small pill at the top that slides down, stays ~2.5 s and goes away by itself. It sits above the
  /// app bar area so the room's bottom bar, chat box and buttons stay usable; tap it to close it.
  void _topToast(Map<String, dynamic> n) {
    _toastTimer?.cancel();
    _toast?.remove();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry e;
    e = OverlayEntry(builder: (ctx) => _TopToast(n: n, onClose: () {
          if (_toast == e) {
            e.remove();
            _toast = null;
          }
        }));
    _toast = e;
    overlay.insert(e);
    _toastTimer = Timer(const Duration(milliseconds: 2800), () {
      if (_toast == e) {
        e.remove();
        _toast = null;
      }
    });
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _toast?.remove();
    _sub?.cancel();
    super.dispose();
  }

  void _create() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Create', style: serif(22)),
            const SizedBox(height: 14),
            _CreateTile(icon: Icons.mic_external_on, title: 'Start a voice room', sub: 'Host a party, choose a cover and theme', onTap: () {
              Navigator.pop(ctx);
              openCreateRoom(context);
            }),
            const SizedBox(height: 10),
            _CreateTile(icon: Icons.videocam, title: 'Make a reel', sub: 'Record with music or upload a video from your phone', onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ReelCreateScreen()));
            }),
            const SizedBox(height: 10),
            _CreateTile(icon: Icons.dynamic_feed, title: 'Share a post', sub: 'Write something and add a photo if you like — shows in Moments', onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const PostCreateScreen(photo: false)));
            }),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomeScreen(),
      MomentsScreen(active: _tab == 1),
      GamesTab(openRooms: () => setState(() => _tab = 0)),
      const InboxScreen(),
      const MeScreen(),
    ];
    return Scaffold(
      body: NotificationListener<UserScrollNotification>(
        // the Create button shrinks to a round + while scrolling down, so it does not cover room cards
        onNotification: (n) {
          final down = n.direction == ScrollDirection.reverse;
          final up = n.direction == ScrollDirection.forward;
          if ((down && _fabWide) || (up && !_fabWide)) setState(() => _fabWide = up);
          return false;
        },
        child: IndexedStack(index: _tab, children: pages),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _create,
              backgroundColor: C.gold,
              foregroundColor: const Color(0xFF1A1206),
              isExtended: _fabWide,
              icon: const Icon(Icons.add),
              label: const Text('Create', style: TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      bottomNavigationBar: ValueListenableBuilder<int>(
        valueListenable: App.i.unread,
        builder: (context, unread, _) => NavigationBar(
          selectedIndex: _tab,
          height: 66,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.mic_none), selectedIcon: Icon(Icons.mic), label: 'Rooms'),
            const NavigationDestination(icon: Icon(Icons.auto_awesome_mosaic_outlined), selectedIcon: Icon(Icons.auto_awesome_mosaic), label: 'Moments'),
            const NavigationDestination(icon: Icon(Icons.sports_esports_outlined), selectedIcon: Icon(Icons.sports_esports), label: 'Games'),
            NavigationDestination(
              icon: Badge(isLabelVisible: unread > 0, label: Text(unread > 99 ? '99+' : '$unread'), child: const Icon(Icons.chat_bubble_outline)),
              selectedIcon: const Icon(Icons.chat_bubble),
              label: 'Inbox',
            ),
            const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
          ],
        ),
      ),
    );
  }
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.icon, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(gradient: C.goldGrad, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: const Color(0xFF1A1206)),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(sub, style: const TextStyle(color: C.mute, fontSize: 12)),
              ])),
              const Icon(Icons.chevron_right, color: C.mute),
            ]),
          ),
        ),
      );
}


class _TopToast extends StatelessWidget {
  const _TopToast({required this.n, required this.onClose});
  final Map<String, dynamic> n;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final gift = (n['data'] as Map?)?['type'] == 'gift';
    return Positioned(
      top: top + 6,
      left: 0,
      right: 0,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutBack,
          builder: (_, v, child) => Transform.translate(offset: Offset(0, -40 * (1 - v)), child: Opacity(opacity: v.clamp(0, 1), child: child)),
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: onClose,
              child: Container(
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .86),
                padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xEE2A1A4A), Color(0xEE1A1030)]),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0x66FFC94A)),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 3))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: C.gold.withValues(alpha: .18)),
                    child: Icon(gift ? Icons.card_giftcard : Icons.notifications_active, color: C.gold, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('${n['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white)),
                      if (n['body'] != null)
                        Text('${n['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE3A0), fontSize: 11.5)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
