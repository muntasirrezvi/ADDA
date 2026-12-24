import 'dart:math' as math;

import '../ui/kit.dart';
import '../widgets/medals.dart';
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'badge_wall.dart';
import 'social_vip.dart' show ago;
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';

/// Names of store items (frames, entrances) for reward lists.
final _itemNames = <String, Map<String, dynamic>>{};
Future<void> _loadItemNames() async {
  if (_itemNames.isNotEmpty) return;
  try {
    final r = await db.from('store_items').select('id, name, kind');
    for (final e in r) {
      _itemNames['${e['id']}'] = Map<String, dynamic>.from(e);
    }
  } catch (_) {}
}

String _itemName(String id) => '${_itemNames[id]?['name'] ?? id}';
String _itemKind(String id) => '${_itemNames[id]?['kind'] ?? (id.startsWith('ent_') ? 'entrance' : 'frame')}';

/// Level and Wealth are separate: Level comes from everything you do, Wealth only from coins you spend.
class LevelWealthScreen extends StatefulWidget {
  const LevelWealthScreen({super.key, this.wealth = false});
  final bool wealth;
  @override
  State<LevelWealthScreen> createState() => _LevelWealthScreenState();
}

class _LevelWealthScreenState extends State<LevelWealthScreen> {
  Map<String, dynamic>? _lv, _w, _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _loadItemNames();
    try {
      final a = await App.i.rpc('level_rewards_info');
      final b = await App.i.rpc('wealth_info');
      final c = await App.i.rpc('level_info');
      if (mounted) setState(() {
        _info = Map<String, dynamic>.from(c as Map);
        _lv = Map<String, dynamic>.from(a as Map);
        _w = Map<String, dynamic>.from(b as Map);
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  late int _tab = widget.wealth ? 1 : 0;

  /// The two rings at the top: user level and wealth level. Tap one to see its rewards.
  Widget _ring(int tab, int value, String label, double progress, String sub, Color color) => Expanded(
        child: Tap(
          onTap: () => setState(() => _tab = tab),
          child: Column(children: [
            SizedBox(
              width: 88,
              height: 88,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: progress.clamp(0, 1), strokeWidth: 7, color: color, backgroundColor: const Color(0x1FFFFFFF))),
                Column(mainAxisSize: MainAxisSize.min, children: [Text('$value', style: cinzel(24, U.ink, 1.1)), Text(label, style: jost(9.5, FontWeight.w600, U.mute))]),
              ]),
            ),
            const SizedBox(height: 6),
            Text(sub, textAlign: TextAlign.center, style: jost(10.5, FontWeight.w500, U.mute)),
          ]),
        ),
      );

  Widget _rings() {
    final i = _info!;
    final xp = (i['xp'] as num).toInt(), a = (i['this_at'] as num).toInt(), b = (i['next_at'] as num).toInt();
    final wl = (_w!['level'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: glass(22),
      child: Row(children: [
        _ring(0, (i['level'] as num).toInt(), 'User level', b > a ? (xp - a) / (b - a) : 1, '${compact(xp)} / ${compact(b)} XP', const Color(0xFF7FD4FF)),
        _ring(1, wl, 'Wealth', ((_w!['spent'] as num) - (_w!['this_level_at'] as num)) / math.max(1, (_w!['next_level_at'] as num) - (_w!['this_level_at'] as num)), '${compact(_w!['spent'] as num)} / ${compact(_w!['next_level_at'] as num)} coins', const Color(0xFFFFD66B)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _lv != null && _w != null && _info != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Levels & medals')),
      body: !ready
          ? const Center(child: CircularProgressIndicator(color: U.gold))
          : Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 0), child: Column(children: [
                _rings(),
                const SizedBox(height: 10),
                Seg(const ['Level', 'Wealth'], index: _tab, onChanged: (v) => setState(() => _tab = v)),
              ])),
              Expanded(child: _tab == 0 ? _levelTab() : _wealthTab()),
            ]),
    );
  }

  // ---------- Level ----------
  Widget _levelTab() {
    final lv = (_lv!['level'] as num?)?.toInt() ?? 1;
    final rewards = [for (final r in (_lv!['rewards'] as List)) Map<String, dynamic>.from(r as Map)];
    final got = rewards.where((r) => (r['level'] as num) <= lv).length;
    final ahead = rewards.length - got;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 30), children: [
        ..._earnXp(),
        const PageLabel('Level rewards'),
        Group([
          Tap(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelRewardsScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Image.asset('assets/ui/lv-up.webp', width: 44, height: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('See all level rewards', style: jost(14, FontWeight.w700)),
                    Text(ahead > 0 ? '$got got · $ahead more ahead' : 'You got all $got rewards', style: jost(11, FontWeight.w400, U.mute)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: U.gold, borderRadius: BorderRadius.circular(10)),
                  child: Text('Open', style: jost(11, FontWeight.w800, U.dark)),
                ),
              ]),
            ),
          ),
        ]),
        const _MedalGrid(),
      ]),
    );
  }

  /// "How to earn XP", with the numbers the server is using right now.
  List<Widget> _earnXp() {
    final raw = App.i.settings['xp_rules'];
    if (raw is! Map) return const [];
    num? n(String k) => raw[k] is num ? raw[k] as num : num.tryParse('${raw[k]}');
    final rows = <(String, String, String)>[
      if (n('mic') != null) ('mic', 'Talk on a mic', '+${n('mic')} XP every minute'),
      if (n('gift_coins_per_xp') != null) ('giftbox', 'Send gifts', '+1 XP per ${grouped(n('gift_coins_per_xp')!)} coins'),
      if (n('daily_task') != null) ('check', 'Finish daily tasks', '+${n('daily_task')} XP each'),
      if (n('checkin') != null) ('calendar', 'Check in every day', '+${n('checkin')} XP'),
    ];
    if (rows.isEmpty) return const [];
    return [
      const PageLabel('How to earn XP'),
      Group([for (final r in rows) SettingRow(icon: r.$1, title: r.$2, sub: r.$3, trailing: const SizedBox.shrink())]),
    ];
  }

  // ---------- Wealth ----------
  Widget _wealthTab() {
    final w = _w!;
    final lv = (w['level'] as num).toInt();
    final spent = (w['spent'] as num).toInt();
    final a = (w['this_level_at'] as num).toInt(), b = (w['next_level_at'] as num).toInt();
    final frac = ((spent - a) / (b - a)).clamp(0.0, 1.0);
    final rewards = [for (final r in (w['rewards'] as List)) Map<String, dynamic>.from(r as Map)];
    final history = [for (final h in (w['history'] as List)) Map<String, dynamic>.from(h as Map)];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 30), children: [
        // 1-6: level, coins spent, next level, coins needed, progress, badge
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x99FFC94A)),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF4A2A08), Color(0xFF2A1640), Color(0xFF120A1C)]),
          ),
          child: Column(children: [
            Row(children: [
              WealthEmblem(level: lv, size: 74),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Wealth level', style: TextStyle(color: C.mute, fontSize: 12)),
                  Text('Lv $lv', style: serif(30, color: C.gold)),
                  Text('Coins spent: ${grouped(spent)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: frac, minHeight: 10, backgroundColor: Colors.white12, valueColor: const AlwaysStoppedAnimation(C.gold)),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text('Lv $lv', style: const TextStyle(color: C.mute, fontSize: 12)),
              const Spacer(),
              Text('${grouped((b - spent).clamp(0, b))} coins to Lv ${lv + 1}', style: const TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('Lv ${lv + 1}: ${compact(b)}', style: const TextStyle(color: C.mute, fontSize: 12)),
            ]),
          ]),
        ),
        const SizedBox(height: 6),
        const Text('Only coins you spend on gifts count for Wealth. Your ID level is separate.', style: TextStyle(color: C.mute, fontSize: 11.5)),
        // 7-9: frames, entrances and rewards that unlock by themselves
        const SizedBox(height: 16),
        Text('Wealth rewards', style: serif(20)),
        const Text('Special frames and entrances unlock automatically when you reach the level.', style: TextStyle(color: C.mute, fontSize: 12)),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: C.card, border: Border.all(color: C.line)),
          child: Column(children: [
            for (final (i, r) in rewards.indexed) ...[
              if (i > 0) const Divider(height: 1, color: Colors.white10, indent: 14, endIndent: 14),
              _rewardRow(
                left: Column(mainAxisSize: MainAxisSize.min, children: [
                  WealthEmblem(level: (r['level'] as num).toInt(), size: 40, locked: lv < (r['level'] as num)),
                  Text(compact(r['at'] as num), style: const TextStyle(fontSize: 10, color: C.mute)),
                ]),
                chips: [
                  for (final it in (r['items'] as List))
                    _chip(_itemKind('${it[0]}') == 'entrance' ? Icons.directions_car : Icons.circle_outlined, '${_itemName('${it[0]}')} · ${it[1]}d',
                        asset: _itemKind('${it[0]}') == 'frame' ? 'assets/store/${it[0]}.webp' : null),
                ],
                claimed: r['claimed'] == true,
              ),
            ],
          ]),
        ),
        // 10: history
        const SizedBox(height: 16),
        Text('Wealth history', style: serif(20)),
        const SizedBox(height: 6),
        if (history.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Nothing spent yet', style: TextStyle(color: C.mute))))
        else
          for (final h in history)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(_histIcon('${h['kind']}'), color: C.gold),
              title: Text(_histName('${h['kind']}')),
              subtitle: Text(ago('${h['created_at']}'), style: const TextStyle(fontSize: 11, color: C.mute)),
              trailing: Text('-${grouped(h['coins'] as num)}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.gold)),
            ),
      ]),
    );
  }

  IconData _histIcon(String k) => switch (k) { 'gift_sent' => Icons.card_giftcard, 'store' => Icons.storefront, 'theme' => Icons.palette, _ => Icons.redeem };
  String _histName(String k) => switch (k) { 'gift_sent' => 'Sent a gift', 'store' => 'Bought from the store', 'theme' => 'Bought a room theme', 'luckybag_send' => 'Lucky bag', _ => k };

  Widget _rewardRow({required Widget left, required List<Widget> chips, required bool claimed}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(children: [
          SizedBox(width: 74, child: Center(child: left)),
          const SizedBox(width: 6),
          Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
          if (claimed) const Icon(Icons.check_circle, color: Color(0xFF3FD07A)) else const Icon(Icons.lock_outline, color: C.mute, size: 20),
        ]),
      );

  Widget _chip(IconData icon, String text, {String? asset}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (asset != null) Image.asset(asset, width: 20, height: 20, errorBuilder: (_, __, ___) => Icon(icon, size: 16, color: C.gold)) else Icon(icon, size: 16, color: C.gold),
          const SizedBox(width: 5),
          Flexible(child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
        ]),
      );
}

