import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

const _methodNames = {'bkash': 'bKash', 'nagad': 'Nagad', 'rocket': 'Rocket', 'bank': 'Bank'};

String _tk(num? n) => '৳${grouped((n ?? 0).floor())}';

/// Host earnings. Only the paid part of gifts to an approved host becomes withdrawable,
/// after a 14-day hold. Everything here comes from host_wallet() on the server.
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});
  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  Map<String, dynamic>? _st;
  final _amount = TextEditingController();
  final _account = TextEditingController();
  final _holder = TextEditingController();
  String _method = 'bkash';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _account.dispose();
    _holder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final st = Map<String, dynamic>.from(await App.i.rpc('host_wallet') as Map);
      await App.i.refreshWallet();
      if (!mounted) return;
      setState(() => _st = st);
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

  Future<void> _withdraw(num amount) async {
    final st = _st!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirm withdrawal', style: serif(20)),
        content: Text('${_tk(amount)} to ${_methodNames[st['pay_method']] ?? st['pay_method']} ${st['pay_account']}\n\n'
            'Payments are sent every ${st['payout_day'] ?? 'week'} after review.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: C.mute))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Withdraw', style: TextStyle(color: C.gold))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    await attempt(context, () async {
      await App.i.rpc('host_withdraw', {'p_bdt': amount});
      _amount.clear();
      await _load();
    }, ok: 'Request sent. You will get a notification when it is paid.');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = _st;
    if (st == null) return Scaffold(appBar: AppBar(title: const Text('Host earnings')), body: const Center(child: CircularProgressIndicator(color: C.gold)));
    final status = st['host_status'] as String?;
    return Scaffold(
      appBar: AppBar(title: const Text('Host earnings')),
      body: RefreshIndicator(
        color: C.gold,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: status == 'active' ? _hostView(st) : _applyView(st, status)),
      ),
    );
  }

  // ---------- not a host yet ----------
  List<Widget> _applyView(Map<String, dynamic> st, String? status) {
    final checks = _checks(st);
    final verified = checks.any((c) => c['key'] == 'verified' && c['ok'] == true);
    return [
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Become a host', style: serif(22)),
        const SizedBox(height: 6),
        const Text('Approved hosts can withdraw money from gifts that people buy with real coins. '
            'Gifts paid with free coins (rewards, games, lucky wins) stay as diamonds for the store.', style: TextStyle(color: C.mute)),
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

  // ---------- approved host ----------
  List<Widget> _hostView(Map<String, dynamic> st) {
    final ready = (st['ready_bdt'] as num?) ?? 0;
    final hold = (st['hold_bdt'] as num?) ?? 0;
    final limit = (st['week_limit_bdt'] as num?) ?? 0;
    final used = (st['week_used_bdt'] as num?) ?? 0;
    final min = (st['min_bdt'] as num?) ?? 500;
    final maxNow = ((st['max_now_bdt'] as num?) ?? 0).floor();
    final can = st['can_withdraw'] == true;
    final next = st['next_unlock_at'] == null ? null : DateTime.tryParse('${st['next_unlock_at']}')?.toLocal();
    final amt = int.tryParse(_amount.text.replaceAll(',', '')) ?? 0;
    final checks = _checks(st).where((c) => c['ok'] != true).toList();
    final requests = List<Map<String, dynamic>>.from(((st['requests'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF13402F), Color(0xFF0B1F18)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: C.emerald.withValues(alpha: .5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('READY TO WITHDRAW', style: TextStyle(color: Colors.white60, letterSpacing: 2, fontSize: 11)),
          const SizedBox(height: 6),
          Text(_tk(ready), style: serif(34)),
          const SizedBox(height: 4),
          Text('Paid to ${_methodNames[st['pay_method']] ?? st['pay_method']} ${st['pay_account'] ?? ''}', style: const TextStyle(color: Colors.white70)),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _mini(Icons.lock_clock, 'On hold', _tk(hold), next == null ? 'Gifts wait 14 days' : 'Next unlock ${next.day}/${next.month}')),
        const SizedBox(width: 10),
        Expanded(child: _mini(Icons.diamond, 'Store diamonds', compact((st['store_diamonds'] as num?) ?? 0), 'Use in the store')),
      ]),
      if (st['under_review'] == true) ...[
        const SizedBox(height: 10),
        _notice(Icons.policy_outlined, C.gold, 'Some gifts are being checked by our team. Withdrawals open again after the check.'),
      ],
      const SizedBox(height: 6),
      const Text('Spending diamonds in the store uses store diamonds first. If you spend more than that, money on hold can go down.', style: TextStyle(color: C.mute, fontSize: 11)),
      const Section('This week'),
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Weekly limit ${_tk(used)} / ${_tk(limit)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: limit <= 0 ? 0 : (used / limit).clamp(0, 1).toDouble(), minHeight: 6, color: C.emerald, backgroundColor: C.line),
        ),
        const SizedBox(height: 8),
        Text('Minimum ${_tk(min)} · one request per week · paid every ${st['payout_day'] ?? 'week'}', style: const TextStyle(color: C.mute, fontSize: 12)),
      ])),
      const Section('Withdraw'),
      TextField(
        controller: _amount,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: 'Amount in taka (${_tk(min)} – ${_tk(maxNow)})', prefixText: '৳ '),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 8, children: [
        ActionChip(label: Text('Min ${_tk(min)}'), onPressed: () => setState(() => _amount.text = '${min.floor()}')),
        if (maxNow >= min) ActionChip(label: Text('Max ${_tk(maxNow)}'), onPressed: () => setState(() => _amount.text = '$maxNow')),
      ]),
      if (!can && checks.isNotEmpty) ...[
        const SizedBox(height: 10),
        for (final c in checks)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              const Icon(Icons.cancel, color: C.ruby, size: 16),
              const SizedBox(width: 6),
              Expanded(child: Text('${c['label']}', style: const TextStyle(fontSize: 13))),
              if (c['key'] == 'verified')
                TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VerifyScreen())).then((_) => _load()), child: const Text('Verify', style: TextStyle(color: C.gold))),
            ]),
          ),
      ],
      const SizedBox(height: 14),
      GoldButton(
        label: can ? 'Request withdrawal' : 'Not available right now',
        icon: Icons.account_balance_wallet,
        busy: _busy,
        onTap: can && amt >= min && amt <= maxNow ? () => _withdraw(amt) : null,
      ),
      const Section('History'),
      if (requests.isEmpty) const EmptyState('No withdrawals yet', icon: Icons.account_balance),
      for (final p in requests) _historyRow(p),
    ];
  }

  // ---------- pieces ----------
  List<Map<String, dynamic>> _checks(Map<String, dynamic> st) =>
      List<Map<String, dynamic>>.from(((st['checks'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: child,
      );

  Widget _mini(IconData icon, String label, String value, String sub) => _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 15, color: C.mute), const SizedBox(width: 5), Text(label, style: const TextStyle(color: C.mute, fontSize: 12))]),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(sub, style: const TextStyle(color: C.mute, fontSize: 11)),
        ]),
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
