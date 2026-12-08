import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'badges.dart';
import 'common.dart';

/// Medals, like Yari: you win them by doing things (1 to 3 stars) and can wear up to 5 on your profile.

const _medalArt = {
  'lucky777': 'assets/games/sym_77.webp',
  'game_master': 'assets/games/chip_5m.webp',
  'gift_hero': 'assets/gifts/crown.webp',
  'gift_star': 'assets/home/ruby_star.webp',
  'charm_master': 'assets/gifts/crystal_rose.webp',
  'weekly_top': 'assets/games/crown.webp',
  'cp_star': 'assets/gifts/cp_swans.webp',
  'vip_star': 'assets/gifts/vip_crown.webp',
  'family': 'assets/home/shield.webp',
};

const medalAbout = {
  'level': 'Reach Lv 10, 50 and 100',
  'lucky777': 'Win 1M, 10M and 100M coins in Lucky 777 and Fruit 777',
  'game_master': 'Win 10M, 100M and 1B coins in games',
  'gift_hero': 'Send 1M, 10M and 100M coins of gifts',
  'gift_star': 'Receive 1M, 10M and 100M diamonds of gifts',
  'charm_master': 'Get gifts from 10, 50 and 200 different people',
  'weekly_top': 'Win a weekly top-3 honour badge 1, 5 and 20 times',
  'cp_star': 'Have a CP, then stay together 30 and 100 days',
  'vip_star': 'Reach SVIP 1, SVIP 4 and SVIP 7',
  'family': 'Join a family',
};

/// One medal: its 3D base (bronze, silver or gold by stars) with the medal's picture in the middle,
/// its name and stars. Locked medals are grey.
class MedalView extends StatelessWidget {
  const MedalView({super.key, required this.medal, this.size = 80, this.label = true, this.level = 1});
  final Map<String, dynamic> medal;
  final double size;
  final bool label;
  final int level;

  @override
  Widget build(BuildContext context) {
    final stars = (medal['stars'] as num? ?? 0).toInt();
    final id = '${medal['id']}';
    Widget pic;
    if (id == 'level') {
      pic = Image.asset(levelEmblemAsset(level), width: size, height: size, fit: BoxFit.contain);
    } else {
      pic = SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          Image.asset('assets/levels/medal_${stars.clamp(1, 3)}.webp', width: size, height: size, fit: BoxFit.contain),
          Padding(
            padding: EdgeInsets.only(top: stars >= 2 ? size * .1 : 0),
            child: Image.asset(_medalArt[id] ?? 'assets/games/crown.webp', width: size * .36, height: size * .36, fit: BoxFit.contain),
          ),
        ]),
      );
    }
    if (stars == 0) {
      pic = Opacity(
        opacity: .4,
        child: ColorFiltered(colorFilter: const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]), child: pic),
      );
    }
    if (!label) return pic;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      pic,
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) Icon(Icons.star, size: 12, color: i < stars ? const Color(0xFFFFD36B) : Colors.white24),
      ]),
      Text('${medal['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: stars > 0 ? Colors.white : C.mute)),
    ]);
  }
}

Future<Map<String, dynamic>> loadMedals(String userId) async => Map<String, dynamic>.from(await App.i.rpc('user_medals', {'p_user': userId}) as Map);

/// A small row of the medals someone wears, for their profile.
class WornMedals extends StatefulWidget {
  const WornMedals({super.key, required this.userId, this.size = 34});
  final String userId;
  final double size;
  @override
  State<WornMedals> createState() => _WornMedalsState();
}

class _WornMedalsState extends State<WornMedals> {
  Map<String, dynamic>? _d;
  @override
  void initState() {
    super.initState();
    loadMedals(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final worn = List<String>.from((_d?['worn'] as List?) ?? const []);
    if (worn.isEmpty) return const SizedBox.shrink();
    final all = {for (final m in (_d!['medals'] as List)) '${(m as Map)['id']}': Map<String, dynamic>.from(m)};
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: widget.userId))),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(spacing: 4, alignment: WrapAlignment.center, children: [
          for (final id in worn)
            if (all[id] != null) MedalView(medal: all[id]!, size: widget.size, label: false, level: (_d?['level'] as num? ?? 1).toInt()),
        ]),
      ),
    );
  }
}

/// Yari-style badge row on a profile: SVIP badge, role badges and every medal they have won.
/// Tap any badge to see it big over the whole screen. Nothing shows that was not earned:
/// medals come from the server with their stars (0 stars = not won, hidden here).
class ProfileBadgeRow extends StatefulWidget {
  const ProfileBadgeRow({super.key, required this.userId, required this.profile, this.size = 40});
  final String userId;
  final Map<String, dynamic>? profile;
  final double size;
  @override
  State<ProfileBadgeRow> createState() => _ProfileBadgeRowState();
}

class _ProfileBadgeRowState extends State<ProfileBadgeRow> {
  Map<String, dynamic>? _d;
  @override
  void initState() {
    super.initState();
    loadMedals(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (_) {});
  }