class _LevelPill extends StatelessWidget {
  const _LevelPill({required this.level, required this.reached});
  final int level;
  final bool reached;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        LevelEmblem(level, size: 30, locked: !reached),
        Container(
          margin: const EdgeInsets.only(left: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(colors: reached ? const [Color(0xFFFFC94A), Color(0xFFE07A1A)] : const [Color(0xFF6A4AC8), Color(0xFF3A2A8A)]),
          ),
          child: Text('$level', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
        ),
      ]);
}

/// Wealth badge: a gold diamond with the wealth level, brighter every 10 levels.
class WealthEmblem extends StatelessWidget {
  const WealthEmblem({super.key, required this.level, this.size = 40, this.locked = false});
  final int level;
  final double size;
  final bool locked;
  static const _tiers = [
    [Color(0xFFB08A5A), Color(0xFF6A4A2A)],
    [Color(0xFFD0D8E0), Color(0xFF7A8A9A)],
    [Color(0xFFFFD36B), Color(0xFFC07A10)],
    [Color(0xFF7AE0FF), Color(0xFF1A7AB0)],
    [Color(0xFFFF7AD0), Color(0xFFA01A7A)],
    [Color(0xFFFF6A4A), Color(0xFF9A1A10)],
  ];
  @override
  Widget build(BuildContext context) {
    final t = _tiers[(level ~/ 10).clamp(0, _tiers.length - 1)];
    final body = SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        Transform.rotate(
          angle: .785,
          child: Container(
            width: size * .72,
            height: size * .72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * .12),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: t),
              border: Border.all(color: Colors.white.withValues(alpha: .7), width: size * .03),
              boxShadow: [BoxShadow(color: t[0].withValues(alpha: .5), blurRadius: size * .2)],
            ),
          ),
        ),
        Text('$level', style: TextStyle(fontSize: size * (level >= 100 ? .24 : .3), fontWeight: FontWeight.w900, color: Colors.white, shadows: const [Shadow(color: Colors.black54, blurRadius: 3)])),
      ]),
    );
    return locked ? Opacity(opacity: .4, child: body) : body;
  }
}

