import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../services/phone_rules.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'auth_screens.dart' show countries, LoginScreen;

String _day(DateTime t) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final l = t.toLocal();
  return '${l.day} ${m[l.month - 1]} ${l.year}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Shown while the owner has switched on maintenance mode. Checks again by itself every 30 seconds.
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key, required this.onRetry, required this.signedIn});
  final Future<void> Function() onRetry;
  final bool signedIn;
  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => widget.onRetry());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    await widget.onRetry();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final msg = '${App.i.settings['maintenance_message'] ?? ''}'.trim();
    final until = '${App.i.settings['maintenance_until'] ?? ''}'.trim();
    final support = '${App.i.settings['support_contact'] ?? 'support@adda.app'}';
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.6), radius: 1.1, colors: [Color(0xFF2A1F13), C.bg])),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: C.card, border: Border.all(color: C.gold, width: 1.5)),
                    child: const Icon(Icons.construction, size: 44, color: C.gold),
                  ),
                  const SizedBox(height: 20),
                  Text('Adda is being upgraded', textAlign: TextAlign.center, style: serif(24, color: C.gold)),
                  const SizedBox(height: 10),
                  Text(msg.isEmpty ? 'We are making Adda faster and better. Please come back in a little while.' : msg,
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
                  if (until.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.schedule, size: 18, color: C.gold),
                        const SizedBox(width: 8),
                        Flexible(child: Text('Expected back: $until', style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Text('আপডেট চলছে, একটু পরে আবার আসুন।', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 13)),
                  const SizedBox(height: 22),
                  GoldButton(label: 'Check again', icon: Icons.refresh, busy: _busy, onTap: _check),
                  const SizedBox(height: 10),
                  Text('Need help? $support', textAlign: TextAlign.center, style: const TextStyle(color: C.mute, fontSize: 12)),
                  if (!widget.signedIn) ...[
                    const SizedBox(height: 18),
                    TextButton(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                      child: const Text('Staff sign in', style: TextStyle(color: C.mute, fontSize: 12)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A restricted account: why, until when, and a way to appeal.
class BannedScreen extends StatefulWidget {
  const BannedScreen({super.key});
  @override
  State<BannedScreen> createState() => _BannedScreenState();
}

class _BannedScreenState extends State<BannedScreen> {
  Map<String, dynamic>? _d;
  final _msg = TextEditingController();
  bool _busy = false;
  bool _writing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('appeal_status');
      if (mounted && r is Map) setState(() => _d = Map<String, dynamic>.from(r));
    } catch (_) {
      if (mounted) setState(() => _d = {});
    }
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.length < 10) return toast(context, 'Please explain in at least 10 characters', bad: true);
    setState(() => _busy = true);
    final ok = await attempt(context, () => App.i.rpc('submit_appeal', {'p_message': text}), ok: 'Appeal sent. We will review it soon.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _writing = false;
    });
    if (ok) {
      _msg.clear();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final until = DateTime.tryParse('${d?['banned_until'] ?? App.i.me.value?['banned_until'] ?? ''}');
    final forever = until != null && until.year > DateTime.now().year + 50;
    final reason = '${d?['reason'] ?? ''}'.trim();
    final appeal = d?['appeal'] is Map ? Map<String, dynamic>.from(d!['appeal'] as Map) : null;
    final status = '${appeal?['status'] ?? ''}';
    final waiting = status == 'submitted' || status == 'under_review';
    final canAppeal = d != null && !waiting;
    return Scaffold(
      body: SafeArea(
        child: d == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : RefreshIndicator(
                color: C.gold,
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(22, 40, 22, 24), children: [
                  const Center(child: Icon(Icons.block, size: 56, color: C.ruby)),
                  const SizedBox(height: 14),
                  Text('Your account is restricted', textAlign: TextAlign.center, style: serif(22)),
                  const SizedBox(height: 16),
                  _row(Icons.report_gmailerrorred, 'Reason', reason.isEmpty ? 'Breaking the community rules' : reason),
                  _row(Icons.schedule, 'Until', until == null ? '—' : forever ? 'Permanent' : _day(until)),
                  const SizedBox(height: 14),
                  if (appeal != null) _appealCard(appeal),
                  if (canAppeal && !_writing) ...[
                    const SizedBox(height: 6),
                    GoldButton(label: status == 'rejected' ? 'Appeal again' : 'Appeal this decision', icon: Icons.gavel, onTap: () => setState(() => _writing = true)),
                  ],
                  if (_writing) ...[
                    const SizedBox(height: 6),
                    const Text('Tell us why the restriction should be lifted. Be honest and clear — one appeal is reviewed at a time.', style: TextStyle(color: C.mute, fontSize: 12.5)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _msg,
                      maxLines: 5,
                      minLines: 4,
                      maxLength: 1000,
                      decoration: const InputDecoration(hintText: 'Write your appeal…', alignLabelWithHint: true),
                    ),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() => _writing = false), child: const Text('Cancel'))),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: GoldButton(label: 'Send appeal', busy: _busy, onTap: _send)),
                    ]),
                  ],
                  const SizedBox(height: 20),
                  Center(child: TextButton(onPressed: () => App.i.signOut(), child: const Text('Sign out', style: TextStyle(color: C.gold)))),
                ]),
              ),
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: C.gold),
          const SizedBox(width: 10),
          SizedBox(width: 60, child: Text(label, style: const TextStyle(color: C.mute))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _appealCard(Map<String, dynamic> a) {
    final s = '${a['status']}';
    final (label, color) = switch (s) {
      'submitted' => ('Appeal sent — waiting for review', C.gold),
      'under_review' => ('Your appeal is being reviewed', C.gold),
      'approved' => ('Appeal approved', C.emerald),
      _ => ('Appeal rejected', C.ruby),
    };
    final note = '${a['admin_note'] ?? ''}'.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: .6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(s == 'approved' ? Icons.check_circle : s == 'rejected' ? Icons.cancel : Icons.hourglass_top, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 8),
        Text('${a['message'] ?? ''}', maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Team: $note', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

/// After Google / Facebook sign-in: pick a username, country and phone number (one time).
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  late final _name = TextEditingController(text: _suggested());
  final _phone = TextEditingController();
  final _ref = TextEditingController();
  var _country = countries.first;
  bool _busy = false;

  String _suggested() {
    final u = '${App.i.me.value?['username'] ?? ''}';
    return u.startsWith('user') ? '' : u;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    var phone = _phone.text.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (name.length < 3 || name.length > 20) return toast(context, 'Username must be 3 to 20 characters', bad: true);
    if (phone.length < 6) return toast(context, 'Enter your phone number', bad: true);
    final (okPhone, why) = checkPhone(phone, _country.$3);
    if (okPhone == null) return toast(context, why!, bad: true);
    phone = okPhone;
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await App.i.rpc('complete_profile', {'p_username': name, 'p_country': _country.$2, 'p_phone': phone, 'p_ref': _ref.text.trim().isEmpty ? null : _ref.text.trim()});
      await App.i.reloadMe();
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Finish your profile'), automaticallyImplyLeading: false),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('One last step: choose your username and add your phone number.', style: TextStyle(color: C.mute)),
          const SizedBox(height: 16),
          TextField(controller: _name, maxLength: 20, decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 6),
          DropdownButtonFormField<(String, String, String)>(
            value: _country,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Country', prefixIcon: Icon(Icons.public)),
            items: [for (final c in countries) DropdownMenuItem(value: c, child: Text('${c.$2}  ${c.$3}'))],
            onChanged: (v) => setState(() => _country = v ?? _country),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Phone number',
              prefixText: '${_country.$3} ',
              helperText: phoneRules[_country.$3] == null ? 'Full number with country code' : 'Mobile number: ${phoneRules[_country.$3]!.$2}',
              prefixIcon: const Icon(Icons.phone),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ref,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Referral code (optional)', hintText: 'ID of the friend who invited you', prefixIcon: Icon(Icons.card_giftcard)),
          ),
          const SizedBox(height: 20),
          GoldButton(label: 'Continue', busy: _busy, onTap: _save),
          const SizedBox(height: 8),
          Center(child: TextButton(onPressed: () => App.i.signOut(), child: const Text('Sign out', style: TextStyle(color: C.mute)))),
        ]),
      );
}
