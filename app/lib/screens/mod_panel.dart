import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'inbox_screen.dart' show shortTime;
import 'profile_screen.dart';

bool isModRole(Object? role) => const {'admin', 'superintendent', 'bd', 'moderator'}.contains(role);

/// Moderators work from the app: reports come in here, one tap to act.
class ModPanelScreen extends StatefulWidget {
  const ModPanelScreen({super.key});
  @override
  State<ModPanelScreen> createState() => _ModPanelScreenState();
}

class _ModPanelScreenState extends State<ModPanelScreen> {
  List<Map<String, dynamic>>? _rows;
  String _status = 'new';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await db
          .from('reports')
          .select('*, reporter:profiles!reports_reporter_id_fkey(username), target:profiles!reports_target_user_fkey(id, username, public_id, avatar_url, avatar_preset)')
          .eq('status', _status)
          .order('id', ascending: false)
          .limit(100);
      if (mounted) setState(() {
        _rows = List<Map<String, dynamic>>.from(r);
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _act(Map<String, dynamic> r, String action, [int days = 0]) async {
    final ok = await attempt(context, () => App.i.rpc('admin_resolve_report', {'p_report': r['id'], 'p_action': action, 'p_ban_days': days}), ok: 'Done');
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('Moderator panel')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'new', label: Text('New reports')),
              ButtonSegment(value: 'actioned', label: Text('Done')),
              ButtonSegment(value: 'dismissed', label: Text('Dismissed')),
            ],
            selected: {_status},
            onSelectionChanged: (v) {
              setState(() {
                _status = v.first;
                _rows = null;
              });
              _load();
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text('In any room you can mute, kick, lock seats and delete the room from its ⋯ menu. To ban someone, open their profile → ⋯ → Ban.',
              style: TextStyle(color: C.mute, fontSize: 12)),
        ),
        Expanded(
          child: rows == null
              ? const Center(child: CircularProgressIndicator(color: C.gold))
              : rows.isEmpty
                  ? const EmptyState('Nothing here', icon: Icons.verified_user)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 30),
                        itemCount: rows.length,
                        itemBuilder: (_, i) => _card(rows[i]),
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final t = r['target'] as Map<String, dynamic>?;
    final open = r['status'] == 'new';
    final what = t != null
        ? 'User ${t['username']} (ID ${t['public_id']})'
        : r['target_room'] != null
            ? 'Room #${r['target_room']}'
            : r['target_reel'] != null
                ? 'A reel'
                : 'Unknown';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (t != null)
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: t['id'] as String))),
              child: Avatar(profile: t, size: 38),
            ),
          if (t != null) const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(what, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${r['reason']} · by ${(r['reporter'] as Map?)?['username'] ?? 'someone'} · ${shortTime('${r['created_at']}')}', style: const TextStyle(color: C.mute, fontSize: 12)),
            ]),
          ),
        ]),
        if ((r['details'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${r['details']}')),
        if (!open && r['action'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Action: ${r['action']}', style: const TextStyle(color: C.emerald, fontSize: 12))),
        if (open) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _btn('Dismiss', Colors.white24, () => _act(r, 'dismiss')),
            if (r['target_user'] != null) ...[
              _btn('Warn', const Color(0xFF8F6A1E), () => _act(r, 'warn')),
              _btn('Ban 1 day', C.ruby, () => _act(r, 'ban', 1)),
              _btn('Ban 7 days', C.ruby, () => _act(r, 'ban', 7)),
            ],
            if (r['target_reel'] != null) _btn('Remove reel', C.ruby, () => _act(r, 'remove_reel')),
            if (r['target_room'] != null) _btn('Suspend room', C.ruby, () => _act(r, 'suspend_room')),
          ]),
        ],
      ]),
    );
  }

  Widget _btn(String label, Color c, VoidCallback onTap) => SizedBox(
        height: 32,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        ),
      );
}

/// Ban / unban from a profile (moderators and above).
Future<void> showBanSheet(BuildContext context, String userId, String name) async {
  final days = await showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(14), child: Text('Ban $name', style: serif(20))),
        for (final (d, label) in const [(1, '1 day'), (3, '3 days'), (7, '7 days'), (30, '30 days'), (3650, 'Forever')])
          ListTile(leading: const Icon(Icons.block, color: C.ruby), title: Text(label), onTap: () => Navigator.pop(ctx, d)),
        ListTile(leading: const Icon(Icons.lock_open, color: C.emerald), title: const Text('Unban'), onTap: () => Navigator.pop(ctx, 0)),
      ]),
    ),
  );
  if (days == null || !context.mounted) return;
  String reason = 'unban';
  if (days > 0) {
    final r = await askText(context, 'Why?', hint: 'Reason the user will see');
    if (r == null || !context.mounted) return;
    reason = r.isEmpty ? 'Community rules' : r;
  }
  await attempt(context, () => App.i.rpc('admin_ban', {'p_user': userId, 'p_days': days, 'p_reason': reason}), ok: days == 0 ? 'Unbanned' : 'Banned');
}
