import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';

const _methodNames = {'bkash': 'bKash', 'nagad': 'Nagad', 'rocket': 'Rocket', 'bank': 'Bank'};

String _tk(num? n) => '৳${grouped((n ?? 0).floor())}';

/// Earnings of appointed hosts and official roles. Nothing is withdrawn in the app.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});
  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  Map<String, dynamic>? _st;
  Map<String, dynamic> _month = const {};
  int _tab = 0;
  final _account = TextEditingController();
  final _holder = TextEditingController();
  String _method = 'bkash';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _account.dispose();
    _holder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final st = Map<String, dynamic>.from(await App.i.rpc('host_wallet') as Map);
      final month = Map<String, dynamic>.from(await App.i.rpc('my_earnings') as Map);
      await App.i.refreshWallet();
      if (!mounted) return;
      setState(() {
        _st = st;
        _month = month;
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _apply() async {
    if (_account.text.trim().isEmpty) return toast(context, 'Enter your ${_methodNames[_method]} number', bad: true);
    if (_holder.text.trim().isEmpty) return toast(context, 'Enter the account holder name', bad: true);
    setState(() => _busy = true);
    await attempt(context, () async {
      await App.i.rpc('host_apply', {'p_method': _method, 'p_account': _account.text.trim(), 'p_name': _holder.text.trim()});
      await _load();
    }, ok: 'Application sent. We will notify you when it is approved.');
    if (mounted) setState(() => _busy = false);
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

  @override
  Widget build(BuildContext context) {
    final st = _st;
    if (st == null) return const PageShell(title: 'My earnings', children: [Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))]);
    final status = st['host_status'] as String?;
    final active = status == 'active';
    final official = _month['role'] == 'bd' || _month['role'] == 'moderator';
    num v(String k) => (_month[k] as num?) ?? 0;
    final total = (active ? v('host_bdt') : 0) + (official ? v('referral_bdt') + v('bonus_bdt') : 0);
    final month = DateTime.tryParse('${_month['month']}') ?? DateTime.now();
    final requests = List<Map<String, dynamic>>.from(((st['requests'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    return PageShell(
      title: 'My earnings',
      children: [
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: cssGradient(135, const [Color(0xE60E3B2E), Color(0xE60D0A07)]), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x552EE6C5))),
          child: Row(children: [
            Image.asset('assets/ui/x-cash.webp', width: 72, height: 72),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_months[month.month - 1].toUpperCase()} · IN TAKA', style: jost(11, FontWeight.w700, U.mute)),
                FittedBox(fit: BoxFit.scaleDown, child: Text(_tk(total), style: jost(28, FontWeight.w800))),
                Text('Paid by the Adda team', style: jost(11.5, FontWeight.w400, U.mute)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final (i, label) in const [(0, 'This month'), (1, 'Payouts')])
            Expanded(
              child: Tap(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(gradient: _tab == i ? U.gg : null, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x55E8C47C))),
                  child: Text(label, style: jost(13, FontWeight.w800, _tab == i ? U.dark : U.ink)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        if (_tab == 0) ...[
          Group([
            if (active) _earnRow('giftbox', 'Host gifts', '30% of gifts paid with bought coins', _tk(v('host_bdt'))),
            if (official) _earnRow('handshake', 'Referral 10%', "From your users' top-ups · official only", _tk(v('referral_bdt'))),
            if (official) _earnRow('calendar', 'Monthly bonus 3%', 'On everything your friends bought', _tk(v('bonus_bdt'))),
            _earnRow('controller', 'Gifts from game coins', 'Shown as diamonds, no cash value', '—'),
          ]),
          const SizedBox(height: 10),
          Text("Coins can't be withdrawn. Only official roles (host, BD, moderator, agent) are paid in taka, by hand, by the Adda team. Normal users get referral rewards as coins.",
              style: jost(11.5, FontWeight.w400, U.mute, 1.5)),
          const SizedBox(height: 14),
          ...(active ? _hostView() : _applyView(st, status)),
        ] else ...[
          if (requests.isEmpty) const EmptyState('No payouts yet', icon: Icons.account_balance),
          for (final p in requests) _historyRow(p),
        ],
      ],
    );
  }

  Widget _earnRow(String icon, String title, String sub, String value) =>
      SettingRow(icon: icon, title: title, sub: sub, trailing: Text(value, style: jost(14, FontWeight.w800)));

  // ---------- not a host yet ----------
  List<Widget> _applyView(Map<String, dynamic> st, String? status) {
    final checks = _checks(st);
    final verified = checks.any((c) => c['key'] == 'verified' && c['ok'] == true);
    return [
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Become a host', style: serif(22)),
        const SizedBox(height: 6),
        const Text('Hosts are appointed by the Adda team and paid a salary. '
            'Coins, diamonds and gifts cannot be withdrawn.', style: TextStyle(color: C.mute)),
      ])),
      const SizedBox(height: 12),
      if (status == 'pending')
        _notice(Icons.hourglass_top, C.gold, 'Your application is being reviewed. You will get a notification.')
      else if (status == 'suspended')
        _notice(Icons.block, C.ruby, 'Your host account is suspended. Contact support.')
      else ...[
        if (status == 'rejected') _notice(Icons.info_outline, C.ruby, 'Your last application was not approved. You can apply again.'),
        if (!verified)
          _notice(Icons.badge_outlined, C.gold, 'Verify your ID first. Hosts are approved only after ID verification.',
              action: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VerifyScreen())).then((_) => _load()), child: const Text('Verify', style: TextStyle(color: C.gold)))),
        const Section('Where should we pay you?'),
        Wrap(spacing: 8, children: [
          for (final m in ['bkash', 'nagad', 'rocket']) ChoiceChip(label: Text(_methodNames[m]!), selected: _method == m, selectedColor: C.gold, onSelected: (_) => setState(() => _method = m)),
        ]),
        const SizedBox(height: 10),
        TextField(controller: _account, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: '${_methodNames[_method]} number')),
        TextField(controller: _holder, decoration: const InputDecoration(labelText: 'Account holder name')),
        const SizedBox(height: 6),
        const Text('This number is locked after approval. To change it later you must contact support.', style: TextStyle(color: C.mute, fontSize: 11)),
        const SizedBox(height: 16),
        GoldButton(label: 'Apply to be a host', icon: Icons.mic, busy: _busy, onTap: _apply),
      ],
    ];
  }

  // ---------- appointed host ----------
  List<Widget> _hostView() => [
        _notice(Icons.verified_outlined, C.emerald, 'You are an official Adda host. Your weekly pay is counted here and sent by the Adda team.'),
      ];

  // ---------- pieces ----------
  List<Map<String, dynamic>> _checks(Map<String, dynamic> st) =>
      List<Map<String, dynamic>>.from(((st['checks'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: child,
      );

  Widget _notice(IconData icon, Color color, String text, {Widget? action}) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: .4))),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
          if (action != null) action,
        ]),
      );

  Widget _historyRow(Map<String, dynamic> p) {
    final s = '${p['status']}';
    final color = s == 'paid' ? C.emerald : s == 'rejected' ? C.ruby : C.gold;
    final label = {'pending': 'Under review', 'approved': 'Approved', 'paid': 'Paid', 'rejected': 'Rejected'}[s] ?? s;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_tk(p['bdt'] as num?), style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('${p['created_at']}'.substring(0, 10), style: const TextStyle(color: C.mute, fontSize: 12)),
            if (p['ref'] != null) Text('Ref ${p['ref']}', style: const TextStyle(color: C.mute, fontSize: 12)),
            if (p['note'] != null) Text('${p['note']}', style: const TextStyle(color: C.mute, fontSize: 12)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
          child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
      ]),
    );
  }
}
