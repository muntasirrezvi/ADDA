// Your own Me tab: gathers the numbers and hands them to the pieces in ui/me_view.dart.
import 'visitors_screen.dart';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api.dart';
import '../services/presence.dart';
import '../ui/couple.dart';
import '../ui/me_view.dart';
import '../ui/profile_kit.dart';
import '../ui/tokens.dart';
import '../widgets/badges.dart';
import '../widgets/common.dart';
import '../widgets/gift_fx.dart';
import '../widgets/medals.dart';
import '../widgets/styles.dart';
import '../widgets/entry_fx.dart' show entranceThumb;
import 'agent_desk.dart';
import 'avatar_studio.dart';
import 'badge_wall.dart';
import 'bd_screen.dart';
import 'cp_screen.dart';
import 'diamond_tasks.dart';
import 'events_screen.dart';
import 'gala_screen.dart';
import 'family_screen.dart';
import 'games_tab.dart';
import 'gift_wall.dart';
import 'help_screen.dart';
import 'history_screen.dart';
import 'host_center.dart';
import 'leaderboard_screen.dart';
import 'level_wealth.dart';
import 'mod_panel.dart';
import 'pay_numbers.dart';
import 'plus_screen.dart';
import 'profile_screen.dart';
import 'reel_menu.dart';
import 'reels_screen.dart';
import 'rewards.dart';
import 'showcase.dart';
import 'social_vip.dart';
import 'people_screen.dart';
import 'store_screen.dart';
import 'tasks_screen.dart';
import 'wallet_screen.dart';
import 'wallet_tools.dart';
import 'withdraw_screen.dart';
import 'my_salary.dart';

const _medalList = [
  ('trophy', 'Top gifter', 'top_gifter'), ('medal', 'Veteran', 'veteran'), ('cphearts', 'Sweet couple', 'sweet_couple'), ('mic', 'Mic star', 'mic_star'),
  ('crown', 'Room king', 'room_king'), ('check', 'Task master', 'task_master'), ('giftbox', 'Big giver', 'big_giver'), ('rocket', 'Rocket man', 'rocket_man'),
  ('galaxy', 'Galaxy', 'galaxy'), ('swords', 'PK champion', 'pk_champion'), ('chest', 'Treasure hunter', 'treasure_hunter'), ('crystal', 'Diamond host', 'diamond_host'),
];

