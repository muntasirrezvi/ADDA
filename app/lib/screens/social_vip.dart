import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/room_view.dart' show TopGifters;
import '../widgets/common.dart';
import '../widgets/relation_fx.dart';
import '../widgets/svga_player.dart' show SvgaView;
import '../widgets/badges.dart' show vipLabel;
import 'games_kit.dart' show art, Floaty;
import 'cp_screen.dart';
import 'profile_screen.dart';
import 'room_treasure.dart';
import 'salary.dart';
import 'party_games.dart' show grabBagById;
import 'wallet_screen.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';

// =====================================================================  VIP premium
const _vipCoins = [1000000, 3000000, 6000000, 12000000, 20000000, 40000000, 80000000, 160000000, 300000000, 600000000];
const _vipDays = [(200000, 3), (1000000, 5), (3000000, 7), (10000000, 15), (30000000, 30)];

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  @override
  void initState() {
    super.initState();
    App.i.reloadMe();
  }

  @override
  Widget build(BuildContext context) {
    return PageShell(
      title: 'VIP',
      children: [
        ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: App.i.me,
          builder: (_, me, __) {
            final on = isPremium(me);
            final until = DateTime.tryParse('${me?['vip_until'] ?? ''}')?.toLocal();
            final lv = (me?['vip_level'] as num?)?.toInt() ?? 0;
            final bought = (me?['vip_coins'] as num?)?.toInt() ?? 0;
            final next = _vipCoins.where((c) => c > bought).firstOrNull;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                decoration: BoxDecoration(
                  gradient: cssGradient(160, const [Color(0xF2332008), Color(0xF20D0A07)]),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0x66E8C47C)),
                  boxShadow: const [BoxShadow(color: Color(0x33E8C47C), blurRadius: 30)],
                ),
                child: Column(children: [
                  // the SVIP badge itself, big and alive (tap to see it full screen)
                  Semantics(
                    label: 'See your VIP badge',
                    child: GestureDetector(
                      onTap: () => showBadgeFull(context, image: svipAsset(lv.clamp(1, 10)), title: vipLabel(lv.clamp(1, 10)), glow: svipGlow[lv.clamp(1, 10)]!),
                      child: Image.asset('assets/ui/x-jcrown.webp', width: 116, height: 116, opacity: AlwaysStoppedAnimation(on ? 1 : .55)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(lv == 0 ? 'No VIP yet' : vipLabel(lv), style: cinzel(28, const Color(0xFFFFE2A6))),
                  const SizedBox(height: 4),
                  Text(on && until != null ? 'Active until ${_date(until)}' : 'Buy coins to unlock VIP', textAlign: TextAlign.center, style: jost(12, FontWeight.w500, const Color(0xFFE9DFCC))),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(minHeight: 8, value: next == null ? 1 : bought / next, backgroundColor: Colors.white12, color: U.gold),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: Text(next == null ? '${compact(bought)} VIP points' : 'Recharged ${compact(bought)} of ${compact(next)}', style: jost(11, FontWeight.w500, U.mute))),
                    Text(next == null ? 'Highest level' : '${vipLabel(lv + 1)} next', style: jost(11, FontWeight.w800, U.gold)),
                  ]),
                  const SizedBox(height: 14),
                  Tap(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: U.gbtn, boxShadow: U.gbtnShadow),
                      child: Text(on ? 'Recharge to upgrade' : 'Recharge to get VIP', style: jost(14, FontWeight.w800, U.dark)),
                    ),
                  ),
                ]),
              ),
            const Section('SVIP badges'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 1; i <= 10; i++)
                  GestureDetector(
                    onTap: () => showBadgeFull(context, image: svipAsset(i), title: vipLabel(i), glow: svipGlow[i]!, how: 'Buy ${compact(_vipCoins[i - 1])} coins in total (1 coin = 1 VIP point).'),
                    child: Container(
                      width: 78,
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: lv >= i ? C.gold.withValues(alpha: .12) : C.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: lv >= i ? C.gold : C.line),
                      ),
                      child: Column(children: [
                        Expanded(child: Opacity(opacity: lv >= i ? 1 : .5, child: Image.asset(svipAsset(i)))),
                        Text(vipLabel(i), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: lv >= i ? C.gold : C.mute)),
                      ]),
                    ),
                  ),
              ]),
            ),
            const Section('VIP features'),
            _perk(Icons.workspace_premium, 'VIP badge', 'Your SVIP badge (animated) next to your name in rooms, chat and your profile.'),
            _perk(Icons.face_retouching_natural, 'Profile decoration & special frame', 'A free VIP frame to wear while VIP is on: SVIP 1-2 Laurel, 3-4 Royal, 5-6 Diamond, 7+ Imperial. Put it on in Store → Frames when you want it.'),
            _perk(Icons.directions_car_filled, 'VIP special entrance', 'Your SVIP banner slides in with your name when you enter a room.'),
            _perk(Icons.visibility, 'See who visited your profile', 'Everyone sees how many people visited. Only VIP sees who.'),
            _perk(Icons.card_giftcard, 'VIP-only gifts', 'VIP Crown, VIP Supercar, Royal Sceptre and VIP Palace.'),
            const Section('How many days?'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text('Every purchase adds premium days on top of what you have. Higher VIP levels get bonus days on every purchase.', style: TextStyle(color: C.mute)),
            ),
            const SizedBox(height: 8),
            for (final d in _vipDays)
              ListTile(
                dense: true,
                leading: const Icon(Icons.monetization_on, color: C.gold),
                title: Text('Buy ${compact(d.$1)}+ coins'),
                trailing: Text('${d.$2} days', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
              ),
            const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text('+1 bonus day for every 2 VIP levels', style: TextStyle(color: C.mute, fontSize: 12))),
            const Section('VIP & SVIP levels (1 coin bought = 1 VIP point)'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _vipCoins.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: lv > i ? C.gold.withValues(alpha: .15) : C.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: lv > i ? C.gold : C.line),
                  ),
                  child: Column(children: [
                    Text(vipLabel(i + 1), style: TextStyle(fontWeight: FontWeight.w900, color: lv > i ? (i >= 6 ? const Color(0xFFFF4E6A) : C.gold) : C.text)),
                    Text(compact(_vipCoins[i]), style: const TextStyle(color: C.mute, fontSize: 11)),
                  ]),
                ),
            ]),
            ]);
          },
        ),
      ],
    );
  }

  Widget _perk(IconData i, String t, String s) => ListTile(
        leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: C.gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(12)), child: Icon(i, color: C.gold)),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(s, style: const TextStyle(color: C.mute, fontSize: 12)),
      );
}

