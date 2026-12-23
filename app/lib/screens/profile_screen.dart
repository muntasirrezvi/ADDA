import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/background.dart';
import '../services/calls.dart';
import '../services/presence.dart';
import '../theme.dart';
import 'plus_screen.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../ui/kit.dart';
import '../widgets/common.dart';
import 'badge_wall.dart';
import 'avatar_studio.dart';
import 'games_tab.dart';
import 'inbox_screen.dart';
import 'leaderboard_screen.dart';
import 'reel_menu.dart';
import 'reels_screen.dart';
import 'rewards.dart';
import 'wallet_screen.dart';
import 'wallet_tools.dart';
import 'history_screen.dart';
import 'host_salary.dart';
import 'legal_screen.dart';
import 'store_screen.dart';
import 'family_screen.dart';
import 'events_screen.dart';
import 'tasks_screen.dart';
import '../widgets/medals.dart';
import 'showcase.dart';
import 'room_screen.dart' show openRoom;
import '../widgets/styles.dart';
import 'gift_wall.dart';
import 'agent_desk.dart';
import 'mod_panel.dart';
import 'diamond_tasks.dart';
import 'social_vip.dart';
import 'bd_screen.dart';
import 'help_screen.dart';

/// Your own profile tab.
class MeScreen extends StatelessWidget {
  const MeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: App.i.me,
      builder: (context, me, _) => me == null ? const SizedBox() : ProfileScreen(userId: me['id'] as String, isTab: true),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.userId, this.isTab = false});
  final String userId;
  final bool isTab;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _p;
  int _followers = 0, _following = 0;
  bool _iFollow = false;
  bool _blocked = false;
  List<Map<String, dynamic>> _reels = [];

  bool get _mine => widget.userId == myId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = widget.userId;
      _p = await Profiles.fetch(id, fresh: true);
      final a = await db.from('user_follows').select('follower_id').eq('followee_id', id).count();
      final b = await db.from('user_follows').select('followee_id').eq('follower_id', id).count();
      _followers = a.count;
      _following = b.count;
      if (!_mine) {
        unawaited(App.i.rpc('record_visit', {'p_user': id}).then((_) {}, onError: (_) {}));
        _iFollow = await db.from('user_follows').select('follower_id').eq('follower_id', myId!).eq('followee_id', id).maybeSingle() != null;
        _blocked = await db.from('blocks').select('blocked_id').eq('blocker_id', myId!).eq('blocked_id', id).maybeSingle() != null;
      }
      final r = await db
          .from('reels')
          .select('*, user:profiles!reels_user_id_fkey(id, username, avatar_url, avatar_preset), track:music_tracks(id, title, artist, audio_url)')
          .eq('user_id', id)
          .eq('status', 'active')
          .order('pinned', ascending: false)
          .order('created_at', ascending: false)
          .limit(60);
      _reels = List<Map<String, dynamic>>.from(r);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleFollow() async {
    await attempt(context, () async {
      if (_iFollow) {
        await db.from('user_follows').delete().eq('follower_id', myId!).eq('followee_id', widget.userId);
      } else {
        await db.from('user_follows').insert({'follower_id': myId, 'followee_id': widget.userId});
      }
      setState(() {
        _iFollow = !_iFollow;
        _followers += _iFollow ? 1 : -1;
      });
    });
  }

  void _more() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.copy, color: C.gold),
            title: Text('Copy ID ${shownId(_p) ?? ''}'),
            onTap: () {
              Navigator.pop(ctx);
              Clipboard.setData(ClipboardData(text: '${shownId(_p) ?? ''}'));
              toast(context, 'ID copied');
            },
          ),
          ListTile(
            leading: Icon(_blocked ? Icons.lock_open : Icons.block, color: C.ruby),
            title: Text(_blocked ? 'Unblock' : 'Block'),
            onTap: () async {
              Navigator.pop(ctx);
              await attempt(context, () async {
                if (_blocked) {
                  await db.from('blocks').delete().eq('blocker_id', myId!).eq('blocked_id', widget.userId);
                } else {
                  await db.from('blocks').insert({'blocker_id': myId, 'blocked_id': widget.userId});
                }
                setState(() => _blocked = !_blocked);
              }, ok: _blocked ? 'Unblocked' : 'Blocked. They can no longer message, call or gift you.');
            },
          ),
          if (isModRole(App.i.me.value?['role']) && widget.userId != myId)
            ListTile(
              leading: const Icon(Icons.gavel, color: C.ruby),
              title: const Text('Ban / unban (moderator)'),
              onTap: () {
                Navigator.pop(ctx);
                showBanSheet(context, widget.userId, '${_p?['username'] ?? ''}');
              },
            ),
          ListTile(
            leading: const Icon(Icons.flag, color: C.ruby),
            title: const Text('Report'),
            onTap: () async {
              Navigator.pop(ctx);
              final reason = await showDialog<String>(
                context: context,
                builder: (d) => SimpleDialog(title: Text('Why are you reporting?', style: serif(19)), children: [
                  for (final r in const ['Harassment', 'Hate speech', 'Sexual content', 'Scam or fraud', 'Underage user', 'Other'])
                    SimpleDialogOption(onPressed: () => Navigator.pop(d, r), child: Text(r)),
                ]),
              );
              if (reason == null || !mounted) return;
              await attempt(context, () => db.from('reports').insert({'reporter_id': myId, 'target_user': widget.userId, 'reason': reason}), ok: 'Thanks. Our team will review this.');
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) return Scaffold(appBar: widget.isTab ? null : AppBar(), body: const Center(child: CircularProgressIndicator(color: C.gold)));
    final cover = p['cover_url'] as String?;
    return Scaffold(
      body: RefreshIndicator(
        color: C.gold,
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverAppBar(
            automaticallyImplyLeading: !widget.isTab,
            actions: [
              if (_mine) IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
              if (!_mine) IconButton(icon: const Icon(Icons.more_vert), onPressed: _more),
            ],
          ),
          // photo, name and badges, centred; the cover (if any) sits behind them
          SliverToBoxAdapter(
            child: Stack(children: [
              if (cover != null && cover.isNotEmpty)
                Positioned.fill(
                  child: ShaderMask(
                    shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white70, Colors.transparent], stops: [.3, 1]).createShader(r),
                    blendMode: BlendMode.dstIn,
                    child: CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(children: [
                    styledAvatar(p, 104, Avatar(profile: p, size: 104, ring: C.gold)),
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (isStaff(p)) Padding(padding: const EdgeInsets.only(right: 6), child: StaffBadge(p, height: 22)),
                      Flexible(child: Text('${p['username']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
                      if (p['verified'] == true) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.verified, color: C.gold, size: 18)),
                    ]),
                    const SizedBox(height: 6),
                    Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      LevelBadge(levelOf(p), big: true),
                      if (isPremium(p)) VipBadge(p, big: true),
                      ...honorBadges(p, max: 5),
                      if (p['family_tag'] != null) FamilyTag('${p['family_tag']}', size: 11),
                      // the role badge (Official Manager, BD, Agent…) is shown in front of the name above
                      IdLabel(p),
                      if (p['country'] != null) Text('· ${p['country']}', style: const TextStyle(color: C.mute, fontSize: 12)),
                    ]),
                    ProfileBadgeRow(key: ValueKey('wm${widget.userId}'), userId: widget.userId, profile: p, size: 38),
                    const SizedBox(height: 4),
                    PresenceText(widget.userId),
                  ]),
                ),
              ),
              // "Find": shown only while this person sits on a mic in a voice room; tap to go to that room
              if (!_mine) Positioned(right: 0, top: 8, child: _LiveRoomFind(userId: widget.userId)),
            ]),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if ('${p['bio'] ?? ''}'.isNotEmpty) Text('${p['bio']}', style: const TextStyle(height: 1.4)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: panel(22),
                  child: Row(children: [
                    _stat(compact(_following), 'Following'),
                    _stat(compact(_followers), 'Fans'),
                    _stat(compact(p['charm_xp'] as num? ?? 0), 'Charm'),
                  ]),
                ),
                const SizedBox(height: 14),
                if (_mine)
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
                        _load();
                      },
                      icon: const Icon(Icons.edit, color: C.gold, size: 18),
                      label: const Text('Edit profile', style: TextStyle(color: C.text)),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: GoldButton(label: 'Wallet', icon: Icons.account_balance_wallet, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())))),
                  ])
                else if (!_blocked)
                  Row(children: [
                    Expanded(child: GoldButton(label: _iFollow ? 'Following' : 'Follow', icon: _iFollow ? Icons.check : Icons.add, onTap: _toggleFollow)),
                    const SizedBox(width: 8),
                    _circle(Icons.chat_bubble, () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: widget.userId)))),
                    _circle(Icons.call, () => CallService.i.call(context, widget.userId, video: false)),
                    _circle(Icons.videocam, () => CallService.i.call(context, widget.userId, video: true)),
                  ])
                else
                  const Text('You blocked this person.', style: TextStyle(color: C.ruby)),
                MedalWallCard(key: ValueKey('mw${widget.userId}'), userId: widget.userId),
                ShowcaseCard(key: ValueKey('sc${widget.userId}'), userId: widget.userId),
                GiftWallCard(key: ValueKey('gw${widget.userId}'), userId: widget.userId),
                RelationsCard(key: ValueKey('rel${widget.userId}'), userId: widget.userId),
                BadgeWallCard(key: ValueKey('badges${widget.userId}'), userId: widget.userId),
                if (_mine) ...[
                  const SizedBox(height: 14),
                  _MyMenu(onChanged: _load),
                ],
                const Section('Reels'),
              ]),
            ),
          ),
          if (_reels.isEmpty)
            const SliverToBoxAdapter(child: EmptyState('No reels yet', icon: Icons.videocam_off))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: .62, mainAxisSpacing: 4, crossAxisSpacing: 4),
                delegate: SliverChildBuilderDelegate(
                  (_, i) {
                    return ReelTile(reel: _reels[i], onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ReelsScreen(active: true, initial: _reels, startIndex: i)));
                      _load();
                    });
                  },
                  childCount: _reels.length,
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _stat(String v, String l) => Expanded(
        child: Column(children: [Text(v, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)), Text(l, style: const TextStyle(color: C.mute, fontSize: 12))]),
      );

  Widget _circle(IconData icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(color: C.card, shape: const CircleBorder(side: BorderSide(color: C.line)), child: IconButton(onPressed: onTap, icon: Icon(icon, color: C.gold))),
      );
}

