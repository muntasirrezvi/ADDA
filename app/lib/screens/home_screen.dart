import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/tour.dart' show tourEnabled;
import '../theme.dart';
import '../ui/home_view.dart';
import '../ui/search.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/home_fx.dart';
import 'social_vip.dart';
import 'inbox_screen.dart';
import 'day.dart';
import 'leaderboard_screen.dart';
import 'rewards.dart';
import 'events_screen.dart';
import 'profile_screen.dart';
import 'room_screen.dart';
import 'wallet_screen.dart';

/// Cached homepage extras (templates, themes) so other screens can use them.
class HomeData {
  static Map<String, dynamic> feed = {};
  static List<Map<String, dynamic>> get templates => List<Map<String, dynamic>>.from(feed['templates'] ?? const []);
  static List<Map<String, dynamic>> get themes => [
        for (final t in List<Map<String, dynamic>>.from(feed['themes'] ?? const []))
          // VIP 5 and above: Royal Stage comes with VIP
          if (t['id'] == 'royal_hall' && vipLevelOf(App.i.me.value) >= 5) {...t, 'owned': true, 'vip': true} else t,
      ];
  static String? templateImage(String? id) => templates.where((t) => t['id'] == id).map((t) => t['image_url'] as String?).firstOrNull;
  static Future<void> load() async {
    final r = await App.i.rpc('home_feed');
    feed = Map<String, dynamic>.from(r as Map);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onGoLive});
  final VoidCallback? onGoLive;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _rooms = <String, List<Map<String, dynamic>>>{};
  int _tab = 0;
  List<Map<String, dynamic>> _stars = [];
  List<Map> _eventSlides = [];
  Timer? _auto;

  static const _tabNames = ['Popular', 'New', 'Following', 'Bangla', 'Arabic', 'Music'];
  // the server tab behind each chip; Bangla, Arabic and Music filter the popular list
  static const _tabKeys = ['hot', 'new', 'following', 'hot', 'hot', 'hot'];

  @override
  void initState() {
    super.initState();
    _load();
    _auto = Timer.periodic(const Duration(seconds: 45), (_) => _loadRooms(_tabKeys[_tab], quiet: true));
    // pop the reward calendar once per app start when today's reward is waiting
    if (!_rewardShown) {
      _rewardShown = true;
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted && !tourEnabled) showDailyRewards(context, onlyIfReady: true);
      });
    }
  }

  static bool _rewardShown = false;

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    Days.load();
    try {
      await HomeData.load();
    } catch (_) {}
    if (mounted) setState(() {});
    await _loadRooms(_tabKeys[_tab]);
    try {
      final r = await fetchLeaderboard('charm', 'week', limit: 3);
      if (mounted) setState(() => _stars = r);
    } catch (_) {}
    try {
      final v = await App.i.rpc('event_banners');
      if (mounted && v is List) setState(() => _eventSlides = List<Map>.from(v));
    } catch (_) {}
  }

  Future<void> _loadRooms(String tab, {bool quiet = false}) async {
    try {
      final r = await App.i.rpc('home_rooms', {'p_tab': tab, 'p_limit': 60});
      _rooms[tab] = List<Map<String, dynamic>>.from(r as List);
      if (mounted) setState(() {});
    } catch (e) {
      if (!quiet && mounted) toast(context, errText(e), bad: true);
    }
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void _banner(Map<String, dynamic> b) {
    final a = (b['action'] as String?) ?? '';
    if (a.startsWith('room:')) {
      final id = int.tryParse(a.substring(5));
      if (id != null) openRoom(context, id);
    } else if (a.startsWith('topup')) {
      _open(const WalletScreen());
    } else if (a.startsWith('url:')) {
      launchUrl(Uri.parse(a.substring(4)), mode: LaunchMode.externalApplication);
    } else if (a == 'leaderboard') {
      _open(const LeaderboardScreen());
    } else if (a == 'events') {
      setState(() => _tab = 0);
    } else if (a == 'rooms') {
      toast(context, 'Join any room and send gifts to take part!');
    } else if (const {'wheel', 'tasks', 'family', 'vip', 'store', 'recharge', 'jackpot'}.contains(a)) {
      openEventAction(context, a);
    }
  }

  static Color _hex(Object? h, Color f) {
    if (h is! String || !h.startsWith('#') || h.length != 7) return f;
    return Color(int.parse('FF${h.substring(1)}', radix: 16));
  }

  Slide _colored(Color from, Color to, {required String tag, required String title, required String button, String? art, ImageProvider? image, VoidCallback? onTap}) => Slide(
        tag: tag,
        title: title,
        button: button,
        colors: [Color.lerp(to, Colors.black, .55)!, from, Color.lerp(to, Colors.white, .15)!],
        shadow: from,
        art: art,
        image: image,
        onTap: onTap,
      );

  List<Slide> _slides() {
    final banners = List<Map<String, dynamic>>.from(HomeData.feed['banners'] ?? const []);
    final out = <Slide>[
      for (final b in banners)
        _colored(
          _hex(b['color_from'], const Color(0xFF5B2C86)),
          _hex(b['color_to'], const Color(0xFFC48A3A)),
          tag: noEmoji('${b['subtitle'] ?? ''}'),
          title: noEmoji('${b['title'] ?? ''}'),
          button: '${b['cta_label'] ?? 'Open'}',
          art: (b['image_url'] as String?)?.isNotEmpty == true ? null : homeArtFor('${b['action'] ?? ''}', '${b['title']}'),
          image: (b['image_url'] as String?)?.isNotEmpty == true ? CachedNetworkImageProvider(b['image_url'] as String) : null,
          onTap: () => _banner(b),
        ),
      for (final e in _eventSlides)
        _colored(
          _hex((e['colors'] as List?)?.firstOrNull, const Color(0xFF2A3FD6)),
          _hex((e['colors'] as List?)?.lastOrNull, const Color(0xFF7B2FF0)),
          tag: noEmoji('${e['sub'] ?? ''}'),
          title: noEmoji('${e['title'] ?? ''}'),
          button: 'Open',
          art: homeArtFor('${e['action'] ?? ''}', '${e['title']}'),
          onTap: () => _banner({'action': e['action']}),
        ),
    ];
    if (out.isNotEmpty) return out;
    return [
      Slide(tag: 'RECHARGE EVENT', title: 'Recharge today, open free chests', button: 'Recharge now', colors: const [Color(0xFF3A2208), Color(0xFF9B6B1F), Color(0xFFFFD98A)], shadow: U.gold, art: 'assets/ui/gems.webp', onTap: () => _open(const WalletScreen())),
    ];
  }

  Face _face(Object? name, Object? url, Object? preset) => (size) => Avatar(profile: {'username': name, 'avatar_url': url, 'avatar_preset': preset}, size: size, decor: false);

  RoomTile _tile(Map<String, dynamic> r) {
    final id = (r['id'] as num).toInt();
    final image = r['cover_image'] as String? ?? HomeData.templateImage(r['cover_template'] as String?);
    return RoomTile(
      id: id,
      name: '${r['name']}',
      owner: '${r['owner_name']}',
      language: '${r['language']}',
      count: compact((r['listeners'] as num?) ?? 0),
      tag: r['featured'] == true ? 'TOP' : r['topic'] as String?,
      locked: r['locked'] == true,
      cover: image != null && image.startsWith('http') ? CachedNetworkImageProvider(image) : null,
      face: _face(r['owner_name'], r['owner_avatar'], r['owner_preset']),
      onTap: () => openRoom(context, id),
    );
  }

  List<Map<String, dynamic>>? get _list {
    final all = _rooms[_tabKeys[_tab]];
    if (all == null) return null;
    return switch (_tabNames[_tab]) {
      'Bangla' => all.where((r) => r['language'] == 'বাংলা').toList(),
      'Arabic' => all.where((r) => r['language'] == 'العربية').toList(),
      'Music' => all.where((r) => r['topic'] == 'Music').toList(),
      _ => all,
    };
  }

  @override
  Widget build(BuildContext context) {
    final events = List<Map<String, dynamic>>.from(HomeData.feed['events'] ?? const []);
    final hot = _rooms['hot'] ?? const <Map<String, dynamic>>[];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListenableBuilder(
        listenable: Listenable.merge([App.i.coins, App.i.unread]),
        builder: (context, _) => HomeView(
          coins: compact(App.i.coins.value),
          unread: App.i.unread.value > 0,
          slides: _slides(),
          quick: [
            Quick('assets/ui/trophy.webp', 'Ranking', () => _open(const LeaderboardScreen())),
            Quick('assets/ui/check.webp', 'Tasks', () => openEventAction(context, 'tasks')),
            Quick('assets/ui/checkin.webp', 'Check-in', () => showDailyRewards(context)),
            Quick('assets/ui/shieldfam.webp', 'Family', () => openEventAction(context, 'family')),
            Quick('assets/ui/bag.webp', 'Store', () => openEventAction(context, 'store')),
          ],
          extra: [
            const Padding(padding: EdgeInsets.only(top: 16), child: DayCards()),
            const LiveBagsStrip(),
            if (events.isNotEmpty) _Events(events: events, onChanged: _load),
          ],
          stars: [
            for (final r in _stars)
              Star('${r['username']}', compact(r['score'] as num), _face(r['username'], r['avatar_url'], r['avatar_preset']),
                  () => _open(ProfileScreen(userId: r['user_id'] as String))),
          ],
          live: [
            for (final r in hot.take(12)) LiveFace('${r['owner_name']}', _face(r['owner_name'], r['owner_avatar'], r['owner_preset']), () => openRoom(context, (r['id'] as num).toInt())),
          ],
          tabs: _tabNames,
          tab: _tab,
          onTab: (i) {
            setState(() => _tab = i);
            _loadRooms(_tabKeys[i]);
          },
          rooms: _list?.map(_tile).toList(),
          emptyText: _tabNames[_tab] == 'Following' ? 'Follow rooms you like and they show up here' : 'No live rooms yet. Start one!',
          onWallet: () => _open(const WalletScreen()),
          onSearch: () => _open(SearchScreen(rooms: hot)),
          onBell: () => _open(const NotificationsScreen()),
          onRanking: () => _open(const LeaderboardScreen(kind: 'charm')),
          onGoLive: widget.onGoLive,
          onSeeAll: () => setState(() => _tab = 0),
          onRefresh: _load,
        ),
      ),
    );
  }
}