String _date(DateTime d) => '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String ago(String? iso) {
  final t = DateTime.tryParse(iso ?? '');
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

// =====================================================================  profile visitors
class VisitorsScreen extends StatefulWidget {
  const VisitorsScreen({super.key});
  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await App.i.rpc('my_visitors') as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final list = List<Map<String, dynamic>>.from(d?['list'] as List? ?? const []);
    final prem = d?['premium'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile visitors')),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : RefreshIndicator(
              color: C.gold,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    _num('${d['today']}', 'Last 24 h'),
                    _num('${d['total']}', 'All visitors'),
                  ]),
                ),
                if (!prem)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF5A3A10), Color(0xFF1E1208)]),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: C.gold2),
                    ),
                    child: Column(children: [
                      const Icon(Icons.lock, color: C.gold, size: 34),
                      const SizedBox(height: 6),
                      Text('See who visited you', style: serif(20)),
                      const SizedBox(height: 4),
                      const Text('VIP premium shows the name and profile of every visitor. Buy coins to unlock it.', textAlign: TextAlign.center, style: TextStyle(color: C.mute)),
                      const SizedBox(height: 12),
                      GoldButton(label: 'Get VIP premium', icon: Icons.workspace_premium, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen())).then((_) => _load())),
                    ]),
                  ),
                if (list.isEmpty) const EmptyState('No visitors yet', icon: Icons.visibility_off),
                for (final v in list)
                  prem
                      ? ListTile(
                          leading: Avatar(profile: v, size: 44),
                          title: Row(children: [
                            Flexible(child: Text('${v['username']}', overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 6),
                            LevelBadge(levelOf(v)),
                          ]),
                          subtitle: Text('ID ${v['public_id']} · ${ago(v['last_at'] as String?)}${(v['visits'] as num? ?? 1) > 1 ? ' · ${v['visits']} visits' : ''}',
                              style: const TextStyle(color: C.mute, fontSize: 12)),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: v['user_id'] as String))),
                        )
                      : ListTile(
                          leading: ColorFiltered(
                            colorFilter: _blur,
                            child: const CircleAvatar(radius: 22, backgroundColor: Color(0xFF3A2A4A), child: Icon(Icons.person, color: Colors.white54)),
                          ),
                          title: Container(height: 12, width: 90, decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(6))),
                          subtitle: Text('Someone visited · ${ago(v['last_at'] as String?)}', style: const TextStyle(color: C.mute, fontSize: 12)),
                          trailing: const Icon(Icons.lock, color: C.gold, size: 18),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen())),
                        ),
              ]),
            ),
    );
  }

  static final _blur = ColorFilter.mode(Colors.black.withValues(alpha: .2), BlendMode.darken);

  Widget _num(String v, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Column(children: [Text(v, style: serif(26)), Text(l, style: const TextStyle(color: C.mute, fontSize: 12))]),
        ),
      );
}

// =====================================================================  CP & friends
class RelationsCard extends StatefulWidget {
  const RelationsCard({super.key, required this.userId});
  final String userId;
  @override
  State<RelationsCard> createState() => _RelationsCardState();
}

