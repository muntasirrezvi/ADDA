// "Report & appeal" from the approved design: pick what happened, add details, send.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/kit.dart' show panel;
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/styles.dart' show shownId;

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.userId});
  final String userId;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _reasons = ['Abusive or rude words', 'Spam or links', 'Fake agent or scam', 'Under 18', 'Sexual content', 'Something else'];
  final _details = TextEditingController();
  String? _reason;
  bool _busy = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final d = _details.text.trim();
    final ok = await attempt(context, () => db.from('reports').insert({'reporter_id': myId, 'target_user': widget.userId, 'reason': _reason, if (d.isNotEmpty) 'details': d}), ok: 'Thanks. Our team will review this.');
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Profiles.get(widget.userId);
    return PageShell(
      title: 'Report',
      bottom: AuthButton('Send report', busy: _busy, onTap: _reason == null ? null : _send),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: panel(20),
          child: Row(children: [
            Avatar(profile: p, size: 44, decor: false),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p?['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(14, FontWeight.w800)),
                Text('ID ${shownId(p) ?? ''} · Reporting this user', style: jost(11, FontWeight.w500, U.mute)),
              ]),
            ),
          ]),
        ),
        const PageLabel('What happened?'),
        Group([
          for (final r in _reasons)
            SettingRow(
              icon: r == 'Under 18' ? 'lock' : 'warn',
              title: r,
              trailing: Icon(_reason == r ? Icons.radio_button_checked : Icons.radio_button_off, color: _reason == r ? U.gold : U.mute),
              onTap: () => setState(() => _reason = r),
            ),
        ]),
        const PageLabel('Details (optional)'),
        TextField(controller: _details, maxLength: 200, minLines: 3, maxLines: 5, decoration: const InputDecoration(hintText: 'Tell us what they did')),
        const SizedBox(height: 8),
        Text("Reports are private. The person won't know it was you. A moderator checks every report.", style: jost(12, FontWeight.w500, U.mute)),
      ],
    );
  }
}
