import 'dart:async';
import 'report_screen.dart';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/backdrop.dart';
import '../services/api.dart';
import '../services/background.dart';
import '../services/calls.dart';
import '../services/presence.dart';
import '../theme.dart';
import 'plus_screen.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../ui/couple.dart';
import '../ui/cover.dart';
import '../ui/kit.dart';
import '../widgets/common.dart';
import '../widgets/badges.dart';
import '../widgets/gift_picker.dart';
import '../ui/me_view.dart' show meBg;
import '../ui/profile_kit.dart';
import 'me_page.dart';
import 'badge_wall.dart';
import 'avatar_studio.dart';
import 'inbox_screen.dart';
import 'leaderboard_screen.dart';
import 'reel_menu.dart';
import 'reels_screen.dart';
import 'rewards.dart';
import 'wallet_screen.dart';
import 'wallet_tools.dart';
import 'history_screen.dart';
import 'host_center.dart';
import 'legal_screen.dart';
import 'family_screen.dart';
import 'tasks_screen.dart';
import '../widgets/medals.dart';
import 'showcase.dart';
import 'room_screen.dart' show openRoom;
import '../widgets/styles.dart';
import 'gift_wall.dart';
import 'agent_desk.dart';
import 'mod_panel.dart';
import 'diamond_tasks.dart';
import 'blocked_screen.dart';
import 'auth_screens.dart';
import 'social_vip.dart';
import 'bd_screen.dart';
import 'help_screen.dart';