class _RelationsCardState extends State<RelationsCard> {
  Map<String, dynamic>? _d;
  bool get _mine => widget.userId == myId;
  bool _ownLoaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await App.i.rpc('rel_list', {'p_user': _mine ? null : widget.userId}) as Map);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _ask(String kind) async {
    final cp = kind == 'cp';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(cp ? Icons.favorite : Icons.handshake, color: cp ? const Color(0xFFFF5C8A) : C.gold, size: 40),
        title: Text(cp ? 'Ask to be your CP?' : 'Add as close friend?', style: serif(20), textAlign: TextAlign.center),
        content: Text(
          cp ? 'A CP is your couple partner. You can have one CP at a time and send each other the special CP gifts.' : 'Close friends can send each other the special Friend gifts.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: C.mute))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: Colors.black), onPressed: () => Navigator.pop(ctx, true), child: const Text('Send request')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await attempt(context, () => App.i.rpc('rel_request', {'p_user': widget.userId, 'p_kind': kind}), ok: 'Request sent')) _load();
  }

  Future<void> _answer(int id, bool yes) async {
    if (await attempt(context, () => App.i.rpc('rel_answer', {'p_id': id, 'p_accept': yes}), ok: yes ? 'Accepted' : 'Declined')) _load();
  }

  Future<void> _end(int id, String what) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('End $what?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End', style: TextStyle(color: C.ruby))),
        ],
      ),
    );
    if (ok == true && mounted && await attempt(context, () => App.i.rpc('rel_end', {'p_id': id}))) _load();
  }

  Widget _pairSide(Map<String, dynamic> p) => SizedBox(
        width: 96,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          RelationRing(size: 54, child: Avatar(profile: p, size: 54, decor: false)),
          const SizedBox(height: 4),
          Text('${p['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox(height: 8);
    final cp = d['cp'] as Map?;
    Profiles.load([widget.userId]).then((_) { if (mounted && Profiles.get(widget.userId) != null && !_ownLoaded) setState(() => _ownLoaded = true); });
    final friends = List<Map>.from(d['friends'] as List? ?? const []);
    final incoming = List<Map>.from(d['incoming'] as List? ?? const []);
    final outgoing = List<Map>.from(d['outgoing'] as List? ?? const []);
    final hasCp = outgoing.any((o) => o['kind'] == 'cp');
    final hasFriend = outgoing.any((o) => o['kind'] == 'friend');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      for (final r in incoming)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFF3A1226), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFF5C8A))),
          child: Row(children: [
            Avatar(profile: Map<String, dynamic>.from(r), size: 38),
            const SizedBox(width: 10),
            Expanded(child: Text('${r['username']} wants to be your ${r['kind'] == 'cp' ? 'CP 💞' : 'close friend 🤝'}', style: const TextStyle(fontWeight: FontWeight.w700))),
            IconButton(onPressed: () => _answer((r['id'] as num).toInt(), false), icon: const Icon(Icons.close, color: C.ruby)),
            IconButton(onPressed: () => _answer((r['id'] as num).toInt(), true), icon: const Icon(Icons.check_circle, color: C.emerald)),
          ]),
        ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF3A1226), Color(0xFF1A0A14)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFF5C8A).withValues(alpha: .5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const CpLogo(size: 24, beat: false),
            const SizedBox(width: 6),
            const Text('Couple', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .5)),
            const Spacer(),
            if (_mine || cp != null)
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CpScreen(userId: widget.userId))),
                child: const Text('CP page ›', style: TextStyle(color: Color(0xFFFF5C8A))),
              ),
            if (!_mine && cp == null && !hasCp)
              TextButton.icon(onPressed: () => _ask('cp'), icon: const Icon(Icons.favorite_border, size: 16, color: Color(0xFFFF5C8A)), label: const Text('Be my CP', style: TextStyle(color: Color(0xFFFF5C8A)))),
            if (!_mine && hasCp && cp == null) const Text('CP request sent', style: TextStyle(color: C.mute, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
          if (cp == null)
            Text(_mine ? 'No CP yet. Open someone\'s profile and tap "Be my CP".' : 'No CP yet', style: const TextStyle(color: C.mute, fontSize: 12))
          else
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: cp['user_id'] as String))),
              onLongPress: _mine || cp['user_id'] == myId ? () => _end((cp['id'] as num).toInt(), 'your CP') : null,
              // the two of them in pink CP rings with the beating CP heart in between
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _pairSide(Profiles.get(widget.userId) ?? {'id': widget.userId, 'username': ''}),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    const CpLogo(size: 40),
                    if (cp['since'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('Together ${DateTime.now().difference(DateTime.parse(cp['since'] as String)).inDays + 1} days',
                            style: const TextStyle(color: cpRose, fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ),
                  ]),
                  _pairSide(Map<String, dynamic>.from(cp)),
                ]),
              ),
            ),
          const Divider(height: 22, color: Colors.white12),
          Row(children: [
            const BffLogo(size: 22),
            const SizedBox(width: 6),
            Text('Close friends (${friends.length})', style: const TextStyle(fontWeight: FontWeight.w900)),
            const Spacer(),
            if (!_mine && !hasFriend)
              TextButton.icon(onPressed: () => _ask('friend'), icon: const Icon(Icons.person_add, size: 16, color: C.gold), label: const Text('Add friend', style: TextStyle(color: C.gold))),
            if (!_mine && hasFriend) Text(outgoing.any((o) => o['kind'] == 'friend' && o['status'] == 'accepted') ? 'Friends ✓' : 'Request sent', style: const TextStyle(color: C.mute, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
          if (friends.isEmpty)
            const Text('No close friends yet', style: TextStyle(color: C.mute, fontSize: 12))
          else
            SizedBox(
              height: 80,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final f in friends)
                  GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: f['user_id'] as String))),
                    onLongPress: _mine ? () => _end((f['id'] as num).toInt(), 'this friendship') : null,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Column(children: [
                        Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
                          RelationRing(size: 40, cp: false, child: Avatar(profile: Map<String, dynamic>.from(f), size: 40, decor: false)),
                          const Positioned(bottom: -4, child: BffLogo(size: 16)),
                        ]),
                        const SizedBox(height: 3),
                        SizedBox(width: 56, child: Text('${f['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))),
                      ]),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