class _MyMenu extends StatelessWidget {
  const _MyMenu({required this.onChanged});
  final VoidCallback onChanged;
  Widget _big(String v) => FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)));

  Widget _balance(Color color, IconData icon, String label, Widget value, String action, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
          decoration: tint(color, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: C.gold, size: 30),
            const SizedBox(height: 14),
            Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: Colors.white70)),
            value,
            Text(action, maxLines: 1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.gold)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final me = App.i.me.value ?? {};
    // the Adda store (send coins out of nothing) is the owner's only; other admins send from their own wallet
    final agent = me['role'] == 'agent' || (me['role'] == 'admin' && me['is_owner'] == true);
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) => onChanged());
    Widget tile(IconData icon, Color color, String title, String sub, VoidCallback onTap) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 20)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub, style: const TextStyle(color: C.mute, fontSize: 12)),
          trailing: const Icon(Icons.chevron_right, color: C.mute),
          onTap: onTap,
        );
    Widget group(String title, List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text(title.toUpperCase(), style: const TextStyle(color: C.mute, fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.w700))),
          DecoratedBox(
            decoration: panel(22),
            child: Material(type: MaterialType.transparency, child: Column(children: children)),
          ),
        ]);
    Widget quick(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Container(width: 40, height: 40, decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .16)), child: Icon(icon, color: color, size: 20)),
                const SizedBox(height: 4),
                Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // coins, diamonds and VIP at a glance, then the wallet shortcuts
      Row(children: [
        Expanded(child: _balance(const Color(0xFF6A4A14), Icons.monetization_on, 'COINS', ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => _big(compact(c))), 'Recharge ›', () => go(const WalletScreen()))),
        const SizedBox(width: 9),
        Expanded(child: _balance(const Color(0xFF1C4C86), Icons.diamond, 'DIAMONDS', ValueListenableBuilder<int>(valueListenable: App.i.diamonds, builder: (_, d, __) => _big(compact(d))), 'Exchange ›', () => go(const ExchangeScreen()))),
        const SizedBox(width: 9),
        Expanded(child: _balance(const Color(0xFF4A1E72), Icons.workspace_premium, 'VIP', _big(isPremium(me) ? 'VIP ${vipLevelOf(me)}' : '—'), 'Upgrade ›', () => go(const PremiumScreen()))),
      ]),
      const SizedBox(height: 10),
      DecoratedBox(
        decoration: panel(22),
        child: Material(
          type: MaterialType.transparency,
          child: Row(children: [
            quick(Icons.add_card, 'Wallet', C.gold, () => go(const WalletScreen())),
            if (isStaffRole(me['role'])) quick(Icons.send, 'Send', const Color(0xFF3DDC84), () => go(const SendScreen()))
            else quick(Icons.group_add, 'Invite', const Color(0xFF3DDC84), () => go(const ReferralScreen())),
            quick(Icons.receipt_long, 'History', const Color(0xFFE0485A), () => go(const HistoryScreen())),
          ]),
        ),
      ),
      group('VIP premium', [
        tile(Icons.workspace_premium, C.gold, isPremium(me) ? 'VIP ${vipLevelOf(me)} premium' : 'Get VIP premium',
            isPremium(me) ? 'Active — see visitors, VIP gifts and badge' : 'Buy coins to unlock — 3 to 30 days per purchase', () => go(const PremiumScreen())),
        tile(Icons.military_tech, const Color(0xFFB07CFF), 'Medal', 'Win medals and wear up to 5 on your profile', () => go(MedalsScreen(userId: myId!))),
        tile(Icons.diamond, const Color(0xFFFFB347), 'Store', 'Photo frames, crowns and premium room themes', () => go(const StoreScreen())),
        tile(Icons.diamond_outlined, const Color(0xFF8FD3FF), 'Earn diamonds', 'Premium currency — share reels, perfect weeks and more', () => go(const DiamondTasksScreen())),
        tile(Icons.visibility, const Color(0xFF7FB0FF), 'Profile visitors', 'See who checked out your profile (VIP)', () => go(const VisitorsScreen())),
        tile(Icons.group_add, const Color(0xFF3DDC84), 'Invite & earn', '10% of every friend\'s purchase + 3% monthly bonus', () => go(const ReferralScreen())),
      ]),
      group('Rewards & fun', [
        tile(Icons.mic_external_on, const Color(0xFFB07CFF), 'Host salary', 'Weekly coins for gifts received and time on the mic', () => go(const HostSalaryScreen())),
        tile(Icons.task_alt, const Color(0xFF00C2A8), 'Tasks & rewards', 'Daily check-in, easy tasks, point chests and the lucky wheel', () => go(const TasksScreen())),
        tile(Icons.card_giftcard, C.gold, 'Daily reward', 'Collect free coins every day — more each day for 7 days', () => showDailyRewards(context)),
        tile(Icons.shield_moon, const Color(0xFF7F8CFF), me['family_tag'] != null ? 'My family · ${me['family_tag']}' : 'Family', 'Team up, chat and climb the weekly family ranking', () => go(const FamilyScreen())),
        tile(Icons.emoji_events, const Color(0xFFFFB347), 'Leaderboard', 'Top gifters and most-loved people', () => go(const LeaderboardScreen())),
        tile(Icons.sports_esports, const Color(0xFF8A7BFF), 'Games', 'Play lucky games on your own, any time', () => go(GamesTab(openRooms: () => Navigator.pop(context)))),
      ]),
      if (agent)
        group(me['role'] == 'admin' ? 'Admin tools' : 'Agent tools', [
          tile(Icons.storefront, C.emerald, me['role'] == 'admin' ? 'Admin store' : 'My agent store',
              me['role'] == 'admin' ? 'Send any amount of coins or diamonds to anyone' : 'Send coins and diamonds from your store to users', () => go(const SendScreen(fromStore: true))),
          tile(Icons.receipt_long, const Color(0xFFFFB347), 'Top-up orders', 'Check payments and approve — coins go from your stock', () => go(const AgentDeskScreen())),
        ]),
      if (me['role'] == 'bd')
        group('BD tools', [
          tile(Icons.handshake, const Color(0xFF22C39A), 'BD dashboard', 'Your referral code and the people you brought', () => go(const BdScreen())),
        ]),
      if (isModRole(me['role']))
        group('Moderator tools', [
          tile(Icons.shield, const Color(0xFF7FB0FF), 'Moderator panel', 'Reports from users — warn, ban, remove', () => go(const ModPanelScreen())),
        ]),
      group('Account', [
        tile(Icons.edit, const Color(0xFF7FB0FF), 'Edit profile', 'Name, photo, cover and bio', () => go(const EditProfileScreen())),
        tile(Icons.auto_awesome, const Color(0xFFE0485A), 'AI avatar', 'Turn a photo into a fancy cartoon you', () => go(const AvatarStudio())),
        if (me['verified'] != true) tile(Icons.verified_user, C.emerald, 'Verify my identity', 'Get the verified badge on your profile', () => go(const VerifyScreen())),
        tile(Icons.bookmark, const Color(0xFFFFB347), 'Saved reels', 'Reels you saved from the ⋯ menu', () => go(const SavedReelsScreen())),
        tile(Icons.receipt_long, C.mute, 'Coin & diamond history', 'Purchases, gifts, games and transfers', () => go(const HistoryScreen())),
        tile(Icons.diamond, C.gold, 'Adda Plus', 'Calls, unlimited messages and more', () => go(const PlusScreen())),
        tile(Icons.settings, C.mute, 'Settings & privacy', 'Last seen, background voice, help, sign out', () => go(const SettingsScreen())),
      ]),
    ]);
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final Map<String, dynamic> _p = Map<String, dynamic>.from(App.i.me.value ?? {});
  late final _name = TextEditingController(text: '${_p['username'] ?? ''}');
  late final _bio = TextEditingController(text: '${_p['bio'] ?? ''}');
  bool _busy = false;
  late String? _gender = _p['gender'] as String?;
  late String? _country = _p['country'] as String?;
  late final Set<String> _langs = {for (final l in (_p['languages'] as List?) ?? const []) '$l'};
  String? _birthday;

  static const _countries = [('🇧🇩', 'Bangladesh'), ('🇦🇪', 'UAE'), ('🇸🇦', 'Saudi Arabia'), ('🇮🇳', 'India'), ('🇵🇰', 'Pakistan'), ('🇲🇾', 'Malaysia'), ('🇮🇩', 'Indonesia')];
  static const _languages = ['Bangla', 'English', 'Arabic', 'Hindi', 'Urdu', 'Malay'];

  @override
  void initState() {
    super.initState();
    _loadBirthday();
  }

  Future<void> _loadBirthday() async {
    try {
      final r = await db.from('profile_private').select('birthday').eq('user_id', myId!).maybeSingle();
      if (mounted && r?['birthday'] != null) setState(() => _birthday = '${r!['birthday']}');
    } catch (_) {}
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(_birthday ?? '') ?? DateTime(now.year - 20), firstDate: DateTime(1920), lastDate: DateTime(now.year - 13, now.month, now.day));
    if (d != null && mounted) setState(() => _birthday = d.toIso8601String().substring(0, 10));
  }

  Future<String?> _pick(String bucket, int maxWidth) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: maxWidth.toDouble(), imageQuality: 85);
    if (x == null) return null;
    final ext = x.name.split('.').last.toLowerCase();
    return App.i.upload(bucket, await x.readAsBytes(), ext == 'png' || ext == 'webp' ? ext : 'jpg');
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 3 || name.length > 20) return toast(context, 'Username must be 3 to 20 characters', bad: true);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await db.from('profiles').update({
        'username': name,
        'bio': _bio.text.trim(),
        'avatar_url': _p['avatar_url'],
        'avatar_preset': _p['avatar_preset'] ?? 0,
        'cover_url': _p['cover_url'],
        'country': _country,
      }).eq('id', myId!);
      await db.from('profiles').update({'gender': _gender, 'languages': _langs.toList()}).eq('id', myId!);
      if (_birthday != null) await db.from('profile_private').upsert({'user_id': myId!, 'birthday': _birthday});
      await App.i.loadMe();
    }, ok: 'Profile saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _changePhoto() => attempt(context, () async {
        final u = await _pick('avatars', 600);
        if (u != null) setState(() => _p['avatar_url'] = u);
      });

  Widget _chip(String label, bool on, VoidCallback onTap) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: on ? U.gbtn : null, color: on ? null : const Color(0x14FFFFFF)),
          child: Text(label, style: jost(12, FontWeight.w800, on ? U.dark : U.mute)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const genders = ['male', 'female', 'other'];
    return PageShell(
      title: 'Edit profile',
      trailing: Tap(
        onTap: _busy ? null : _save,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: const Color(0xFF22C39A)),
          child: Text(_busy ? '…' : 'Save', style: jost(13, FontWeight.w800, Colors.white)),
        ),
      ),
      children: [
        Center(
          child: SizedBox(
            width: 128,
            height: 120,
            child: Stack(alignment: Alignment.center, children: [
              Avatar(profile: _p, size: 100, ring: U.gold, decor: false),
              Positioned(
                right: 4,
                bottom: 4,
                child: Semantics(
                  label: 'Change photo',
                  child: Tap(
                    onTap: _changePhoto,
                    child: Container(width: 38, height: 38, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg), child: const Icon(Icons.photo_camera, color: U.dark, size: 18)),
                  ),
                ),
              ),
            ]),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton(onPressed: _changePhoto, child: const Text('Change photo')),
          TextButton(
            onPressed: () => attempt(context, () async {
              final u = await _pick('covers', 1600);
              if (u != null) setState(() => _p['cover_url'] = u);
            }),
            child: const Text('Change cover'),
          ),
          if (_p['avatar_url'] != null) TextButton(onPressed: () => setState(() => _p['avatar_url'] = null), child: const Text('Remove photo')),
        ]),
        if (_p['cover_url'] != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: AspectRatio(aspectRatio: 2.4, child: CachedNetworkImage(imageUrl: _p['cover_url'] as String, fit: BoxFit.cover))),
        const SizedBox(height: 12),
        PCard(
          onTap: () async {
            final url = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const AvatarStudio()));
            if (url != null && mounted) setState(() => _p['avatar_url'] = url);
          },
          child: Row(children: [
            Image.asset('assets/ui/x-crystal.webp', width: 48, height: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('AI avatar', style: jost(14, FontWeight.w800)),
                Text('Turn your photo into a 3D avatar', style: jost(11.5, FontWeight.w400, U.mute)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: U.mute),
          ]),
        ),
        const PageLabel('Name'),
        TextField(controller: _name, maxLength: 20),
        const PageLabel('Bio'),
        TextField(controller: _bio, maxLength: 120, maxLines: 3),
        const PageLabel('Gender'),
        Seg(const ['Male', 'Female', 'Other'], index: genders.indexOf(_gender ?? ''), onChanged: (i) => setState(() => _gender = genders[i])),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const PageLabel('Birthday'),
              PCard(onTap: _pickBirthday, child: Text(_birthday ?? 'Choose', style: jost(13, FontWeight.w600, _birthday == null ? U.mute : U.ink))),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const PageLabel('Country'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: glass(22),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _country,
                    hint: Text('Choose', style: jost(13, FontWeight.w600, U.mute)),
                    dropdownColor: const Color(0xFF1B0F30),
                    items: [
                      for (final (flag, name) in _countries) DropdownMenuItem(value: name, child: Text('$flag $name', overflow: TextOverflow.ellipsis, style: jost(13, FontWeight.w600))),
                      if (_country != null && !_countries.any((x) => x.$2 == _country)) DropdownMenuItem(value: _country, child: Text(_country!, overflow: TextOverflow.ellipsis, style: jost(13, FontWeight.w600))),
                    ],
                    onChanged: (v) => setState(() => _country = v),
                  ),
                ),
              ),
            ]),
          ),
        ]),
        const PageLabel('Languages'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in _languages) _chip(l, _langs.contains(l), () => setState(() => _langs.contains(l) ? _langs.remove(l) : _langs.add(l))),
        ]),
        const PageLabel('Or pick an avatar'),
        GridView.count(
          crossAxisCount: 6,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (var i = 1; i <= 24; i++)
              GestureDetector(
                onTap: () => setState(() {
                  _p['avatar_url'] = null;
                  _p['avatar_preset'] = i;
                }),
                child: Avatar(profile: {'username': _p['username'], 'avatar_preset': i}, size: 48, ring: _p['avatar_url'] == null && _p['avatar_preset'] == i ? U.gold : null, decor: false),
              ),
          ],
        ),
      ],
    );
  }
}

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});
  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  XFile? _doc, _selfie;
  bool _busy = false;

  Future<void> _submit() async {
    if (_doc == null || _selfie == null) return toast(context, 'Add both photos', bad: true);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final d = await App.i.upload('verification', await _doc!.readAsBytes(), 'jpg', private: true);
      final s = await App.i.upload('verification', await _selfie!.readAsBytes(), 'jpg', private: true);
      await App.i.rpc('request_verification', {'p_id_doc': d, 'p_selfie': s});
    }, ok: 'Sent for review. We will notify you.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  Widget _box(String label, XFile? f, ImageSource src, void Function(XFile) set) => Expanded(
        child: GestureDetector(
          onTap: () async {
            final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 85, preferredCameraDevice: src == ImageSource.camera ? CameraDevice.front : CameraDevice.rear);
            if (x != null) setState(() => set(x));
          },
          child: AspectRatio(
            aspectRatio: .8,
            child: Container(
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: f == null ? C.line : C.emerald)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(f == null ? Icons.add_a_photo : Icons.check_circle, color: f == null ? C.gold : C.emerald, size: 36),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Verify identity')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Verified people get a badge on their profile. Your photos are private and only seen by the Adda team.', style: TextStyle(color: C.mute)),
          const SizedBox(height: 16),
          Row(children: [
            _box('National ID or passport', _doc, ImageSource.gallery, (x) => _doc = x),
            const SizedBox(width: 12),
            _box('Selfie holding your ID', _selfie, ImageSource.camera, (x) => _selfie = x),
          ]),
          const SizedBox(height: 20),
          GoldButton(label: 'Submit', busy: _busy, onTap: _submit),
        ]),
      );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _showLastSeen;
  bool _bgAlways = BackgroundAudio.alwaysAllowed;

  @override
  void initState() {
    super.initState();
    db.from('profile_private').select('hide_last_seen').eq('user_id', myId!).maybeSingle().then((r) {
      if (mounted) setState(() => _showLastSeen = r?['hide_last_seen'] != true);
    }).catchError((_) {});
  }

  void _artCredits() {
    showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Art credits'),
              content: const SingleChildScrollView(
                child: Text(
                  'Some 3D art is rendered from free sample models of the Khronos glTF Sample Assets:\n\n'
                  '• "Fox" — model by PixelMannen (CC0), rig and animation © 2014 tomkranis, glTF © 2017 @AsoboStudio and @scurest (CC-BY 4.0)\n'
                  '• 3D gifts (White Horse, Sky Whale, T-Rex, Dolphin) — models by Quaternius, quaternius.com (CC0)\n'
                  '• Crystal Rose, Love Balloons, Flame Supercar entrance, Gold Flame VIP frame, agent plate, gift banner, Great and gift box animations — SVGA Store free pack, svgastore.com\n'
                  '• "Car Concept" — © 2024 Darmstadt Graphics Group GmbH (CC-BY 4.0), from a CC0 model by Unity Fan\n\n'
                  'Room entrances are rendered from these Sketchfab models (CC-BY 4.0):\n'
                  '• "2021 Audi R8 V10 Performance Quattro" by supercarmodels\n'
                  '• "Cheetah running" by AVINAS\n'
                  '• "MD-500 Defender Helicopter" by Duane\'s Mind\n'
                  '• "Yacht" by Sergei\n'
                  '• "F/A18 C Hornet - fighter jet" by waelXcm\n'
                  '• "Falcon 9 SpaceX rocket" by artemycz\n\n'
                  'Studio lighting HDRIs from Poly Haven (CC0). Thank you!',
                ),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
            ),
          );
  }

  @override
  Widget build(BuildContext context) {
    final support = '${App.i.settings['support_contact'] ?? 'support@adda.app'}';
    return PageShell(title: 'Settings', children: [
      const PageLabel('Privacy'),
      Group([
        SettingRow(
          icon: 'crystal',
          title: 'Show my last seen',
          sub: 'Off: people only see Online or Offline, never the time.',
          trailing: GoldSwitch(
            on: _showLastSeen ?? true,
            onChanged: _showLastSeen == null
                ? null
                : (v) async {
                    setState(() => _showLastSeen = v);
                    await attempt(context, () => App.i.rpc('set_presence_privacy', {'p_hide': !v}));
                  },
          ),
        ),
      ]),
      const PageLabel('App'),
      Group([
        SettingRow(
          icon: 'headset',
          title: 'Keep room on in background',
          sub: 'Off: ask once each time you open Adda.',
          trailing: GoldSwitch(
            on: _bgAlways,
            onChanged: (v) async {
              await BackgroundAudio.setAlways(v);
              setState(() => _bgAlways = v);
            },
          ),
        ),
        SettingRow(icon: 'handshake', title: 'Help and support', sub: 'Questions and contact', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen()))),
        SettingRow(icon: 'lock', title: 'Privacy policy', onTap: () => LegalScreen.open(context)),
        SettingRow(icon: 'receipt', title: 'Terms of service', onTap: () => LegalScreen.open(context, terms: true)),
        SettingRow(icon: 'photo', title: 'Art credits', onTap: _artCredits),
      ]),
      const SizedBox(height: 18),
      AuthButton('Sign out', onTap: () async {
        await App.i.signOut();
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      }),
      const SizedBox(height: 10),
      Group([
        SettingRow(
          icon: 'warn',
          title: 'Delete my account',
          sub: 'Your profile, rooms and coins will be removed',
          danger: true,
          onTap: () async {
            if (!await confirm(context, 'Delete account?', 'This cannot be undone. Your coins and diamonds will be lost.', yes: 'Delete', danger: true)) return;
            if (!context.mounted) return;
            final ok = await attempt(context, () => App.i.rpc('delete_my_account'));
            if (ok) {
              await App.i.signOut();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            }
          },
        ),
      ]),
      const SizedBox(height: 16),
      Center(child: Text('Adda 1.0.0 · auto-updates on', style: jost(12, FontWeight.w400, U.mute))),
    ]);
  }
}


