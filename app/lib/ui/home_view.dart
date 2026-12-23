// The Home screen of the approved design. It only draws: all data comes in from the caller, so the
// screenshot test can render exactly what the app shows.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

/// Draws a person's face in a circle of the given size.
typedef Face = Widget Function(double size);

class Slide {
  const Slide({required this.tag, required this.title, required this.button, required this.colors, required this.shadow, this.art, this.image, this.onTap});
  final String tag, title, button;
  final List<Color> colors;
  final Color shadow;
  final String? art;
  final ImageProvider? image;
  final VoidCallback? onTap;
}

class Quick {
  const Quick(this.image, this.label, this.onTap);
  final String image, label;
  final VoidCallback? onTap;
}

class Star {
  const Star(this.name, this.score, this.face, [this.onTap]);
  final String name, score;
  final Face face;
  final VoidCallback? onTap;
}

class LiveFace {
  const LiveFace(this.name, this.face, this.onTap);
  final String name;
  final Face face;
  final VoidCallback? onTap;
}

class RoomTile {
  const RoomTile({required this.id, required this.name, required this.owner, required this.language, required this.count, required this.face, this.tag, this.locked = false, this.cover, this.others = const [], this.onTap});
  final int id;
  final String name, owner, language, count;
  final String? tag;
  final bool locked;
  final ImageProvider? cover;
  final Face face;
  final List<Face> others;
  final VoidCallback? onTap;
}

