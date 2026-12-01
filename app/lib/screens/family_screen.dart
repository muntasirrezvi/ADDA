import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

/// Small family tag pill shown next to names (e.g. [LION]).
class FamilyTag extends StatelessWidget {
  const FamilyTag(this.tag, {super.key, this.size = 10});
  final String? tag;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (tag == null || tag!.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * .5, vertical: size * .12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF2E7DFF), Color(0xFF9B4DFF)]),
        borderRadius: BorderRadius.circular(size),
        border: Border.all(color: Colors.white38, width: .6),
      ),
      child: Text('🛡 ${tag!}', style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: Colors.white, height: 1.2)),
    );
  }
}

/// Entry: your family if you have one, otherwise the family ranking to join or create one.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  Map<String, dynamic>? _mine;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await App.i.rpc('family_detail');
      _mine = d == null ? null : Map<String, dynamic>.from(d as Map);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_mine != null) return FamilyDetail(family: _mine!, onChanged: _load);
    return FamilyList(onChanged: _load);
  }
}

class FamilyList extends StatefulWidget {
  const FamilyList({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<FamilyList> createState() => _FamilyListState();
}

class _FamilyListState extends State<FamilyList> {
  List<Map> _list = [];
  final _q = TextEditingController();
  Timer? _deb;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _deb?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await App.i.rpc('family_list', {'p_search': _q.text.trim()}) as List;
      if (mounted) setState(() => _list = List<Map>.from(l));
    } catch (_) {}
  }

  Future<void> _create() async {
    final name = TextEditingController(), tag = TextEditingController(), notice = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Create a family'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 20, decoration: const InputDecoration(labelText: 'Family name')),
          TextField(controller: tag, maxLength: 5, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Tag (shown next to names)', hintText: 'e.g. LION')),
          TextField(controller: notice, maxLength: 200, decoration: const InputDecoration(labelText: 'Notice (optional)')),
          const Text('Creating a family costs 500K coins.', style: TextStyle(color: C.mute, fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await attempt(context, () async {
      await App.i.rpc('family_create', {'p_name': name.text, 'p_tag': tag.text, 'p_notice': notice.text});
      await App.i.refreshWallet();
      await App.i.reloadMe();
    }, ok: 'Your family is ready 🎉');
    if (done) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Families')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Create')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 90), children: [
          TextField(
            controller: _q,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by name, tag or ID'),
            onChanged: (_) {
              _deb?.cancel();
              _deb = Timer(const Duration(milliseconds: 400), _load);
            },
          ),
          const SizedBox(height: 10),
          const Text('This week\'s ranking', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          if (_list.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No families yet — create the first one!', style: TextStyle(color: C.mute)))),
          for (var i = 0; i < _list.length; i++) _row(i, _list[i]),
        ]),
      ),
    );
  }

  Widget _row(int i, Map f) => Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: i < 3 ? [C.gold, const Color(0xFFC0C0C0), const Color(0xFFCD7F32)][i] : C.card,
            child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w900, color: i < 3 ? Colors.black : Colors.white)),
          ),
          title: Row(children: [Flexible(child: Text('${f['name']}', overflow: TextOverflow.ellipsis)), const SizedBox(width: 6), FamilyTag('${f['tag']}')]),
          subtitle: Text('Lv ${f['level']} · ${f['members']}/${f['seats']} members · ID ${f['id']}', style: const TextStyle(color: C.mute, fontSize: 12)),
          trailing: Text(compact((f['points_week'] as num?) ?? 0), style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900)),
          onTap: () async {
            final d = await App.i.rpc('family_detail', {'p_family': f['id']});
            if (d == null || !mounted) return;
            await Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetail(family: Map<String, dynamic>.from(d as Map), onChanged: widget.onChanged)));
            _load();
          },
        ),
      );
}

class FamilyDetail extends StatefulWidget {
  const FamilyDetail({super.key, required this.family, this.onChanged});
  final Map<String, dynamic> family;
  final VoidCallback? onChanged;
  @override
  State<FamilyDetail> createState() => _FamilyDetailState();
}

