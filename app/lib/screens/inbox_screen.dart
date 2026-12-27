import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../services/translate.dart';
import '../services/presence.dart';
import '../services/calls.dart';
import '../theme.dart';
import '../ui/tokens.dart';
import '../ui/page_kit.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../widgets/common.dart';
import '../widgets/gift_picker.dart';
import '../widgets/gift_fx.dart' show GiftIcon;
import 'chat_extras.dart';
import 'profile_screen.dart';
import 'family_screen.dart';
import 'events_screen.dart';
import 'room_screen.dart';
import 'social_vip.dart';
import 'store_screen.dart';
import 'wallet_screen.dart';
import 'day.dart';
import 'plus_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Map<String, dynamic>> _threads = [];
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  RealtimeChannel? _ch;

  @override
  void initState() {
    super.initState();
    _load();
    _ch = db
        .channel('inbox:$myId')
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'direct_messages', callback: (_) => _load())
        .subscribe();
  }

  @override
  void dispose() {
    if (_ch != null) db.removeChannel(_ch!);
    super.dispose();
  }

  Future<void> _load() async {
    Days.load();
    final me = myId;
    if (me == null) return;
    try {
      final rows = await db.from('direct_messages').select().or('sender_id.eq.$me,receiver_id.eq.$me').order('id', ascending: false).limit(300);
      final seen = <String>{};
      final threads = <Map<String, dynamic>>[];
      final unread = <String, int>{};
      for (final m in rows) {
        final other = m['sender_id'] == me ? m['receiver_id'] as String : m['sender_id'] as String;
        if (m['receiver_id'] == me && m['read_at'] == null) unread[other] = (unread[other] ?? 0) + 1;
        if (seen.add(other)) threads.add({...m, 'other': other});
      }
      for (final t in threads) {
        t['unread'] = unread[t['other']] ?? 0;
      }
      final req = await App.i.rpc('dm_requests_in');
      final requests = req is List ? req.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <Map<String, dynamic>>[];
      var online = <String>[];
      try {
        final f = await db.from('user_follows').select('followee_id').eq('follower_id', me).limit(60);
        final ids = {...threads.map((t) => t['other'] as String), ...f.map((r) => r['followee_id'] as String)}.take(60).toList();
        if (ids.isNotEmpty) {
          final p = await App.i.rpc('user_presence', {'p_ids': ids}) as List;
          online = [for (var i = 0; i < p.length && i < ids.length; i++) if ((p[i] as Map)['online'] == true) '${(p[i] as Map)['user_id']}'];
        }
      } catch (_) {}
      await Profiles.load([...threads.map((t) => t['other'] as String), ...requests.map((r) => r['from_id'] as String), ...online]);
      if (mounted) {
        setState(() {
          _threads = threads;
          _requests = requests;
          _online = online;
        });
      }
    } catch (_) {}
    if (mounted) setState(() {
        _loading = false;
      });
  }

  Future<void> _showRequests() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF141019),
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
              const Padding(padding: EdgeInsets.all(8), child: Text('Message requests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              for (final r in _requests)
                ListTile(
                  leading: Avatar(profile: Profiles.get(r['from_id'] as String?), size: 44),
                  title: Text('${Profiles.get(r['from_id'] as String?)?['username'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${r['body']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute)),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: r['from_id'] as String)));
                  },
                ),
            ]),
          ),
        ),
      );

  List<String> _online = [];

  /// "Online now" faces, then the Alerts and Requests buttons.
  Widget _top() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.fromLTRB(2, 0, 0, 8), child: Text('Online now', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
        DayCircles(
          online: _online,
          onChat: (u) async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: u)));
            _load();
          },
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: App.i.unread,
              builder: (_, n, __) => _chip(Icons.notifications, 'Alerts', n, C.ruby, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _chip(Icons.handshake, 'Requests', _requests.length, const Color(0xFF7C4DFF), () async {
              await _showRequests();
              _load();
            }),
          ),
        ]),
        const SizedBox(height: 12),
      ]);

  Widget _chip(IconData icon, String label, int count, Color badge, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: panel(18),
          child: Row(children: [
            Icon(icon, color: C.gold, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
            if (count > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: badge, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
      );

  String _preview(Map<String, dynamic> m) {
    switch (m['kind']) {
      case 'call':
        return '📞 ${m['body'] ?? 'Call'}';
      case 'voice':
        return '${m['sender_id'] == myId ? 'You: ' : ''}🎤 Voice message';
      case 'gift':
        return '🎁 ${m['body'] ?? 'Gift'}';
      default:
        return '${m['sender_id'] == myId ? 'You: ' : ''}${m['body'] ?? ''}';
    }
  }

  /// each conversation sits on its own soft card
  Widget _card(Widget child) => DecoratedBox(
        decoration: panel(20),
        child: Material(type: MaterialType.transparency, child: child),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: RefreshIndicator(
        color: C.gold,
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 110),
                    itemCount: 1 + (_threads.isEmpty ? 1 : _threads.length),
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, j) {
                      if (j == 0) return _top();
                      if (_threads.isEmpty) return const EmptyState('No messages yet. Say hi to someone from their profile.', icon: Icons.chat_bubble_outline);
                      final i = j - 1;
                      final t = _threads[i];
                      final p = Profiles.get(t['other'] as String);
                      final unread = t['unread'] as int;
                      return _card(ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        leading: Avatar(profile: p, size: 48),
                        title: nameWithStaff(p, Text('${p?['username'] ?? ''}', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600))),
                        subtitle: Text(_preview(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: unread > 0 ? C.text : C.mute)),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(shortTime('${t['created_at']}'), style: const TextStyle(color: C.mute, fontSize: 11)),
                          if (unread > 0)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: C.ruby, borderRadius: BorderRadius.circular(10)),
                              child: Text('$unread', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            ),
                        ]),
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: t['other'] as String)));
                          _load();
                        },
                      ));
                    },
                  ),
      ),
    );
  }
}