/// The name plates beside the photo: level, SVIP and Adda Plus.
List<Widget> profilePills(Map<String, dynamic>? p, {int? level}) {
  final lv = level ?? levelOf(p);
  final vip = vipLevelOf(p);
  final plus = DateTime.tryParse('${p?['plus_until'] ?? ''}')?.isAfter(DateTime.now()) ?? false;
  final glow = svipGlow[vip.clamp(1, 10)]!;
  return [
    ProfilePill('Lv$lv', icon: lv >= 15 ? 'assets/ui/lv-wing.webp' : 'assets/ui/lv-star.webp', colors: levelTierColors(lv)),
    if (vip > 0) ProfilePill(vipLabel(vip), icon: svipAsset(vip), colors: vip >= 10 ? const [Color(0xFFC81E78), Color(0xFFF08A3C)] : [Color.lerp(glow, Colors.black, .6)!, Color.lerp(glow, Colors.black, .2)!]),
    if (plus) const ProfilePill('Adda Plus', icon: 'assets/ui/pl-badge.webp', colors: [Color(0xFF0C2C50), Color(0xFF2A8AC0)]),
  ];
}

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
  int _friends = 0;
  Map<String, dynamic>? _live;
  Map<String, dynamic>? _cp, _mate;
  final _card = GlobalKey();
  bool _docked = false;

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
      // friends = people who follow each other
      final fans = await db.from('user_follows').select('follower_id').eq('followee_id', id).limit(1000);
      final idols = await db.from('user_follows').select('followee_id').eq('follower_id', id).limit(1000);
      final mine = {for (final r in idols) r['followee_id']};
      _friends = fans.where((r) => mine.contains(r['follower_id'])).length;
      if (!_mine) {
        unawaited(App.i.rpc('record_visit', {'p_user': id}).then((_) {}, onError: (_) {}));
        _iFollow = await db.from('user_follows').select('follower_id').eq('follower_id', myId!).eq('followee_id', id).maybeSingle() != null;
        _blocked = await db.from('blocks').select('blocked_id').eq('blocker_id', myId!).eq('blocked_id', id).maybeSingle() != null;
        try {
          final live = await App.i.rpc('user_live_room', {'p_user': id});
          _live = live is Map ? Map<String, dynamic>.from(live) : null;
        } catch (_) {}
        try {
          final cp = Map<String, dynamic>.from(await App.i.rpc('cp_info', {'p_user': id}) as Map);
          final other = cpPartner(cp);
          final mate = other == null ? null : await Profiles.fetch(other, fresh: true);
          _cp = mate == null ? null : cp;
          _mate = mate;
        } catch (_) {}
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
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => ReportScreen(userId: widget.userId)));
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
    if (_mine) {
      final me = MePage(profile: {...p, ...?App.i.me.value}, followers: _followers, following: _following, reels: _reels, onRefresh: _load);
      return Scaffold(
        backgroundColor: meBg,
        body: widget.isTab
            ? me
            : Stack(children: [
                me,
                const Positioned(left: 4, bottom: 16, child: SafeArea(child: BackButton(color: Colors.white))),
              ]),
      );
    }
    final cover = p['cover_url'] as String?;
    final country = '${p['country'] ?? ''}';
    final gender = '${p['gender'] ?? ''}';
    final medals = Medal.of(p);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
        Positioned.fill(
          child: AuthBg(
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: _watchCard,
              child: RefreshIndicator(
                color: C.gold,
                onRefresh: _load,
                child: CustomScrollView(slivers: [
                  SliverToBoxAdapter(
                    child: Fit390(
                      child: Column(children: [
                        ProfileCover(
                          cover: cover == null || cover.isEmpty ? null : CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover, errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF241830))),
                          head: _headRow(),
                          name: ProfileName('${p['username']}', verified: p['verified'] == true),
                        ),
                        ProfileInfo(
                          avatar: _face(p, C.gold, _photoSize),
                          couple: _mate == null ? null : CoupleHeader(owner: _face(p, C.gold, 100), partner: _face(_mate, const Color(0xFFFF7AAE), 100), onPartner: _openMate),
                          pills: profilePills(p),
                          idPill: ProfilePill(
                            country.isEmpty ? '' : '${_flags[country] ?? ''} $country'.trim(),
                            lead: 'ID ${shownId(p) ?? ''}',
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: '${shownId(p) ?? ''}'));
                              toast(context, 'ID copied');
                            },
                          ),
                          meta: [
                            if (isStaff(p)) StaffBadge(p, height: 22),
                            if (gender == 'male' || gender == 'female') Image.asset('assets/ui/uc-$gender.webp', width: 24, height: 24, semanticLabel: gender),
                            PresenceText(widget.userId),
                          ],
                        ),
                        if (_mate != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: CpBanner(level: (_cp?['level'] as num? ?? 0).toInt(), name: '${_mate!['username']}', days: (_cp?['days'] as num? ?? 0).toInt(), onTap: _openMate),
                          ),
                        VipCard(
                          key: _card,
                          stats: [
                            VipStat('assets/ui/rs-people.webp', compact(_followers), 'Fans'),
                            VipStat('assets/ui/rw-follow.webp', compact(_following), 'Following'),
                            VipStat('assets/ui/x-handshake.webp', compact(_friends), 'Friends'),
                            VipStat('assets/ui/fl-diamond.webp', compact(p['charm_xp'] as num? ?? 0), 'Charm', gold: true),
                          ],
                          button: _followButton(),
                          actions: _actions(),
                          note: _blocked ? 'You blocked this person.' : null,
                        ),
                        if (_live?['room_id'] != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _liveBanner()),
                        MedalStage(medals, key: ValueKey('stage${widget.userId}${medals.length}')),
                        if ('${p['bio'] ?? ''}'.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: Align(alignment: Alignment.centerLeft, child: Text('${p['bio']}', style: jost(14, FontWeight.w600, const Color(0xFFF3EDE0)))),
                          ),
                      ]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ProfileBadgeRow(key: ValueKey('wm${widget.userId}'), userId: widget.userId, profile: p, size: 38),
                  GiftWallCard(key: ValueKey('gw${widget.userId}'), userId: widget.userId),
                MedalWallCard(key: ValueKey('mw${widget.userId}'), userId: widget.userId),
                ShowcaseCard(key: ValueKey('sc${widget.userId}'), userId: widget.userId),
                RelationsCard(key: ValueKey('rel${widget.userId}'), userId: widget.userId),
                BadgeWallCard(key: ValueKey('badges${widget.userId}'), userId: widget.userId),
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
            ),
          ),
        ),
        if (!_blocked)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VipDock(show: _docked, button: _followButton(height: 44, size: 15), actions: _actions()),
          ),
      ]),
    );
  }

  static const _photoSize = 82.0;

  /// The dock shows once the buttons have scrolled off the top.
  bool _watchCard(ScrollUpdateNotification n) {
    if (n.depth != 0) return false;
    final box = _card.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return false;
    final gone = box.localToGlobal(Offset(0, box.size.height)).dy < MediaQuery.paddingOf(context).top + 60;
    if (gone != _docked) setState(() => _docked = gone);
    return false;
  }

  /// their photo, in the frame they wear
  Widget _face(Map<String, dynamic>? who, Color ring, double size) => styledAvatar(who, size, Avatar(profile: who, size: size, ring: ring));

  Widget _followButton({double height = 52, double size = 18}) =>
      ProfileGoldButton(label: _iFollow ? 'Following' : 'Follow', icon: _iFollow ? Icons.check_rounded : Icons.add_rounded, onTap: _toggleFollow, height: height, size: size);

  List<VipAction> _actions() => [
        VipAction(Icons.chat_bubble_rounded, 'Message', OrbColor.blue, () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: widget.userId)))),
        VipAction(Icons.call_rounded, 'Call', OrbColor.green, () => CallService.i.call(context, widget.userId, video: false)),
        VipAction(Icons.videocam_rounded, 'Video', OrbColor.violet, () => CallService.i.call(context, widget.userId, video: true)),
        VipAction(Icons.card_giftcard_rounded, 'Gift', OrbColor.pink, () => sendGiftTo(context, widget.userId)),
      ];

  void _openMate() {
    final id = _mate?['id'];
    if (id != null) Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: '$id')));
  }

  static const _flags = {'Bangladesh': '🇧🇩', 'United Arab Emirates': '🇦🇪', 'UAE': '🇦🇪', 'Saudi Arabia': '🇸🇦', 'India': '🇮🇳', 'Pakistan': '🇵🇰', 'Malaysia': '🇲🇾', 'Indonesia': '🇮🇩'};

  Widget _headRow() => Row(children: [
        if (!widget.isTab) _head(Icons.chevron_left_rounded, 'Back', () => Navigator.maybePop(context)) else const SizedBox(width: 40),
        const Spacer(),
        _head(Icons.more_horiz, 'More', _more),
      ]);

  Widget _head(IconData icon, String label, VoidCallback onTap) => Semantics(
        label: label,
        child: Tap(onTap: onTap, child: Container(width: 40, height: 40, decoration: glass(20), child: Icon(icon, color: U.ink))),
      );

  /// "Live now in <room>" with a Join button, while they sit on a mic.
  Widget _liveBanner() => Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFF4A2E7A), Color(0xFF7A2E55)])),
        child: Row(children: [
          const Icon(Icons.graphic_eq, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Live now in ${_live?['name'] ?? _live?['room_name'] ?? 'a room'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w800)),
              Text('Tap to join', style: jost(11, FontWeight.w500, const Color(0xFFE9DFCC))),
            ]),
          ),
          GestureDetector(
            onTap: () => openRoom(context, (_live!['room_id'] as num).toInt()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7FF0CF), Color(0xFF22C39A)])),
              child: Text('Join', style: jost(12, FontWeight.w800, const Color(0xFF052A20))),
            ),
          ),
        ]),
      );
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
  // chosen at sign-up; the person may change it one time
  bool get _genderLocked => _p['gender'] != null && (_p['gender_changes'] as num? ?? 0) >= 1;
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
    if (_p['gender'] != null && _gender != _p['gender']) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Change gender?', style: serif(20)),
          content: const Text('You can change it only once. After this it stays for good.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: C.mute))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Change', style: TextStyle(color: C.gold))),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await db.from('profiles').update({
        'username': name,
        'bio': _bio.text.trim(),
        'avatar_url': _p['avatar_url'],
        'avatar_preset': _p['avatar_preset'] ?? 0,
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

  Future<Uint8List?> _coverPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90);
    return x?.readAsBytes();
  }

  Future<bool> _setCover(String? url) async {
    await db.from('profiles').update({'cover_url': url}).eq('id', myId!);
    await App.i.loadMe();
    if (mounted) setState(() => _p['cover_url'] = url);
    return true;
  }

  Future<void> _changeCover() async {
    final current = _p['cover_url'] as String?;
    Uint8List? first;
    if (current == null) {
      first = await _coverPhoto();
      if (first == null) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => CoverScreen(
          current: current == null ? null : CachedNetworkImage(imageUrl: current, fit: BoxFit.cover),
          initial: first,
          pick: _coverPhoto,
          onSave: (png) => attempt(ctx, () async => _setCover(await App.i.upload('covers', png, 'png')), ok: 'Cover saved'),
          onRemove: current == null ? null : () => attempt(ctx, () async => _setCover(null), ok: 'Cover removed'),
        ),
      ),
    );
  }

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
    const genders = ['male', 'female'];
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
          TextButton(onPressed: _changeCover, child: const Text('Change cover')),
          if (_p['avatar_url'] != null) TextButton(onPressed: () => setState(() => _p['avatar_url'] = null), child: const Text('Remove photo')),
        ]),
        if (_p['cover_url'] != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: AspectRatio(aspectRatio: coverAspect, child: CachedNetworkImage(imageUrl: _p['cover_url'] as String, fit: BoxFit.cover))),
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
        Seg(const ['Male', 'Female'], index: genders.indexOf(_gender ?? ''), onChanged: (i) => _genderLocked ? toast(context, 'Gender was already changed once', bad: true) : setState(() => _gender = genders[i])),
        Padding(padding: const EdgeInsets.fromLTRB(2, 6, 2, 0), child: Text(_genderLocked ? 'Locked: you already changed it once.' : _p['gender'] == null ? 'Choose once; after that you can change it one time.' : 'You can change it only once.', style: jost(11, FontWeight.w500, U.mute))),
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