// =====================================================================  room ranking (top bar)
class RoomTopBar extends StatefulWidget {
  const RoomTopBar({super.key, required this.roomId, required this.refresh});
  final int roomId;
  /// bumps whenever a gift or game happens so the numbers stay fresh
  final Listenable refresh;
  @override
  State<RoomTopBar> createState() => _RoomTopBarState();
}

class _RoomTopBarState extends State<RoomTopBar> {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 90), (_) => _load());
    widget.refresh.addListener(_soon);
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _load);
  }

  @override
  void dispose() {
    _t?.cancel();
    _debounce?.cancel();
    widget.refresh.removeListener(_soon);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_top', {'p_room': widget.roomId, 'p_period': 'day'}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final list = List<Map<String, dynamic>>.from(_d?['list'] as List? ?? const []);
    final top = list.take(3).toList();
    final total = _d?['total'] as num? ?? 0;
    return TopGifters(
      onTap: () => showRoomTop(context, widget.roomId),
      faces: [for (final u in top) Avatar(profile: u, size: 26, decor: false)],
      label: total > 0 ? compact(total) : 'Top',
    );
  }
}

const _medal = [Color(0xFFFFD36B), Color(0xFFD8DEE9), Color(0xFFE0915A)];

void showRoomTop(BuildContext context, int roomId) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      maxChildSize: .92,
      builder: (_, scroll) => DefaultTabController(
        length: 3,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Row(children: [const Icon(Icons.emoji_events, color: C.gold), const SizedBox(width: 6), Text('Room ranking', style: serif(20))])),
          const TabBar(indicatorColor: C.gold, labelColor: C.gold, unselectedLabelColor: C.mute, tabs: [Tab(text: 'Today'), Tab(text: '7 days'), Tab(text: 'All time')]),
          Expanded(
            child: TabBarView(children: [
              for (final p in const ['day', 'week', 'all']) _TopList(roomId: roomId, period: p),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class _TopList extends StatelessWidget {
  const _TopList({required this.roomId, required this.period});
  final int roomId;
  final String period;
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: App.i.rpc('room_top', {'p_room': roomId, 'p_period': period}),
      builder: (_, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: C.gold));
        final d = Map<String, dynamic>.from(snap.data as Map);
        final list = List<Map<String, dynamic>>.from(d['list'] as List);
        return ListView(padding: const EdgeInsets.only(bottom: 30), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              _box('Total', d['total'] as num),
              _box('Gifts', d['gifts'] as num),
              _box('Games', d['games'] as num),
            ]),
          ),
          if (list.isEmpty) const EmptyState('No gifts or games here yet', icon: Icons.emoji_events_outlined),
          for (var i = 0; i < list.length; i++)
            ListTile(
              leading: SizedBox(
                width: 76,
                child: Row(children: [
                  SizedBox(
                    width: 26,
                    child: i < 3 ? Icon(Icons.military_tech, color: _medal[i], size: 24) : Text('${i + 1}', textAlign: TextAlign.center, style: const TextStyle(color: C.mute, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 6),
                  Avatar(profile: list[i], size: 42),
                ]),
              ),
              title: Row(children: [
                Flexible(child: Text('${list[i]['username']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                const SizedBox(width: 4),
                LevelBadge(levelOf(list[i])),
              ]),
              subtitle: Text('Gifts ${compact(list[i]['gifts'] as num)} · Games ${compact(list[i]['games'] as num)}', style: const TextStyle(color: C.mute, fontSize: 12)),
              trailing: CoinText(compact(list[i]['total'] as num), size: 14),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: list[i]['user_id'] as String))),
            ),
        ]);
      },
    );
  }

  Widget _box(String l, num v) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Column(children: [Text(compact(v), style: serif(18, color: C.gold)), Text(l, style: const TextStyle(color: C.mute, fontSize: 11))]),
        ),
      );
}

// =====================================================================  room game boxes
class RoomBoxesButton extends StatefulWidget {
  const RoomBoxesButton({super.key, required this.roomId, required this.refresh});
  final int roomId;
  final Listenable refresh;
  @override
  State<RoomBoxesButton> createState() => _RoomBoxesButtonState();
}

