import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show art;
import 'greedy_live.dart' show greedyName;

/// My Greedy invoice: one page per day (days split at midnight, Bangladesh time). Every round I played,
/// what I put on each food, which won and which lost, what came back and the round's final result.
/// Only my own bets: nobody else's are ever shown.
class GreedyInvoiceScreen extends StatefulWidget {
  const GreedyInvoiceScreen({super.key, this.preview});
  /// fixed data for the preview test (no server)
  final ({List<Map<String, dynamic>> days, Map<String, dynamic> invoice})? preview;
  @override
  State<GreedyInvoiceScreen> createState() => _GreedyInvoiceScreenState();
}

const _gold = Color(0xFFF7C948);
const _green = Color(0xFF7CF5A0);
const _red = Color(0xFFFF9A8A);

String _signed(num v) => '${v > 0 ? '+' : v < 0 ? '-' : ''}${grouped(v.abs())}';

String _artOf(String id) => switch (id) {
      'g_fruit' => 'group_fruit',
      'g_pizza' => 'group_pizza',
      _ => 'greedy_$id',
    };

class _GreedyInvoiceScreenState extends State<GreedyInvoiceScreen> {
  List<Map<String, dynamic>> _days = [];
  String? _day; // yyyy-mm-dd; null = today
  Map<String, dynamic>? _inv;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final pv = widget.preview;
    if (pv != null) {
      _days = pv.days;
      _inv = pv.invoice;
      _loading = false;
      return;
    }
    _loadDays();
    _load();
  }

  Future<void> _loadDays() async {
    try {
      final r = await App.i.rpc('greedy_invoice_days');
      if (mounted && r is List) setState(() => _days = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('greedy_invoice', {'p_day': _day}) as Map);
      if (mounted) setState(() => _inv = r);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() {
        _loading = false;
      });
    }
  }

  String _dayLabel(String d) {
    final now = DateTime.now().toUtc().add(const Duration(hours: 6));
    final today = DateTime.utc(now.year, now.month, now.day);
    final x = DateTime.tryParse(d);
    if (x == null) return d;
    final diff = today.difference(DateTime.utc(x.year, x.month, x.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${x.day} ${m[x.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final inv = _inv;
    final rounds = ((inv?['rounds'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final sum = Map<String, dynamic>.from((inv?['summary'] as Map?) ?? const {});
    final groups = Map<String, dynamic>.from((inv?['groups'] as Map?) ?? const {});
    final shownDay = '${inv?['day'] ?? ''}';
    // day chips: today first, then the earlier days I played (newest first)
    final earlier = _days.where((d) => _dayLabel('${d['day']}') != 'Today').toList();
    final todayRow = _days.where((d) => _dayLabel('${d['day']}') == 'Today').firstOrNull;
    return Scaffold(
      backgroundColor: const Color(0xFF2A0508),
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A0A0F),
        title: const Text('My Greedy invoice'),
        actions: [IconButton(onPressed: () {
          _loadDays();
          _load();
        }, icon: const Icon(Icons.refresh))],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadDays();
          await _load();
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 24), children: [
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              _dayChip(null, 'Today', todayRow),
              for (final d in earlier) _dayChip('${d['day']}', _dayLabel('${d['day']}'), d),
            ]),
          ),
          const SizedBox(height: 10),
          _summaryCard(shownDay, sum),
          const SizedBox(height: 12),
          if (_loading && inv == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: _gold)))
          else if (_error != null)
            Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _red)))
          else if (rounds.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('No rounds played on this day.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
            )
          else
            for (final r in rounds) _roundCard(r, groups),
          const SizedBox(height: 8),
          const Text('Only you can see this invoice. Days change at 12 midnight (Bangladesh time).', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11.5)),
        ]),
      ),
    );
  }

  Widget _dayChip(String? key, String label, Map<String, dynamic>? d) {
    final selected = _day == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) {
          setState(() => _day = key);
          _load();
        },
        label: Text(d == null ? label : '$label · ${d['rounds']}'),
        selectedColor: _gold,
        backgroundColor: const Color(0xFF4A0A0F),
        labelStyle: TextStyle(color: selected ? const Color(0xFF3A1A00) : Colors.white, fontWeight: FontWeight.w800),
        side: const BorderSide(color: Color(0x66F7C948)),
        showCheckmark: false,
      ),
    );
  }

  Widget _summaryCard(String day, Map<String, dynamic> s) {
    final bet = (s['bet'] as num? ?? 0).toInt();
    final win = (s['win'] as num? ?? 0).toInt();
    final net = win - bet;
    Widget cell(String l, String v, Color c) => Expanded(
          child: Column(children: [
            Text(l, style: const TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 16))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7A1219), Color(0xFF3A0509)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _gold, width: 1.5),
      ),
      child: Column(children: [
        Row(children: [
          const Icon(Icons.receipt_long, color: _gold, size: 20),
          const SizedBox(width: 6),
          Text(day.isEmpty ? 'Daily summary' : 'Daily summary · ${_dayLabel(day)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          cell('ROUNDS', grouped((s['rounds'] as num? ?? 0)), Colors.white),
          cell('WON ROUNDS', grouped((s['wins'] as num? ?? 0)), Colors.white),
          cell('TOTAL BET', compact(bet), Colors.white),
          cell('TOTAL WIN', compact(win), _gold),
        ]),
        const Divider(color: Colors.white24, height: 20),
        Row(children: [
          const Text('Profit / loss', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(_signed(net), style: TextStyle(color: net >= 0 ? _green : _red, fontWeight: FontWeight.w900, fontSize: 18)),
        ]),
      ]),
    );
  }

  Widget _roundCard(Map<String, dynamic> r, Map<String, dynamic> groups) {
    final settled = r['settled'] == true;
    final result = '${r['result'] ?? ''}';
    final mult = (r['mult'] as num?) ?? 0;
    final group = '${r['group'] ?? ''}';
    final bets = Map<String, dynamic>.from((r['bets'] as Map?) ?? const {});
    final bet = (r['bet'] as num? ?? 0).toInt();
    final win = (r['win'] as num? ?? 0).toInt();
    final at = DateTime.fromMillisecondsSinceEpoch((r['at_ms'] as num? ?? 0).toInt(), isUtc: true).add(const Duration(hours: 6));
    final time = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    // per food: won (paid amount × multiplier) or lost (the amount)
    final lines = <(String, int, bool, int)>[];
    var lost = 0;
    final keys = bets.keys.toList()..sort((a, b) => (bets[b] as num).compareTo(bets[a] as num));
    for (final k in keys) {
      final amt = (bets[k] as num).toInt();
      num m = 0;
      if (settled && k == result) m = mult;
      if (settled && k == group) m = (groups[k] as num?) ?? 0;
      final pay = (amt * m).floor();
      if (settled && pay == 0) lost += amt;
      lines.add((k, amt, pay > 0, pay));
    }
    final net = win - bet;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3E0A0F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: !settled ? Colors.white24 : (net > 0 ? const Color(0x997CF5A0) : const Color(0x55FF9A8A))),
      ),
      child: Column(children: [
        // header: round number, time, result
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          decoration: const BoxDecoration(color: Color(0xFF5A0D14), borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
          child: Row(children: [
            Text('Round ${r['round_no']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: _gold)),
            const SizedBox(width: 8),
            Text(time, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
            const Spacer(),
            if (settled) ...[
              const Text('Result ', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
              art(_artOf(result), size: 26),
              const SizedBox(width: 4),
              Text('${greedyName(result)} x$mult', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ] else
              const Text('Waiting for result…', style: TextStyle(color: Colors.white60, fontSize: 12.5)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Column(children: [
            for (final (k, amt, won, pay) in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  art(_artOf(k), size: 26),
                  const SizedBox(width: 8),
                  Expanded(child: Text(greedyName(k), style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text(grouped(amt), style: const TextStyle(color: Colors.white70)),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 104,
                    child: Text(
                      !settled ? '—' : (won ? 'Won +${grouped(pay)}' : 'Lost -${grouped(amt)}'),
                      textAlign: TextAlign.right,
                      style: TextStyle(color: !settled ? Colors.white54 : (won ? _green : _red), fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                  ),
                ]),
              ),
          ]),
        ),
        const Divider(color: Colors.white12, height: 8),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Column(children: [
            _total('Total bet', grouped(bet), Colors.white),
            _total('Won', settled ? '+${grouped(win)}' : '—', _green),
            _total('Lost on other foods', settled ? '-${grouped(lost)}' : '—', _red),
            const SizedBox(height: 2),
            _total('Final result', settled ? _signed(net) : 'pending', !settled ? Colors.white60 : (net >= 0 ? _green : _red), bold: true),
          ]),
        ),
      ]),
    );
  }

  Widget _total(String l, String v, Color c, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(children: [
          Text(l, style: TextStyle(color: Colors.white70, fontWeight: bold ? FontWeight.w900 : FontWeight.w600, fontSize: bold ? 14 : 13)),
          const Spacer(),
          Text(v, style: TextStyle(color: c, fontWeight: bold ? FontWeight.w900 : FontWeight.w700, fontSize: bold ? 15 : 13)),
        ]),
      );
}
