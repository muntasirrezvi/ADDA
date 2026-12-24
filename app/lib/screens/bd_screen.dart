import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

/// BD dashboard: the people this BD brought in (they joined with the BD's Adda ID) and what they bought.
class BdScreen extends StatefulWidget {
  const BdScreen({super.key});
  @override
  State<BdScreen> createState() => _BdScreenState();
}

class _BdScreenState extends State<BdScreen> {
  int _days = 30, _sort = 0;
  String _q = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _people = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
        _loading = true;
      });
    try {
      final r = await App.i.rpc('bd_people', {'p_days': _days}) as List;
      _people = [for (final x in r) Map<String, dynamic>.from(x as Map)];
      _error = null;
    } catch (e) {
      _error = errText(e);
    }
    if (mounted) setState(() {
        _loading = false;
      });
  }

  int _coins(Map<String, dynamic> p) => (p['recharge_coins'] as num?)?.toInt() ?? 0;

  Widget _stat(IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x1AFFFFFF))),
          child: Column(children: [
            Icon(icon, color: const Color(0xFF7FF0CF), size: 26),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: jost(20, FontWeight.w800))),
            Text(label, textAlign: TextAlign.center, style: jost(10.5, FontWeight.w500, U.mute)),
          ]),
        ),
      );

  Widget _chip(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tap(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), gradient: on ? U.gg : null, color: on ? null : const Color(0x14FFFFFF)),
            child: Text(label, style: jost(12, FontWeight.w800, on ? U.dark : U.ink)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final code = '${App.i.me.value?['public_id'] ?? ''}';
    final total = _people.fold<int>(0, (a, p) => a + _coins(p));
    var list = _people.where((p) => _q.isEmpty || '${p['username']} ${p['public_id']}'.toLowerCase().contains(_q)).toList();
    if (_sort == 1) list = [...list]..sort((a, b) => '${b['joined']}'.compareTo('${a['joined']}'));
    if (_sort == 2) list = list.where((p) => _coins(p) == 0).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('BD dashboard')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0F5A49), Color(0xFF0B2A33), Color(0xFF1A1026)]),
              border: Border.all(color: const Color(0x5522C39A)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('OFFICIAL BD', style: jost(11, FontWeight.w800, const Color(0xFF7FF0CF))),
              const SizedBox(height: 8),
              Text('Your referral code', style: jost(11, FontWeight.w500, const Color(0xFFBFE9DC))),
              Row(children: [
                Expanded(child: Text(code, style: jost(30, FontWeight.w800))),
                IconButton(
                  tooltip: 'Copy code',
                  icon: const Icon(Icons.copy, color: U.gold),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    toast(context, 'Code copied. New users add it in their first 7 days.');
                  },
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [for (final d in [7, 30, 90]) _chip('$d days', _days == d, () {
            _days = d;
            _load();
          })]),
          const SizedBox(height: 12),
          Row(children: [
            _stat(Icons.group, '${_people.length}', 'Users you brought'),
            const SizedBox(width: 8),
            _stat(Icons.shopping_bag, '${_people.where((p) => _coins(p) > 0).length}', 'Bought coins'),
            const SizedBox(width: 8),
            _stat(Icons.monetization_on, compact(total), 'Coins bought'),
          ]),
          const SizedBox(height: 14),
          TextField(onChanged: (v) => setState(() => _q = v.trim().toLowerCase()), decoration: const InputDecoration(hintText: 'Search name or ID', prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 10),
          Row(children: [for (final (i, l) in ['Top buyers', 'Newest', 'No purchase'].indexed) _chip(l, _sort == i, () => setState(() => _sort = i))]),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: U.gold)))
          else if (_error != null)
            EmptyState(_error!)
          else if (list.isEmpty)
            const EmptyState('No users here')
          else
            for (final p in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: p['id'] as String))),
                leading: Avatar(profile: {'username': p['username']}, size: 42, decor: false),
                title: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(14, FontWeight.w700)),
                subtitle: Text('ID ${p['public_id']} · ${p['role']}', style: jost(11, FontWeight.w500, U.mute)),
                trailing: Text(compact(_coins(p)), style: jost(14, FontWeight.w800, _coins(p) > 0 ? U.gold : U.mute)),
              ),
        ]),
      ),
    );
  }
}
