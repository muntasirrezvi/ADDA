// Host center, as in the approved prototype: level, this week and last week, the weekly goal,
// host salary (coming soon), earnings and rules.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'create_room.dart';
import 'games_kit.dart' show Sfx;
import 'help_screen.dart';
import 'host_salary.dart';
import 'withdraw_screen.dart';

class HostCenterScreen extends StatefulWidget {
  const HostCenterScreen({super.key});
  @override
  State<HostCenterScreen> createState() => _HostCenterScreenState();
}

class _HostCenterScreenState extends State<HostCenterScreen> {
  Map<String, dynamic>? _d;
  String? _err;
  bool _last = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('host_center') as Map);
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    }
  }

  Future<void> _claim() async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('host_goal_claim', {'p_last': _last}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      Sfx.play('win');
      await App.i.reloadMe();
      if (mounted) toast(context, '+${compact(r['got'] as num)} coins and a gold wing frame for 7 days');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) => _load());

  Widget _box(Widget child, {List<Color> colors = const [Color(0xE62A1747), Color(0xE60F0A1C)]}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: cssGradient(135, colors),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0x55E8C47C)),
        ),
        child: child,
      );

  Widget _stat(String art, String value, String label) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x1AFFFFFF))),
          child: Column(children: [
            Image.asset('assets/ui/$art.webp', width: 30, height: 30),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: jost(15, FontWeight.w800))),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: jost(10, FontWeight.w400, U.mute))),
          ]),
        ),
      );

  Widget _goal(String label, num have, num need, String text, Color color) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(label, style: jost(12, FontWeight.w800))),
            Text(have >= need ? '$text ✓' : text, style: jost(12)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: need <= 0 ? 1.0 : (have / need).clamp(0, 1).toDouble(), minHeight: 8, backgroundColor: const Color(0x1AFFFFFF), color: color),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return PageShell(title: 'Host center', children: [
        Padding(
          padding: const EdgeInsets.all(40),
          child: Center(child: _err != null ? Text(_err!, style: jost(13, FontWeight.w400, U.mute)) : const CircularProgressIndicator(color: U.gold)),
        ),
      ]);
    }
    final official = d['host'] == 'active';
    final w = Map<String, dynamic>.from(d[_last ? 'last_week' : 'this_week'] as Map);
    final mins = (w['mic_minutes'] as num).toInt();
    final gifts = (w['gifts'] as num).toInt();
    final micNeed = (d['mic_need'] as num).toInt();
    final giftNeed = (d['gift_need'] as num).toInt();
    final done = mins >= micNeed && gifts >= giftNeed;
    final claimed = d[_last ? 'claimed_last' : 'claimed'] == true;
    final level = (d['level'] as num?)?.toInt() ?? 0;
    return PageShell(
      title: 'Host center',
      bottom: Tap(
        onTap: () => openCreateRoom(context),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(18)),
          child: Text('Go live now', style: jost(14, FontWeight.w800, U.dark)),
        ),
      ),
      children: [
        _box(
          Row(children: [
            Image.asset('assets/ui/x-medal.webp', width: 84, height: 84),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(official ? 'OFFICIAL HOST' : d['host'] == 'pending' ? 'APPLICATION WAITING' : 'NOT A HOST YET', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
                FittedBox(fit: BoxFit.scaleDown, child: Text(level > 0 ? 'Host · Lv $level' : 'Host', style: cinzel(22, U.ink, 1.2))),
                if (d['family'] != null) Text('Family: ${d['family']}', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
              ]),
            ),
          ]),
          colors: const [Color(0xE63A2410), Color(0xE6140D1A)],
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final t in const [(false, 'This week'), (true, 'Last week')])
            Expanded(
              child: Tap(
                onTap: () => setState(() => _last = t.$1),
                child: Container(
                  height: 38,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: _last == t.$1 ? U.gg : null, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x55E8C47C))),
                  child: Text(t.$2, style: jost(13, FontWeight.w800, _last == t.$1 ? U.dark : U.ink)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          _stat('rw-mic', '${mins ~/ 60}h', 'Mic time'),
          _stat('x-giftbox', compact(gifts), 'Gift coins'),
          _stat('x-handshake', '+${w['fans']}', 'New fans'),
          _stat('x-checkin', '${w['days']} / 7', 'Live days'),
        ]),
        const PageLabel('Weekly goal · resets Monday'),
        _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Hit both to win a bonus', style: jost(14, FontWeight.w800)),
          Text('Gold wing frame 7 days + ${compact(d['goal_coins'] as num)} coins', style: jost(11.5, FontWeight.w400, U.mute)),
          _goal('Mic time', mins, micNeed, '${mins ~/ 60}h / ${micNeed ~/ 60}h', const Color(0xFF7FD3FF)),
          _goal('Gifts received', gifts, giftNeed, '${compact(gifts)} / ${compact(giftNeed)} coins', const Color(0xFFFFD166)),
          if (done && official) ...[
            const SizedBox(height: 12),
            Tap(
              onTap: claimed || _busy ? null : _claim,
              child: Container(
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: claimed ? null : U.gg, color: claimed ? const Color(0x14FFFFFF) : null, borderRadius: BorderRadius.circular(14)),
                child: Text(claimed ? 'Collected' : 'Collect the bonus', style: jost(13, FontWeight.w800, claimed ? U.mute : U.dark)),
              ),
            ),
          ],
        ])),
        const SizedBox(height: 12),
        Group([
          SettingRow(
            icon: 'key',
            title: 'Host salary',
            sub: d['salary_on'] == true ? 'Weekly coins for gifts and mic time' : 'Coming soon · we\'ll tell you when it opens',
            trailing: d['salary_on'] == true ? null : Text('OFF', style: jost(11, FontWeight.w800, U.mute)),
            onTap: d['salary_on'] == true ? () => _go(const HostSalaryScreen()) : null,
          ),
          SettingRow(icon: 'wallet', title: 'My earnings', sub: 'Gift income in taka', onTap: () => _go(const EarningsScreen())),
          SettingRow(icon: 'receipt', title: 'Host rules', sub: 'What counts as mic time and gifts', onTap: () => _go(const HelpScreen())),
        ]),
      ],
    );
  }
}