class HomeBanners extends StatefulWidget {
  const HomeBanners({super.key, required this.banners, required this.onTap});
  final List<Map<String, dynamic>> banners;
  final void Function(Map<String, dynamic>) onTap;
  @override
  State<HomeBanners> createState() => _HomeBannersState();
}

class _HomeBannersState extends State<HomeBanners> {
  final _pc = PageController(viewportFraction: .92);
  Timer? _t;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_pc.hasClients || widget.banners.length < 2) return;
      _pc.animateToPage((_i + 1) % widget.banners.length, duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _pc.dispose();
    super.dispose();
  }

  Color _hex(String? h, Color f) {
    if (h == null || !h.startsWith('#') || h.length != 7) return f;
    return Color(int.parse('FF${h.substring(1)}', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      SizedBox(
        height: 150,
        child: PageView.builder(
          controller: _pc,
          itemCount: widget.banners.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) {
            final b = widget.banners[i];
            final img = b['image_url'] as String?;
            final action = '${b['action'] ?? ''}';
            final art = homeArtFor(action, '${b['title']}');
            final from = _hex(b['color_from'], C.ruby);
            final to = _hex(b['color_to'], C.bg);
            return GestureDetector(
              onTap: () => widget.onTap(b),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                child: img != null && img.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(fit: StackFit.expand, children: [
                          AnimatedBuilder(
                            animation: _pc,
                            builder: (_, child) {
                              final page = _pc.hasClients && _pc.position.haveDimensions ? (_pc.page ?? _i.toDouble()) : _i.toDouble();
                              return Transform.translate(offset: Offset((page - i) * 60, 0), child: Transform.scale(scale: 1.12, child: child));
                            },
                            child: CachedNetworkImage(imageUrl: img, fit: BoxFit.cover),
                          ),
                          LightSweep(period: 5, offset: i * 1.3),
                        ]),
                      )
                    : PremiumCard(
                        colors: [Color.lerp(from, Colors.white, .06)!, Color.lerp(to, Colors.black, .35)!],
                        shadow: from,
                        child: Stack(children: [
                          if (art != null)
                            Positioned(
                              right: 4,
                              top: 6,
                              bottom: 6,
                              width: 128,
                              child: IdleArt(phase: i.toDouble(), child: Image.asset(art, fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
                            ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(18, 10, art != null ? 128 : 18, 10),
                            // long titles shrink a little instead of overflowing
                            child: LayoutBuilder(builder: (_, box) => FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: box.maxWidth,
                                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(noEmoji('${b['title']}'), maxLines: 2, style: const TextStyle(fontSize: 20, height: 1.1, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -.3)),
                              if (b['subtitle'] != null) ...[
                                const SizedBox(height: 4),
                                HighlightText('${b['subtitle']}', maxLines: 2, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.25)),
                              ],
                              if (b['cta_label'] != null) ...[
                                const SizedBox(height: 10),
                                GoldPill(
                                  label: '${b['cta_label']}',
                                  small: true,
                                  icon: action == 'invite'
                                      ? Icons.card_giftcard
                                      : action.startsWith('topup')
                                          ? Icons.add_circle
                                          : Icons.emoji_events,
                                ),
                              ],
                            ]),
                              ),
                            )),
                          ),
                        ]),
                      ),
              ),
            );
          },
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < widget.banners.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.all(3),
            width: i == _i ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == _i ? C.gold : C.line, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    ]);
  }
}

