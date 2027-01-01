import 'package:flutter/material.dart';

import 'page_kit.dart';
import 'tokens.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _roles = {'superadmin': 'Super Admin', 'admin': 'Admin', 'superintendent': 'Superintendent', 'moderator': 'Moderator', 'bd': 'BD', 'cs': 'CS team'};

num _n(Object? v) => num.tryParse('${v ?? 0}') ?? 0;

/// Taka written the Bangladeshi way: 1,23,456. Never rounded up.
String salaryTk(Object? v) {
  final s = _n(v).floor().toString();
  if (s.length <= 3) return '৳$s';
  var head = s.substring(0, s.length - 3);
  final parts = <String>[s.substring(s.length - 3)];
  while (head.length > 2) {
    parts.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  parts.insert(0, head);
  return '৳${parts.join(',')}';
}

String _pct(Object? v) {
  final n = _n(v);
  return n == n.roundToDouble() ? '${n.toInt()}%' : '$n%';
}

String _day(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)}';

String _title(Map<String, dynamic> r, bool week) {
  final d = DateTime.tryParse('${r['period']}') ?? DateTime(2000);
  return week ? '${_day(d)} – ${_day(DateTime(d.year, d.month, d.day + 6))}' : '${_months[d.month - 1]} ${d.year}';
}

/// What a staff member sells, their rate and what they get. Data comes from `my_pay`.
class SalaryView extends StatelessWidget {
  const SalaryView({super.key, required this.data, required this.tab, required this.onTab});
  final Map<String, dynamic> data;
  final int tab;
  final ValueChanged<int> onTab;

  List<Map<String, dynamic>> _list(String k) => [for (final e in (data[k] as List?) ?? const []) Map<String, dynamic>.from(e as Map)];

  @override
  Widget build(BuildContext context) {
    final role = '${data['role']}';
    final bd = role == 'bd';
    final weeks = _list('weeks'), months = _list('months');
    final week = bd && tab == 0;
    final rows = week ? weeks : months;
    final now = rows.isEmpty ? null : rows.first;
    return PageShell(title: 'My salary', children: [
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: cssGradient(135, const [Color(0xE60E3B2E), Color(0xE60D0A07)]), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x552EE6C5))),
        child: Row(children: [
          Image.asset('assets/ui/x-cash.webp', width: 72, height: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${(_roles[role] ?? role).toUpperCase()} · ${week ? 'THIS WEEK' : 'THIS MONTH'}', style: jost(11, FontWeight.w700, U.mute)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(salaryTk(now?['amount']), style: jost(28, FontWeight.w800))),
              Text(bd ? 'Your BD code: ${data['code']}' : 'So far, changes until the period ends', style: jost(11.5, FontWeight.w400, U.mute)),
            ]),
          ),
        ]),
      ),
      if (bd) ...[
        const SizedBox(height: 12),
        Row(children: [
          for (final (i, label) in const [(0, 'Weekly'), (1, 'Monthly bonus')])
            Expanded(
              child: GestureDetector(
                onTap: () => onTab(i),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(gradient: tab == i ? U.gg : null, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x55E8C47C))),
                  child: Text(label, style: jost(13, FontWeight.w800, tab == i ? U.dark : U.ink)),
                ),
              ),
            ),
        ]),
      ],
      if (now != null) ...[
        const SizedBox(height: 12),
        Group(_calc(role, week, now)),
        if (_target(role, week, now) case final String hint) ...[
          const SizedBox(height: 10),
          Text(hint, style: jost(12, FontWeight.w700, U.gold, 1.5)),
        ],
      ],
      if (rows.length > 1) ...[
        const SizedBox(height: 16),
        Text(week ? 'Earlier weeks' : 'Earlier months', style: jost(14, FontWeight.w800)),
        const SizedBox(height: 8),
        Group([for (final r in rows.skip(1)) _past(r, week)]),
      ],
      const SizedBox(height: 12),
      Text('The Adda team checks this and pays by bKash or bank. The app only keeps the account.', style: jost(11.5, FontWeight.w400, U.mute, 1.5)),
    ]);
  }

  Widget _line(String icon, String title, String sub, String value) =>
      SettingRow(icon: icon, title: title, sub: sub, trailing: Text(value, style: jost(14, FontWeight.w800)));

  List<Widget> _calc(String role, bool week, Map<String, dynamic> r) {
    final share = _n(r['share_of']) > 1 ? ', shared by ${_n(r['share_of']).toInt()}' : '';
    final rate = _line('trophy', 'Your commission', _n(r['bonus_rate']) > 0 ? 'Includes ${_pct(r['bonus_rate'])} target bonus$share' : 'Of the amount above$share', _pct(r['rate']));
    final get = _line('cash', 'You get', _title(r, week), salaryTk(r['amount']));
    if (role == 'bd') {
      return [
        _line('handshake', 'Total sales', 'Coins bought by your users', salaryTk(r['sales'])),
        _line('receipt', 'After ${_pct(data['bd_cut_pct'])} charges', 'Server and other costs', salaryTk(r['base'])),
        rate,
        get,
      ];
    }
    return [
      if (role == 'moderator') _line('handshake', 'Team sales', '${_n(r['count']).toInt()} active BD', salaryTk(r['sales'])),
      if (role == 'superintendent') _line('handshake', 'Team sales', '${_n(r['count']).toInt()} successful moderators', salaryTk(r['sales'])),
      _line('receipt', role == 'moderator' ? 'Team net' : 'Company net income', 'After fees and server costs', salaryTk(r['base'])),
      rate,
      get,
    ];
  }

  /// how far the next target is
  String? _target(String role, bool week, Map<String, dynamic> r) {
    final sales = _n(r['sales']);
    if (role == 'bd' && !week) {
      final need = _n(r['target'] ?? data['bd_month_min']) - sales;
      return need > 0 ? '${salaryTk(need)} more sales this month adds ${_pct(data['bd_month_pct'])} bonus.' : 'Monthly target reached.';
    }
    final next = r['next'] == null ? null : Map<String, dynamic>.from(r['next'] as Map);
    if (next == null) return null;
    final need = _n(next['sales']) - sales;
    if (role == 'bd') return '${salaryTk(need)} more sales this week raises you to ${_pct(next['rate'])}.';
    final people = _n(next['count']) - _n(r['count']);
    final what = role == 'moderator' ? 'active BD' : 'successful moderator';
    return 'For a ${_pct(next['bonus'])} bonus: ${[if (need > 0) '${salaryTk(need)} more team sales', if (people > 0) '${people.toInt()} more $what'].join(' and ')}.';
  }

  Widget _past(Map<String, dynamic> r, bool week) {
    final paid = r['paid'] == null ? null : Map<String, dynamic>.from(r['paid'] as Map);
    return SettingRow(
      icon: 'calendar',
      title: _title(r, week),
      sub: paid != null ? 'Paid · ${paid['ref']}' : (_n(r['amount']) > 0 ? 'Waiting for payment' : 'Nothing to pay'),
      trailing: Text(salaryTk(paid?['amount'] ?? r['amount']), style: jost(14, FontWeight.w800, paid != null ? const Color(0xFF7FF0CF) : U.ink)),
    );
  }
}