class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.coins,
    required this.unread,
    required this.slides,
    required this.quick,
    required this.stars,
    required this.live,
    required this.tabs,
    required this.tab,
    required this.onTab,
    required this.rooms,
    required this.emptyText,
    this.extra = const [],
    this.onWallet,
    this.onSearch,
    this.onBell,
    this.onRanking,
    this.onGoLive,
    this.onSeeAll,
    this.onRefresh,
  });

  final String coins, emptyText;
  final bool unread;
  final List<Slide> slides;
  final List<Quick> quick;
  final List<Star> stars;
  final List<LiveFace> live;
  final List<String> tabs;
  final int tab;
  final ValueChanged<int> onTab;
  /// null while loading
  final List<RoomTile>? rooms;
  /// app sections that sit under the quick actions (lucky bags, upcoming events)
  final List<Widget> extra;
  final VoidCallback? onWallet, onSearch, onBell, onRanking, onGoLive, onSeeAll;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = rooms;
    Widget pad(Widget w, [double top = 0]) => SliverPadding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), sliver: SliverToBoxAdapter(child: w));
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        pad(_header(), 14),
        if (slides.isNotEmpty) SliverPadding(padding: const EdgeInsets.only(top: 14), sliver: SliverToBoxAdapter(child: _Carousel(slides))),
        pad(_quickRow(), 16),
        for (final w in extra) SliverToBoxAdapter(child: w),
        if (stars.isNotEmpty) pad(_Podium(stars, onRanking), 18),
        pad(_section('Live now', 'See all ›', onSeeAll), 22),
        SliverPadding(padding: const EdgeInsets.only(top: 12), sliver: SliverToBoxAdapter(child: _stories())),
        SliverPadding(padding: const EdgeInsets.only(top: 18), sliver: SliverToBoxAdapter(child: _tabRow())),
        if (list == null)
          const SliverPadding(padding: EdgeInsets.all(40), sliver: SliverToBoxAdapter(child: Center(child: CircularProgressIndicator(color: U.gold))))
        else if (list.isEmpty)
          SliverPadding(padding: const EdgeInsets.all(40), sliver: SliverToBoxAdapter(child: Text(emptyText, textAlign: TextAlign.center, style: jost(14, FontWeight.w500, U.mute))))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisExtent: 238, mainAxisSpacing: 14, crossAxisSpacing: 14),
              delegate: SliverChildBuilderDelegate((_, i) => _RoomCard(list[i]), childCount: list.length),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
    return Stack(children: [
      const Positioned.fill(child: ColoredBox(color: U.bg)),
      const Positioned.fill(child: Image(image: AssetImage('assets/ui/bg.webp'), fit: BoxFit.cover, alignment: Alignment.topCenter)),
      const Positioned.fill(child: IgnorePointer(child: _Drift())),
      SafeArea(
        bottom: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: U.maxWidth),
              child: onRefresh == null ? scroll : RefreshIndicator(color: U.gold, onRefresh: onRefresh!, child: scroll),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _header() => SizedBox(
        height: 40,
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF4D1), U.gold, Color(0xFF9C6A24)]).createShader(r),
                  child: Text('Adda', style: cinzel(36, Colors.white, 1)),
                ),
              ),
            ),
          ),
          Tap(
            onTap: onWallet,
            child: Container(
              height: 37,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: cssGradient(160, const [Color(0xD8392D4D), Color(0xB81B0F30)], const [0, .6]),
                border: Border.all(color: const Color(0x30FFFFFF)),
              ),
              child: Row(children: [
                const _Coin(18),
                const SizedBox(width: 8),
                Text(coins, style: jost(13, FontWeight.w600)),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          _round('assets/ui/i-search.webp', onSearch, 'Search'),
          const SizedBox(width: 10),
          _round('assets/ui/i-bell.webp', onBell, 'Notifications', dot: unread),
        ]),
      );

  Widget _round(String icon, VoidCallback? onTap, String label, {bool dot = false}) => Semantics(
        label: label,
        child: Tap(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(center: Alignment(-.3, -.5), radius: .7, colors: [Color(0x40FFFFFF), Color(0x10FFFFFF)]),
              border: Border.all(color: const Color(0x30FFFFFF)),
              boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3))],
            ),
            child: Stack(alignment: Alignment.center, children: [
              Image.asset(icon, width: 22, height: 22),
              if (dot)
                const Positioned(
                  right: 9,
                  top: 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: U.ruby, shape: BoxShape.circle, boxShadow: [BoxShadow(color: U.ruby, blurRadius: 6)]),
                    child: SizedBox(width: 8, height: 8),
                  ),
                ),
            ]),
          ),
        ),
      );

  Widget _quickRow() => SizedBox(
        height: 74,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < quick.length; i++)
            Expanded(
              child: Tap(
                onTap: quick[i].onTap,
                child: Column(children: [
                  SizedBox(
                    height: 52,
                    child: Loop(
                      seconds: 1.5,
                      reverse: true,
                      builder: (_, t, child) => Transform.translate(offset: Offset(0, -4 * Curves.easeInOut.transform(i.isOdd ? 1 - t : t)), child: child),
                      child: OverflowBox(maxHeight: 56, maxWidth: 56, child: Image.asset(quick[i].image, width: 56, height: 56)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(quick[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w600, U.mute)),
                ]),
              ),
            ),
        ]),
      );

  Widget _section(String title, String link, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(title, style: jost(17, FontWeight.w800)),
          Tap(onTap: onTap, child: Text(link, style: jost(12, FontWeight.w700, U.gold))),
        ]),
      );

  Widget _stories() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(children: [
          _story(
            'Go live',
            Container(width: 54, height: 54, alignment: Alignment.center, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg), child: Text('+', style: jost(28, FontWeight.w400, U.dark, 1))),
            false,
            onGoLive,
          ),
          for (final l in live) ...[const SizedBox(width: 14), _story(l.name, l.face(54), true, l.onTap)],
        ]),
      );

  Widget _story(String name, Widget face, bool isLive, VoidCallback? onTap) => Tap(
        onTap: onTap,
        child: SizedBox(
          width: 66,
          child: Column(children: [
            SizedBox(
              width: 66,
              height: 66,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Positioned.fill(child: Loop(seconds: 3, builder: (_, t, __) => CustomPaint(painter: _Ring(t)))),
                face,
                if (isLive)
                  Positioned(
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: U.ruby, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x99FF4F7B), blurRadius: 8)]),
                      child: Text('LIVE', style: jost(9, FontWeight.w800, Colors.white, 1.4)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, U.mute)),
          ]),
        ),
      );

  Widget _tabRow() => SizedBox(
        height: 37,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: tabs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Tap(
            onTap: () => onTab(i),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: i == tab ? U.gg : null,
                boxShadow: i == tab ? const [BoxShadow(color: U.gold, offset: Offset(0, 6), blurRadius: 18, spreadRadius: -6)] : null,
              ),
              child: Text(tabs[i], style: jost(13, FontWeight.w700, i == tab ? U.dark : U.mute)),
            ),
          ),
        ),
      );
}

class _Coin extends StatelessWidget {
  const _Coin(this.size);
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(center: Alignment(-.3, -.4), radius: .75, colors: [Color(0xFFFFF7D8), Color(0xFFF0C766), Color(0xFF9C6A1D)], stops: [0, .45, 1]),
          border: Border.all(color: const Color(0x33FFFFFF), width: 2),
          boxShadow: const [BoxShadow(color: Color(0x88E8C47C), blurRadius: 8)],
        ),
      );
}