/// Shown in Settings; keep in step with pubspec.yaml.
const appVersion = '1.0.0';

/// Sign in with Google or Facebook as well as the phone number.
class LinkedAccountsScreen extends StatefulWidget {
  const LinkedAccountsScreen({super.key});
  @override
  State<LinkedAccountsScreen> createState() => _LinkedAccountsScreenState();
}

class _LinkedAccountsScreenState extends State<LinkedAccountsScreen> with WidgetsBindingObserver {
  Set<String> _linked = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // back from the browser
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final ids = await db.auth.getUserIdentities();
      if (mounted) setState(() => _linked = {for (final i in ids) i.provider});
    } catch (_) {}
  }

  Future<void> _link(OAuthProvider p, bool open) async {
    if (!open) {
      toast(context, 'Not available yet');
      return;
    }
    await attempt(context, () => db.auth.linkIdentity(p, redirectTo: 'adda://login', authScreenLaunchMode: LaunchMode.externalApplication));
  }

  @override
  Widget build(BuildContext context) => PageShell(title: 'Linked accounts', children: [
        const PageLabel('Sign in faster'),
        Group([
          for (final (p, key, name) in const [(OAuthProvider.google, 'login_google', 'Google'), (OAuthProvider.facebook, 'login_facebook', 'Facebook')])
            SettingRow(
              icon: 'handshake',
              title: name,
              sub: _linked.contains(p.name) ? 'Linked' : (App.i.feature(key) ? 'Tap to link' : 'Coming soon'),
              trailing: _linked.contains(p.name) ? const GoldPill('Linked', size: 11) : null,
              onTap: _linked.contains(p.name) ? null : () => _link(p, App.i.feature(key)),
            ),
        ]),
      ]);
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _showLastSeen;
  bool _bgAlways = BackgroundAudio.alwaysAllowed;
  bool _hidden = false;
  int _dmFrom = 0, _blockedCount = 0;
  bool _ntfGifts = true, _ntfInvites = true;
  String _phone = '';
  static const _dmChoices = ['everyone', 'friends', 'none'];

  Future<void> _loadPrivacy() async {
    try {
      final p = await db.from('user_prefs').select('hidden_visits, dm_from, ntf_gifts, ntf_invites').eq('user_id', myId!).maybeSingle();
      final b = await db.from('blocks').select('blocked_id').eq('blocker_id', myId!);
      if (!mounted) return;
      setState(() {
        _hidden = p?['hidden_visits'] == true;
        _ntfGifts = p?['ntf_gifts'] != false;
        _ntfInvites = p?['ntf_invites'] != false;
        _dmFrom = _dmChoices.indexOf('${p?['dm_from'] ?? 'everyone'}').clamp(0, 2);
        _blockedCount = b.length;
      });
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _loadPrivacy();
    // only the ends of my own number are shown
    final digits = db.auth.currentUser?.phone?.isNotEmpty == true ? db.auth.currentUser!.phone! : '${db.auth.currentUser?.userMetadata?['phone'] ?? ''}';
    final d = digits.replaceAll('+', '');
    if (d.length > 8) _phone = '+${d.substring(0, 5)} ··· ${d.substring(d.length - 3)}';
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
    final verified = App.i.me.value?['verified'] == true;
    return PageShell(title: 'Settings', children: [
      const PageLabel('Account'),
      Group([
        SettingRow(icon: 'lock', title: 'Phone and password', sub: _phone.isEmpty ? 'Change your password' : _phone, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForgotScreen(initial: db.auth.currentUser?.phone ?? '')))),
        SettingRow(
          icon: 'check',
          title: 'Verify identity',
          sub: 'Get the blue tick',
          trailing: verified ? const GoldPill('Verified', size: 11) : null,
          onTap: verified ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VerifyScreen())),
        ),
        SettingRow(icon: 'handshake', title: 'Linked accounts', sub: 'Google · Facebook', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LinkedAccountsScreen()))),
      ]),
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
        if (App.i.feature('hidden_visits'))
          SettingRow(
            icon: 'crown',
            title: 'Hide me from profile visitors',
            sub: 'Adda Plus only',
            trailing: GoldSwitch(
              on: _hidden,
              onChanged: (v) async {
                if (v && !App.i.isPlus) {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusScreen()));
                  return;
                }
                if (await attempt(context, () => App.i.rpc('set_hidden_visits', {'p_on': v})) && mounted) setState(() => _hidden = v);
              },
            ),
          ),
        const SettingRow(icon: 'handshake', title: 'Who can message me', sub: 'Friends only stops new message requests', trailing: SizedBox.shrink()),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: AuthSeg(
            labels: const ['Everyone', 'Friends', 'No one'],
            index: _dmFrom,
            gold: true,
            onChanged: (i) async {
              if (await attempt(context, () => App.i.rpc('set_dm_from', {'p_from': _dmChoices[i]})) && mounted) setState(() => _dmFrom = i);
            },
          ),
        ),
        SettingRow(
          icon: 'warn',
          title: 'Blocked users',
          trailing: Text(_blockedCount > 0 ? '$_blockedCount  ›' : '›', style: jost(13, FontWeight.w700, U.mute)),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const BlockedScreen()));
            _loadPrivacy();
          },
        ),
      ]),
      const PageLabel('Notifications'),
      Group([
        const SettingRow(icon: 'headset', title: 'Push notifications', sub: 'Coming soon: phone alerts when Adda is closed', trailing: GoldSwitch(on: false)),
        SettingRow(
          icon: 'giftbox',
          title: 'Gifts and rewards',
          trailing: GoldSwitch(on: _ntfGifts, onChanged: (v) async {
            if (await attempt(context, () => App.i.rpc('set_notify_pref', {'p_key': 'gifts', 'p_on': v})) && mounted) setState(() => _ntfGifts = v);
          }),
        ),
        SettingRow(
          icon: 'handshake',
          title: 'Room invites',
          trailing: GoldSwitch(on: _ntfInvites, onChanged: (v) async {
            if (await attempt(context, () => App.i.rpc('set_notify_pref', {'p_key': 'invites', 'p_on': v})) && mounted) setState(() => _ntfInvites = v);
          }),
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
        ValueListenableBuilder<bool>(
          valueListenable: Fx.saver,
          builder: (_, on, __) => SettingRow(icon: 'crystal', title: 'Data saver', sub: 'Lighter effects and images', trailing: GoldSwitch(on: on, onChanged: Fx.setSaver)),
        ),
        SettingRow(icon: 'handshake', title: 'Help and support', sub: 'Questions and contact', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen()))),
        SettingRow(icon: 'lock', title: 'Privacy policy', onTap: () => LegalScreen.open(context)),
        SettingRow(icon: 'receipt', title: 'Terms of service', onTap: () => LegalScreen.open(context, terms: true)),
        SettingRow(icon: 'photo', title: 'Art credits', onTap: _artCredits),
        SettingRow(icon: 'check', title: 'Version', trailing: Text(appVersion, style: jost(13, FontWeight.w700, U.mute))),
      ]),
      const FxCard(),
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
