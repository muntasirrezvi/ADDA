import 'package:flutter/material.dart';
import '../ui/motion.dart';

import 'cp_screen.dart';
import '../ui/page_kit.dart';
import '../ui/kit.dart' show panel;
import '../ui/tokens.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/gift_fx.dart' show GiftIcon;

Future<Map<String, dynamic>> _wall(String userId) async =>
    Map<String, dynamic>.from(await App.i.rpc('gift_wall', {'p_user': userId}) as Map);

/// Profile card: a row of the gifts this person has received. Tap to see all of them.
class GiftWallCard extends StatefulWidget {
  const GiftWallCard({super.key, required this.userId});
  final String userId;
  @override
  State<GiftWallCard> createState() => _GiftWallCardState();
}

class _GiftWallCardState extends State<GiftWallCard> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _wall(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (_) {});
  }

  /// The prototype's gift wall: a 4-wide grid of gift boxes with how many of each.
  @override
  Widget build(BuildContext context) {
    final gifts = List<Map<String, dynamic>>.from(((_d?['gifts'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => GiftWallScreen(userId: widget.userId)));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Gift wall', style: jost(16, FontWeight.w800)),
            const Spacer(),
            if (_d != null) Text('${grouped((_d?['count'] as num?) ?? 0)} gifts', style: jost(12, FontWeight.w700, U.gold)),
          ]),
          const SizedBox(height: 8),
          if (_d != null && gifts.isEmpty)
            Text('No gifts yet', style: jost(12, FontWeight.w500, U.mute))
          else
            GridView.count(
              crossAxisCount: 4,
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.1,
              children: [
                for (final g in gifts.take(8))
                  Container(
                    decoration: BoxDecoration(color: const Color(0xCC15101A), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x17FFFFFF))),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      GiftIcon(gift: g, size: 38),
                      Text('x${compact((g['count'] as num?) ?? 0)}', style: jost(11, FontWeight.w800, U.gold)),
                    ]),
                  ),
              ],
            ),
        ]),
      ),
    );
  }
}

/// All gifts someone has received, biggest first, with who sent the most.
class GiftWallScreen extends StatefulWidget {
  const GiftWallScreen({super.key, required this.userId});
  final String userId;
  @override
  State<GiftWallScreen> createState() => _GiftWallScreenState();
}

class _GiftWallScreenState extends State<GiftWallScreen> {
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _catalog = const [];
  String? _err;

  @override
  void initState() {
    super.initState();
    _wall(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (e) {
      if (mounted) setState(() => _err = errText(e));
    });
    // gifts not received yet are shown unlit
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    try {
      final rows = List<Map<String, dynamic>>.from(await db.from('gifts').select().eq('active', true).order('sort'));
      if (mounted) setState(() => _catalog = rows);
    } catch (_) {}
  }

  Widget _tile(Map<String, dynamic> g, num count) => Opacity(
        opacity: count > 0 ? 1 : .35,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: panel(16),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            GiftIcon(gift: g, size: 38),
            const SizedBox(height: 4),
            Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w700)),
            Text(count > 0 ? 'x${compact(count)}' : 'Not yet', style: jost(11, FontWeight.w800, count > 0 ? U.gold : U.mute)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Profiles.get(widget.userId);
    final gifts = List<Map<String, dynamic>>.from(((_d?['gifts'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    final senders = List<Map<String, dynamic>>.from(((_d?['senders'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    final got = {for (final g in gifts) '${g['id']}'};
    final unlit = [for (final g in _catalog) if (!got.contains('${g['id']}')) g];
    final mine = widget.userId == myId;
    return PageShell(title: mine ? 'Gift wall & CP' : "${p?['username'] ?? 'Their'}'s gifts", children: [
      if (_err != null)
        Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(_err!, style: jost(13, FontWeight.w500, U.mute))))
      else if (_d == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
      else ...[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: panel(22),
          child: Row(children: [
            _stat(grouped((_d?['count'] as num?) ?? 0), 'Gifts'),
            _stat('${_d?['kinds'] ?? 0}', 'Kinds'),
            _stat(compact((_d?['value'] as num?) ?? 0), 'Coins value'),
          ]),
        ),
        if (mine) ...[
          const SizedBox(height: 10),
          Group([SettingRow(icon: 'cphearts', title: 'CP partner', sub: 'Couple level and love points', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CpScreen())))]),
        ],
        PageLabel(_catalog.isEmpty ? 'Gift wall' : 'Gift wall · ${got.length} of ${got.length + unlit.length} lit'),
        GridView.count(
          crossAxisCount: 4,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .76,
          children: [
            for (final g in gifts) Rim(radius: 16, child: _tile(g, (g['count'] as num?) ?? 0)),
            for (final g in unlit) _tile(g, 0),
          ],
        ),
        if (senders.isNotEmpty) ...[
          const PageLabel('Top senders'),
          Group([
            for (var i = 0; i < senders.length; i++)
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  Text(i < 3 ? const ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Avatar(profile: senders[i], size: 38, decor: false),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${senders[i]['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w800))),
                  CoinText(compact((senders[i]['total'] as num?) ?? 0)),
                ]),
              ),
          ]),
        ],
      ],
    ]);
  }

  Widget _stat(String v, String l) => Expanded(
        child: Column(children: [Text(v, style: cinzel(20, U.ink, 1.2)), Text(l, style: jost(12, FontWeight.w500, U.mute))]),
      );
}
