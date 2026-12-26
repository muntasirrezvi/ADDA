// Settings -> Blocked users.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/styles.dart' show shownId;

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});
  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  List<Map<String, dynamic>>? _rows;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await db.from('blocks').select('blocked_id, created_at').eq('blocker_id', myId!);
      _rows = [for (final r in b) {...await Profiles.fetch(r['blocked_id'] as String) ?? {'id': r['blocked_id'], 'username': 'User'}, 'blocked_at': r['created_at']}];
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() {});
  }

  static String _day(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    return d == null ? '' : '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = _rows?.where((p) => q.isEmpty || '${p['username']}'.toLowerCase().contains(q) || '${shownId(p) ?? ''}'.contains(q)).toList();
    return PageShell(title: 'Blocked users', children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: panel(20),
        child: Text("People you block can't message you, call you, see your rooms in their feed or send you gifts. They aren't told.", style: jost(12, FontWeight.w500, U.mute)),
      ),
      const SizedBox(height: 10),
      TextField(onChanged: (v) => setState(() => _q = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search blocked users', isDense: true)),
      if (rows == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
      else if (rows.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 60), child: Center(child: Text(q.isEmpty ? 'You have not blocked anyone' : 'No one found', style: jost(13, FontWeight.w500, U.mute))))
      else
        for (final p in rows)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: panel(20),
            child: Row(children: [
              Avatar(profile: p, size: 44, decor: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700)),
                  Text('ID ${shownId(p) ?? ''} · blocked ${_day('${p['blocked_at'] ?? ''}')}', style: jost(11, FontWeight.w500, U.mute)),
                ]),
              ),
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