/// My medals, four across; grey until won.
class _MedalGrid extends StatefulWidget {
  const _MedalGrid();
  @override
  State<_MedalGrid> createState() => _MedalGridState();
}

class _MedalGridState extends State<_MedalGrid> {
  List<Map<String, dynamic>> _medals = const [];

  @override
  void initState() {
    super.initState();
    loadMedals(myId!).then((d) {
      if (mounted) setState(() => _medals = [for (final m in (d['medals'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)]);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_medals.isEmpty) return const SizedBox.shrink();
    final won = _medals.where((m) => (m['stars'] as num? ?? 0) > 0).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Row(children: [
          Expanded(child: Text('Medals', style: jost(12, FontWeight.w700, const Color(0xFFE9DFCC)))),
          Text('$won of ${_medals.length}', style: jost(12, FontWeight.w700, U.gold)),
        ]),
      ),
      GridView.count(
        crossAxisCount: 4,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: .86,
        children: [
          for (final m in _medals)
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: myId!))),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: panel(18),
                child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 72, child: MedalView(medal: m, size: 46))),
              ),
            ),
        ],
      ),
    ]);
  }
}

/// The prototype's Level rewards page: your level with its progress, then every level reward.
/// Rewards are given by themselves the moment you reach the level.
class LevelRewardsScreen extends StatefulWidget {
  const LevelRewardsScreen({super.key});
  @override
  State<LevelRewardsScreen> createState() => _LevelRewardsScreenState();
}