class MePage extends StatefulWidget {
  const MePage({super.key, required this.profile, required this.followers, required this.following, required this.reels, required this.onRefresh, this.sample});
  /// fixed data for the picture test; the app leaves this empty and asks the server
  final Map<String, Map<String, dynamic>>? sample;
  final Map<String, dynamic> profile;
  final int followers, following;
  final List<Map<String, dynamic>> reels;
  final Future<void> Function() onRefresh;
  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  Map<String, dynamic> _level = {}, _wealth = {}, _medals = {}, _gifts = {}, _rel = {}, _visits = {}, _items = {};
  int _tab = 0;
  List<Map<String, dynamic>>? _liked;
  Map<String, dynamic> _cp = {};
  /// a CS team member is an ordinary user with a salary
  bool _salaried = false;
  Map<String, dynamic>? _mate;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _rpc(String name, [Map<String, dynamic>? args]) async {
    try {
      final v = await App.i.rpc(name, args);
      return v is Map ? Map<String, dynamic>.from(v) : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _load() async {
    final fixed = widget.sample;
    if (fixed != null) {
      _level = fixed['level_info'] ?? {};
      _wealth = fixed['wealth_info'] ?? {};
      _medals = fixed['user_medals'] ?? {};
      _gifts = fixed['gift_wall'] ?? {};
      _rel = fixed['rel_list'] ?? {};
      _visits = fixed['my_visitors'] ?? {};
      _items = fixed['user_showcase'] ?? {};
      return;
    }
    final id = '${widget.profile['id']}';
    final r = await Future.wait([
      _rpc('level_info'),
      _rpc('wealth_info'),
      _rpc('user_medals', {'p_user': id}),
      _rpc('gift_wall', {'p_user': id}),
      _rpc('rel_list'),
      _rpc('my_visitors'),
      _rpc('user_showcase', {'p_user': id}),
    ]);
    if (!mounted) return;
    setState(() {
      _level = r[0];
      _wealth = r[1];
      _medals = r[2];
      _gifts = r[3];
      _rel = r[4];
      _visits = r[5];
      _items = r[6];
    });
    await _loadCp(id);
    if (widget.profile['role'] == 'user') {
      final pay = await _rpc('my_pay');
      if (mounted) setState(() => _salaried = pay['role'] != null);
    }
  }

  /// the same couple others see on this profile
  Future<void> _loadCp(String id) async {
    final cp = await _rpc('cp_info', {'p_user': id});
    if (cp.isEmpty) return;
    final other = cpPartner(cp);
    Map<String, dynamic>? mate;
    try {
      mate = other == null ? null : await Profiles.fetch(other, fresh: true);
    } catch (_) {
      return;
    }
    if (mounted) {
      setState(() {
        _cp = cp;
        _mate = mate;
      });
    }
  }

  void _openMate() => _go(ProfileScreen(userId: '${_mate!['id']}'));

  Future<void> _refresh() async {
    await Future.wait([widget.onRefresh(), _load()]);
  }

  Future<void> _go(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    if (mounted) await _refresh();
  }

  Future<void> _showLiked() async {
    setState(() => _tab = 1);
    if (_liked != null) return;
    try {
      final ids = [for (final r in await db.from('reel_likes').select('reel_id').eq('user_id', myId!).limit(60)) r['reel_id']];
      final list = ids.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await db
              .from('reels')
              .select('*, user:profiles!reels_user_id_fkey(id, username, avatar_url, avatar_preset), track:music_tracks(id, title, artist, audio_url)')
              .inFilter('id', ids)
              .eq('status', 'active'));
      if (mounted) setState(() => _liked = list);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  List<Map> _list(Object? v) => (v is List ? v : const []).whereType<Map>().toList();
  num _num(Object? v, [num or = 0]) => v is num ? v : or;

  void _share() => SharePlus.instance.share(ShareParams(text: 'Find me on Adda: ${widget.profile['username']} (ID ${shownId(widget.profile) ?? ''})'));

  Widget _face(Map<String, dynamic> p, double size) => Avatar(profile: p, size: size, ring: const Color(0xFFFF8FBF), decor: false);

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final role = '${p['role'] ?? ''}';
    final level = _num(_level['level'], levelOf(p)).toInt();
    final wl = _num(_wealth['level'], _num(p['wealth_level'], 1)).toInt();
    final cp = _rel['cp'] is Map ? Map<String, dynamic>.from(_rel['cp'] as Map) : null;
    final friends = _list(_rel['friends']);
    final plus = DateTime.tryParse('${p['plus_until'] ?? ''}')?.isAfter(DateTime.now()) ?? false;
    final vip = vipLevelOf(p);
    final medals = _list(_medals['medals']);
    final won = {for (final m in medals) if (_num(m['stars']) > 0) '${m['id']}'};
    final gifts = _list(_gifts['gifts']);
    final visitors = _num(_visits['total']).toInt();
    final xp = _num(_level['xp']), xpFrom = _num(_level['this_at']), xpTo = _num(_level['next_at']);
    final spent = _num(_wealth['spent']), wFrom = _num(_wealth['this_level_at']), wTo = _num(_wealth['next_level_at']);
    double part(num v, num a, num b) => b > a ? ((v - a) / (b - a)).toDouble() : 0;
    final incoming = _list(_rel['incoming']);
    final agent = role == 'agent' || (role == 'admin' && p['is_owner'] == true);
    final id = shownId(p);

    final badges = <MeBadge>[
      if (vip > 0) MeBadge('assets/ui/x-vipbadge.webp', vipLabel(vip), const [Color(0xFF8A4AD8), Color(0xFF2E1260)], onTap: () => _go(const PremiumScreen())),
      MeBadge('assets/ui/x-coinstack.webp', 'Wealth $wl', const [Color(0xFFC8901C), Color(0xFF5A3A06)], onTap: () => _go(const LevelWealthScreen(wealth: true))),
      if (p['family_tag'] != null) MeBadge('assets/ui/x-shieldfam.webp', '${p['family_tag']}', const [Color(0xFFD83A68), Color(0xFF5A1030)], onTap: () => _go(const FamilyScreen())),
      if (cp != null) MeBadge('assets/ui/x-cphearts.webp', 'CP · ${cp['username']}', const [Color(0xFF6A5AE0), Color(0xFF22186A)], onTap: () => _go(const CpScreen())),
      if (plus) MeBadge('assets/ui/pl-badge.webp', 'Adda Plus', const [Color(0xFF2A8AC0), Color(0xFF0C2C50)], onTap: () => _go(const PlusScreen())),
      if (level >= 5) MeBadge(level >= 15 ? 'assets/ui/lv-wing.webp' : 'assets/ui/lv-star.webp', level >= 15 ? 'Golden Wing' : 'Star', const [Color(0xFF3AA878), Color(0xFF0E4030)], onTap: () => _go(const LevelWealthScreen())),
    ].take(5).toList();

    final mine = <(Widget, String, String, Color)>[
      for (final kind in const ['frame', 'entrance'])
        for (final it in _list(_items[kind]).take(2))
          (
            meImg(kind == 'entrance' ? entranceThumb('${it['id']}') : 'assets/store/${it['id']}.webp', w: 62, h: 56),
            '${it['name'] ?? ''}',
            kind == 'frame' ? 'Frame' : 'Entrance',
            kind == 'frame' ? const Color(0xFF8A6214) : const Color(0xFF8E2350),
          ),
    ];

    final tiles = <MeTile>[
      MeTile('x-check', 'Tasks', 'Earn daily', const Color(0xFF1F9A7A), () => _go(const TasksScreen())),
      MeTile('x-calendar', 'Daily reward', 'Free coins', const Color(0xFFC07A1C), () => showDailyRewards(context)),
      MeTile('x-trophy', 'Ranking', 'Top users', const Color(0xFFB0567A), () => _go(const LeaderboardScreen())),
      MeTile('x-shieldfam', 'Family', '${p['family_tag'] ?? 'Join one'}', const Color(0xFF4A5AD0), () => _go(const FamilyScreen())),
      if (isStaffRole(role))
        MeTile('x-cash', 'Send', 'Coins', const Color(0xFF2A9A58), () => _go(const SendScreen()))
      else
        MeTile('x-handshake', 'Invite', '10% reward', const Color(0xFF2A9A58), () => _go(const ReferralScreen())),
      MeTile('x-giftbox', 'Gift wall', '${compact(_num(_gifts['count']))} gifts', const Color(0xFFB03A6A), () => _go(GiftWallScreen(userId: '${p['id']}'))),
      MeTile('x-cphearts', 'CP', cp == null ? 'Find one' : '${cp['username']}', const Color(0xFFC83A5A), () => _go(const CpScreen()), badge: incoming.isEmpty ? null : '${incoming.length}'),
      MeTile('x-crystal', 'AI avatar', 'Make yours', const Color(0xFF7A3AD0), () => _go(const AvatarStudio())),
      App.i.feature('gala')
          ? MeTile('em-trophycup', 'Event', 'Weekend Gala', const Color(0xFF2A7AC0), () => _go(const GalaScreen()))
          : MeTile('x-megaphone', 'Events', 'Win prizes', const Color(0xFF2A7AC0), () => _go(const RechargeEventScreen())),
      MeTile('x-mic', 'Host center', 'Weekly goal', const Color(0xFF8A4AC0), () => _go(const HostCenterScreen())),
      MeTile('x-controller', 'Games', 'Play now', const Color(0xFF5A5AE0), () => _go(GamesTab(openRooms: () => Navigator.pop(context)))),
      MeTile('x-gems', 'Earn diamonds', 'Premium', const Color(0xFF2A90B0), () => _go(const DiamondTasksScreen())),
    ];

    final account = <(String, String, String, VoidCallback)>[
      ('x-receipt', 'Coin & diamond history', 'Purchases, gifts, games', () => _go(const HistoryScreen())),
      ('x-vipcard', 'Profile visitors', 'Who checked your profile', () => _go(const VisitorsScreen())),
      ('x-medal', 'My collection', 'Badges, frames and entrances', () => _go(_Collection(userId: '${p['id']}'))),
      ('x-photo', 'Saved reels', 'Videos you saved', () => _go(const SavedReelsScreen())),
      if (p['verified'] != true) ('x-check', 'Verify my identity', 'Get the blue tick', () => _go(const VerifyScreen())),
      ('x-headset', 'Help & support', 'Chat with the Adda team', () => _go(const HelpScreen())),
      ('x-key', 'Settings & privacy', 'Last seen, account, sign out', () => _go(const SettingsScreen())),
    ];

    final work = <(String, String, String, VoidCallback)>[
      if (role == 'host' || role == 'agent') ('x-cash', 'My earnings', 'Gift and referral income', () => _go(const EarningsScreen())),
      if (isModRole(role) || _salaried) ('x-cash', 'My salary', 'Sales, commission and payments', () => _go(const MySalaryScreen())),
      if (isModRole(role)) ('x-shieldfam', 'Moderator panel', 'Reports from users', () => _go(const ModPanelScreen())),
      if (role == 'bd') ('x-handshake', 'BD dashboard', 'Your code and your people', () => _go(const BdScreen())),
      if (agent) ('x-wallet', role == 'admin' ? 'Admin store' : 'My agent store', 'Send coins and diamonds', () => _go(const SendScreen(fromStore: true))),
      if (role == 'admin') ('x-wallet', 'Payment numbers', 'bKash and bank for customers', () => _go(const PayNumbersScreen())),
      if (agent) ('x-coin', 'Top-up orders', 'Check payments and approve', () => _go(const AgentDeskScreen())),
    ];

    final reels = _tab == 0 ? widget.reels : (_liked ?? const <Map<String, dynamic>>[]);
    final cover = '${p['cover_url'] ?? ''}';

    Widget pad(Widget w) => SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: w));

    return ColoredBox(
      color: meBg,
      child: RefreshIndicator(
        color: U.gold,
        onRefresh: _refresh,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: MeHero(
              // the frame they wear sits around the photo; without one, a gold ring
              avatar: styledAvatar(p, 82, Avatar(profile: p, size: 82, ring: U.gold)),
              name: '${p['username']}',
              verified: p['verified'] == true,
              onShare: _share,
              onSettings: () => _go(const SettingsScreen()),
              pills: profilePills(p, level: level),
              idPill: ProfilePill('${p['country'] ?? ''}', lead: 'ID ${id ?? ''}', onTap: () {
                Clipboard.setData(ClipboardData(text: '${id ?? ''}'));
                toast(context, 'ID copied');
              }),
              meta: [
                if (isStaff(p)) StaffBadge(p, height: 22),
                if (p['gender'] == 'male' || p['gender'] == 'female') Image.asset('assets/ui/uc-${p['gender']}.webp', width: 24, height: 24, semanticLabel: '${p['gender']}'),
                PresenceText('${p['id']}'),
              ],
              badges: badges,
              couple: _mate == null
                  ? null
                  : CoupleHeader(
                      owner: styledAvatar(p, 100, Avatar(profile: p, size: 100, ring: U.gold)),
                      partner: styledAvatar(_mate, 100, Avatar(profile: _mate, size: 100, ring: const Color(0xFFFF7AAE))),
                      onPartner: _openMate,
                    ),
              cover: cover.isEmpty ? null : CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover, errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF241830))),
              below: _mate == null ? null : Center(child: CpBanner(level: (_cp['level'] as num? ?? 0).toInt(), name: '${_mate!['username']}', days: (_cp['days'] as num? ?? 0).toInt(), onTap: _openMate)),
              card: VipCard(
                stats: [
                  VipStat('assets/ui/rs-people.webp', compact(widget.followers), 'Fans', onTap: () => _go(const PeopleScreen(tab: 1))),
                  VipStat('assets/ui/rw-follow.webp', compact(widget.following), 'Following', onTap: () => _go(const PeopleScreen())),
                  VipStat('assets/ui/x-handshake.webp', compact(friends.length), 'Friends', onTap: () => _go(const CpScreen())),
                  VipStat('assets/ui/eye.webp', compact(visitors), 'Visitors', onTap: () => _go(const VisitorsScreen())),
                  VipStat('assets/ui/fl-diamond.webp', compact(_num(p['charm_xp'])), 'Charm', gold: true),
                ],
                button: ProfileGoldButton(label: 'Edit profile', icon: Icons.edit_rounded, onTap: () => _go(const EditProfileScreen())),
                actions: [
                  VipAction(Icons.share_rounded, 'Share', OrbColor.blue, _share),
                  VipAction(Icons.account_balance_wallet_rounded, 'Wallet', OrbColor.green, () => _go(const WalletScreen())),
                  VipAction(Icons.badge_rounded, 'Special ID', OrbColor.violet, () => _go(const SpecialIdScreen())),
                  VipAction(Icons.favorite_rounded, 'CP', OrbColor.pink, () => _go(const CpScreen())),
                ],
              ),
              medals: Medal.of(p),
              bio: '${p['bio'] ?? ''}',
            ),
          ),
          pad(ValueListenableBuilder<int>(
            valueListenable: App.i.coins,
            builder: (_, coins, __) => ValueListenableBuilder<int>(
              valueListenable: App.i.diamonds,
              builder: (_, diamonds, __) => MeWallet(
                coins: grouped(coins),
                diamonds: grouped(diamonds),
                vip: vip > 0 ? vipLabel(vip) : 'Get VIP',
                onRecharge: () => _go(const WalletScreen()),
                onHistory: () => _go(const HistoryScreen()),
                onExchange: () => _go(const ExchangeScreen()),
                onVip: () => _go(const PremiumScreen()),
              ),
            ),
          )),
          pad(Padding(padding: const EdgeInsets.only(top: 14), child: MePlus(active: plus, onTap: () => _go(const PlusScreen())))),
          pad(MeSection('MY LEVEL', action: 'All rewards', onTap: () => _go(const LevelWealthScreen()))),
          pad(MeLevel(
            level: level,
            xpText: xpTo > 0 ? '${compact(xp)} / ${compact(xpTo)} XP' : '',
            xp: part(xp, xpFrom, xpTo),
            wealthLabel: 'Wealth · W$wl',
            wealthText: wTo > 0 ? '${compact(spent)} / ${compact(wTo)}' : '',
            wealth: part(spent, wFrom, wTo),
            onTap: () => _go(const LevelWealthScreen()),
          )),
          pad(MeSection('MEDALS  ${won.length}/12', action: 'Wear up to 5', onTap: () => _go(MedalsScreen(userId: '${p['id']}')))),
          pad(MeCabinet(medals: [for (final (art, name, key) in _medalList) (art, name, won.contains(key))], onTap: () => _go(MedalsScreen(userId: '${p['id']}')))),
          pad(MeSection('GIFT WALL', action: '${compact(_num(_gifts['count']))} gifts', onTap: () => _go(GiftWallScreen(userId: '${p['id']}')))),
          pad(gifts.isEmpty
              ? Container(padding: const EdgeInsets.all(16), decoration: meGlass(), child: Row(children: [meImg('assets/ui/x-giftbox.webp', w: 48, h: 48), const SizedBox(width: 12), Expanded(child: Text('No gifts yet. Join a room and get your first one.', style: jost(12, FontWeight.w500)))]))
              : MeTiles(
                  onTap: () => _go(GiftWallScreen(userId: '${p['id']}')),
                  tiles: [
                    for (final g in gifts.take(8)) (GiftIcon(gift: Map<String, dynamic>.from(g), size: 52), '×${compact(_num(g['count']))}', '', const Color(0xFF4A2A7A)),
                  ],
                )),
          pad(MeSection('MY CP', action: 'Friends', onTap: () => _go(const CpScreen()))),
          pad(MeCp(
            me: _face(p, 62),
            meName: '${p['username']}',
            partner: cp == null ? null : _face(cp, 62),
            partnerName: cp == null ? null : '${cp['username']}',
            onTap: () => _go(const CpScreen()),
          )),
          // waiting CP / friend requests can be answered right here
          if (incoming.isNotEmpty) pad(RelationsCard(key: ValueKey('rel${incoming.length}'), userId: '${p['id']}')),
          pad(MeSection('MY ITEMS', action: 'Backpack', onTap: () => _go(const StoreScreen()))),
          if (mine.isNotEmpty) pad(MeTiles(height: 112, tiles: mine, onTap: () => _go(const StoreScreen()))),
          pad(Padding(padding: EdgeInsets.only(top: mine.isEmpty ? 0 : 14), child: MeStoreBanner(onTap: () => _go(const StoreScreen())))),
          pad(const MeSection('EXPLORE')),
          pad(MeGrid(tiles)),
          pad(const MeSection('ACCOUNT')),
          pad(MeList(account)),
          if (work.isNotEmpty) pad(const MeSection('MY ROLE')),
          if (work.isNotEmpty) pad(MeList(work)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 22, 14, 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                MePill('My reels', gold: _tab == 0, onTap: () => setState(() => _tab = 0)),
                const SizedBox(width: 8),
                MePill('Liked', gold: _tab == 1, onTap: _showLiked),
              ]),
            ),
          ),
          if (reels.isEmpty)
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 110), child: Center(child: Text(_tab == 0 ? 'No reels yet' : 'No liked reels yet', style: jost(12.5, FontWeight.w500, U.mute)))))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: .62, mainAxisSpacing: 5, crossAxisSpacing: 5),
                delegate: SliverChildBuilderDelegate(
                  (_, i) => ReelTile(reel: reels[i], onTap: () => _go(ReelsScreen(active: true, initial: reels, startIndex: math.min(i, reels.length - 1)))),
                  childCount: reels.length,
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Everything you have collected: badges, entrances, frames.
class _Collection extends StatelessWidget {
  const _Collection({required this.userId});
  final String userId;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My collection')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [BadgeWallCard(userId: userId), ShowcaseCard(userId: userId)]),
      );
}
