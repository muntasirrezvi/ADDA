import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/entry_fx.dart' show entranceThumb;
import '../widgets/medals.dart';

/// Profile showcase like Yari: Vehicle, Frame and Crown someone owns right now, with star tiers.
class ShowcaseCard extends StatefulWidget {
  const ShowcaseCard({super.key, required this.userId});
  final String userId;
  @override
  State<ShowcaseCard> createState() => _ShowcaseCardState();
}

class _ShowcaseCardState extends State<ShowcaseCard> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    App.i.rpc('user_showcase', {'p_user': widget.userId}).then((v) {
      if (mounted && v is Map) setState(() => _d = Map<String, dynamic>.from(v));
    }).catchError((_) {});
  }

  int _stars(Map it) {
    final p = (it['price'] as num? ?? 0).toDouble() * ('${it['currency']}' == 'diamonds' ? 2 : 1);
    return p >= 8000000 ? 3 : p >= 3000000 ? 2 : 1;
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null || d.isEmpty) return const SizedBox.shrink();
    Widget section(String title, String kind) {
      final items = ((d[kind] as List?) ?? const []).whereType<Map>().toList();
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 10),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final it = items[i];
              final id = '${it['id']}';
              final art = kind == 'entrance' ? entranceThumb(id) : 'assets/store/$id.webp';
              final s = _stars(it);
              return Container(
                width: 82,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                    [const Color(0xFF3A2A5A), const Color(0xFF5A2A7A), const Color(0xFF7A4A12)][s - 1],
                    const Color(0xFF14101E),
                  ]),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: s == 3 ? C.gold : Colors.white24),
                ),
                child: Column(children: [
                  Expanded(child: Image.asset(art, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.card_giftcard, color: C.gold))),
                  Text('★' * s, style: const TextStyle(color: C.gold, fontSize: 11, height: 1.1)),
                  Text('${it['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white70)),
                ]),
              );
            },
          ),
        ),
      ]);
    }

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        section('Vehicle', 'entrance'),
        section('Frame', 'frame'),
        section('Crown', 'crown'),
      ]),
    );
  }
}

/// Medal wall: every medal earned (1–3 stars); "More" opens the full medal page.
class MedalWallCard extends StatefulWidget {
  const MedalWallCard({super.key, required this.userId});
  final String userId;
  @override
  State<MedalWallCard> createState() => _MedalWallCardState();
}

class _MedalWallCardState extends State<MedalWallCard> {
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    loadMedals(widget.userId).then((v) {
      if (mounted) setState(() => _d = v);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final got = ((d['medals'] as List?) ?? const []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).where((m) => (m['stars'] as num? ?? 0) > 0).toList();
    if (got.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Medal · ${got.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: widget.userId))),
            child: const Text('More ›', style: TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final m in got.take(8)) MedalView(medal: m, size: 64, level: (d['level'] as num? ?? 1).toInt()),
        ]),
      ]),
    );
  }
}
