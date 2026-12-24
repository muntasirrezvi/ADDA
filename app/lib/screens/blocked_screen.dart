// Settings -> Blocked users.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});
  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await db.from('blocks').select('blocked_id').eq('blocker_id', myId!);
      _rows = [for (final r in b) await Profiles.fetch(r['blocked_id'] as String) ?? {'id': r['blocked_id'], 'username': 'User'}];
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return PageShell(title: 'Blocked users', children: [
      if (rows == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
      else if (rows.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 60), child: Center(child: Text('You have not blocked anyone', style: jost(13, FontWeight.w500, U.mute))))
      else
        for (final p in rows)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: panel(20),
            child: Row(children: [
              Avatar(profile: p, size: 44, decor: false),
              const SizedBox(width: 12),
              Expanded(child: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700))),
              GestureDetector(
                onTap: () async {
                  if (await attempt(context, () => db.from('blocks').delete().eq('blocker_id', myId!).eq('blocked_id', p['id'] as String), ok: 'Unblocked')) _load();
                },
                child: const GoldPill('Unblock', size: 12),
              ),
            ]),
          ),
    ]);
  }
}