class _RoomBoxesButtonState extends State<RoomBoxesButton> {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 90), (_) => _load());
    widget.refresh.addListener(_soon);
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _load);
  }

  @override
  void dispose() {
    _t?.cancel();
    _debounce?.cancel();
    widget.refresh.removeListener(_soon);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_boxes', {'p_room': widget.roomId}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  int get _ready {
    final boxes = List<Map>.from(_d?['boxes'] as List? ?? const []);
    if (((_d?['mine'] as num?) ?? 0) <= 0) return 0;
    return boxes.where((b) => b['open'] == true && b['claimed'] == null).length;
  }

  double get _progress {
    final boxes = List<Map>.from(_d?['boxes'] as List? ?? const []);
    if (boxes.isEmpty) return 0;
    final tot = (_d?['total'] as num?)?.toDouble() ?? 0;
    final next = boxes.where((b) => b['open'] != true).firstOrNull;
    if (next == null) return 1;
    return (tot / (next['need'] as num)).clamp(0, 1).toDouble();
  }

  int get _icon {
    final boxes = List<Map>.from(_d?['boxes'] as List? ?? const []);
    final opened = boxes.where((b) => b['open'] == true).length;
    return (opened + 1).clamp(1, 5);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _ready;
    return GestureDetector(
      onTap: () => _sheet(context),
      child: SizedBox(
        width: 58,
        height: 62,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          SizedBox(width: 52, height: 52, child: CircularProgressIndicator(value: _progress, strokeWidth: 3, backgroundColor: Colors.black38, color: C.gold)),
          ready > 0 ? Floaty(child: art('chest_$_icon', size: 40)) : art('chest_$_icon', size: 38),
          Positioned(
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8), border: Border.all(color: C.gold2)),
              child: Text('${List.from(_d?['boxes'] as List? ?? const []).where((b) => b['open'] == true).length}/5', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
            ),
          ),
          if (ready > 0)
            Positioned(
              top: -2,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(color: C.ruby, shape: BoxShape.circle),
                child: Text('$ready', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
              ),
            ),
        ]),
      ),
    );
  }

  void _sheet(BuildContext context) {
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (_, a, __) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: RoomTreasure(roomId: widget.roomId, onChanged: _load),
        ),
      ),
    ));
  }
}

// =====================================================================  lucky-bag events
/// Live lucky bags across the app (home screen strip + room banner).
class LiveBags {
  static final list = ValueNotifier<List<Map<String, dynamic>>>([]);
  static Timer? _t;
  static int _users = 0;

  static void start() {
    _users++;
    if (_t != null) return;
    refresh();
    _t = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  static void stop() {
    _users = (_users - 1).clamp(0, 99);
    if (_users == 0) {
      _t?.cancel();
      _t = null;
    }
  }

  static Future<void> refresh() async {
    try {
      list.value = List<Map<String, dynamic>>.from(await App.i.rpc('live_bags') as List);
    } catch (_) {}
  }
}

/// Grab a bag from anywhere — lucky bags are worldwide, no need to join the room.
Future<void> goGrab(BuildContext context, Map<String, dynamic> bag) async {
  await grabBagById(context, (bag['id'] as num).toInt());
  await LiveBags.refresh();
}

class LiveBagsStrip extends StatefulWidget {
  const LiveBagsStrip({super.key});
  @override
  State<LiveBagsStrip> createState() => _LiveBagsStripState();
}

class _LiveBagsStripState extends State<LiveBagsStrip> {
  @override
  void initState() {
    super.initState();
    LiveBags.start();
  }

  @override
  void dispose() {
    LiveBags.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: LiveBags.list,
      builder: (_, bags, __) {
        if (bags.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Section('Lucky Bag events 🧧'),
          SizedBox(
            height: 92,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: bags.length,
              itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(right: 10), child: BagCard(bag: bags[i])),
            ),
          ),
        ]);
      },
    );
  }
}

class BagCard extends StatelessWidget {
  const BagCard({super.key, required this.bag, this.width = 290});
  final Map<String, dynamic> bag;
  final double width;
  @override
  Widget build(BuildContext context) {
    final grabbed = bag['grabbed'] == true;
    return GestureDetector(
      onTap: () => goGrab(context, bag),
      child: Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFE2412F), Color(0xFFB0121E), Color(0xFF7A0A14)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFFD36B), width: 1.2),
          boxShadow: [BoxShadow(color: const Color(0xFFE2412F).withValues(alpha: .35), blurRadius: 10)],
        ),
        child: Row(children: [
          Floaty(child: art('luckybag', size: 56)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${bag['host']} · ${bag['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.monetization_on, size: 14, color: Color(0xFFFFD36B)),
                const SizedBox(width: 3),
                Text(grouped((bag['total'] as num).toInt()), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFE9A8))),
                Text('  · ${bag['left_count']} left', style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ]),
              Text('in ${bag['room_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white70)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFF1B8), Color(0xFFF2B83A)]), borderRadius: BorderRadius.circular(20)),
            child: Text(grabbed ? 'Open' : 'Go', style: const TextStyle(color: Color(0xFF5A1A06), fontWeight: FontWeight.w900)),
          ),
        ]),
      ),
    );
  }
}

/// Thin banner inside rooms for bags running in other rooms.
class RoomBagBanner extends StatefulWidget {
  const RoomBagBanner({super.key, required this.roomId});
  final int roomId;
  @override
  State<RoomBagBanner> createState() => _RoomBagBannerState();
}

class _RoomBagBannerState extends State<RoomBagBanner> {
  int _i = 0;
  Timer? _rot;
  final _closed = <int>{};

