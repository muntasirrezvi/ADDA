// Profile visitors, as in the prototype: the eye, the numbers, who came, and hiding my own visits.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'plus_screen.dart';
import 'profile_screen.dart';
import 'social_vip.dart' show PremiumScreen, ago;

class VisitorsScreen extends StatefulWidget {
  const VisitorsScreen({super.key});
  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  Map<String, dynamic>? _d;
  int _tab = 0;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await App.i.rpc('my_visitors') as Map);
      final p = await db.from('user_prefs').select('hidden_visits').eq('user_id', myId!).maybeSingle();
      _hidden = p?['hidden_visits'] == true;
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  int _n(String k) => (_d?[k] as num?)?.toInt() ?? 0;

  Widget _stat(int v, String label, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: panel(18),
          child: Column(children: [
            Text(grouped(v), style: jost(16, FontWeight.w900, c)),
            Text(label, style: jost(10.5, FontWeight.w500, U.mute)),
          ]),
        ),
      );

  Widget _visitor(Map<String, dynamic> v) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: v['user_id'] as String))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Avatar(profile: v, size: 44, decor: false),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(child: Text('${v['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700))),
                  const SizedBox(width: 6),
                  LevelBadge(levelOf(v)),
                ]),
                Text('${ago(v['last_at'] as String?)}${(v['visits'] as num? ?? 1) > 1 ? ' · ${v['visits']} visits' : ''}', style: jost(11, FontWeight.w500, U.mute)),
              ]),
            ),
            const GoldPill('View', size: 12),
          ]),
        ),
      );

  /// Without VIP the server sends no names: blurred rows with the offer on top.
  Widget _locked(int rows) => Stack(alignment: Alignment.center, children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: Column(children: [
            for (var i = 0; i < rows.clamp(4, 6); i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  CircleAvatar(radius: 20, backgroundColor: Color.lerp(const Color(0xFF7A3FE0), const Color(0xFFE8C47C), i / 6)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(height: 9, width: 90 + (i % 3) * 20, color: Colors.white38),
                    const SizedBox(height: 6),
                    Container(height: 7, width: 60, color: Colors.white24),
                  ])),
                  Container(height: 26, width: 56, decoration: BoxDecoration(color: const Color(0x9922C39A), borderRadius: BorderRadius.circular(12))),
                ]),
              ),
          ]),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/ui/eye.webp', width: 66, height: 66),
          const SizedBox(height: 6),
          Text('See who visited you', style: jost(15, FontWeight.w800)),
          Text('Names and photos are for VIP premium', style: jost(11, FontWeight.w500, U.mute)),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen())).then((_) => _load()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(999)),
              child: Text('Get VIP premium', style: jost(13, FontWeight.w800, U.dark)),
            ),
          ),
        ]),
      ]);

  Future<void> _hide(bool v) async {
    if (v && !App.i.isPlus) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusScreen()));
      return;
    }
    if (await attempt(context, () => App.i.rpc('set_hidden_visits', {'p_on': v}))) {
      if (mounted) setState(() => _hidden = v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final prem = d?['premium'] == true;
    final now = DateTime.now();
    final list = List<Map<String, dynamic>>.from(d?['list'] as List? ?? const []).where((v) {
      if (_tab == 2) return true;
      final at = DateTime.tryParse('${v['last_at']}');
      return at != null && now.difference(at) < Duration(days: _tab == 0 ? 1 : 7);
    }).toList();
    return PageShell(title: 'Profile visitors', children: [
      if (d == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
      else ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: panel(24),
          child: Row(children: [
            Image.asset('assets/ui/eye.webp', width: 76, height: 76),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('WHO SAW YOUR PROFILE', style: jost(11, FontWeight.w700, U.mute)),
                Text(grouped(_n('total')), style: serif(30)),
                Text('+${grouped(_n('today'))} today', style: jost(11, FontWeight.w500, U.mute)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          _stat(_n('today'), 'Today', const Color(0xFF7FF0CF)),
          _stat(_n('week'), 'This week', U.ink),
          _stat(_n('followed'), 'Followed you', U.gold),
        ]),
        const SizedBox(height: 12),
        AuthSeg(labels: const ['Today', 'This week', 'All'], index: _tab, gold: true, onChanged: (i) => setState(() => _tab = i)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: panel(22),
          child: !prem && _n('total') > 0
              ? _locked(_n('total'))
              : list.isEmpty
                  ? Padding(padding: const EdgeInsets.symmetric(vertical: 34), child: Center(child: Text('No visitors yet', style: jost(13, FontWeight.w500, U.mute))))
                  : Column(children: [for (final v in list) _visitor(v)]),
        ),
        if (App.i.feature('hidden_visits')) ...[
          const SizedBox(height: 10),
          Group([
            SettingRow(prefix: 'pl', icon: 'ghost', title: 'Hide my visits', sub: "Others won't see that you visited (Adda Plus)", trailing: GoldSwitch(on: _hidden, onChanged: _hide)),
          ]),
        ],
      ],
    ]);
  }
}
