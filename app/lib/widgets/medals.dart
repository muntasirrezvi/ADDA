import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import 'badges.dart';
import 'common.dart';

/// Medals, like Yari: you win them by doing things (1 to 3 stars) and can wear up to 5 on your profile.

/// the prototype's picture for each medal
const _medalArt = {
  'top_gifter': 'trophy', 'veteran': 'medal', 'sweet_couple': 'cphearts', 'mic_star': 'mic', 'room_king': 'crown', 'task_master': 'check',
  'big_giver': 'giftbox', 'rocket_man': 'rocket', 'galaxy': 'galaxy', 'pk_champion': 'swords', 'treasure_hunter': 'chest', 'diamond_host': 'crystal', 'gala': 'starmedal',
};

/// One medal: the prototype's 3D picture and its name. Locked medals are grey.
class MedalView extends StatelessWidget {
  const MedalView({super.key, required this.medal, this.size = 80, this.label = true});
  final Map<String, dynamic> medal;
  final double size;
  final bool label;

  @override
  Widget build(BuildContext context) {
    final won = (medal['stars'] as num? ?? 0) > 0;
    Widget pic = Image.asset('assets/ui/x-${_medalArt['${medal['id']}'] ?? 'medal'}.webp', width: size, height: size, fit: BoxFit.contain);
    if (!won) {
      pic = Opacity(
        opacity: .4,
        child: ColorFiltered(colorFilter: const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]), child: pic),
      );
    }
    if (!label) return pic;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      pic,
      const SizedBox(height: 4),
      Text('${medal['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: won ? Colors.white : C.mute)),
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
            if (all[id] != null) MedalView(medal: all[id]!, size: widget.size, label: false),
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
    Widget badge(String path, String title, String how) => _tapper(Image.asset(path, width: s, height: s, fit: BoxFit.contain), () => showBadgeFull(context, image: path, title: title, how: how));
    final plusUntil = DateTime.tryParse('${p?['plus_until'] ?? ''}');
    final items = <Widget>[
      if (level >= 5) badge('assets/ui/lv-star.webp', 'Star badge', 'Reach Lv 5'),
      if (level >= 15) badge('assets/ui/lv-wing.webp', 'Golden Wing badge', 'Reach Lv 15'),
      if (plusUntil != null && plusUntil.isAfter(DateTime.now())) badge('assets/ui/pl-badge.webp', 'Adda Plus', 'For Adda Plus members'),
      if (vip > 0) badge('assets/ui/x-vipbadge.webp', vipLabel(vip), 'Won by buying coins. It stays while VIP is active.'),
      if (role == 'host') Padding(padding: const EdgeInsets.only(right: 6), child: RoleBadge('host', height: s * .9)),
      if (role == 'admin') Padding(padding: const EdgeInsets.only(right: 6), child: RoleBadge('admin', height: s * .9)),
      for (final m in won)
        _tapper(
          MedalView(medal: m, size: s, label: false),
          () => showBadgeFull(
            context,
            art: MedalView(medal: m, size: 240, label: false),
            title: '${m['name']}',
            how: '${m['how'] ?? ''}',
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

  Future<void> _setWorn(List<String> ids) async {
    final ok = await attempt(context, () => App.i.rpc('wear_medals', {'p_ids': ids}));
    if (ok) await _load();
  }

  void _tap(Map<String, dynamic> m) {
    final id = '${m['id']}';
    if ((m['stars'] as num? ?? 0) == 0) return toast(context, '🔒 ${m['name']} · ${m['how'] ?? 'Keep playing to unlock it'}');
    if (!_mine) return toast(context, '🏅 ${m['name']}');
    final next = [..._worn];
    if (next.remove(id)) {
      toast(context, '${m['name']} taken off your profile');
    } else {
      if (next.length >= 5) return toast(context, 'You can wear up to 5 medals — tap one to take it off', bad: true);
      next.add(id);
      toast(context, '🏅 ${m['name']} is shown on your profile');
    }
    _setWorn(next);
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final got = all.where((m) => (m['stars'] as num? ?? 0) > 0).length;
    return PageShell(
      title: 'Medals',
      trailing: Text('$got of ${all.length}', style: jost(12, FontWeight.w700, U.mute)),
      children: [
        if (_d == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
        else
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: LayoutBuilder(builder: (context, box) {
              final cols = (box.maxWidth / 88).floor().clamp(3, 8);
              final w = (box.maxWidth - 8 * (cols - 1)) / cols;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in all)
                  Tap(
                    onTap: () => _tap(m),
                    child: Container(
                      width: w,
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                      decoration: BoxDecoration(
                        color: const Color(0x12FFFFFF),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _worn.contains(m['id']) ? U.gold : const Color(0x1AFFFFFF)),
                      ),
                      child: MedalView(medal: m, size: w < 80 ? w * .6 : 48),
                    ),
                  ),
              ]);
            }),
          ),
      ],
    );
  }
}
