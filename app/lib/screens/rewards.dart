import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/checkin_view.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show Sfx;

/// Opens the 7-day reward calendar. With [onlyIfReady] it opens only when today's reward
/// has not been collected yet (used once when the app starts).
Future<void> showDailyRewards(BuildContext context, {bool onlyIfReady = false}) async {
  Map<String, dynamic> st;
  try {
    st = Map<String, dynamic>.from(await App.i.rpc('checkin_status') as Map);
  } catch (e) {
    if (!onlyIfReady && context.mounted) toast(context, errText(e), bad: true);
    return;
  }
  if (onlyIfReady && st['claimed_today'] == true) return;
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _CheckinPage(initial: st)));
}

class _CheckinPage extends StatefulWidget {
  const _CheckinPage({required this.initial});
  final Map<String, dynamic> initial;
  @override
  State<_CheckinPage> createState() => _CheckinPageState();
}

class _CheckinPageState extends State<_CheckinPage> {
  late Map<String, dynamic> _st = widget.initial;
  bool _busy = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _st['claimed_today'] == true) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _collect() async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('daily_checkin') as Map);
      if (r['ok'] != true) throw Exception(r['error'] ?? 'Come back tomorrow');
      Sfx.play('coin');
      Future.delayed(const Duration(milliseconds: 250), () => Sfx.play('win'));
      if (mounted) toast(context, '+${grouped(r['reward'] as num)} coins');
      unawaited(App.i.refreshWallet());
      _st = Map<String, dynamic>.from(await App.i.rpc('checkin_status') as Map);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  String _countdown() {
    final next = DateTime.tryParse('${_st['next_at']}')?.toLocal();
    if (next == null) return 'tomorrow';
    final d = next.difference(DateTime.now());
    if (d.isNegative) return 'now';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) => CheckinView(
        days: [for (final d in _st['days'] as List) CheckinDay(((d as Map)['day'] as num).toInt(), d['amount'] as num, '${d['state']}')],
        claimed: _st['claimed_today'] == true,
        busy: _busy,
        waitText: _countdown(),
        onClaim: _collect,
      );
}