class _FamilyDetailState extends State<FamilyDetail> {
  late Map<String, dynamic> _f = widget.family;

  bool get _member => _f['my_role'] != null;
  bool get _boss => _f['my_role'] == 'owner' || _f['my_role'] == 'elder';

  Future<void> _reload() async {
    try {
      final d = await App.i.rpc('family_detail', {'p_family': _f['id']});
      if (d == null) {
        widget.onChanged?.call();
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      if (mounted) setState(() => _f = Map<String, dynamic>.from(d as Map));
    } catch (_) {}
  }

  Future<void> _apply() async {
    String? res;
    final ok = await attempt(context, () async => res = await App.i.rpc('family_apply', {'p_family': _f['id']}) as String?);
    if (!ok || !mounted) return;
    toast(context, res == 'joined' ? 'You joined the family 🎉' : 'Request sent — wait for the owner to accept');
    await App.i.reloadMe();
    if (res == 'joined') {
      widget.onChanged?.call();
      if (mounted) Navigator.of(context).maybePop();
    } else {
      await _reload();
    }
  }

  void _menu() {
    final owner = _f['my_role'] == 'owner';
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_boss)
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Edit notice'),
              onTap: () async {
                Navigator.pop(ctx);
                final t = await askText(context, 'Family notice', initial: '${_f['notice'] ?? ''}');
                if (t == null || !mounted) return;
                if (await attempt(context, () => App.i.rpc('family_update', {'p_notice': t}))) _reload();
              },
            ),
          if (_boss)
            ListTile(
              leading: const Icon(Icons.lock_open),
              title: Text(_f['join_mode'] == 'open' ? 'Joining: open → ask first' : 'Joining: ask first → open'),
              onTap: () async {
                Navigator.pop(ctx);
                if (await attempt(context, () => App.i.rpc('family_update', {'p_join_mode': _f['join_mode'] == 'open' ? 'apply' : 'open'}))) _reload();
              },
            ),
          if (owner)
            ListTile(
              leading: const Icon(Icons.label),
              title: const Text('Change tag'),
              onTap: () async {
                Navigator.pop(ctx);
                final t = await askText(context, 'New tag (1-5 letters)', initial: '${_f['tag']}');
                if (t == null || !mounted) return;
                if (await attempt(context, () => App.i.rpc('family_update', {'p_tag': t}))) {
                  await App.i.reloadMe();
                  _reload();
                }
              },
            ),
          ListTile(
            leading: const Icon(Icons.logout, color: C.ruby),
            title: Text(owner ? 'Disband family' : 'Leave family', style: const TextStyle(color: C.ruby)),
            onTap: () async {
              Navigator.pop(ctx);
              final sure = await confirm(context, owner ? 'Disband the family?' : 'Leave the family?',
                  owner ? 'Everyone is removed and the family closes for good.' : 'Your points stay with the family.', yes: owner ? 'Disband' : 'Leave', danger: true);
              if (!sure || !mounted) return;
              final ok = await attempt(context, () => App.i.rpc(owner ? 'family_disband' : 'family_leave'));
              if (ok) {
                await App.i.reloadMe();
                widget.onChanged?.call();
                if (mounted) Navigator.of(context).maybePop();
              }
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _requests() async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _Requests());
    _reload();
  }