class _Events extends StatelessWidget {
  const _Events({required this.events, required this.onChanged});
  final List<Map<String, dynamic>> events;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Section('Upcoming events'),
      SizedBox(
        height: 96,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: events.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final e = events[i];
            final at = DateTime.tryParse('${e['starts_at']}')?.toLocal();
            final going = e['me'] == true;
            return FadeSlideIn(index: i, child: Container(
              width: 240,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${e['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${e['room']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute, fontSize: 12)),
                    if (at != null) Text('${_day(at)} · ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')} · ${e['going']} going', style: const TextStyle(color: C.gold, fontSize: 11)),
                  ]),
                ),
                IconButton(
                  icon: Icon(going ? Icons.event_available : Icons.event, color: going ? C.emerald : C.gold),
                  onPressed: () => attempt(context, () async {
                    if (going) {
                      await db.from('event_rsvps').delete().eq('event_id', e['id']).eq('user_id', myId!);
                    } else {
                      await db.from('event_rsvps').insert({'event_id': e['id'], 'user_id': myId});
                    }
                    await onChanged();
                  }, ok: going ? 'Removed from your events' : 'We will remind you'),
                ),
              ]),
            ));
          },
        ),
      ),
    ]);
  }

  String _day(DateTime d) {
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) return 'Today';
    final t = now.add(const Duration(days: 1));
    if (d.year == t.year && d.month == t.month && d.day == t.day) return 'Tomorrow';
    return '${d.day}/${d.month}';
  }
}
