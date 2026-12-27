// The design's second game look (Fruit Party, Luxury Car, Rocket): background art, gold-rim top bar,
// a board that keeps its shape, a history strip and a chip tray.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx;
import 'gx.dart' show showGxSheet;
import 'backdrop.dart';
import 'tokens.dart';

class Q4Screen extends StatelessWidget {
  const Q4Screen({super.key, required this.bg, required this.children});
  final String bg;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF08060C),
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/ui/$bg.webp', fit: BoxFit.cover),
          const ColoredBox(color: Color(0x33000000)),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// The round countdown: a green ring that turns red for the last 3 seconds; a turning star while drawing.
class Q4Timer extends StatelessWidget {
  const Q4Timer({super.key, required this.left, required this.total, this.drawing = false});
  final int left, total;
  final bool drawing;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (_, c) {
          final warn = !drawing && left <= 3 && left > 0;
          return Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(center: Alignment(0, -.3), colors: [Color(0xFF3A2A12), Color(0xFF0C0804)], stops: [0, .9]),
              border: Border.fromBorderSide(BorderSide(color: Color(0xFFE8C47C), width: 2)),
              boxShadow: [BoxShadow(color: Color(0xCC000000), blurRadius: 16, offset: Offset(0, 6))],
            ),
            child: CustomPaint(
              painter: _Ring(drawing ? 1 : (left / total).clamp(0, 1), drawing ? const Color(0xFFFFD36A) : (warn ? const Color(0xFFFF4D4D) : const Color(0xFF6DFF6A))),
              child: Center(
                child: Text(drawing ? '★' : '$left',
                    style: jost(c.maxWidth * (drawing ? .36 : .44), FontWeight.w900, warn ? const Color(0xFFFF7070) : Colors.white, 1)),
              ),
            ),
          );
        }),
      );
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.color);
  final double value;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(0, 0, size.width, size.height).deflate(size.width * .11);
    final w = size.width * .08;
    final back = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = const Color(0x1AFFFFFF);
    canvas.drawArc(r, 0, math.pi * 2, false, back);
    canvas.drawArc(
        r,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w
          ..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.color != color;
}

/// The last results, newest first (the newest one is ringed).
class Q4History extends StatelessWidget {
  const Q4History({super.key, required this.items});
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x12FFFFFF), Color(0xAA000000)]),
          border: Border.all(color: const Color(0x44FFD98A)),
        ),
        child: Row(children: [
          Opacity(opacity: .9, child: Image.asset('assets/ui/g-ui-hist.webp', width: 30, height: 30)),
          const SizedBox(width: 6),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => Center(child: items[i]),
            ),
          ),
        ]),
      );
}

/// A picture in the history strip.
Widget q4HistPic(String art, {required bool newest}) => Container(
      width: 36,
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x24FFFFFF),
        borderRadius: BorderRadius.circular(11),
        border: newest ? Border.all(color: const Color(0xFFFFD98A), width: 2) : null,
      ),
      child: Image.asset('assets/ui/$art.webp', fit: BoxFit.contain),
    );

class Q4Chips extends StatelessWidget {
  const Q4Chips({super.key, required this.values, required this.selected, required this.onPick});
  final List<(int, String)> values;
  final int selected;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x18FFFFFF), Color(0xB0000000)]),
          border: Border.all(color: const Color(0x66FFD98A)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final (v, art) in values)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Semantics(
                  button: true,
                  selected: v == selected,
                  label: 'Chip ${_k(v)}',
                  child: GestureDetector(
                    onTap: () {
                      Sfx.play('pop', volume: .5);
                      onPick(v);
                    },
                    child: AnimatedScale(
                      scale: v == selected ? 1.12 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 64),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: v == selected
                                ? BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFFFFE7A8), width: 2),
                                    boxShadow: const [BoxShadow(color: Color(0xFFFFD98A), blurRadius: 14, blurStyle: BlurStyle.outer)],
                                  )
                                : null,
                            child: Stack(fit: StackFit.expand, children: [
                              Image.asset('assets/ui/$art.webp', fit: BoxFit.contain),
                              Center(
                                child: Text(_k(v),
                                    style: jost(13.5, FontWeight.w900, Colors.white).copyWith(shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

String _k(int v) => v >= 1000000000 ? '${v ~/ 1000000000}B' : v >= 1000000 ? '${v ~/ 1000000}M' : (v >= 1000 ? '${v ~/ 1000}K' : '$v');

/// A small gold "what I have on it" badge.
Widget q4Badge(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE57E), Color(0xFFD88B10)]),
        boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Text(text, style: jost(11, FontWeight.w900, const Color(0xFF3A1F00), 1.3)),
    );

/// The rules: numbered lines with the pictures they talk about.
void showQ4Rules(BuildContext context, String title, List<(List<String>, String)> rows) => showGxSheet(
      context,
      title,
      ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              CircleAvatar(radius: 12, backgroundColor: const Color(0xFFFFD36A), child: Text('${i + 1}', style: jost(12, FontWeight.w900, const Color(0xFF3A1F00)))),
              const SizedBox(width: 10),
              for (final a in rows[i].$1) Padding(padding: const EdgeInsets.only(right: 6), child: Image.asset('assets/ui/$a.webp', width: 34, height: 34)),
              Expanded(child: Text(rows[i].$2, style: jost(13, FontWeight.w600))),
            ]),
          ),
        Text('Game coins only · just for fun · coins never become cash', textAlign: TextAlign.center, style: jost(12, FontWeight.w600, const Color(0xFFB9AFC6))),
        const FxCard(),
      ]),
    );