class _LevelRewardsScreenState extends State<LevelRewardsScreen> {
  Map<String, dynamic>? _lv, _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _loadItemNames();
    try {
      final a = await App.i.rpc('level_rewards_info');
      final c = await App.i.rpc('level_info');
      if (mounted) setState(() {
        _lv = Map<String, dynamic>.from(a as Map);
        _info = Map<String, dynamic>.from(c as Map);
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Widget _hero(Map<String, dynamic> i) {
    final lv = (i['level'] as num).toInt();
    final xp = (i['xp'] as num).toInt();
    final a = (i['this_at'] as num).toInt(), b = (i['next_at'] as num).toInt();
    final maxed = lv >= ((i['max'] as num?)?.toInt() ?? 100);
    final frac = maxed ? 1.0 : ((xp - a) / math.max(1, b - a)).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: cssGradient(135, const [Color(0xFF1C1230), Color(0xFF0D0A14)]),
        border: Border.all(color: const Color(0x55E8C47C)),
      ),
      child: Row(children: [
        Image.asset('assets/ui/lv-up.webp', width: 84, height: 84),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your level', style: jost(12, FontWeight.w500, U.mute)),
            Text('$lv', style: cinzel(30, const Color(0xFFFFE3A0))),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 5,
                child: Stack(children: [
                  const Positioned.fill(child: ColoredBox(color: Color(0x14FFFFFF))),
                  FractionallySizedBox(
                    widthFactor: frac,
                    child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF7FD3FF), Color(0xFF2EE6C5)]))),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Text(maxed ? 'Top level reached' : '${grouped(xp)} / ${grouped(b)} XP to Level ${lv + 1}', style: jost(12, FontWeight.w500, U.mute)),
          ]),
        ),
      ]),
    );
  }

  Widget _outline(String label, {required VoidCallback onTap}) => Tap(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x88E8C47C)), color: const Color(0x14E8C47C)),
          child: Text(label, style: jost(13, FontWeight.w700, U.gold)),
        ),
      );

  Widget _histories(Map<String, dynamic> i) => Row(children: [
        Expanded(
          child: _outline('XP history', onTap: () => _history(context, 'XP history', [
                for (final h in (i['xp_history'] as List))
                  ListTile(
                    dense: true,
                    leading: Icon(_xpIcon('${h['source']}'), color: C.gold),
                    title: Text(_xpName('${h['source']}')),
                    subtitle: Text('${ago('${h['at']}')} · total ${grouped(h['total'] as num)} XP · Lv ${h['level']}', style: const TextStyle(fontSize: 11, color: C.mute)),
                    trailing: Text('+${h['xp']} XP', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
                  ),
              ])),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _outline('Reward history', onTap: () => _history(context, 'Reward history', [
                for (final h in (i['reward_history'] as List))
                  ListTile(
                    dense: true,
                    leading: Icon(h['kind'] == 'wealth' ? Icons.diamond : Icons.card_giftcard, color: C.gold),
                    title: Text('${h['kind'] == 'wealth' ? 'Wealth' : 'Level'} ${h['level']} reward'),
                    subtitle: Text([
                      if ((h['coins'] as num? ?? 0) > 0) '${compact(h['coins'] as num)} coins',
                      if ((h['vip'] as num? ?? 0) > 0) 'SVIP ${h['vip']} · ${h['vip_days']}d',
                      for (final it in (h['items'] as List? ?? const [])) '${_itemName('${it[0]}')} · ${it[1]}d',
                      if (h['theme'] != null) 'theme ${h['theme']}',
                    ].join(', '), style: const TextStyle(fontSize: 11, color: C.mute)),
                    trailing: Text(ago('${h['at']}'), style: const TextStyle(fontSize: 11, color: C.mute)),
                  ),
              ])),
        ),
      ]);

  void _history(BuildContext context, String title, List<Widget> rows) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: C.bg,
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: .7,
          builder: (_, sc) => ListView(controller: sc, children: [
            Padding(padding: const EdgeInsets.all(16), child: Text(title, style: serif(22))),
            if (rows.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('Nothing yet', style: TextStyle(color: C.mute)))),
            ...rows,
          ]),
        ),
      );

  IconData _xpIcon(String s) => switch (s) {
        'gift' => Icons.card_giftcard, 'charm' => Icons.favorite, 'game' => Icons.casino, 'buy' => Icons.shopping_bag, 'checkin' || 'streak' => Icons.event_available,
        'task' || 'daily_task' => Icons.task_alt, 'chat' => Icons.chat_bubble, 'join' => Icons.meeting_room, 'mic' => Icons.mic, 'reel' => Icons.movie, 'follower' => Icons.person_add, _ => Icons.bolt
      };
  String _xpName(String s) => switch (s) {
        'gift' => 'Sent gifts', 'charm' => 'Received gifts', 'game' => 'Played games', 'buy' => 'Bought coins', 'checkin' => 'Daily login',
        'streak' => '7-day login streak bonus', 'task' => 'Diamond task', 'daily_task' => 'Daily task bonus', 'chat' => 'Chatted in a room',
        'join' => 'Joined a room', 'mic' => 'Time on the mic in voice rooms', 'reel' => 'Posted a reel', 'follower' => 'Got a follower', _ => s
      };


  /// The prototype's level rewards: (title, line under it, picture).
  static const _levelLook = <int, (String, String, String)>{
    5: ('Star badge', 'Shown on your profile', 'lv-star'),
    10: ('Gold frame · 7 days', 'Profile frame', 'lv-frameg'),
    15: ('Golden Wing badge', 'Shown on your profile', 'lv-wing'),
    20: ('Magic Door entrance · 7 days', 'Shows when you join a room', 'lv-door'),
    25: ('Name plate', 'Special chat name style', 'lv-plate'),
    30: ('Trophy badge', 'For Level 30', 'lv-cup'),
    35: ('Gold frame · 30 days', 'Profile frame', 'lv-frameg'),
    40: ('Magic Door entrance · forever', 'Shows when you join a room', 'lv-door'),
    50: ('Golden Wing badge + XP orb', 'Big milestone', 'lv-xp'),
  };

  Widget _row(Map<String, dynamic> r, int mine) {
    final level = (r['level'] as num).toInt();
    final coins = (r['coins'] as num?) ?? 0;
    final look = _levelLook[level];
    final title = look?.$1 ?? (coins > 0 ? '${grouped(coins)} free coins' : 'Welcome gift');
    final sub = look?.$2 ?? (coins > 0 ? 'Free coins · work in games and small gifts' : 'Given when you joined');
    final art = look?.$3 ?? (coins >= 10000 ? 'rw-chest' : coins >= 5000 ? 'rw-st10' : coins >= 3000 ? 'rw-st6' : 'rw-st3');
    final locked = mine < level;
    return Opacity(
      opacity: locked ? .6 : (mine >= level ? .85 : 1),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xCC15101A), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x14FFFFFF))),
        child: Row(children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(18)),
            child: Image.asset('assets/ui/$art.webp', width: 48, height: 48, fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(8)),
                    child: Text('Lv $level', style: jost(11, FontWeight.w900, U.dark)),
                  ),
                ),
                TextSpan(text: title, style: jost(14, FontWeight.w700)),
              ])),
              Text(sub, style: jost(11.5, FontWeight.w400, const Color(0xFFCFC6DC))),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            constraints: const BoxConstraints(minWidth: 74),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: locked ? const Color(0x12FFFFFF) : const Color(0x3322C39A), borderRadius: BorderRadius.circular(14)),
            child: locked ? Image.asset('assets/ui/ld-lock.webp', width: 18, height: 18) : Text('Got it', style: jost(13, FontWeight.w800, const Color(0xFF7FF0CF))),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lvData = _lv, info = _info;
    if (lvData == null || info == null) {
      return const PageShell(title: 'Level rewards', children: [SizedBox(height: 80), Center(child: CircularProgressIndicator(color: U.gold))]);
    }
    final lv = (lvData['level'] as num?)?.toInt() ?? 1;
    final rewards = [for (final r in (lvData['rewards'] as List)) Map<String, dynamic>.from(r as Map)];
    return PageShell(title: 'Level rewards', children: [
      _hero(info),
      const SizedBox(height: 10),
      _histories(info),
      const PageLabel('Rewards'),
      for (final r in rewards) _row(r, lv),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelGuideScreen())),
          child: Text('How levels work', style: jost(13, FontWeight.w700, U.gold)),
        ),
      ),
    ]);
  }
}