String shortTime(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (now.difference(d).inDays < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];
  return '${d.day}/${d.month}';
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.userId});
  final String userId;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgs = <Map<String, dynamic>>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  RealtimeChannel? _ch;
  Map<String, dynamic>? _other;
  ChatTheme _theme = chatThemes.first;
  final _voice = VoiceRecorder();
  bool _uploading = false, _hasText = false;
  /// can we chat freely? null while loading; otherwise {can, sent, got}
  Map<String, dynamic>? _dm;
  bool get _canChat => _dm == null || _dm!['can'] == true;

  Future<void> _loadDm() async {
    try {
      final r = await App.i.rpc('dm_status', {'p_user': _o});
      if (mounted && r is Map) setState(() => _dm = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  Future<void> _answer(bool yes) async {
    final id = (_dm?['got'] as Map?)?['id'];
    if (id == null) return;
    if (await attempt(context, () => App.i.rpc('dm_request_answer', {'p_id': id, 'p_accept': yes}), ok: yes ? 'You can chat now' : 'Request declined')) {
      await _loadDm();
      await _load();
    }
  }

  String get _o => widget.userId;

  @override
  void initState() {
    super.initState();
    _load();
    loadChatTheme(_o).then((id) {
      if (mounted) setState(() => _theme = chatThemeById(id));
    });
    _input.addListener(() {
      final has = _input.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
    _ch = db
        .channel('dm:${myId}_$_o')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'direct_messages',
          callback: (p) {
            final m = p.newRecord;
            final ours = (m['sender_id'] == _o && m['receiver_id'] == myId) || (m['sender_id'] == myId && m['receiver_id'] == _o);
            if (!ours || _msgs.any((x) => x['id'] == m['id'])) return;
            setState(() => _msgs.insert(0, m));
            if (m['receiver_id'] == myId) _markRead();
          },
        )
        .subscribe();
  }

  /// free-message limit, only when the team has switched it on
  Map<String, dynamic>? _plus;
  Future<void> _loadPlus() async {
    try {
      final r = await App.i.rpc('plus_status', {'p_user': _o});
      if (mounted && r is Map) setState(() => _plus = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  Widget _plusBar() {
    final left = (_plus!['left'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF43207A), Color(0xFF1C0F33), Color(0xFF4A3410)]),
        border: Border.all(color: const Color(0x88E8C47C)),
      ),
      child: Row(children: [
        Expanded(child: Text(left > 0 ? '$left free messages left to this person' : 'Free messages are used up', style: jost(12.5, FontWeight.w700))),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusScreen()));
            _loadPlus();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), gradient: U.gg),
            child: Text('Adda Plus', style: jost(12, FontWeight.w800, U.dark)),
          ),
        ),
      ]),
    );
  }

  Future<void> _load() async {
    if (_dm == null) unawaited(_loadDm());
    unawaited(_loadPlus());
    _other = await Profiles.fetch(_o);
    final me = myId!;
    final rows = await db
        .from('direct_messages')
        .select()
        .or('and(sender_id.eq.$me,receiver_id.eq.$_o),and(sender_id.eq.$_o,receiver_id.eq.$me)')
        .order('id', ascending: false)
        .limit(100);
    if (!mounted) return;
    setState(() => _msgs
      ..clear()
      ..addAll(rows));
    _markRead();
  }

  Future<void> _markRead() async {
    try {
      await db.from('direct_messages').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('receiver_id', myId!).eq('sender_id', _o).isFilter('read_at', null);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (!_canChat) {
      // not friends yet: the first message goes as a request
      final ok = await attempt(context, () => App.i.rpc('dm_request', {'p_to': _o, 'p_body': text}), ok: 'Message request sent');
      if (ok) {
        _input.clear();
        await _loadDm();
      }
      return;
    }
    _input.clear();
    try {
      final row = await db.from('direct_messages').insert({'sender_id': myId, 'receiver_id': _o, 'body': text, 'kind': 'text'}).select().single();
      if (mounted && !_msgs.any((x) => x['id'] == row['id'])) setState(() => _msgs.insert(0, row));
      unawaited(_loadPlus());
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
      _input.text = text;
    }
  }

  Future<void> _insert(Map<String, dynamic> fields) async {
    final row = await db.from('direct_messages').insert({'sender_id': myId, 'receiver_id': _o, ...fields}).select().single();
    if (mounted && !_msgs.any((x) => x['id'] == row['id'])) setState(() => _msgs.insert(0, row));
  }

  Future<void> _attach() async {
    try {
      setState(() => _uploading = true);
      final f = await pickAndUploadAttachment(context);
      if (f != null) await _insert(f);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _recStart() async {
    final ok = await _voice.start();
    if (!ok) {
      if (mounted) toast(context, 'Allow the microphone to send voice messages', bad: true);
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _recStop({bool cancel = false}) async {
    if (!_voice.recording) return;
    setState(() => _uploading = !cancel);
    try {
      final f = await _voice.stop(cancel: cancel);
      if (f != null) {
        await _insert(f);
      } else if (!cancel && mounted) {
        toast(context, 'Hold the mic button to record');
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _requestBanner() {
    final got = _dm?['got'] as Map?;
    final sent = _dm?['sent'] as Map?;
    final name = '${_other?['username'] ?? 'They'}';
    Widget box(List<Widget> c) => Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .6), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.gold.withValues(alpha: .4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: c),
        );
    if (got != null) {
      return box([
        Text('💌 $name wants to chat with you', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('"${got['body']}"', style: const TextStyle(color: C.mute)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _answer(false), child: const Text('Decline', style: TextStyle(color: C.text)))),
          const SizedBox(width: 8),
          Expanded(child: GoldButton(label: 'Accept', icon: Icons.check, onTap: () => _answer(true))),
        ]),
      ]);
    }
    if (sent != null && sent['status'] == 'pending') {
      return box([
        const Text('⏳ Message request sent', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('You can chat when $name accepts. You can change your message below.', style: const TextStyle(color: C.mute, fontSize: 12)),
      ]);
    }
    return box([
      const Text('You are not friends yet', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(sent?['status'] == 'declined'
          ? '$name said no to your last request. Follow each other to chat, or try again later.'
          : 'Follow each other (or add as close friend) to chat freely — or send one message request below.', style: const TextStyle(color: C.mute, fontSize: 12)),
    ]);
  }

  /// the free-message limit applies to me in this chat
  bool get _limited => _plus?['on'] == true && _plus?['plus'] != true;

  Widget _round(IconData icon, String tip, VoidCallback? onTap, {bool plain = false, bool locked = false}) => Tooltip(
        message: tip,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(shape: BoxShape.circle, color: plain ? null : const Color(0x14FFFFFF), border: plain ? null : Border.all(color: const Color(0x22FFFFFF))),
                child: Icon(icon, size: plain ? 18 : 20, color: onTap == null ? Colors.white24 : U.ink),
              ),
              if (locked)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(padding: const EdgeInsets.all(2), decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg), child: const Icon(Icons.lock, size: 10, color: U.dark)),
                ),
            ]),
          ),
        ),
      );

  /// One-tap lines above the typing bar, as in the prototype.
  /// A gift in the chat: the gold card of the design.
  Widget _giftMsg(Map<String, dynamic> m, bool mine) {
    final meta = m['meta'] as Map?;
    final body = '${m['body'] ?? 'Gift'}';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: cssGradient(135, const [Color(0xFF3A2410), Color(0xFF7A4E1B)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x66E8C47C)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GiftIcon(gift: {'id': meta?['gift'] ?? '', 'icon_url': meta?['icon_url']}, size: 44),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${mine ? 'You sent' : 'Sent you'} $body', style: jost(13, FontWeight.w800, const Color(0xFFFFE3A0))),
              Text(shortTime('${m['created_at']}'), style: jost(10, FontWeight.w500, const Color(0xFFD9CDB5))),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _quickRow() {
    final last = _msgs.where((m) => m['sender_id'] == _o && '${m['body'] ?? ''}'.trim().isNotEmpty && m['kind'] == 'text').firstOrNull;
    Widget chip(String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(color: const Color(0xCC15101A), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x22FFFFFF))),
              child: Text(label, style: jost(12, FontWeight.w700)),
            ),
          ),
        );
    void say(String t) {
      _input.text = t;
      _send();
    }

    return SizedBox(
      height: 42,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(10, 4, 4, 6), children: [
        if (App.i.feature('translate') && last != null) chip('Translate', () => showTranslation(context, '${last['body']}')),
        if (_canChat)
          chip('🎁 Send gift', () async {
            if (await sendGiftTo(context, _o, inChat: true) && mounted) await _loadDm();
          }),
        chip('👋 Hi', () => say('👋 Hi')),
        chip('🎤 Join my room', () => say('🎤 Join my room')),
        chip('⚔️ PK tonight?', () => say('⚔️ PK tonight?')),
      ]),
    );
  }

  Future<void> _pickTheme() async {
    final r = await pickChatTheme(context, _theme.id);
    if (r == null) return;
    await saveChatTheme(_o, r.$1, all: r.$2);
    if (mounted) setState(() => _theme = chatThemeById(r.$1));
  }

  @override
  void dispose() {
    if (_ch != null) db.removeChannel(_ch!);
    _voice.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _other;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(color: Color(0xF20C0912), border: Border(bottom: BorderSide(color: Color(0x14FFFFFF)))),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 64,
              child: Row(children: [
                const SizedBox(width: 6),
                _round(Icons.arrow_back_ios_new, 'Back', () => Navigator.maybePop(context), plain: true),
                const SizedBox(width: 4),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: _o))),
                    child: Row(children: [
                      Avatar(profile: p, size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          nameWithStaff(p, Text('${p?['username'] ?? ''}', overflow: TextOverflow.ellipsis, style: jost(16, FontWeight.w700)), badge: 16),
                          PresenceText(_o, size: 11),
                        ]),
                      ),
                    ]),
                  ),
                ),
                if (_limited)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(12)),
                    child: Text('${(_plus?['left'] as num?)?.toInt() ?? 0} left', style: jost(10.5, FontWeight.w800)),
                  ),
                _round(Icons.palette_outlined, 'Chat theme', _pickTheme),
                const SizedBox(width: 6),
                _round(Icons.videocam_outlined, 'Video call', () => CallService.i.call(context, _o, video: true), locked: _limited),
                const SizedBox(width: 6),
                _round(Icons.call_outlined, 'Audio call', () => CallService.i.call(context, _o, video: false), locked: _limited),
                const SizedBox(width: 10),
              ]),
            ),
          ),
        ),
      ),
      body: Stack(children: [
        Positioned.fill(child: ChatBackground(theme: _theme)),
        Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[i];
              final mine = m['sender_id'] == myId;
              if (m['kind'] == 'call') {
                return Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(('${m['body']}').contains('Video') ? Icons.videocam : Icons.call, size: 15, color: C.gold),
                      const SizedBox(width: 6),
                      Text('${m['body']}', style: const TextStyle(fontSize: 12, color: C.mute)),
                    ]),
                  ),
                );
              }
              if (m['kind'] == 'gift') return _giftMsg(m, mine);
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .74),
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    gradient: mine ? LinearGradient(colors: _theme.mine) : null,
                    color: mine ? null : _theme.theirs,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(mine ? 18 : 4),
                      bottomRight: Radius.circular(mine ? 4 : 18),
                    ),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (m['kind'] == 'voice' && m['media_url'] != null)
                      VoiceBubble(msg: m, color: mine ? _theme.mineText : C.text)
                    else if (m['media_url'] != null && (m['meta'] as Map?)?['type'] != null)
                      AttachmentBubble(msg: m, color: mine ? _theme.mineText : C.text)
                    else
                      Text('${m['body'] ?? ''}', style: TextStyle(color: mine ? _theme.mineText : C.text)),
                      if (!mine && App.i.feature('translate') && '${m['body'] ?? ''}'.trim().isNotEmpty)
                        GestureDetector(
                          onTap: () => showTranslation(context, '${m['body']}'),
                          child: const Padding(padding: EdgeInsets.only(top: 4), child: Text('Translate', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.gold))),
                        ),
                    const SizedBox(height: 2),
                    Text(shortTime('${m['created_at']}') + (mine && m['read_at'] != null ? '  ✓✓' : ''), style: TextStyle(fontSize: 10, color: mine ? _theme.mineText.withValues(alpha: .6) : C.mute)),
                  ]),
                ),
              );
            },
          ),
        ),
        if (_uploading) const LinearProgressIndicator(minHeight: 2, color: C.gold, backgroundColor: Colors.transparent),
        if (!_canChat) _requestBanner(),
        if (_canChat && !_voice.recording) _quickRow(),
        if (_plus?['on'] == true && _plus?['plus'] != true) _plusBar(),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 8, 8),
            color: Colors.black.withValues(alpha: .35),
            child: _voice.recording
                ? Row(children: [
                    IconButton(icon: const Icon(Icons.delete_outline, color: Color(0xFFFF8A80)), onPressed: () => _recStop(cancel: true)),
                    const Icon(Icons.fiber_manual_record, color: Color(0xFFFF4A4A), size: 14),
                    const SizedBox(width: 6),
                    ValueListenableBuilder<int>(
                      valueListenable: _voice.seconds,
                      builder: (_, v, __) => Text('Recording ${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Spacer(),
                    Container(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: _theme.mine), shape: BoxShape.circle),
                      child: IconButton(onPressed: () => _recStop(), icon: Icon(Icons.send, color: _theme.mineText)),
                    ),
                  ])
                : Row(children: [
                    _round(Icons.add, 'Photo or file', _uploading || !_canChat ? null : _attach),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(hintText: _canChat ? 'Message' : 'Write a message request…', counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: _theme.mine), shape: BoxShape.circle),
                      child: _hasText
                          ? IconButton(onPressed: _send, icon: Icon(Icons.send, color: _theme.mineText))
                          : IconButton(tooltip: 'Record a voice message', onPressed: _uploading || !_canChat ? null : _recStart, icon: Icon(Icons.mic, color: _theme.mineText)),
                    ),
                  ]),
          ),
        ),
      ]),
      ]),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  /// people with inbox messages I have not opened: (their profile, newest text, how many)
  List<(Map<String, dynamic>, String, int)> _mail = [];

  @override
  void initState() {
    super.initState();
    _load();
    App.i.unreadDm.addListener(_loadMail);
    _loadMail();
  }

  @override
  void dispose() {
    App.i.unreadDm.removeListener(_loadMail);
    super.dispose();
  }

  Future<void> _loadMail() async {
    try {
      final rows = await db.from('direct_messages').select('sender_id, kind, body').eq('receiver_id', myId!).isFilter('read_at', null).order('id', ascending: false).limit(200);
      final by = <String, (String, int)>{};
      for (final m in List<Map<String, dynamic>>.from(rows)) {
        final from = '${m['sender_id']}';
        final had = by[from];
        by[from] = (had?.$1 ?? (m['kind'] == 'text' ? '${m['body'] ?? ''}' : 'Sent you a ${m['kind']}'), (had?.$2 ?? 0) + 1);
      }
      final people = by.isEmpty ? const [] : await db.from('profiles').select('id, username, avatar_url, avatar_preset').inFilter('id', by.keys.toList());
      final of = {for (final p in List<Map<String, dynamic>>.from(people)) '${p['id']}': p};
      if (mounted) setState(() => _mail = [for (final e in by.entries) if (of[e.key] != null) (of[e.key]!, e.value.$1, e.value.$2)]);
    } catch (_) {}
  }

  Future<void> _load() async {
    final rows = await db.from('notifications').select().eq('user_id', myId!).order('id', ascending: false).limit(100);
    _rows = List<Map<String, dynamic>>.from(rows);
    if (mounted) setState(() {
        _loading = false;
      });
    try {
      await db.from('notifications').update({'read': true}).eq('user_id', myId!).eq('read', false);
      App.i.unread.value = 0;
    } catch (_) {}
  }


  void _open(Map<String, dynamic> n) {
    final d = Map<String, dynamic>.from(n['data'] as Map? ?? {});
    // announcements from the admin can say where they open: room:201, store, topup, invite, vip, events
    final act = '${d['action'] ?? ''}';
    if (act.isNotEmpty) {
      if (act.startsWith('room:')) {
        final id = int.tryParse(act.substring(5));
        if (id != null) openRoom(context, id);
      } else if (act.startsWith('store')) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen()));
      } else if (act.startsWith('topup')) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      } else if (act.startsWith('invite')) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ReferralScreen()));
      } else if (act.startsWith('vip')) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen()));
      } else if (act == 'wheel' || act == 'tasks') {
        openEventAction(context, act);
      } else if (act == 'family') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen()));
      } else if (act == 'events') {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
      return;
    }
    if (d['room'] != null) {
      openRoom(context, (d['room'] as num).toInt());
    } else if (d['type'] == 'relationship') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: myId!)));
    } else if (d['type'] == 'referral') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ReferralScreen()));
    } else if (d['type'] == 'vip') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PremiumScreen()));
    } else if ((d['type'] == 'dm_request' || d['type'] == 'dm') && d['from'] is String) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: d['from'] as String)));
    } else if ((d['type'] == 'follow' || d['type'] == 'profile') && d['user_id'] is String) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: d['user_id'] as String)));
    } else if (d['type'] == 'level' || d['type'] == 'level_reward') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: myId!)));
    } else if (d['type'] == 'topup') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
    } else if (d['type'] == 'store_gift') {
      // a present from the store: open it so they can put it on
      Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(focus: d['item'] as String?)));
    }
  }

  static const _tabs = ['All', 'Rewards', 'Social', 'System'];
  int _tab = 0;

  String _art(String? type) => switch (type) {
        'gift' || 'store_gift' => 'giftbox',
        'topup' || 'topup_order' => 'coinstack',
        'donation' => 'gems',
        'promo' => 'megaphone',
        'relationship' => 'cphearts',
        'vip' => 'vipcard',
        'referral' => 'handshake',
        'mic_invite' || 'call' => 'mic',
        'level' => 'medal',
        'level_reward' => 'chest',
        'wallet' || 'payout' => 'coinstack',
        'profile' || 'follow' => 'handshake',
        'dm_request' || 'dm' => 'handshake',
        'owner_alert' => 'warn',
        _ => 'bell',
      };

  int _group(String? type) => switch (type) {
        'gift' || 'store_gift' || 'topup' || 'topup_order' || 'donation' || 'level' || 'level_reward' || 'wallet' || 'vip' || 'referral' => 1,
        'relationship' || 'dm' || 'dm_request' || 'mic_invite' || 'call' || 'follow' || 'profile' => 2,
        _ => 3,
      };

  String? _button(Map<String, dynamic> d) => switch (d['type']) {
        'mic_invite' => 'Join',
        'relationship' || 'store_gift' => 'View',
        'dm' || 'dm_request' => 'Reply',
        'topup' || 'wallet' => 'Wallet',
        'follow' || 'profile' => 'View',
        'level_reward' => 'View',
        _ => d['room'] != null ? 'Join' : ('${d['action'] ?? ''}'.isNotEmpty ? 'Open' : null),
      };

  Widget _row(Map<String, dynamic> n) {
    final d = Map<String, dynamic>.from(n['data'] as Map? ?? {});
    final type = d['type'] as String?;
    final unread = n['read'] != true;
    final button = _button(d);
    // the prototype's card: the picture on a tinted tile; unread ones carry a coloured edge and a green button
    final tint = switch (_group(type)) { 1 => const Color(0xFFE8C47C), 2 => const Color(0xFFFF4F7B), _ => const Color(0xFF4D9BFF) };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Tap(
        onTap: () => _open(n),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xCC15101A),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: unread ? tint.withValues(alpha: .55) : const Color(0x17FFFFFF)),
            boxShadow: unread ? [BoxShadow(color: tint.withValues(alpha: .25), blurRadius: 18, spreadRadius: -6)] : null,
          ),
          child: Stack(children: [
            if (unread) Positioned(left: 0, top: 16, bottom: 16, child: Container(width: 4, decoration: BoxDecoration(color: tint, borderRadius: const BorderRadius.horizontal(right: Radius.circular(4))))),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tint.withValues(alpha: .85), tint.withValues(alpha: .35)]),
                  ),
                  child: Image.asset('assets/ui/x-${_art(type)}.webp', width: 36, height: 36),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${n['title']}', style: jost(14, FontWeight.w700)),
                    if (n['body'] != null) Text('${n['body']}', style: jost(11, FontWeight.w400, U.mute)),
                    Text(shortTime('${n['created_at']}'), style: jost(11, FontWeight.w400, U.mute)),
                  ]),
                ),
                if (button != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: unread ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7FF0CF), Color(0xFF22C39A)]) : null,
                      color: unread ? null : const Color(0x1AFFFFFF),
                    ),
                    child: Text(button, style: jost(12, FontWeight.w800, unread ? const Color(0xFF052A20) : U.ink)),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _tab == 0 ? _rows : _rows.where((n) => _group((n['data'] as Map?)?['type'] as String?) == _tab).toList();
    return PageShell(title: 'Notifications', children: [
      AuthSeg(labels: _tabs, index: _tab, gold: true, onChanged: (i) => setState(() => _tab = i)),
      if (_loading)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))
      else if (rows.isEmpty && (_mail.isEmpty || _tab == 1 || _tab == 3))
        const Padding(padding: EdgeInsets.only(top: 60), child: EmptyState('Nothing yet', icon: Icons.notifications_none))
      else ...[
        // unread inbox messages first, in All and Social
        if (_tab == 0 || _tab == 2)
          for (final m in _mail)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Avatar(profile: m.$1, size: 44),
              title: Text('${m.$1['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(m.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text)),
              trailing: CircleAvatar(radius: 10, backgroundColor: C.ruby, child: Text('${m.$3}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white))),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: '${m.$1['id']}')));
                await App.i.refreshUnreadDm();
                await _loadMail();
              },
            ),
        for (final n in rows) _row(n),
      ],
    ]);
  }
}
