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
    final p = (it['price'] as num? ?? 0).toDouble() * ('${it['currency']}' == 'diamonds' ? 0.4 : 1);
    return p >= 1600000 ? 3 : p >= 600000 ? 2 : 1;
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null || d.isEmpty) return const SizedBox.shrink();
    List<Map> items(String kind) => ((d[kind] as List?) ?? const []).whereType<Map>().toList();
    Widget tile(Map it, String kind) {
      final id = '${it['id']}';
      return StageCard(
        label: '${it['name'] ?? ''}',
        stars: _stars(it),
        child: Image.asset(kind == 'entrance' ? entranceThumb(id) : 'assets/store/$id.webp', fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.card_giftcard, color: C.gold)),
      );
    }

    Widget section(String title, String kind) {
      final list = items(kind);
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        Row(children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const Spacer(),
          if (list.length > 4)
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StageGridScreen(title: title, tiles: [for (final it in list) tile(it, kind)]))),
              child: const Text('See all ›', style: TextStyle(color: C.mute)),
            ),
        ]),
        const SizedBox(height: 10),
        StageGrid(tiles: [for (final it in list.take(8)) tile(it, kind)]),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      section('Entrance', 'entrance'),
      section('Frames', 'frame'),
      section('Crowns', 'crown'),
    ]);
  }
}

/// Yari-style item card: gold laurel border, a gem on top, a curtained stage with a pedestal, and the
/// name on a plate at the bottom.
class StageCard extends StatelessWidget {
  const StageCard({super.key, required this.child, required this.label, this.stars = 0, this.onTap, this.blue = false});
  final Widget child;
  final String label;
  final int stars;
  final VoidCallback? onTap;
  final bool blue;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: .82,
          child: LayoutBuilder(builder: (_, box) {
            final w = box.maxWidth;
            return Stack(clipBehavior: Clip.none, children: [
              // gold frame
              Positioned.fill(
                top: w * .06,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(w * .14),
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF0B0), Color(0xFFE0A030), Color(0xFF8A5A10), Color(0xFFE0A030)]),
                  ),
                  padding: EdgeInsets.all(w * .035),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(w * .11),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: blue ? const [Color(0xFF0E6A7A), Color(0xFF0A2A4A), Color(0xFF14204A)] : const [Color(0xFF4A2A8A), Color(0xFF2A1A5A), Color(0xFF1A1440)],
                      ),
                    ),
                    child: Stack(children: [
                      // curtain folds
                      Positioned.fill(
                        child: CustomPaint(painter: _Curtain(blue ? const Color(0x2266E0FF) : const Color(0x22B08AFF))),
                      ),
                      // pedestal
                      Positioned(
                        left: w * .14,
                        right: w * .14,
                        bottom: w * .22,
                        child: Container(
                          height: w * .1,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.all(Radius.elliptical(w, w * .1)),
                            gradient: const LinearGradient(colors: [Color(0xFF8A5A10), Color(0xFFFFE08A), Color(0xFF8A5A10)]),
                          ),
                        ),
                      ),
                      Positioned(left: w * .1, right: w * .1, top: w * .12, bottom: w * .28, child: child),
                      // name plate
                      Positioned(
                        left: w * .04,
                        right: w * .04,
                        bottom: w * .03,
                        child: Container(
                          height: w * .2,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(w * .08),
                            color: const Color(0xFF14204A),
                            border: Border.all(color: const Color(0xFFE0A030), width: 1),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: w * .11, color: Colors.white)),
                          ),
                        ),
                      ),
                      if (stars > 0)
                        Positioned(
                          top: w * .02,
                          right: w * .06,
                          child: Text('★' * stars, style: TextStyle(color: C.gold, fontSize: w * .1)),
                        ),
                    ]),
                  ),
                ),
              ),
              // gem on top
              Positioned(
                top: 0,
                left: w * .41,
                child: Transform.rotate(
                  angle: .785,
                  child: Container(
                    width: w * .16,
                    height: w * .16,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF8AD0FF), Color(0xFF1A4AD0)]),
                      border: Border.all(color: const Color(0xFFFFD36B), width: 2),
                    ),
                  ),
                ),
              ),
            ]);
          }),
        ),
      );
}

class _Curtain extends CustomPainter {
  _Curtain(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = c;
    for (var i = 0; i < 6; i++) {
      final x = s.width * (i + .5) / 6;
      canvas.drawRect(Rect.fromLTWH(x - s.width * .03, 0, s.width * .06, s.height * .7), p);
    }
  }

  @override
  bool shouldRepaint(_Curtain old) => false;
}

/// 4 cards in a row.
class StageGrid extends StatelessWidget {
  const StageGrid({super.key, required this.tiles});
  final List<Widget> tiles;
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 8,
        childAspectRatio: .82,
        children: tiles,
      );
}

class StageGridScreen extends StatelessWidget {
  const StageGridScreen({super.key, required this.title, required this.tiles});
  final String title;
  final List<Widget> tiles;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(padding: const EdgeInsets.all(14), children: [StageGrid(tiles: tiles)]),
      );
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
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Medals · ${got.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: widget.userId))),
            child: const Text('See all ›', style: TextStyle(color: C.mute)),
          ),
        ]),
        const SizedBox(height: 10),
        StageGrid(tiles: [
          for (final m in got.take(8))
            StageCard(
              blue: true,
              label: '${m['name'] ?? ''}',
              stars: (m['stars'] as num? ?? 0).toInt(),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MedalsScreen(userId: widget.userId))),
              child: FittedBox(child: MedalView(medal: m, size: 64, label: false, level: (d['level'] as num? ?? 1).toInt())),
            ),
        ]),
      ]),
    );
  }
}
