import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Agents check payments and send coins straight from the app — no dashboard needed.
class AgentDeskScreen extends StatefulWidget {
  const AgentDeskScreen({super.key});
  @override
  State<AgentDeskScreen> createState() => _AgentDeskScreenState();
}

class _AgentDeskScreenState extends State<AgentDeskScreen> {
  static const _tabs = [('submitted', 'To check'), ('awaiting_payment', 'Waiting'), ('approved', 'Approved'), ('rejected', 'Rejected')];
  static const _method = {'bkash': 'bKash', 'nagad': 'Nagad', 'rocket': 'Rocket', 'upay': 'Upay', 'bank': 'Bank', 'usdt': 'USDT'};
  String _tab = 'submitted';
  List<Map<String, dynamic>>? _rows;
  RealtimeChannel? _ch;

  @override
  void initState() {
    super.initState();
    _load();
    _ch = db
        .channel('agent-desk-$myId')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'topup_orders', callback: (_) => _load())
        .subscribe();
  }

  @override
  void dispose() {
    if (_ch != null) db.removeChannel(_ch!);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      var q = db.from('topup_orders').select('*, user:profiles!topup_orders_user_id_fkey(username, public_id)').eq('status', _tab);
      if (App.i.me.value?['role'] == 'agent') q = q.eq('agent_id', myId!);
      final r = await q.order(_tab == 'submitted' ? 'submitted_at' : 'created_at', ascending: _tab == 'submitted').limit(100);
      if (mounted) setState(() {
        _rows = List<Map<String, dynamic>>.from(r);
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  String _what(Map o) => o['kind'] == 'plus' ? 'Adda Plus (${o['pack_id'] == 'plus3' ? '3 months' : '1 month'})' : o['kind'] == 'diamonds' ? '${grouped((o['diamonds'] as num? ?? 0).toInt())} diamonds' : '${grouped((o['coins'] as num).toInt())} coins';

  Future<void> _open(Map<String, dynamic> o) async {
    String? proof;
    if (o['proof_path'] != null) {
      try {
        proof = await db.storage.from('payment-proofs').createSignedUrl('${o['proof_path']}', 600);
      } catch (_) {}
    }
    if (!mounted) return;
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141019),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${(o['user'] as Map?)?['username'] ?? ''} wants ${_what(o)}', style: serif(20)),
            const SizedBox(height: 10),
            _line('Amount paid', '${o['amount']} ${o['currency']}'),
            _line('Paid with', _method[o['method']] ?? '${o['method']}'),
            _line('Paid to', '${o['pay_to'] ?? ''}'),
            _line('Sender number', '${o['sender_number'] ?? '—'}'),
            _line('TrxID', '${o['trx_id'] ?? '—'}'),
            _line('User ID', '${(o['user'] as Map?)?['public_id'] ?? ''}'),
            if (proof != null) Padding(padding: const EdgeInsets.only(top: 10), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(proof))),
            const SizedBox(height: 8),
            const Text('Check this TrxID and amount in your bKash or bank statement before approving.', style: TextStyle(color: C.mute, fontSize: 12)),
            if (o['status'] == 'submitted') ...[
              const SizedBox(height: 12),
              GoldButton(
                label: 'Approve and send ${_what(o)}',
                icon: Icons.check_circle,
                onTap: () async {
                  final ok = await attempt(ctx, () => App.i.rpc('approve_topup', {'p_order': o['id']}), ok: 'Approved');
                  if (ok && ctx.mounted) Navigator.pop(ctx, true);
                },
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: C.ruby, side: const BorderSide(color: C.ruby), padding: const EdgeInsets.symmetric(vertical: 12)),
                onPressed: () async {
                  final why = await askText(ctx, 'Why reject?', hint: 'e.g. TrxID not found');
                  if (why == null || !ctx.mounted) return;
                  final ok = await attempt(ctx, () => App.i.rpc('reject_topup', {'p_order': o['id'], 'p_reason': why.isEmpty ? 'Payment not found' : why}), ok: 'Rejected');
                  if (ok && ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Reject'),
              ),
            ],
          ]),
        ),
      ),
    );
    if (done == true) _load();
  }

  Widget _line(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 120, child: Text(k, style: const TextStyle(color: C.mute))),
          Expanded(child: SelectableText(v, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('Top-up orders')),
      body: Column(children: [
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), children: [
            for (final (id, label) in _tabs)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _tab == id,
                  selectedColor: C.gold,
                  onSelected: (_) {
                    setState(() {
                      _tab = id;
                      _rows = null;
                    });
                    _load();
                  },
                ),
              ),
          ]),
        ),
        Expanded(
          child: rows == null
              ? const Center(child: CircularProgressIndicator(color: C.gold))
              : rows.isEmpty
                  ? const EmptyState('No orders here', icon: Icons.receipt_long)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 30),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final o = rows[i];
                          return ListTile(
                            tileColor: C.card,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            title: Text('${(o['user'] as Map?)?['username'] ?? ''} · ${_what(o)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text('${o['amount']} ${o['currency']} by ${_method[o['method']] ?? o['method']} · TrxID ${o['trx_id'] ?? '—'}', style: const TextStyle(color: C.mute, fontSize: 12)),
                            trailing: const Icon(Icons.chevron_right, color: C.mute),
                            onTap: () => _open(o),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}