  @override
  void initState() {
    super.initState();
    LiveBags.start();
    _rot = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _rot?.cancel();
    LiveBags.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: LiveBags.list,
      builder: (_, all, __) {
        // every live bag in the world that I have not grabbed yet; up to two at a time, rotating
        final bags = all.where((b) => b['grabbed'] != true && !_closed.contains(b['id'])).toList();
        if (bags.isEmpty) return const SizedBox.shrink();
        final show = [for (var k = 0; k < math.min(2, bags.length); k++) bags[(_i + k) % bags.length]];
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Column(children: [
            for (final b in show)
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                transitionBuilder: (c, a) => SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(a), child: c),
                child: Padding(
                  key: ValueKey(b['id']),
                  padding: const EdgeInsets.only(bottom: 4),
                  child: BagStrip(bag: b, onClose: () => setState(() => _closed.add((b['id'] as num).toInt()))),
                ),
              ),
          ]),
        );
      },
    );
  }
}

/// Slim red-gold lucky bag strip (like the event banners in big voice apps): host, amount, people left and Go.
class BagStrip extends StatelessWidget {
  const BagStrip({super.key, required this.bag, this.onClose});
  final Map<String, dynamic> bag;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final host = <String, dynamic>{'avatar_url': bag['host_avatar'], 'avatar_preset': bag['host_preset'], 'username': bag['host']};
    return GestureDetector(
      onTap: () => goGrab(context, bag),
      child: Container(
        height: 44,
        padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFF7A2A), Color(0xFFE2412F), Color(0xFFB0121E)]),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFFD36B), width: 1.2),
          boxShadow: [BoxShadow(color: const Color(0xFFE2412F).withValues(alpha: .4), blurRadius: 8)],
        ),
        child: Row(children: [
          Avatar(profile: host, size: 36),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${bag['host'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
              Text('${compact(bag['total'] as num)} coins ${bag['title'] ?? 'Lucky Bag'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Color(0xFFFFE9A8), fontWeight: FontWeight.w700)),
            ]),
          ),
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF7A0A14), shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFD36B))),
            child: FittedBox(child: Padding(padding: const EdgeInsets.all(2), child: Text('${bag['left_count']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11)))),
          ),
          const SizedBox(width: 4),
          Floaty(child: art('luckybag', size: 34)),
          const SizedBox(width: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFF1B8), Color(0xFFF2B83A)]), borderRadius: BorderRadius.circular(16)),
            child: const Text('Go', style: TextStyle(color: Color(0xFF5A1A06), fontWeight: FontWeight.w900)),
          ),
          if (onClose != null)
            GestureDetector(
              onTap: onClose,
              child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.close, size: 14, color: Colors.white70)),
            ),
        ]),
      ),
    );
  }
}

Future<void> showEventBagSetup(BuildContext context, int roomId) async {
  final total = TextEditingController(text: '200000');
  final count = TextEditingController(text: '20');
  final title = TextEditingController(text: 'Welcome party');
  var minutes = 30;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Floaty(child: art('luckybag', size: 70))),
          Text('Start a Lucky Bag event', style: serif(22), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('Your event shows to every active user worldwide — on the home screen and at the top of every room. Anyone can tap Go and grab coins.',
              textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 12)),
          const SizedBox(height: 14),
          TextField(controller: title, maxLength: 24, decoration: const InputDecoration(labelText: 'Event name', counterText: '')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: total, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total coins'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'How many people'))),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final m in const [10, 30, 60, 180])
              ChoiceChip(
                label: Text(m < 60 ? '$m min' : '${m ~/ 60} h'),
                selected: minutes == m,
                selectedColor: C.gold,
                labelStyle: TextStyle(color: minutes == m ? Colors.black : C.text, fontWeight: FontWeight.w700),
                onSelected: (_) => set(() => minutes = m),
              ),
          ]),
          const SizedBox(height: 16),
          GoldButton(
            label: 'Start event',
            icon: Icons.celebration,
            onTap: () async {
              final t = int.tryParse(total.text.replaceAll(',', '').trim()) ?? 0;
              final c = int.tryParse(count.text.trim()) ?? 0;
              final have = App.i.coins.value;
              if (t > have) {
                final go = await showDialog<bool>(
                  context: ctx,
                  builder: (d) => AlertDialog(
                    title: const Text('Not enough coins'),
                    content: Text('This Lucky Bag needs ${compact(t)} coins but you have ${compact(have)}.\n\nRecharge, or make the bag smaller.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Change amount')),
                      FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Recharge')),
                    ],
                  ),
                );
                if (go == true && ctx.mounted) {
                  await Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen()));
                }
                return;
              }
              final ok = await attempt(ctx, () async {
                await App.i.rpc('event_bag_create', {'p_room': roomId, 'p_total': t, 'p_count': c, 'p_minutes': minutes, 'p_title': title.text});
                await App.i.refreshWallet();
              }, ok: 'Your Lucky Bag event is live 🧧');
              if (ok && ctx.mounted) {
                Navigator.pop(ctx);
                LiveBags.refresh();
              }
            },
          ),
        ]),
      );
    }),
  );
}