/// The turning rainbow ring round a live host.
class _Ring extends CustomPainter {
  _Ring(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = SweepGradient(
        colors: const [U.ruby, U.gold, Color(0xFF7C4DFF), Color(0xFF2EE6C5), U.ruby],
        transform: GradientRotation(t * 2 * math.pi - math.pi / 2),
      ).createShader(Offset.zero & size);
    canvas.drawCircle(c, size.width / 2 - 1.5, p);
  }

  @override
  bool shouldRepaint(_Ring old) => old.t != t;
}

class _Carousel extends StatefulWidget {
  const _Carousel(this.slides);
  final List<Slide> slides;
  @override
  State<_Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<_Carousel> {
  PageController? _pc;
  double _fraction = 0;
  Timer? _timer;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      final pc = _pc;
      if (pc == null || !pc.hasClients || widget.slides.length < 2) return;
      pc.animateToPage((_i + 1) % widget.slides.length, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        LayoutBuilder(builder: (_, box) {
          // the slide is the screen less 16 px each side, with 12 px between slides
          final f = (box.maxWidth - 20) / box.maxWidth;
          if (_pc == null || (f - _fraction).abs() > .001) {
            _pc?.dispose();
            _fraction = f;
            _pc = PageController(viewportFraction: f, initialPage: math.min(_i, widget.slides.length - 1));
          }
          return SizedBox(
            height: 182,
            child: PageView.builder(
              controller: _pc,
              clipBehavior: Clip.none,
              itemCount: widget.slides.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: _slide(widget.slides[i])),
            ),
          );
        }),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.slides.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: i == _i ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(color: i == _i ? U.gold : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      ]);

  Widget _slide(Slide s) => Tap(
        onTap: s.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: s.shadow, offset: const Offset(0, 26), blurRadius: 50, spreadRadius: -22)]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: LayoutBuilder(builder: (_, box) {
              // the picture gets smaller on narrow phones and the words keep to their own 58%
              final narrow = box.maxWidth < 330;
              final textWidth = s.art == null ? box.maxWidth - 40 : box.maxWidth * .582;
              return Stack(children: [
              Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: cssGradient(125, s.colors, const [0, .5, 1])))),
              if (s.image != null) Positioned.fill(child: Image(image: s.image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())),
              const Positioned.fill(child: CustomPaint(painter: _Sheen())),
              if (s.art != null)
                Positioned(
                  right: 4,
                  top: 8,
                  width: narrow ? 96 : 130,
                  height: 160,
                  child: Loop(
                    seconds: 3.5,
                    reverse: true,
                    builder: (_, t, child) => Transform.translate(offset: Offset(0, -8 * Curves.easeInOut.transform(t)), child: child),
                    child: Image.asset(s.art!, fit: BoxFit.contain),
                  ),
                ),
              Positioned(
                left: 20,
                top: 20,
                bottom: 10,
                width: textWidth,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 208,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(s.tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w800, const Color(0xFFFFE8B0))),
                      const SizedBox(height: 6),
                      Text(s.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: cinzel(24, U.ink, 1.08)),
                      const SizedBox(height: 7),
                      Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999), boxShadow: U.gbtnShadow),
                        child: Center(widthFactor: 1, child: Text(s.button, style: jost(13, FontWeight.w800, const Color(0xFF2B1803)))),
                      ),
                    ]),
                  ),
                ),
              ),
            ]);
            }),
          ),
        ),
      );
}

