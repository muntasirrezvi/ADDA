import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart' show toast, errText;

/// Messages to the Adda team, and their replies.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const _topics = ['Coins', 'Account', 'Gifts', 'Games', 'Rooms', 'Other'];
  final _text = TextEditingController();
  String _topic = 'Other';
  bool _busy = false;
  List<Map<String, dynamic>>? _mine;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await db.from('support_tickets').select().eq('user_id', myId!).order('id', ascending: false).limit(30);
      if (mounted) setState(() => _mine = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) setState(() => _mine = []);
    }
  }

  Future<void> _send() async {
    if (_text.text.trim().length < 10) return toast(context, 'Write a little more, at least 10 letters', bad: true);
    setState(() => _busy = true);
    try {
      await App.i.rpc('ticket_send', {'p_topic': _topic, 'p_body': _text.text.trim()});
      _text.clear();
      if (mounted) toast(context, 'Sent. The team will reply here.');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => PageShell(
        title: 'Write to us',
        bottom: AuthButton('Send', busy: _busy, onTap: _send),
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _topics) ChoiceChip(label: Text(t), selected: _topic == t, onSelected: (_) => setState(() => _topic = t)),
          ]),
          const SizedBox(height: 10),
          TextField(controller: _text, maxLength: 1000, minLines: 4, maxLines: 8, decoration: const InputDecoration(hintText: 'Tell us what happened')),
          const PageLabel('Your messages'),
          if (_mine == null)
            const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: C.gold)))
          else if (_mine!.isEmpty)
            Text('No messages yet.', style: jost(13, FontWeight.w400, U.mute))
          else
            for (final t in _mine!)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('${t['topic']} · ${t['status']}', style: jost(11, FontWeight.w800, U.gold)),
                    const SizedBox(height: 4),
                    Text('${t['body']}', style: jost(13, FontWeight.w400)),
                    if (t['reply'] != null) ...[const SizedBox(height: 8), Text('Adda team: ${t['reply']}', style: jost(13, FontWeight.w700, U.gold))],
                  ]),
                ),
              ),
        ],
      );
}