// =====================================================================  lucky gift win
Future<void> showLuckyWin(BuildContext context, int mult, int won) async {
  final big = mult >= 50;
  final nav = Navigator.of(context);
  unawaited(Future.delayed(Duration(milliseconds: big ? 3200 : 2200), () {
    if (nav.canPop()) nav.maybePop();
  }));
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'win',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (_, __, ___) => const SizedBox.shrink(),
    transitionBuilder: (ctx, a, __, ___) {
      final t = Curves.elasticOut.transform(a.value.clamp(0, 1));
      return Center(
        child: Transform.scale(
          scale: .4 + .6 * t,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: 280,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFE2412F), Color(0xFF8A0A18)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0xFFFFD36B), width: 2),
                boxShadow: [BoxShadow(color: const Color(0xFFFFD36B).withValues(alpha: .45), blurRadius: 30)],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // "Great!" burst (svgastore.com free pack)
                const SizedBox(width: 170, height: 88, child: SvgaView(source: 'assets/svga/great.svga', sound: false, fit: BoxFit.contain)),
                Text(big ? 'SUPER WIN' : 'LUCKY WIN', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 3, color: Color(0xFFFFE9A8))),
                const SizedBox(height: 4),
                ShaderMask(
                  shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF6D8), Color(0xFFF2B83A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
                  child: Text('×$mult', style: serif(big ? 76 : 64, color: Colors.white)),
                ),
                const SizedBox(height: 6),
                CoinText('+${grouped(won)}', size: 24),
              ]),
            ),
          ),
        ),
      );
    },
  );
}