/// Soft light spot and thin slanted stripes over a banner.
class _Sheen extends CustomPainter {
  const _Sheen();
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * .82, size.height * .28);
    canvas.drawRect(Offset.zero & size, Paint()..shader = const RadialGradient(colors: [Color(0x55FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCircle(center: c, radius: size.width * .34)));
    final p = Paint()
      ..color = const Color(0x0AFFFFFF)
      ..strokeWidth = 2;
    const step = 19.9, slope = .466; // 115deg stripes
    for (var x = 0.0; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x - size.height * slope, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_Sheen old) => false;
}

class _Podium extends StatelessWidget {
  const _Podium(this.stars, this.onRanking);
  final List<Star> stars; // first, second, third
  final VoidCallback? onRanking;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x77E8C47C), width: 1.5)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: cssGradient(170, const [Color(0xFF2A1258), Color(0xFF120824)], const [0, .75]),
          boxShadow: const [
            BoxShadow(color: Color(0xFF7C4DFF), offset: Offset(0, 26), blurRadius: 44, spreadRadius: -24),
            BoxShadow(color: Color(0x99E8C47C), blurRadius: 26, spreadRadius: -10),
          ],
        ),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Weekly stars', style: jost(15.5, FontWeight.w800)),
            Tap(onTap: onRanking, child: Text('Full ranking ›', style: jost(12.5, FontWeight.w700, U.gold))),
          ]),
          AspectRatio(aspectRatio: 1000 / 700, child: LayoutBuilder(builder: (_, box) => _stage(box.maxWidth, box.maxHeight))),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Row(children: [
              for (final k in const [1, 0, 2]) ...[
                if (k != 1) const SizedBox(width: 8),
                Expanded(child: k < stars.length ? _name(k) : const SizedBox()),
              ],
            ]),
          ),
        ]),
      );

  Widget _stage(double w, double h) {
    // left, top, width of each medal as shares of the stage (same numbers as the prototype)
    const spots = [(.5, -.014, .34), (.174, .165, .275), (.824, .238, .275)];
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: -w * .15, top: -h * .24, width: w * 1.3, height: w * 1.3, child: const CustomPaint(painter: _Rays())),
      Positioned(left: 0, right: 0, bottom: 0, child: Image.asset('assets/ui/rk-podium.webp', fit: BoxFit.fitWidth)),
      for (var i = 0; i < math.min(3, stars.length); i++)
        Positioned(
          left: w * (spots[i].$1 - spots[i].$3 / 2),
          top: h * spots[i].$2,
          width: w * spots[i].$3,
          height: w * spots[i].$3,
          child: Loop(
            seconds: 2,
            reverse: true,
            builder: (_, t, child) => Transform.translate(offset: Offset(0, -4 * Curves.easeInOut.transform((t + i * .35) % 1)), child: child),
            child: Tap(
              onTap: stars[i].onTap,
              child: Stack(alignment: Alignment.center, children: [
                stars[i].face(w * spots[i].$3 * .58),
                Positioned.fill(child: IgnorePointer(child: Image.asset('assets/ui/rk-f${i + 1}.webp'))),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _name(int k) {
    const borders = [Color(0xCCFFD98A), Color(0x66CFD6E6), Color(0x80CD8C64)];
    return Container(
      height: 53,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borders[k]),
        gradient: k == 0 ? cssGradient(160, const [Color(0xCC5A3D0A), Color(0xCC1D1030)]) : null,
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(stars[k].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700, Colors.white, 1.4)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Image.asset('assets/ui/diamond.webp', width: 16, height: 16),
          const SizedBox(width: 3),
          Flexible(child: Text(stars[k].score, maxLines: 1, style: jost(12, FontWeight.w800, const Color(0xFFFFE3A0), 1.4))),
        ]),
      ]),
    );
  }
}

/// Faint sun rays behind the winner.
class _Rays extends CustomPainter {
  const _Rays();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final p = Paint()..shader = const RadialGradient(colors: [Color(0x26FFD98A), Color(0x26FFD98A), Color(0x00FFD98A)], stops: [0, .1, .58]).createShader(rect);
    for (var a = 0; a < 360; a += 20) {
      canvas.drawArc(rect, (a - 90) * math.pi / 180, 7 * math.pi / 180, true, p);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => false;
}

class _RoomCard extends StatelessWidget {
  const _RoomCard(this.r);
  final RoomTile r;

  static const _covers = [
    [Color(0xFF5B3A8C), Color(0xFFC9506C), Color(0xFFE8B26A)],
    [Color(0xFF0E3B43), Color(0xFF1F9D7F), Color(0xFFE8C47C)],
    [Color(0xFF1B2A4A), Color(0xFF3D5A99), Color(0xFF7FD3FF)],
    [Color(0xFF3A1020), Color(0xFF8B3A6B), Color(0xFFF0A6B6)],
    [Color(0xFF4A1942), Color(0xFFD6456B), Color(0xFFFFB36B)],
    [Color(0xFF0D3B4F), Color(0xFF14808A), Color(0xFF7BF1D0)],
  ];

  Widget _tag(Widget child, {Color color = const Color(0x66000000)}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
        child: child,
      );

