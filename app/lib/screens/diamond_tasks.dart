import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'casino_fx.dart' show Sparkles;

/// Diamonds are the premium currency: a few hard tasks earn them, and they buy the premium store items.
class DiamondTasksScreen extends StatefulWidget {
  const DiamondTasksScreen({super.key});
  @override
  State<DiamondTasksScreen> createState() => _DiamondTasksScreenState();
}

class _DiamondTasksScreenState extends State<DiamondTasksScreen> {
  Map<String, dynamic>? _d;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('diamond_tasks') as Map);
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _claim(String task) async {
    setState(() => _busy = task);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('diamond_claim', {'p_task': task}) as Map);
      App.i.diamonds.value = (r['diamonds'] as num).toInt();
      if (mounted) toast(context, '+${grouped((r['earned'] as num).toInt())} diamonds 💎');
      await _load();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  static const _icons = {
    'reel_share': Icons.share,
    'reel_likes_100': Icons.favorite,
    'reel_likes_500': Icons.favorite,
    'reel_likes_1000': Icons.favorite,
    'reel_views_10k': Icons.visibility,
    'checkin_week': Icons.event_available,
    'gifts_week': Icons.card_giftcard,
    'invite_buyer': Icons.group_add,
    'room_week': Icons.meeting_room,
  };

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final tasks = List<Map<String, dynamic>>.from(d?['tasks'] as List? ?? const []);
    return Scaffold(
      appBar: AppBar(title: const Text('Earn diamonds')),
      body: d == null
          ? const Center(child: CircularProgressIndicator(color: C.gold))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 30), children: [
                Container(
                  height: 140,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(colors: [Color(0xFF1A4A7A), Color(0xFF3A1A6A), Color(0xFF12082A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    border: Border.all(color: const Color(0xFF8FD3FF)),
                  ),
                  child: Stack(children: [
                    const Positioned.fill(child: Sparkles(count: 26, color: Color(0xFFBFEAFF))),
                    Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.diamond, size: 40, color: Color(0xFF8FD3FF)),
                        ValueListenableBuilder<int>(
                          valueListenable: App.i.diamonds,
                          builder: (_, v, __) => Text(compact(v), style: serif(30, color: Colors.white)),
                        ),
                        Text('Earned from tasks so far: ${compact(d['earned'] as num)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Diamonds are our premium currency. They buy the premium frames and crowns, and they are not easy to get — complete these to earn some.',
                  style: TextStyle(color: C.mute, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                for (final t in tasks) _task(t),
              ]),
            ),
    );
  }

  Widget _task(Map<String, dynamic> t) {
    final open = (t['open'] as num? ?? 0).toInt();
    final goal = (t['goal'] as num?)?.toInt();
    final prog = (t['progress'] as num?)?.toInt();
    final auto = t['auto'] == true;
    final task = '${t['task']}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open > 0 ? const Color(0xFF8FD3FF) : C.line, width: open > 0 ? 1.6 : 1),
      ),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [const Color(0xFF8FD3FF).withValues(alpha: .3), const Color(0xFFB07CFF).withValues(alpha: .3)])),
          child: Icon(_icons[task] ?? Icons.star, color: const Color(0xFF8FD3FF)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${t['sub']}', style: const TextStyle(color: C.mute, fontSize: 12)),
            if (goal != null && prog != null && goal > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: (prog / goal).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: Colors.white10, valueColor: const AlwaysStoppedAnimation(Color(0xFF8FD3FF))),
              ),
              const SizedBox(height: 2),
              Text('${compact(prog)} / ${compact(goal)}', style: const TextStyle(color: C.mute, fontSize: 11)),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          CoinText('+${compact(t['amount'] as num)}', size: 13, diamond: true),
          const SizedBox(height: 6),
          if (auto)
            const Text('auto', style: TextStyle(color: C.mute, fontSize: 11))
          else
            SizedBox(
              height: 32,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: open > 0 ? const Color(0xFF8FD3FF) : Colors.white10,
                  foregroundColor: open > 0 ? Colors.black : Colors.white38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: open > 0 && _busy == null ? () => _claim(task) : null,
                child: _busy == task
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(open > 1 ? 'Claim ×$open' : 'Claim', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
              ),
            ),
        ]),
      ]),
    );
  }
}