  Widget _tapper(Widget child, VoidCallback onTap) => GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: Padding(padding: const EdgeInsets.only(right: 6), child: child));

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final s = widget.size;
    final vip = vipLevelOf(p);
    final role = '${p?['role'] ?? ''}';
    final level = (_d?['level'] as num? ?? 1).toInt();
    final worn = List<String>.from((_d?['worn'] as List?) ?? const []);
    final won = [for (final m in ((_d?['medals'] as List?) ?? const [])) Map<String, dynamic>.from(m as Map)]
        .where((m) => (m['stars'] as num? ?? 0) > 0)
        .toList()
      // worn medals first, then the rest by stars
      ..sort((a, b) {
        final wa = worn.indexOf('${a['id']}'), wb = worn.indexOf('${b['id']}');
        if (wa >= 0 || wb >= 0) return (wa < 0 ? 99 : wa).compareTo(wb < 0 ? 99 : wb);
        return (b['stars'] as num).compareTo(a['stars'] as num);
      });
    final items = <Widget>[
      if (vip > 0)
        _tapper(
          VipBadgeLive(vip, big: true),
          () => showBadgeFull(context, image: svipAsset(vip), title: vipLabel(vip), glow: svipGlow[vip.clamp(1, 10)]!, how: 'Won by buying coins. Each SVIP level needs more VIP points; it stays while VIP is active.'),
        ),
      if (role == 'host') Padding(padding: const EdgeInsets.only(right: 6), child: RoleBadge('host', height: s * .9)),
      if (role == 'admin') Padding(padding: const EdgeInsets.only(right: 6), child: RoleBadge('admin', height: s * .9)),
      for (final m in won)
        _tapper(
          MedalView(medal: m, size: s, label: false, level: level),
          () => showBadgeFull(
            context,
            art: MedalView(medal: m, size: 240, label: false, level: level),
            title: '${m['name']}',
            stars: (m['stars'] as num).toInt(),
            how: medalAbout['${m['id']}'] ?? '',
          ),
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SizedBox(
        height: s + 4,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          ...items,
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: widget.userId))),
            child: const Center(child: Icon(Icons.chevron_right, color: C.mute)),
          ),
        ]),
      ),
    );
  }
}

/// Medal page: the medals being worn on top, then every medal by kind.
class MedalsScreen extends StatefulWidget {
  const MedalsScreen({super.key, required this.userId});
  final String userId;
  @override
  State<MedalsScreen> createState() => _MedalsScreenState();
}

class _MedalsScreenState extends State<MedalsScreen> {
  Map<String, dynamic>? _d;
  bool get _mine => widget.userId == myId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await loadMedals(widget.userId);
      if (mounted) setState(() => _d = v);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  List<Map<String, dynamic>> get _all => List<Map<String, dynamic>>.from(((_d?['medals'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
  List<String> get _worn => List<String>.from((_d?['worn'] as List?) ?? const []);
  int get _level => (_d?['level'] as num? ?? 1).toInt();

  Future<void> _setWorn(List<String> ids) async {
    final ok = await attempt(context, () => App.i.rpc('wear_medals', {'p_ids': ids}));
    if (ok) await _load();
  }

  void _detail(Map<String, dynamic> m) {
    final id = '${m['id']}';
    final stars = (m['stars'] as num? ?? 0).toInt();
    final worn = _worn.contains(id);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A0F2E),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            MedalView(medal: m, size: 140, level: _level),
            const SizedBox(height: 8),
            Text(medalAbout[id] ?? '', textAlign: TextAlign.center, style: const TextStyle(color: C.mute)),
            const SizedBox(height: 14),
            if (_mine && stars > 0)
              GoldButton(
                label: worn ? 'Take it off' : 'Wear medal',
                icon: worn ? Icons.remove_circle_outline : Icons.military_tech,
                onTap: () {
                  Navigator.pop(ctx);
                  final next = [..._worn];
                  if (worn) {
                    next.remove(id);
                  } else {
                    if (next.length >= 5) {
                      toast(context, 'You can wear up to 5 medals — take one off first', bad: true);
                      return;
                    }
                    next.add(id);
                  }
                  _setWorn(next);
                },
              )
            else if (_mine)
              const Text('Not won yet — keep going!', style: TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final byId = {for (final m in all) '${m['id']}': m};
    final got = all.where((m) => (m['stars'] as num? ?? 0) > 0).length;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFF14092A),
        appBar: AppBar(backgroundColor: Colors.transparent, title: const Text('Medal')),
        body: _d == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : Column(children: [
                // medals being worn
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A1A6A), Color(0xFF1A0B36)]),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF7A4AD0).withValues(alpha: .6)),
                  ),
                  child: Column(children: [
                    const Text('Current Medal', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFE9D8FF))),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      for (var i = 0; i < 5; i++)
                        i < _worn.length && byId[_worn[i]] != null
                            ? GestureDetector(onTap: () => _detail(byId[_worn[i]]!), child: MedalView(medal: byId[_worn[i]]!, size: 56, label: false, level: _level))
                            : Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                                child: const Icon(Icons.add, color: Colors.white38),
                              ),
                    ]),
                    const SizedBox(height: 8),
                    Text('Obtained medal(s): $got', style: const TextStyle(color: Color(0xFFB9A2E6), fontSize: 12)),
                  ]),
                ),
                const TabBar(indicatorColor: C.gold, labelColor: C.gold, unselectedLabelColor: C.mute, tabs: [Tab(text: 'Achievement'), Tab(text: 'Gift'), Tab(text: 'Activity')]),
                Expanded(
                  child: TabBarView(children: [
                    for (final tab in const ['achievement', 'gift', 'activity'])
                      GridView.count(
                        padding: const EdgeInsets.all(14),
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: .95,
                        children: [
                          for (final m in all.where((m) => m['tab'] == tab))
                            GestureDetector(
                              onTap: () => _detail(m),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF221238),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: _worn.contains(m['id']) ? C.gold : const Color(0xFF3A2460)),
                                ),
                                child: Center(child: MedalView(medal: m, size: 96, level: _level)),
                              ),
                            ),
                        ],
                      ),
                  ]),
                ),
              ]),
      ),
    );
  }
}
