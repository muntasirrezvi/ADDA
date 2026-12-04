import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Host salary, like Yari: paid in coins every week (Saturday to Friday).
/// Judged on gifts received that week and valid days (60+ minutes on the mic).
class HostSalaryScreen extends StatefulWidget {
  const HostSalaryScreen({super.key});
  @override
  State<HostSalaryScreen> createState() => _HostSalaryScreenState();
}

String _c(num n) => n >= 100000 ? compact(n) : grouped(n);

String _day(String? iso) {
  final t = DateTime.tryParse(iso ?? '')?.toUtc().add(const Duration(hours: 6));
  if (t == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${m[t.month - 1]}';
}

class _HostSalaryScreenState extends State<HostSalaryScreen> {
  Map<String, dynamic>? _d;
  String? _err;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('my_host_salary') as Map);
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    }
  }

  Future<void> _claim(Map w) async {
    setState(() => _busy = '${w['week_start']}');
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('host_salary_claim', {'p_week': w['week_start']}) as Map);
      App.i.coins.value = (r['balance'] as num).toInt();
      if (mounted) toast(context, '+${_c(r['coins'] as num)} coins — Level ${r['level']} salary 🎉');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('Host salary'), actions: [IconButton(icon: const Icon(Icons.help_outline), onPressed: _rules)]),
      body: d == null
          ? Center(child: _err != null ? Text(_err!, style: const TextStyle(color: C.mute)) : const CircularProgressIndicator(color: C.gold))
          : RefreshIndicator(
              color: C.gold,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
                if (d['enabled'] != true)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: C.ruby.withValues(alpha: .2), borderRadius: BorderRadius.circular(12)),
                    child: const Text('Host salary is paused right now.', textAlign: TextAlign.center),
                  ),
                _week(d),
                const SizedBox(height: 18),
                Text('Levels', style: serif(20)),
                const SizedBox(height: 8),
                _levels(d),
                const SizedBox(height: 18),
                Text('Past weeks', style: serif(20)),
                const SizedBox(height: 8),
                ..._history(d),
              ]),
            ),
    );
  }

  Widget _week(Map<String, dynamic> d) {
    final cur = Map<String, dynamic>.from(d['current'] as Map);
    final lv = (cur['level'] as num).toInt();
    final next = cur['next'] as Map?;
    final gifts = (cur['gifts'] as num).toInt();
    final days = (cur['valid_days'] as num).toInt();
    final today = (d['today_minutes'] as num).toInt();
    final need = (d['valid_minutes'] as num).toInt();
    final end = DateTime.tryParse('${cur['week_end']}');
    final left = end?.difference(DateTime.now());
    // which days of this week (Sat..Fri) are valid
    final start = DateTime.tryParse('${cur['week_start']}')?.toUtc().add(const Duration(hours: 6));
    final valid = <int>{};
    for (final x in List<Map>.from(cur['daily'] as List)) {
      final day = DateTime.tryParse('${x['day']}');
      if (day != null && start != null && (x['minutes'] as num) >= need) {
        valid.add(DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays);
      }
    }
    final todayIdx = start == null ? -1 : DateTime.now().toUtc().add(const Duration(hours: 6)).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

    Widget bar(String label, num have, num want, String text) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const Spacer(),
              Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: want <= 0 ? 1 : (have / want).clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: Colors.white12,
                color: have >= want ? const Color(0xFF3DDC84) : C.gold,
              ),
            ),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF5A2A8A), Color(0xFF1E1040)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.gold.withValues(alpha: .6)),
        boxShadow: [BoxShadow(color: const Color(0xFF7B2FF0).withValues(alpha: .35), blurRadius: 18)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.mic_external_on, color: C.gold),
          const SizedBox(width: 8),
          Expanded(child: Text('This week', style: serif(20))),
          if (left != null && !left.isNegative)
            Text('ends in ${left.inDays}d ${left.inHours % 24}h', style: const TextStyle(color: Colors.white60, fontSize: 12)),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(gradient: lv > 0 ? C.goldGrad : null, color: lv > 0 ? null : Colors.white12, borderRadius: BorderRadius.circular(10)),
            child: Text(lv > 0 ? 'Level $lv' : 'No level yet', style: TextStyle(fontWeight: FontWeight.w900, color: lv > 0 ? const Color(0xFF1A1206) : Colors.white70)),
          ),
          const SizedBox(width: 10),
          if (lv > 0) CoinText(_c(cur['coins'] as num), size: 22),
        ]),
        bar('Gifts received', gifts, (next?['gifts'] as num?) ?? gifts, next == null ? '${_c(gifts)} · top level' : '${_c(gifts)} / ${_c(next['gifts'] as num)}'),
        bar('Valid days (${need}m+ on mic)', days, (next?['days'] as num?) ?? days, next == null ? '$days / 7' : '$days / ${next['days']}'),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < 7; i++)
            Column(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: valid.contains(i) ? const Color(0xFF3DDC84) : Colors.white10,
                  border: Border.all(color: i == todayIdx ? C.gold : Colors.white24, width: i == todayIdx ? 2 : 1),
                ),
                child: valid.contains(i) ? const Icon(Icons.check, size: 16, color: Colors.black) : null,
              ),
              const SizedBox(height: 3),
              Text(const ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'][i], style: const TextStyle(fontSize: 10, color: Colors.white60)),
            ]),
        ]),
        bar('On the mic today', today, need, today >= need ? '$today min ✓' : '$today / $need min'),
        if (next != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Next: Level ${next['lv']} — ${_c(next['coins'] as num)} coins. Get ${_c(((next['gifts'] as num) - gifts).clamp(0, double.infinity))} more in gifts'
              '${(next['days'] as num) > days ? ' and ${(next['days'] as num) - days} more valid day${(next['days'] as num) - days > 1 ? 's' : ''}' : ''}.',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        const SizedBox(height: 8),
        const Text('Collect the salary after the week ends (Friday midnight).', style: TextStyle(color: Colors.white54, fontSize: 11)),
      ]),
    );
  }

  Widget _levels(Map<String, dynamic> d) {
    final lv = ((d['current'] as Map)['level'] as num).toInt();
    final levels = List<Map>.from(d['levels'] as List);
    const head = TextStyle(color: C.mute, fontSize: 11, fontWeight: FontWeight.w700);
    return Container(
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(children: [
            SizedBox(width: 44, child: Text('Level', style: head)),
            Expanded(child: Text('Gifts a week', style: head)),
            SizedBox(width: 60, child: Text('Days', style: head)),
            SizedBox(width: 80, child: Text('Salary', style: head, textAlign: TextAlign.right)),
          ]),
        ),
        for (final x in levels)
          Container(
            color: (x['lv'] as num).toInt() == lv ? C.gold.withValues(alpha: .12) : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              SizedBox(width: 44, child: Text('Lv ${x['lv']}', style: const TextStyle(fontWeight: FontWeight.w800))),
              Expanded(child: Text(_c(x['gifts'] as num))),
              SizedBox(width: 60, child: Text('${x['days']} days')),
              SizedBox(width: 80, child: Align(alignment: Alignment.centerRight, child: CoinText(_c(x['coins'] as num)))),
            ]),
          ),
      ]),
    );
  }

  List<Widget> _history(Map<String, dynamic> d) {
    final hist = List<Map>.from(d['history'] as List);
    if (hist.isEmpty) {
      return [const Padding(padding: EdgeInsets.all(20), child: Text('No past weeks yet. Get on the mic and receive gifts!', textAlign: TextAlign.center, style: TextStyle(color: C.mute)))];
    }
    return [
      for (final w in hist)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_day('${w['week_start']}')} – ${_day(DateTime.tryParse('${w['week_end']}')?.subtract(const Duration(days: 1)).toIso8601String())}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text('Gifts ${_c(w['gifts'] as num)} · ${w['valid_days']} valid days${(w['level'] as num) > 0 ? ' · Level ${w['level']}' : ''}', style: const TextStyle(color: C.mute, fontSize: 12)),
              ]),
            ),
            switch ('${w['status']}') {
              'ready' => SizedBox(
                  width: 120,
                  child: GoldButton(label: 'Collect ${_c(w['coins'] as num)}', busy: _busy == '${w['week_start']}', onTap: _busy == null ? () => _claim(w) : null),
                ),
              'paid' => Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.check_circle, color: Color(0xFF3DDC84), size: 18), const SizedBox(width: 4), CoinText(_c(w['coins'] as num))]),
              'expired' => const Text('Expired', style: TextStyle(color: C.mute)),
              _ => const Text('No level', style: TextStyle(color: C.mute, fontSize: 12)),
            },
          ]),
        ),
    ];
  }

  void _rules() {
    final d = _d;
    final need = (d?['valid_minutes'] as num?) ?? 60;
    final weeks = (d?['claim_weeks'] as num?) ?? 4;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How host salary works'),
        content: SingleChildScrollView(
          child: Text(
            'Every week (Saturday to Friday, Bangladesh time) your level is set by two things:\n\n'
            '• Gifts received — the coin value of all gifts sent to you that week.\n'
            '• Valid days — days you spend $need minutes or more on the mic (on a seat or the Super Mic, not muted, with the app open in the room).\n\n'
            'Reach both targets of a level to earn its salary. The salary is paid in coins — not real money.\n\n'
            'After the week ends, tap Collect. Unclaimed salary expires after $weeks weeks.\n\n'
            'Gifts from accounts on your own phone don\'t count.',
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
      ),
    );
  }
}
