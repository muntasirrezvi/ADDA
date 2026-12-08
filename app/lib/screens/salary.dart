import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

String _tk(num v) => '৳${v % 1 == 0 ? grouped(v.toInt()) : v.toStringAsFixed(2)}';
String _day(String? iso) {
  final t = DateTime.tryParse(iso ?? '')?.toUtc().add(const Duration(hours: 6));
  if (t == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${m[t.month - 1]}';
}

/// Weekly referral salary: this week's progress, the level table (targets & rewards) and past weeks.
class WeeklySalaryCard extends StatefulWidget {
  const WeeklySalaryCard({super.key});
  @override
  State<WeeklySalaryCard> createState() => _WeeklySalaryCardState();
}

class _WeeklySalaryCardState extends State<WeeklySalaryCard> {
  Map<String, dynamic>? _d;
  bool _table = false;

  @override
  void initState() {
    super.initState();
    App.i.rpc('my_salary').then((r) {
      if (mounted) setState(() => _d = Map<String, dynamic>.from(r as Map));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox(height: 60, child: Center(child: CircularProgressIndicator(color: C.gold)));
    final cur = Map<String, dynamic>.from(d['current'] as Map);
    final levels = List<Map>.from(d['levels'] as List);
    final hist = List<Map>.from(d['history'] as List);
    final next = cur['next'] as Map?;
    final lv = (cur['level'] as num).toInt();
    final pct = (((d['pct'] as num?) ?? .1) * 100).round();
    final end = DateTime.tryParse('${cur['week_end']}');
    final left = end == null ? null : end.difference(DateTime.now());
    double prog(num have, num need) => need <= 0 ? 1 : (have / need).clamp(0, 1).toDouble();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d['enabled'] == false)
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.ruby.withValues(alpha: .2), borderRadius: BorderRadius.circular(12)),
          child: const Text('Invite salary is paused right now. New purchases by your invites are not counted until it is back on.', textAlign: TextAlign.center),
        ),
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF1E5A3A), Color(0xFF0E2A1E)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: C.gold.withValues(alpha: .6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.payments, color: C.gold),
            const SizedBox(width: 8),
            Expanded(child: Text('Weekly salary', style: serif(20))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFE08A), Color(0xFFE9A020)]), borderRadius: BorderRadius.circular(12)),
              child: Text(lv > 0 ? 'Lv.$lv' : 'Lv.0', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('${_day('${cur['week_start']}')} – ${_day(end?.subtract(const Duration(minutes: 1)).toIso8601String())}'
              '${left != null && !left.isNegative ? '  ·  ${left.inDays}d ${left.inHours % 24}h left' : ''}',
              style: const TextStyle(color: C.mute, fontSize: 12)),
          const SizedBox(height: 12),
          Row(children: [
            _box(_tk(cur['commission'] as num), '$pct% commission'),
            _box(_tk(cur['bonus'] as num), 'Level bonus'),
            _box(_tk(cur['total'] as num), 'This week', hi: true),
          ]),
          const SizedBox(height: 12),
          if (next != null) ...[
            Text('Next: Lv.${next['lv']} → +${_tk(next['bonus'] as num)} bonus', style: const TextStyle(fontWeight: FontWeight.w800, color: C.gold)),
            const SizedBox(height: 8),
            _bar('Paying friends', '${cur['payers']} / ${next['payers']}', prog(cur['payers'] as num, next['payers'] as num)),
            const SizedBox(height: 6),
            _bar('Friends\' purchases', '${_tk(cur['sales'] as num)} / ${_tk(next['sales'] as num)}', prog(cur['sales'] as num, next['sales'] as num)),
          ] else
            const Text('Top level reached this week! 🏆', style: TextStyle(fontWeight: FontWeight.w800, color: C.gold)),
          const SizedBox(height: 10),
          Text('New friends this week: ${cur['new_refs']}', style: const TextStyle(color: C.mute, fontSize: 12)),
          TextButton.icon(
            onPressed: () => setState(() => _table = !_table),
            icon: Icon(_table ? Icons.expand_less : Icons.table_chart, color: C.gold, size: 18),
            label: Text(_table ? 'Hide target & reward' : 'Target & reward', style: const TextStyle(color: C.gold)),
          ),
          if (_table) _levelTable(levels, lv),
          const Text('Commission is counted on every purchase your friends make. The week runs Saturday to Friday; the team pays the salary after the week ends.',
              style: TextStyle(color: C.mute, fontSize: 11.5)),
        ]),
      ),
      if (hist.isNotEmpty) ...[
        const Section('Past weeks'),
        for (final h in hist)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Week of ${_day('${h['week_start']}')}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('Lv.${h['level']} · ${h['payers']} paying · sales ${_tk(h['sales'] as num)}', style: const TextStyle(color: C.mute, fontSize: 12)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_tk(h['total'] as num), style: const TextStyle(fontWeight: FontWeight.w900, color: C.gold, fontSize: 16)),
                Text(h['status'] == 'paid' ? 'Paid ✓' : 'To be paid', style: TextStyle(fontSize: 11, color: h['status'] == 'paid' ? C.emerald : C.mute)),
              ]),
            ]),
          ),
      ],
    ]);
  }

  Widget _box(String v, String l, {bool hi = false}) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(color: hi ? C.gold.withValues(alpha: .18) : Colors.black26, borderRadius: BorderRadius.circular(12), border: Border.all(color: hi ? C.gold : Colors.white12)),
          child: Column(children: [
            FittedBox(child: Text(v, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: hi ? C.gold : Colors.white))),
            const SizedBox(height: 2),
            FittedBox(child: Text(l, style: const TextStyle(color: C.mute, fontSize: 11))),
          ]),
        ),
      );

  Widget _bar(String label, String value, double p) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: p, minHeight: 8, backgroundColor: Colors.black38, valueColor: const AlwaysStoppedAnimation(C.gold)),
        ),
      ]);

  Widget _levelTable(List<Map> levels, int mine) {
    const head = TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF1E3A20));
    Widget cell(String t, {bool b = false, Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontWeight: b ? FontWeight.w900 : FontWeight.w600, fontSize: 13, color: c))),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF3A7A50))),
      child: Table(
        border: const TableBorder(horizontalInside: BorderSide(color: Color(0xFF3A7A50)), verticalInside: BorderSide(color: Color(0xFF3A7A50))),
        columnWidths: const {0: FlexColumnWidth(.7), 1: FlexColumnWidth(1.1), 2: FlexColumnWidth(1.3), 3: FlexColumnWidth(1.1)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFFFE6B0)),
            children: [
              for (final h in const ['Lv.', 'Paying\nfriends', 'Friends\'\npurchases', 'Bonus'])
                Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text(h, textAlign: TextAlign.center, style: head)),
            ],
          ),
          for (final l in levels)
            TableRow(
              decoration: BoxDecoration(color: (l['lv'] as num).toInt() == mine ? C.gold.withValues(alpha: .25) : const Color(0xFF1E5A3A)),
              children: [
                cell('${l['lv']}', b: true),
                cell('≥${l['payers']}'),
                cell('≥${_tk(l['sales'] as num)}'),
                cell('+${_tk(l['bonus'] as num)}', b: true, c: C.gold),
              ],
            ),
        ],
      ),
    );
  }
}
