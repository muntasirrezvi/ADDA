// Send a gift outside a voice room: from a profile, a chat or a call.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/auth_kit.dart';
import '../ui/tokens.dart';
import 'common.dart';
import 'gift_fx.dart';

/// Opens the gift sheet and sends the chosen gift to [userId]. With [inChat] it also lands in the chat.
/// Returns true when a gift was sent.
Future<bool> sendGiftTo(BuildContext context, String userId, {bool inChat = false}) async {
  final gift = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141019),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _GiftSheet(),
  );
  if (gift == null || !context.mounted) return false;
  return attempt(
    context,
    () => inChat
        ? App.i.rpc('send_dm_gift', {'p_to': userId, 'p_gift': gift['id'], 'p_qty': 1})
        : App.i.rpc('send_gift', {'p_room': null, 'p_receivers': [userId], 'p_gift': gift['id'], 'p_qty': 1}),
    ok: '${gift['name']} sent',
  );
}

class _GiftSheet extends StatefulWidget {
  const _GiftSheet();
  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> {
  List<Map<String, dynamic>>? _gifts;
  Map<String, dynamic>? _sel;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = List<Map<String, dynamic>>.from(await db.from('gifts').select().eq('active', true).order('sort'));
      rows.removeWhere((g) => '${g['category'] ?? 'gift'}' != 'gift');
      if (mounted) setState(() => _gifts = rows);
    } catch (_) {
      if (mounted) setState(() => _gifts = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _gifts;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Text('Send a gift', style: jost(16, FontWeight.w800)),
            const Spacer(),
            ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => CoinText(compact(c))),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 300,
            child: list == null
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? Center(child: Text('No gifts right now', style: jost(13, FontWeight.w500, U.mute)))
                    : GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 100, childAspectRatio: .8, mainAxisSpacing: 8, crossAxisSpacing: 8),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final g = list[i];
                          final on = identical(g, _sel);
                          return Tap(
                            onTap: () => setState(() => _sel = g),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0x14FFFFFF),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: on ? U.gold : const Color(0x14FFFFFF), width: on ? 1.5 : 1),
                              ),
                              child: Column(children: [
                                Expanded(child: Center(child: GiftIcon(gift: g, size: 46))),
                                Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w700)),
                                Text(compact(g['price'] as num), style: jost(11, FontWeight.w800, U.gold)),
                              ]),
                            ),
                          );
                        },
                      ),
          ),
          const SizedBox(height: 10),
          AuthButton(_sel == null ? 'Choose a gift' : 'Send ${_sel!['name']}', onTap: _sel == null ? null : () => Navigator.pop(context, _sel)),
        ]),
      ),
    );
  }
}
