// Owner only: the bKash number and bank account that customers pay into.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'wallet_screen.dart';

class PayNumbersScreen extends StatefulWidget {
  const PayNumbersScreen({super.key});
  @override
  State<PayNumbersScreen> createState() => _PayNumbersScreenState();
}

class _PayNumbersScreenState extends State<PayNumbersScreen> {
  final _number = {for (final m in appPayMethods) m: TextEditingController()};
  final _name = {for (final m in appPayMethods) m: TextEditingController()};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._number.values, ..._name.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() => attempt(context, () async {
        final rows = await db.from('agent_pay_accounts').select().eq('agent_id', myId!).eq('active', true);
        for (final r in rows) {
          _number[r['method']]?.text = '${r['account_number'] ?? ''}';
          _name[r['method']]?.text = '${r['account_name'] ?? ''}';
        }
      });

  Future<void> _save(String method) async {
    setState(() => _busy = true);
    await attempt(context, () => App.i.rpc('owner_save_pay_number', {'p_method': method, 'p_number': _number[method]!.text, 'p_name': _name[method]!.text}), ok: 'Saved');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Payment numbers')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          const Text('Customers send money here when they buy coins or Adda Plus. Leave a box empty and save to close that method.', style: TextStyle(color: C.mute, fontSize: 12)),
          for (final m in appPayMethods) ...[
            Section(methodNames[m]!),
            TextField(
              controller: _number[m],
              keyboardType: m == 'bkash' ? TextInputType.phone : TextInputType.text,
              maxLines: m == 'bank' ? 2 : 1,
              decoration: InputDecoration(labelText: m == 'bkash' ? 'bKash number' : 'Bank, branch and account number'),
            ),
            const SizedBox(height: 10),
            TextField(controller: _name[m], decoration: const InputDecoration(labelText: 'Account name')),
            const SizedBox(height: 10),
            GoldButton(label: 'Save ${methodNames[m]}', icon: Icons.check, busy: _busy, onTap: () => _save(m)),
          ],
        ]),
      );
}
