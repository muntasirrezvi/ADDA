// "Report & appeal" from the approved design: report a person, or follow your own appeal.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart' show C;
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/kit.dart' show panel;
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/styles.dart' show shownId;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Up to three screenshots. They go to a private folder only the team can open.
class ShotPicker extends StatelessWidget {
  const ShotPicker({super.key, required this.shots, required this.onChanged});
  final List<Uint8List> shots;
  final VoidCallback onChanged;

  static Future<List<String>> upload(List<Uint8List> shots) async => [for (final b in shots) await App.i.upload('evidence', b, 'jpg', private: true)];

  Future<void> _add(BuildContext context) async {
    await attempt(context, () async {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
      if (x == null) return;
      shots.add(await x.readAsBytes());
      onChanged();
    });
  }

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < shots.length; i++)
          Tap(
            onTap: () {
              shots.removeAt(i);
              onChanged();
            },
            child: Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.memory(shots[i], width: 72, height: 72, fit: BoxFit.cover)),
              const Positioned(top: 4, right: 4, child: CircleAvatar(radius: 9, backgroundColor: Colors.black87, child: Icon(Icons.close, size: 12, color: Colors.white))),
            ]),
          ),
        if (shots.length < 3)
          Tap(
            onTap: () => _add(context),
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0x0FFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x55B27CFF))),
              child: Text('＋\nAdd', textAlign: TextAlign.center, style: jost(12, FontWeight.w700, U.mute, 1.3)),
            ),
          ),
      ]);
}

/// Where the appeal stands, and a box to send one or add to it.
class AppealPanel extends StatefulWidget {
  const AppealPanel({super.key, this.canSend = true});
  /// false when nothing is restricted and no appeal is waiting
  final bool canSend;
  @override
  State<AppealPanel> createState() => _AppealPanelState();
}

class _AppealPanelState extends State<AppealPanel> {
  final _more = TextEditingController();
  final List<Uint8List> _shots = [];
  bool _busy = false;
  Map<String, dynamic>? _appeal;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await db.from('ban_appeals').select().eq('user_id', myId!).order('created_at', ascending: false).limit(1).maybeSingle();
      if (mounted) setState(() => _appeal = r);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _more.text.trim();
    if (text.isEmpty) {
      toast(context, 'Write what happened first');
      return;
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final paths = await ShotPicker.upload(_shots);
      await App.i.rpc('submit_appeal', {'p_message': text, if (paths.isNotEmpty) 'p_shots': paths});
    }, ok: 'Appeal sent. The team will check it.');
    if (!mounted) return;
    if (ok) {
      _more.clear();
      _shots.clear();
    }
    setState(() => _busy = false);
    await _load();
  }

  Widget _step(String title, String sub, {required bool done, bool now = false, bool last = false}) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Column(children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? C.emerald : (now ? U.gold : const Color(0x22FFFFFF))),
              child: done ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
            ),
            if (!last) Expanded(child: Container(width: 2, color: done ? C.emerald : const Color(0x22FFFFFF))),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: jost(13.5, FontWeight.w800, done || now ? U.ink : U.mute)),
                Text(sub, style: jost(11.5, FontWeight.w500, U.mute)),
              ]),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final a = _appeal;
    final status = '${a?['status'] ?? ''}';
    final open = status == 'open';
    final sent = DateTime.tryParse('${a?['created_at'] ?? ''}')?.toLocal();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (a != null) ...[
        const PageLabel('Appeal status'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: panel(22),
          child: Column(children: [
            _step('Appeal sent', sent == null ? '' : '${_months[sent.month - 1]} ${sent.day} · ${TimeOfDay.fromDateTime(sent).format(context)}', done: true),
            _step('Under review', open ? 'A moderator is checking · usually within 48 hours' : 'Checked', done: !open, now: open),
            _step('Decision', open ? "You'll get a notice in Inbox" : (status == 'lifted' ? 'The restriction was lifted' : 'The restriction stays'), done: !open, last: true),
          ]),
        ),
      ],
      if (widget.canSend || open) ...[
        PageLabel(open ? 'Add more info' : 'Your appeal'),
        TextField(controller: _more, maxLength: open ? 200 : 300, minLines: 3, maxLines: 5, decoration: const InputDecoration(hintText: 'Explain what happened')),
        ShotPicker(shots: _shots, onChanged: () => setState(() {})),
        const SizedBox(height: 12),
        AuthButton(open ? 'Update appeal' : 'Send appeal', busy: _busy, onTap: _send),
      ] else
        Padding(padding: const EdgeInsets.only(top: 14), child: Text('There is nothing to appeal right now.', style: jost(12, FontWeight.w500, U.mute))),
    ]);
  }
}

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.userId, this.appeal = false});
  /// who is being reported; none when opened only to follow an appeal
  final String? userId;
  final bool appeal;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _reasons = ['Abusive or rude words', 'Spam or links', 'Fake agent or scam', 'Under 18', 'Sexual content', 'Something else'];
  final _details = TextEditingController();
  final List<Uint8List> _shots = [];
  late int _tab = widget.appeal || widget.userId == null ? 1 : 0;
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
    final ok = await attempt(context, () async {
      final paths = await ShotPicker.upload(_shots);
      await db.from('reports').insert({'reporter_id': myId, 'target_user': widget.userId, 'reason': _reason, if (d.isNotEmpty) 'details': d, if (paths.isNotEmpty) 'shots': paths});
    }, ok: 'Thanks. Our team will review this.');
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  DateTime? _future(String key) {
    final t = DateTime.tryParse('${App.i.me.value?[key] ?? ''}');
    return t != null && t.isAfter(DateTime.now()) ? t.toLocal() : null;
  }

  List<Widget> _appealPage() {
    final ban = _future('banned_until');
    final mute = _future('muted_until');
    final until = ban ?? mute;
    return [
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: panel(22),
        child: Row(children: [
          Image.asset(until == null ? 'assets/ui/x-check.webp' : 'assets/ui/x-warn.webp', width: 62, height: 62),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(until == null ? 'ACCOUNT OK' : 'ACCOUNT LIMITED', style: jost(11, FontWeight.w800, U.mute)),
              Text(until == null ? 'No restriction' : (ban != null ? 'Account suspended' : 'Chat ban'), style: jost(17, FontWeight.w800)),
              if (until != null) Text('Ends ${_months[until.month - 1]} ${until.day}', style: jost(12, FontWeight.w500, U.mute)),
            ]),
          ),
        ]),
      ),
      AppealPanel(canSend: until != null),
    ];
  }

  List<Widget> _reportPage() {
    final p = Profiles.get(widget.userId!);
    return [
      const SizedBox(height: 12),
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
      const PageLabel('Screenshots'),
      ShotPicker(shots: _shots, onChanged: () => setState(() {})),
      const SizedBox(height: 14),
      Text("Reports are private. The person won't know it was you. A moderator checks every report.", style: jost(12, FontWeight.w500, U.mute)),
    ];
  }

  @override
  Widget build(BuildContext context) => PageShell(
        title: 'Report & appeal',
        bottom: _tab == 0 ? AuthButton('Send report', busy: _busy, onTap: _reason == null ? null : _send) : null,
        children: [
          if (widget.userId != null) AuthSeg(gold: true, labels: const ['Report', 'Ban appeal'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
          ...(_tab == 0 ? _reportPage() : _appealPage()),
        ],
      );
}
