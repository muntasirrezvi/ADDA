import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _cats = [('account', 'Account'), ('coins', 'Coins & top-up'), ('payment', 'Payment'), ('bug', 'App problem'), ('report', 'Report someone'), ('other', 'Other')];
String _catName(Object? c) => _cats.firstWhere((x) => x.$1 == c, orElse: () => ('other', 'Other')).$2;

(String, Color) _statusLook(Object? s) => switch (s) {
      'open' => ('Waiting for us', C.gold),
      'pending' => ('Replied', C.emerald),
      _ => ('Solved', C.mute),
    };

String _when(Object? iso) {
  final t = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes}m ago';
  if (d.inDays < 1) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return '${t.day}/${t.month}/${t.year}';
}

/// Help & support: my tickets, and a button to open a new one.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('my_tickets');
      if (mounted) setState(() => _rows = (r as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (e) {
      if (mounted) {
        setState(() => _rows = []);
        toast(context, errText(e), bad: true);
      }
    }
  }

  Future<void> _new() async {
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => const NewTicketScreen()));
    await _load();
    if (id != null && mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(ticketId: id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final support = '${App.i.settings['support_contact'] ?? 'support@adda.app'}';
    return Scaffold(
      appBar: AppBar(title: const Text('Help & support')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        backgroundColor: C.gold,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text('New ticket', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: rows == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : RefreshIndicator(
              color: C.gold,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                  child: Row(children: [
                    const Icon(Icons.support_agent, color: C.gold, size: 30),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Tell us your problem in a ticket. Our team replies here and you get a notification.', style: TextStyle(fontSize: 12.5, height: 1.35)),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty) const Padding(padding: EdgeInsets.only(top: 30), child: EmptyState('No tickets yet', icon: Icons.chat_bubble_outline)),
                for (final t in rows) _tile(t),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse(support.contains('@') ? 'mailto:$support' : support), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.mail_outline, size: 16, color: C.mute),
                    label: Text(support, style: const TextStyle(color: C.mute, fontSize: 12)),
                  ),
                ),
              ]),
            ),
    );
  }

  Widget _tile(Map<String, dynamic> t) {
    final (label, color) = _statusLook(t['status']);
    final last = t['last'] is Map ? Map<String, dynamic>.from(t['last'] as Map) : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(ticketId: (t['id'] as num).toInt())));
            await _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${t['subject']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
                  child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 4),
              Text('#${t['id']} · ${_catName(t['category'])} · ${_when(t['updated_at'])}', style: const TextStyle(color: C.mute, fontSize: 11.5)),
              if (last != null) ...[
                const SizedBox(height: 6),
                Text('${last['staff'] == true ? 'Support: ' : 'You: '}${last['body']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key});
  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _cat = 'coins';
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_subject.text.trim().length < 3) return toast(context, 'Write a short title', bad: true);
    if (_body.text.trim().length < 5) return toast(context, 'Describe the problem', bad: true);
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('ticket_create', {'p_subject': _subject.text.trim(), 'p_category': _cat, 'p_body': _body.text.trim()}) as Map);
      if (mounted) Navigator.pop(context, (r['id'] as num).toInt());
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New ticket')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('What is it about?', style: TextStyle(color: C.mute, fontSize: 12.5)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in _cats)
              ChoiceChip(
                label: Text(c.$2),
                selected: _cat == c.$1,
                selectedColor: C.gold,
                labelStyle: TextStyle(color: _cat == c.$1 ? Colors.black : Colors.white, fontWeight: FontWeight.w700),
                onSelected: (_) => setState(() => _cat = c.$1),
              ),
          ]),
          const SizedBox(height: 16),
          TextField(controller: _subject, maxLength: 80, decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Paid an agent but got no coins')),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            maxLines: 6,
            minLines: 4,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Details', hintText: 'What happened? Add IDs, amounts and times if you have them.', alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          GoldButton(label: 'Send ticket', icon: Icons.send, busy: _busy, onTap: _send),
        ]),
      );
}

/// One ticket: the messages, and a box to reply.
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.ticketId});
  final int ticketId;
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Map<String, dynamic>? _d;
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('ticket_thread', {'p_ticket': widget.ticketId});
      if (!mounted) return;
      setState(() => _d = Map<String, dynamic>.from(r as Map));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final ok = await attempt(context, () => App.i.rpc('ticket_reply', {'p_ticket': widget.ticketId, 'p_body': text}));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _reply.clear();
      await _load();
    }
  }

  Future<void> _solve() async {
    if (!await confirm(context, 'Mark as solved?', 'Close this ticket. You can still reply later to open it again.', yes: 'Solved')) return;
    if (!mounted) return;
    final ok = await attempt(context, () => App.i.rpc('ticket_solve', {'p_ticket': widget.ticketId}), ok: 'Ticket closed');
    if (ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final t = d?['ticket'] is Map ? Map<String, dynamic>.from(d!['ticket'] as Map) : null;
    final msgs = (d?['messages'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final (label, color) = _statusLook(t?['status']);
    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'Ticket' : '#${t['id']} · ${t['subject']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (t != null && t['status'] != 'solved') TextButton(onPressed: _solve, child: const Text('Solved', style: TextStyle(color: C.gold))),
        ],
      ),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : Column(children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: color.withValues(alpha: .1),
                child: Text('${_catName(t?['category'])} · $label', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: C.gold,
                  onRefresh: _load,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) => _bubble(msgs[i]),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: const BoxDecoration(color: C.panel, border: Border(top: BorderSide(color: C.line))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: TextField(
                        controller: _reply,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(hintText: 'Write a reply…', counterText: '', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _busy ? null : _send,
                      icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.gold)) : const Icon(Icons.send, color: C.gold),
                    ),
                  ]),
                ),
              ),
            ]),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final staff = m['staff'] == true;
    return Align(
      alignment: staff ? Alignment.centerLeft : Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: staff ? C.card : const Color(0xFF3A2E17),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(staff ? 4 : 14),
              bottomRight: Radius.circular(staff ? 14 : 4),
            ),
            border: Border.all(color: staff ? C.line : C.gold.withValues(alpha: .4)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (staff) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.verified, size: 13, color: C.gold)),
              Flexible(
                child: Text(staff ? 'Adda Support' : 'You', overflow: TextOverflow.ellipsis, style: TextStyle(color: staff ? C.gold : Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Text(_when(m['created_at']), style: const TextStyle(color: C.mute, fontSize: 10.5)),
            ]),
            const SizedBox(height: 4),
            SelectableText('${m['body']}', style: const TextStyle(fontSize: 14, height: 1.35)),
          ]),
        ),
      ),
    );
  }
}
