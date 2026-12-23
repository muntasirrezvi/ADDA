// Tasks & rewards, laid out as in the approved prototype: welcome gift, 7-day check-in,
// activity chests, three daily tasks and one free spin of the lucky wheel a day.
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../services/sfx.dart';
import '../theme.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'events_screen.dart';
import 'games_tab.dart';
import 'leaderboard_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  Map<String, dynamic>? _d, _ci, _chests, _wheel;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>?> _rpc(String name) async {
    try {
      return Map<String, dynamic>.from(await App.i.rpc(name) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final r = await Future.wait([_rpc('daily_tasks'), _rpc('checkin_status'), _rpc('points_chests'), _rpc('wheel_info')]);
    if (mounted) {
      setState(() {
        _d = r[0];
        _ci = r[1];
        _chests = r[2];
        _wheel = r[3];
      });
    }
  }

  Future<void> _claim(String key) async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('task_claim', {'p_task': key}) as Map);
      Sfx.play('coin', always: true);
      unawaited(App.i.refreshWallet());
      final got = (r['coins'] as num?) ?? 0;
      if (mounted) toast(context, got > 0 ? '+${grouped(got)} free coins' : 'Done. Free coin limit for today is reached');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    await _load();
  }

  Future<void> _checkin() async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('daily_checkin') as Map);
      if (r['ok'] != true) throw Exception(r['error'] ?? 'Come back tomorrow');
      Sfx.play('coin', always: true);
      unawaited(App.i.refreshWallet());
      if (mounted) toast(context, '+${grouped(r['reward'] as num)} coins');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _chest(int tier) async {
    try {
      await App.i.rpc('points_chest_open', {'p_tier': tier});
      Sfx.play('win', always: true);
      await App.i.reloadMe();
      if (mounted) toast(context, 'Chest opened: free frame for 1 day. Find it in your backpack.');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    await _load();
  }

  Widget _box({required Widget child}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: cssGradient(165, const [Color(0xE62A1747), Color(0xE6160D28), Color(0xE60F0A1C)], const [0, .55, 1]),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x55B27CFF)),
        ),
        child: child,
      );

  Widget _small(String label, VoidCallback? onTap, {bool gold = true}) => Tap(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 62, minHeight: 34),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            gradient: gold ? U.gg : null,
            borderRadius: BorderRadius.circular(14),
            border: gold ? null : Border.all(color: const Color(0x66E8C47C)),
          ),
          child: Text(label, style: jost(12, FontWeight.w800, gold ? U.dark : U.gold)),
        ),
      );

  Widget _bar(double v) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: v.clamp(0.0, 1.0), minHeight: 6, backgroundColor: const Color(0x1AFFFFFF), color: U.gold),
      );

  Widget _welcome(Map d) {
    final today = (d['free_today'] as num?) ?? 0;
    final cap = (d['free_cap'] as num?) ?? 6000;
    return _box(
      child: Column(children: [
        Row(children: [
          Image.asset('assets/ui/rw-chest.webp', width: 54, height: 54),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Welcome gift', style: jost(14, FontWeight.w800)),
              Text('50,000 free coins · new players get it once', style: jost(12, FontWeight.w400, U.mute)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Free coins today', style: jost(12))),
          Text('${grouped(today)} / ${grouped(cap)}', style: jost(12, FontWeight.w800, U.gold)),
        ]),
        const SizedBox(height: 6),
        _bar(cap == 0 ? 0 : today / cap),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: Text('Free coins work in games and small gifts.', style: jost(11, FontWeight.w400, U.mute))),
      ]),
    );
  }

  Widget _checkinBox(Map ci) {
    final days = [for (final e in (ci['days'] as List)) Map<String, dynamic>.from(e as Map)];
    final claimed = ci['claimed_today'] == true;
    final today = days.where((d) => d['day'] == ci['day']).firstOrNull;
    Widget day(Map d) {
      final got = d['state'] == 'claimed';
      final n = d['day'] as int;
      return Container(
        height: 92,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: d['state'] == 'today' ? const Color(0x33E8C47C) : const Color(0x0DFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: d['state'] == 'today' ? U.gold : const Color(0x1AFFFFFF)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Day $n', style: jost(10.5, FontWeight.w400, U.mute)),
          Image.asset('assets/ui/${got ? 'ld-ok' : 'ld-$n'}.webp', width: 40, height: 40),
          FittedBox(fit: BoxFit.scaleDown, child: Text(got ? '✓' : n == 7 ? '+ gift' : grouped(d['amount'] as num), style: jost(12, FontWeight.w800))),
        ]),
      );
    }

    return _box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('7-day check-in', style: jost(15, FontWeight.w800))),
          Text('FREE', style: jost(11, FontWeight.w800, const Color(0xFF7FF0CF))),
        ]),
        const SizedBox(height: 2),
        Text('Come back every day. Day 7 gives a free gift.', style: jost(11.5, FontWeight.w400, U.mute)),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (_, c) {
          final w = (c.maxWidth - 18) / 4;
          return Wrap(spacing: 6, runSpacing: 6, children: [for (final d in days) SizedBox(width: d['day'] == 7 ? w * 2 + 6 : w, child: day(d))]);
        }),
        const SizedBox(height: 12),
        Tap(
          onTap: claimed || _busy || today == null ? null : _checkin,
          child: Opacity(
            opacity: claimed ? .55 : 1,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(16)),
              child: Text(claimed || today == null ? 'Come back tomorrow' : "Claim today's ${grouped(today['amount'] as num)} coins", style: jost(14, FontWeight.w800, U.dark)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _chestBox(Map c) {
    final today = (c['today'] as num).toInt();
    final chests = [for (final e in (c['chests'] as List)) Map<String, dynamic>.from(e as Map)];
    return _box(
      child: Column(children: [
        Row(children: [
          Expanded(child: Text('Activity points', style: jost(14, FontWeight.w800))),
          Text('$today / 100', style: jost(12, FontWeight.w800, U.gold)),
        ]),
        const SizedBox(height: 8),
        _bar(today / 100),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final ch in chests)
            Tap(
              onTap: ch['claimed'] == true
                  ? null
                  : today >= (ch['need'] as num)
                      ? () => _chest((ch['tier'] as num).toInt())
                      : () => toast(context, 'Earn ${ch['need']} points today to open this chest'),
              child: Opacity(
                opacity: ch['claimed'] == true ? .4 : today >= (ch['need'] as num) ? 1 : .65,
                child: Column(children: [
                  Image.asset('assets/ui/${(ch['need'] as num) >= 100 ? 'rw-chest' : 'rw-gift'}.webp', width: 40, height: 40),
                  Text(ch['claimed'] == true ? '✓' : '${ch['need']}', style: jost(11, FontWeight.w800)),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _task(Map t) {
    final key = '${t['key']}';
    final need = (t['need'] as num?) ?? 1;
    final have = (t['progress'] as num?) ?? 0;
    final claimed = t['claimed'] == true;
    final done = have >= need;
    void go() {
      final page = switch (key) {
        'games' => GamesTab(openRooms: () => Navigator.popUntil(context, (r) => r.isFirst)),
        'follow' => const LeaderboardScreen(),
        _ => null,
      };
      if (page == null) {
        Navigator.popUntil(context, (r) => r.isFirst);
      } else {
        Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(backgroundColor: U.bg, body: SafeArea(child: page)))).then((_) => _load());
      }
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Image.asset('assets/ui/${key == 'mic' ? 'rw-mic' : key == 'games' ? 'rw-pad' : 'rw-follow'}.webp', width: 44, height: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['title']}', style: jost(13, FontWeight.w700)),
            Text('+${grouped((t['coins'] as num?) ?? 0)} free coins', style: jost(11, FontWeight.w400, U.mute)),
            const SizedBox(height: 6),
            _bar(need == 0 ? 0 : have / need),
          ]),
        ),
        const SizedBox(width: 10),
        claimed ? Text('Done', style: jost(12, FontWeight.w800, U.mute)) : done ? _small('Claim', () => _claim(key)) : _small('Go', go, gold: false),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final tasks = List<Map>.from(d?['tasks'] as List? ?? const []);
    final free = _wheel?['free'] == true;
    return PageShell(title: 'Tasks & rewards', children: [
      if (d == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: U.gold)))
      else ...[
        _welcome(d),
        if (_ci != null) _checkinBox(_ci!),
        if (_chests != null) _chestBox(_chests!),
        const PageLabel('Daily tasks'),
        Group([for (final t in tasks) _task(t)]),
        const PageLabel('Lucky wheel'),
        _box(
          child: Row(children: [
            const Icon(Icons.casino, color: U.gold, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(free ? '1 free spin today' : 'Next free spin tomorrow', style: jost(13, FontWeight.w800)),
                Text('Win free coins or a free frame.', style: jost(11, FontWeight.w400, U.mute)),
              ]),
            ),
            _small('Spin', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WheelScreen())).then((_) => _load())),
          ]),
        ),
      ],
    ]);
  }
}