  @override
  Widget build(BuildContext context) => Tap(
        onTap: r.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 20), blurRadius: 40, spreadRadius: -18)]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: LayoutBuilder(builder: (_, box) {
              final w = box.maxWidth, h = box.maxHeight;
              return Stack(children: [
                Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: cssGradient(150, _covers[r.id.abs() % _covers.length], const [0, .55, 1])))),
                if (r.cover != null) Positioned.fill(child: Image(image: r.cover!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())),
                const Positioned.fill(child: CustomPaint(painter: _CardLight())),
                const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xDD000000)], stops: [.45, 1])))),
                // orbit ring and host
                Positioned(
                  left: w / 2 - 60,
                  top: h * .4 - 21,
                  child: Container(width: 120, height: 42, decoration: BoxDecoration(borderRadius: const BorderRadius.all(Radius.elliptical(60, 21)), border: Border.all(color: const Color(0x55FFFFFF), width: 1.5))),
                ),
                Positioned(
                  left: w / 2 - 39,
                  top: h * .4 - 39,
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x22FFFFFF), spreadRadius: 6), BoxShadow(color: Color(0xAA000000), offset: Offset(0, 16), blurRadius: 30)]),
                    foregroundDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x99FFFFFF), width: 3)),
                    child: r.face(78),
                  ),
                ),
                if (r.others.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: h * .63,
                    child: Center(
                      child: SizedBox(
                        width: 24 + 17.0 * (r.others.length - 1),
                        height: 24,
                        child: Stack(children: [
                          for (var i = 0; i < r.others.length; i++)
                            Positioned(
                              left: 17.0 * i,
                              child: Container(width: 24, height: 24, foregroundDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x66FFFFFF), width: 2)), child: r.others[i](24)),
                            ),
                        ]),
                      ),
                    ),
                  ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: _tag(Row(children: [
                    const SizedBox(width: 6, height: 6, child: DecoratedBox(decoration: BoxDecoration(color: U.ruby, shape: BoxShape.circle, boxShadow: [BoxShadow(color: U.ruby, blurRadius: 8)]))),
                    const SizedBox(width: 5),
                    Text('LIVE · ${r.count}', style: jost(10, FontWeight.w800)),
                  ])),
                ),
                Positioned(right: 12, top: 12, child: Loop(seconds: 1, builder: (_, t, __) => _bars(t))),
                if (r.locked)
                  Positioned(
                    left: 10,
                    top: 40,
                    child: Container(width: 24, height: 24, decoration: const BoxDecoration(shape: BoxShape.circle, color: U.gold), child: const Icon(Icons.lock, size: 14, color: U.dark)),
                  ),
                if (r.tag != null) Positioned(right: 10, bottom: 46, child: _tag(Text(r.tag!, style: jost(9, FontWeight.w800)), color: const Color(0x26FFFFFF))),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(15, FontWeight.w700)),
                    Text('${r.owner} · ${r.language}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, const Color(0xC0FFFFFF))),
                  ]),
                ),
                const Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(24)), border: Border(top: BorderSide(color: Color(0x33FFFFFF))))))),
              ]);
            }),
          ),
        ),
      );

  Widget _bars(double t) => SizedBox(
        width: 18,
        height: 16,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < 4; i++)
            Container(width: 3, height: 4 + 11 * math.sin((t + i * .23) * math.pi).abs(), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2))),
        ]),
      );
}

/// Light spot and faint circles on a room cover.
class _CardLight extends CustomPainter {
  const _CardLight();
  @override
  void paint(Canvas canvas, Size size) {
    final spot = Offset(size.width * .7, size.height * .18);
    canvas.drawRect(Offset.zero & size, Paint()..shader = const RadialGradient(colors: [Color(0x55FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCircle(center: spot, radius: size.width * .6)));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x0DFFFFFF);
    final c = Offset(size.width * .5, size.height * .4);
    for (var r = 1.0; r < size.height; r += 16) {
      canvas.drawCircle(c, r, p);
    }
  }

  @override
  bool shouldRepaint(_CardLight old) => false;
}

class GoLiveButton extends StatelessWidget {
  const GoLiveButton({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999), boxShadow: U.gbtnShadow),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/ui/i-plus.webp', width: 20, height: 20, color: const Color(0xFF2B1803)),
            const SizedBox(width: 8),
            Text('Go live', style: jost(15, FontWeight.w800, const Color(0xFF2B1803))),
          ]),
        ),
      );
}

/// A few small pictures slowly floating behind the page.
class _Drift extends StatelessWidget {
  const _Drift();
  // picture, place (share of the screen), size
  static const _items = [('star', .62, .32, 34.0), ('diamond', .08, .49, 20.0), ('gems', .23, .64, 36.0), ('diamond', .84, .88, 34.0)];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => Loop(
          seconds: 16,
          builder: (_, t, __) => Stack(children: [
            for (var i = 0; i < _items.length; i++)
              Positioned(
                left: box.maxWidth * _items[i].$2 + 14 * math.sin((t + i / 4) * 2 * math.pi),
                top: box.maxHeight * _items[i].$3 + 22 * math.cos((t + i / 4) * 2 * math.pi),
                child: Opacity(
                  opacity: .35,
                  child: Transform.rotate(angle: .4 * math.sin((t + i / 3) * 2 * math.pi), child: Image.asset('assets/ui/${_items[i].$1}.webp', width: _items[i].$4)),
                ),
              ),
          ]),
        ),
      );
}