  void _memberTap(Map m) {
    final owner = _f['my_role'] == 'owner';
    final uid = m['user_id'] as String;
    if (uid == myId) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.person), title: const Text('View profile'), onTap: () {
            Navigator.pop(ctx);
            Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: uid)));
          }),
          if (owner && m['role'] != 'elder')
            ListTile(leading: const Icon(Icons.star), title: const Text('Make elder'), onTap: () async {
              Navigator.pop(ctx);
              if (await attempt(context, () => App.i.rpc('family_set_role', {'p_user': uid, 'p_role': 'elder'}))) _reload();
            }),
          if (owner && m['role'] == 'elder')
            ListTile(leading: const Icon(Icons.star_border), title: const Text('Make member'), onTap: () async {
              Navigator.pop(ctx);
              if (await attempt(context, () => App.i.rpc('family_set_role', {'p_user': uid, 'p_role': 'member'}))) _reload();
            }),
          if (owner)
            ListTile(leading: const Icon(Icons.workspace_premium), title: const Text('Make owner'), onTap: () async {
              Navigator.pop(ctx);
              if (!await confirm(context, 'Give the family to ${m['username']}?', 'You will become an elder.', yes: 'Give')) return;
              if (mounted && await attempt(context, () => App.i.rpc('family_set_role', {'p_user': uid, 'p_role': 'owner'}))) _reload();
            }),
          if (_boss && m['role'] != 'owner' && !(m['role'] == 'elder' && !owner))
            ListTile(leading: const Icon(Icons.person_remove, color: C.ruby), title: const Text('Remove from family', style: TextStyle(color: C.ruby)), onTap: () async {
              Navigator.pop(ctx);
              if (await attempt(context, () => App.i.rpc('family_kick', {'p_user': uid}))) _reload();
            }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    final list = List<Map>.from(f['list'] as List? ?? const []);
    final req = (f['requests'] as num?)?.toInt() ?? 0;
    final header = Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF243B8F), Color(0xFF5A1F8F)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('🛡', style: TextStyle(fontSize: 40)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Flexible(child: Text('${f['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))), const SizedBox(width: 6), FamilyTag('${f['tag']}', size: 11)]),
              Text('ID ${f['id']} · Lv ${f['level']} · owner ${f['owner'] ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _stat('This week', compact((f['points_week'] as num?) ?? 0)),
          _stat('Total', compact((f['points_total'] as num?) ?? 0)),
          _stat('Members', '${f['members']}/${f['seats']}'),
        ]),
        if ('${f['notice'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('📢 ${f['notice']}', style: const TextStyle(fontSize: 13)),
        ],
      ]),
    );
    final members = ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
      if (_boss && req > 0)
        Card(color: C.ruby.withValues(alpha: .2), child: ListTile(leading: const Icon(Icons.person_add), title: Text('$req join request${req > 1 ? 's' : ''}'), trailing: const Icon(Icons.chevron_right), onTap: _requests)),
      for (final m in list)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Avatar(profile: Map<String, dynamic>.from(m), size: 40),
          title: Text('${m['username']}'),
          subtitle: Text(m['role'] == 'owner' ? '👑 Owner' : (m['role'] == 'elder' ? '⭐ Elder' : 'Member'), style: const TextStyle(color: C.mute, fontSize: 12)),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(compact((m['points_week'] as num?) ?? 0), style: const TextStyle(color: C.gold, fontWeight: FontWeight.w900)),
            const Text('this week', style: TextStyle(color: C.mute, fontSize: 10)),
          ]),
          onTap: _member ? () => _memberTap(m) : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: m['user_id'] as String))),
        ),
      const SizedBox(height: 10),
      const Text('Every gift a member sends adds points to the family. More points = higher level = more seats.', style: TextStyle(color: C.mute, fontSize: 12)),
    ]);
    if (!_member) {
      return Scaffold(
        appBar: AppBar(title: Text('${f['name']}')),
        body: Column(children: [
          header,
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: GoldButton(
              label: f['in_other'] == true ? 'You are already in a family' : (f['applied'] == true ? 'Request sent ✓' : (f['join_mode'] == 'open' ? 'Join family' : 'Ask to join')),
              icon: Icons.group_add,
              onTap: (f['in_other'] == true || f['applied'] == true) ? null : _apply,
            ),
          ),
          Expanded(child: members),
        ]),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My family'),
          actions: [
            IconButton(icon: const Icon(Icons.leaderboard), tooltip: 'Ranking', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyList()))),
            IconButton(icon: const Icon(Icons.more_vert), onPressed: _menu),
          ],
        ),
        body: Column(children: [
          header,
          const TabBar(tabs: [Tab(text: 'Members'), Tab(text: 'Chat')]),
          Expanded(child: TabBarView(children: [RefreshIndicator(onRefresh: _reload, child: members), FamilyChat(familyId: (f['id'] as num).toInt())])),
        ]),
      ),
    );
  }

  Widget _stat(String label, String value) => Expanded(
        child: Column(children: [
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
      );
}

class _Requests extends StatefulWidget {
  const _Requests();
  @override
  State<_Requests> createState() => _RequestsState();
}

class _RequestsState extends State<_Requests> {
  List<Map> _l = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await App.i.rpc('family_requests_list') as List;
      if (mounted) setState(() => _l = List<Map>.from(l));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .6,
        child: Column(children: [
          const Padding(padding: EdgeInsets.all(14), child: Text('Join requests', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          if (_l.isEmpty) const Expanded(child: Center(child: Text('No requests', style: TextStyle(color: C.mute)))),
          if (_l.isNotEmpty)
            Expanded(
              child: ListView(children: [
                for (final r in _l)
                  ListTile(
                    leading: Avatar(profile: Map<String, dynamic>.from(r), size: 38),
                    title: Text('${r['username']}'),
                    subtitle: Text('Lv ${r['user_level'] ?? 1}', style: const TextStyle(color: C.mute, fontSize: 12)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.close, color: C.ruby), onPressed: () async {
                        await attempt(context, () => App.i.rpc('family_answer', {'p_request': r['id'], 'p_accept': false}));
                        _load();
                      }),
                      IconButton(icon: const Icon(Icons.check, color: Color(0xFF3DDC84)), onPressed: () async {
                        await attempt(context, () => App.i.rpc('family_answer', {'p_request': r['id'], 'p_accept': true}), ok: '${r['username']} joined');
                        _load();
                      }),
                    ]),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class FamilyChat extends StatefulWidget {
  const FamilyChat({super.key, required this.familyId});
  final int familyId;
  @override
  State<FamilyChat> createState() => _FamilyChatState();
}

class _FamilyChatState extends State<FamilyChat> {
  final _msgs = <Map<String, dynamic>>[];
  final _text = TextEditingController();
  RealtimeChannel? _ch;

  @override
  void initState() {
    super.initState();
    _load();
    _ch = db
        .channel('family:${widget.familyId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'family_messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'family_id', value: widget.familyId),
          callback: (p) async {
            final row = p.newRecord;
            await Profiles.load([row['user_id'] as String?]);
            if (mounted) setState(() => _msgs.insert(0, row));
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final ch = _ch;
    if (ch != null) unawaited(db.removeChannel(ch));
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = List<Map<String, dynamic>>.from(await db.from('family_messages').select().eq('family_id', widget.familyId).order('id', ascending: false).limit(80));
      await Profiles.load(rows.map((r) => r['user_id'] as String?));
      if (mounted) setState(() => _msgs
        ..clear()
        ..addAll(rows));
    } catch (_) {}
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    await attempt(context, () => App.i.rpc('family_send', {'p_body': t}));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView.builder(
          reverse: true,
          padding: const EdgeInsets.all(12),
          itemCount: _msgs.length,
          itemBuilder: (_, i) {
            final m = _msgs[i];
            final p = Profiles.get(m['user_id'] as String?);
            final name = '${p?['username'] ?? 'Someone'}';
            if (m['kind'] == 'system') {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Center(child: Text('$name ${m['body']}', style: const TextStyle(color: C.mute, fontSize: 12))),
              );
            }
            final mine = m['user_id'] == myId;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!mine) ...[Avatar(profile: p, size: 30, decor: false), const SizedBox(width: 6)],
                Flexible(
                  child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                    if (!mine) Text(name, style: const TextStyle(color: C.mute, fontSize: 11)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: mine ? const Color(0xFF3B2A7A) : C.card, borderRadius: BorderRadius.circular(14)),
                      child: Text('${m['body']}'),
                    ),
                  ]),
                ),
              ]),
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 8),
          child: Row(children: [
            Expanded(child: TextField(controller: _text, maxLength: 300, decoration: const InputDecoration(hintText: 'Message your family', counterText: ''), onSubmitted: (_) => _send())),
            IconButton(icon: const Icon(Icons.send, color: C.gold), onPressed: _send),
          ]),
        ),
      ),
    ]);
  }
}
