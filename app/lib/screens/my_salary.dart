import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/page_kit.dart';
import '../ui/salary_view.dart';
import '../widgets/common.dart';

/// Salary and commission of official roles, as counted by the server.
class MySalaryScreen extends StatefulWidget {
  const MySalaryScreen({super.key});
  @override
  State<MySalaryScreen> createState() => _MySalaryScreenState();
}

class _MySalaryScreenState extends State<MySalaryScreen> {
  Map<String, dynamic>? _data;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('my_pay') as Map);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return const PageShell(title: 'My salary', children: [Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.gold)))]);
    if (d['role'] == null) return const PageShell(title: 'My salary', children: [EmptyState('Only official roles have a salary', icon: Icons.payments)]);
    return SalaryView(data: d, tab: _tab, onTab: (t) => setState(() => _tab = t));
  }
}