/// The "Find" pill on someone's profile: visible only while they sit on a mic seat (or the Super Mic) of an
/// open voice room and are online. Checks again every 15 seconds, so it disappears by itself when they get
/// off the mic or leave. Tapping it takes you into that room.
class _LiveRoomFind extends StatefulWidget {
  const _LiveRoomFind({required this.userId});
  final String userId;
  @override
  State<_LiveRoomFind> createState() => _LiveRoomFindState();
}

class _LiveRoomFindState extends State<_LiveRoomFind> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _room;
  Timer? _t;
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void initState() {
    super.initState();
    _check();
    _t = Timer.periodic(const Duration(seconds: 15), (_) => _check());
  }

  Future<void> _check() async {
    try {
      final r = await App.i.rpc('user_live_room', {'p_user': widget.userId});
      final room = r is Map ? Map<String, dynamic>.from(r) : null;
      if (mounted && '${room?['room_id']}' != '${_room?['room_id']}') setState(() => _room = room);
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (room == null) return const SizedBox.shrink();
    final id = (room['room_id'] as num).toInt();
    return GestureDetector(
      onTap: () async {
        // check once more that they are still there before taking you in
        await _check();
        if (!context.mounted) return;
        if (_room == null) {
          toast(context, 'They just left the mic');
          return;
        }
        openRoom(context, id);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF2FD0A8), Color(0xFF17A889)]),
          borderRadius: BorderRadius.horizontal(left: Radius.circular(22)),
          boxShadow: [BoxShadow(color: Color(0x5517A889), blurRadius: 10)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          // little sound bars, moving, so it reads as "talking in a room now"
          SizedBox(height: 15, child: AnimatedBuilder(
            animation: _a,
            builder: (_, __) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 3,
                  height: 5 + 9 * (0.5 + 0.5 * math.sin((_a.value + i * .3) * 2 * math.pi)).abs(),
                  margin: const EdgeInsets.only(right: 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          )),
          const SizedBox(width: 6),
          const Text('Find', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
        ]),
      ),
    );
  }
}
