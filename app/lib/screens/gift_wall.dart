import 'package:flutter/material.dart';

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
  String? _err;

  @override
  void initState() {
    super.initState();
    _wall(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (e) {
      if (mounted) setState(() => _err = errText(e));
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Profiles.get(widget.userId);
    final gifts = List<Map<String, dynamic>>.from(((_d?['gifts'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    final senders = List<Map<String, dynamic>>.from(((_d?['senders'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    return Scaffold(
      appBar: AppBar(title: Text(p?['username'] != null ? "${p!['username']}'s gifts" : 'Gifts received')),
      body: _err != null
          ? Center(child: Text(_err!, style: const TextStyle(color: C.mute)))
          : _d == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(14), children: [
                  Row(children: [
                    _stat(grouped((_d?['count'] as num?) ?? 0), 'Gifts'),
                    _stat('${_d?['kinds'] ?? 0}', 'Kinds'),
                    _stat(compact((_d?['value'] as num?) ?? 0), 'Coins value'),
                  ]),
                  if (senders.isNotEmpty) ...[
                    const Section('Top senders'),
                    for (var i = 0; i < senders.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(const ['🥇', '🥈', '🥉'][i], style: const TextStyle(fontSize: 22)),
                          const SizedBox(width: 6),
                          Avatar(profile: senders[i], size: 36, decor: false),
                        ]),
                        title: Text('${senders[i]['username'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        trailing: CoinText(compact((senders[i]['total'] as num?) ?? 0)),
                      ),
                  ],
                  const Section('All gifts'),
                  if (gifts.isEmpty)
                    const EmptyState('No gifts yet', icon: Icons.redeem)
                  else
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: .72,
                      children: [
                        for (final g in gifts)
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              GiftIcon(gift: g, size: 44),
                              const SizedBox(height: 4),
                              Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              Text('x${grouped((g['count'] as num?) ?? 0)}', style: const TextStyle(fontSize: 12, color: C.gold, fontWeight: FontWeight.w900)),
                            ]),
                          ),
                      ],
                    ),
                ]),
    );
  }

  Widget _stat(String v, String l) => Expanded(
        child: Column(children: [Text(v, style: serif(20)), Text(l, style: const TextStyle(color: C.mute, fontSize: 12))]),
      );
}