// =====================================================================  referrals
class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  Map<String, dynamic>? _d;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await App.i.rpc('my_referrals') as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  String _tk(num v) => '৳${v % 1 == 0 ? grouped(v.toInt()) : v.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final people = List<Map<String, dynamic>>.from(d?['people'] as List? ?? const []);
    final history = List<Map<String, dynamic>>.from(d?['history'] as List? ?? const []);
    final pct = (((d?['pct'] as num?) ?? 0.1) * 100).round();
    final mpct = (((d?['monthly_pct'] as num?) ?? 0.03) * 100).round();
    final months = List<Map<String, dynamic>>.from(d?['months'] as List? ?? const []);
    final bonusDue = months.where((m) => m['finished'] == true && m['bonus_paid'] != true).fold<num>(0, (a, m) => a + ((m['bonus_bdt'] as num?) ?? 0));
    void copy(String text, String msg) {
      Clipboard.setData(ClipboardData(text: text));
      toast(context, msg);
    }

    final invite = d == null ? '' : 'Join me on Adda — voice rooms, gifts and games! Use my referral code ${d['code']} when you sign up.';
    // same two sides as the prototype: official BD / Moderators earn taka, everyone else gets coins
    final official = d?['official'] == true;
    final coinsMonth = (d?['coins_month'] as num?) ?? 0;
    final coinsTotal = (d?['coins_total'] as num?) ?? 0;
    final steps = official
        ? [
            'Share your code. Users enter it when they sign up.',
            'Each time they buy coins, $pct% is added to your account in taka.',
            'At month end you get a $mpct% bonus on their total, also in taka.',
          ]
        : [
            'Share your code. Friends enter it when they sign up.',
            'Each time they buy coins, you get $pct% of it as a coin gift.',
            'Coins land in your wallet right away. Use them for gifts and the store.',
          ];
    return PageShell(title: 'Invite & earn', children: [
      if (d == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: U.gold)))
      else ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: cssGradient(150, const [Color(0xFF1F4E96), Color(0xFF2B6CB0), Color(0xFF4FA3D9)], const [0, .55, 1]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0x55FFFFFF)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('REFERRAL PROGRAMME', style: jost(11, FontWeight.w800, const Color(0xFFD8F3FF))),
                  const SizedBox(height: 4),
                  Text(official ? 'Earn $pct% in taka' : 'Get $pct% back in coins', style: cinzel(22, Colors.white, 1.25)),
                  const SizedBox(height: 6),
                  Text(
                      official
                          ? 'On every top-up by users under you, plus a $mpct% monthly bonus. Paid in taka by the Adda team.'
                          : 'Every time a friend you invited buys coins, you get $pct% of it as a coin gift.',
                      style: jost(12, FontWeight.w400, const Color(0xFFE6F6FF))),
                ]),
              ),
              Image.asset('assets/ui/x-handshake.webp', width: 86, height: 86),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x66FFFFFF))),
              child: Row(children: [
                Expanded(child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text('${d['code']}', style: jost(20, FontWeight.w800, Colors.white).copyWith(letterSpacing: 3)))),
                Tap(
                  onTap: () => copy('${d['code']}', 'Code copied'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: const Color(0xFF22C39A), borderRadius: BorderRadius.circular(12)),
                    child: Text('Copy', style: jost(12, FontWeight.w800, Colors.white)),
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  label: 'Share',
                  child: Tap(
                    onTap: () => copy(invite, 'Invite message copied — paste it to your friends'),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x66FFFFFF))),
                      child: const Icon(Icons.share, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          _stat('${d['joined']}', 'Friends invited'),
          const SizedBox(width: 10),
          _stat('${people.where((p) => ((p[official ? 'bought_bdt' : 'bought_coins'] as num?) ?? 0) > 0).length}', 'Bought coins'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _stat(official ? _tk((d['pending'] as num) + bonusDue) : compact(coinsMonth), official ? 'To be paid' : 'Coins this month', const Color(0xFF7FF0CF)),
          const SizedBox(width: 10),
          _stat(official ? _tk(d['paid'] as num) : compact(coinsTotal), official ? 'Paid to you' : 'Total coins', const Color(0xFFFFE3A0)),
        ]),
        const SizedBox(height: 10),
        Text(
            official
                ? "The Adda team sends it to you by hand every week or month. Coins can't be withdrawn."
                : 'Rewards come as coins straight to your wallet. Taka earnings are only for official BD and Moderators.', style: jost(11.5, FontWeight.w400, U.mute)),
        const PageLabel('How it works'),
        PCard(
          child: Column(children: [
            for (var n = 0; n < steps.length; n++)
              Padding(
                padding: EdgeInsets.only(top: n == 0 ? 0 : 12),
                child: Row(children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg),
                    child: Text('${n + 1}', style: jost(12, FontWeight.w800, U.dark)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(steps[n], style: jost(12.5))),
                ]),
              ),
          ]),
        ),
        if (official && months.isNotEmpty) ...[
          const PageLabel('Month by month'),
          Group([
            for (final m in months)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_month('${m['month']}'), style: jost(13, FontWeight.w800)),
                      Text('Friends bought ${_tk(m['purchases_bdt'] as num)} · $pct% = ${_tk(m['commission_bdt'] as num)}', style: jost(11, FontWeight.w400, U.mute)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('+${_tk(m['bonus_bdt'] as num)}', style: jost(13, FontWeight.w800, const Color(0xFF7FF0CF))),
                    Text(
                      m['bonus_paid'] == true ? '$mpct% bonus · paid' : m['finished'] == true ? '$mpct% bonus · to be paid' : '$mpct% bonus · this month',
                      style: jost(10.5, FontWeight.w500, m['bonus_paid'] == true ? const Color(0xFF7FF0CF) : U.gold),
                    ),
                  ]),
                ]),
              ),
          ]),
        ],
        if (d['referred_by'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('You were invited by ${(d['referred_by'] as Map)['username']} (ID ${(d['referred_by'] as Map)['public_id']})', style: jost(12, FontWeight.w400, U.mute)),
          )
        else if (d['can_add'] == true) ...[
          const PageLabel('Were you invited?'),
          Row(children: [
            Expanded(child: TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Friend\'s referral code'))),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                if (await attempt(context, () => App.i.rpc('set_referrer', {'p_code': _code.text.trim()}), ok: 'Saved. Thanks!')) _load();
              },
              child: const Text('Add'),
            ),
          ]),
        ],
        const PageLabel('Your friends'),
        if (people.isEmpty)
          const EmptyState('No one yet — share your code!', icon: Icons.group_add)
        else
          Group([
            for (final p in people)
              ListTile(
                leading: Avatar(profile: p, size: 40),
                title: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13, FontWeight.w700)),
                subtitle: Text(
                    official
                        ? 'ID ${p['public_id']} · bought ${_tk(p['bought_bdt'] as num)}'
                        : ((p['bought_coins'] as num?) ?? 0) > 0
                            ? 'Bought ${compact(p['bought_coins'] as num)} coins'
                            : 'Signed up · no top-up yet',
                    style: jost(11, FontWeight.w400, U.mute)),
                trailing: Text(official ? '+${_tk(p['earned'] as num)}' : '+${compact((p['earned_coins'] as num?) ?? 0)}', style: jost(13, FontWeight.w800, const Color(0xFF7FF0CF))),
              ),
          ]),
        if (official && history.isNotEmpty) ...[
          const PageLabel('Commission history'),
          Group([
            for (final h in history)
              ListTile(
                title: Text('${h['username']} bought ${compact(h['coins'] as num)} coins', style: jost(13, FontWeight.w700)),
                subtitle: Text('${ago(h['created_at'] as String?)} · paid ${_tk(h['paid_bdt'] as num)}', style: jost(11, FontWeight.w400, U.mute)),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_tk(h['bdt'] as num), style: jost(13, FontWeight.w800)),
                  Text(h['status'] == 'paid' ? 'Paid' : 'Pending', style: jost(10.5, FontWeight.w600, h['status'] == 'paid' ? const Color(0xFF7FF0CF) : U.gold)),
                ]),
              ),
          ]),
        ],
      ],
    ]);
  }

  static const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  String _month(String ymd) {
    final p = ymd.split('-');
    if (p.length < 2) return ymd;
    return '${_monthNames[(int.tryParse(p[1]) ?? 1) - 1]} ${p[0]}';
  }

  Widget _stat(String v, String l, [Color color = U.ink]) => Expanded(
        child: PCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: jost(20, FontWeight.w800, color))),
            Text(l, style: jost(11, FontWeight.w400, U.mute)),
          ]),
        ),
      );
}
