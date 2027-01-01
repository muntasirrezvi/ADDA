// The Carrom table as Rezvi's reference picture shows it. Everything is laid out on a 1206 x 1485
// canvas (the picture's own pixels) and scaled as one piece, so nothing is ever cut off, on a full
// screen or in the half-screen panel inside a room. No server calls here: the screen feeds it.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const double kCarromW = 1206, kCarromH = 1485;
const Rect _boardRect = Rect.fromLTWH(45, 124, 1116, 1116);
const double _rim = 22, _surf = 1072;
const Color _cream = Color(0xFFFBE7C8);

/// Where a finger is, in board units (0..1 across the playing surface).
Offset carromBoardPoint(Offset local) => Offset((local.dx - _rim) / _surf, (local.dy - _rim) / _surf);

/// One coin as it should be drawn now; [sink] 0..1 while it drops into a pocket.
class CarromPiece {
  const CarromPiece(this.pos, this.kind, [this.sink = 0]);
  final Offset pos;
  final String kind; // w, b, q
  final double sink;
}

class CarromScene {
  const CarromScene({
    this.pieces = const [],
    this.striker,
    this.strikerSink = 0,
    this.glow = false,
    this.aimAng,
    this.aimPow,
    this.flip = false,
    this.coinR = .027,
    this.strikerR = .036,
  });
  final List<CarromPiece> pieces;
  final Offset? striker;
  final double strikerSink;
  final bool glow, flip;
  final double? aimAng, aimPow;
  final double coinR, strikerR;
}

class CarromSeat {
  const CarromSeat({required this.face, required this.name, required this.coin, required this.score, this.queen = false});
  final Widget face; // 130 x 130 round picture
  final String name, coin;
  final int score;
  final bool queen;
}

class CarromView extends StatelessWidget {
  const CarromView({
    super.key,
    required this.scene,
    required this.spin,
    this.left,
    this.right,
    this.turnSide,
    this.turnKey = 0,
    this.turnFrom = 1,
    this.turnLeft = Duration.zero,
    this.slider = .5,
    this.onSlide,
    this.tip,
    this.note,
    this.overlay,
    this.onMenu,
    this.onDown,
    this.onDrag,
    this.onRelease,
  });

  final ValueListenable<CarromScene> scene;
  final Animation<double> spin;
  final CarromSeat? left, right;
  final int? turnSide; // 0 left, 1 right
  final int turnKey;
  final double turnFrom;
  final Duration turnLeft;
  final double slider;
  final ValueChanged<double>? onSlide; // null: not my turn
  final String? tip, note;
  final Widget? overlay;
  final VoidCallback? onMenu;
  final ValueChanged<Offset>? onDown, onDrag;
  final VoidCallback? onRelease;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.1), radius: .95, colors: [Color(0xFF802A12), Color(0xFF6C1C0B), Color(0xFF540F05)], stops: [0, .6, 1])),
      child: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: kCarromW,
            height: kCarromH,
            child: MediaQuery.withNoTextScaling(child: _canvas()),
          ),
        ),
      ),
    );
  }

  Widget _canvas() {
    final sliderX = 303 + 600 * slider.clamp(0.0, 1.0);
    final mine = onSlide != null;
    return Stack(clipBehavior: Clip.none, children: [
      const Positioned(left: 45, top: 52, child: _Outlined('Carrom', 46, Color(0xFFFFF01F))),
      Positioned(left: 1061, top: 2, child: _MenuButton(onMenu)),
      // the board never changes while playing, so it is painted once and cached
      Positioned.fromRect(rect: _boardRect, child: const RepaintBoundary(child: CustomPaint(painter: CarromBoardPainter(), isComplex: true))),
      Positioned.fromRect(
        rect: _boardRect,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: onDown == null ? null : (d) => onDown!(carromBoardPoint(d.localPosition)),
          onPanUpdate: onDrag == null ? null : (d) => onDrag!(carromBoardPoint(d.localPosition)),
          onPanEnd: onRelease == null ? null : (_) => onRelease!(),
          onPanCancel: onRelease,
          child: RepaintBoundary(child: CustomPaint(painter: _PiecesPainter(scene, spin))),
        ),
      ),
      // slider
      Positioned(
        left: 262,
        top: 1290,
        width: 682,
        height: 92,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: mine ? (d) => onSlide!(((d.localPosition.dx + 262 - 303) / 600).clamp(0.0, 1.0)) : null,
          onPanUpdate: mine ? (d) => onSlide!(((d.localPosition.dx + 262 - 303) / 600).clamp(0.0, 1.0)) : null,
          child: const CustomPaint(painter: _TrackPainter()),
        ),
      ),
      Positioned(
        left: sliderX - 40,
        top: 1296,
        child: IgnorePointer(child: Opacity(opacity: mine && tip == null ? 1 : .45, child: const SizedBox(width: 80, height: 80, child: CustomPaint(painter: CarromCoinPainter('s'))))),
      ),
      if (note != null || tip != null)
        Positioned(
          left: 150,
          right: 150,
          top: 1330,
          child: IgnorePointer(child: Center(child: _Tip((note ?? tip)!, arrow: note == null))),
        ),
      if (left != null) ..._seat(left!, 0),
      if (right != null) ..._seat(right!, 1),
      if (overlay != null) Positioned.fromRect(rect: _boardRect, child: overlay!),
    ]);
  }

  List<Widget> _seat(CarromSeat s, int side) {
    final cx = side == 0 ? 111.0 : 1095.0;
    return [
      Positioned(
        left: cx - 66,
        top: 1277,
        width: 132,
        height: 132,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFD9730D), boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 6))]),
          child: ClipOval(child: FittedBox(fit: BoxFit.cover, child: s.face)),
        ),
      ),
      if (turnSide == side)
        Positioned(
          left: cx - 80,
          top: 1263,
          width: 160,
          height: 160,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(turnKey),
                tween: Tween(begin: turnFrom.clamp(0.0, 1.0), end: 0),
                duration: turnLeft,
                builder: (_, v, __) => CustomPaint(painter: _RingPainter(v)),
              ),
            ),
          ),
        ),
      Positioned(
        left: cx - 105,
        top: 1420,
        width: 210,
        child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: _cream, fontSize: 36, height: 1.3, fontWeight: FontWeight.w500, decoration: TextDecoration.none)),
      ),
      // score and coin colour along the bottom
      Positioned(
        left: side == 0 ? 262 : null,
        right: side == 1 ? kCarromW - 944 : null,
        top: 1412,
        height: 62,
        child: Row(mainAxisSize: MainAxisSize.min, textDirection: side == 0 ? TextDirection.ltr : TextDirection.rtl, children: [
          SizedBox(width: 72, child: Center(child: _Outlined('${s.score}', 50, _cream))),
          const SizedBox(width: 10),
          SizedBox(width: 60, height: 60, child: CustomPaint(painter: CarromCoinPainter(s.coin))),
          if (s.queen) const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: SizedBox(width: 44, height: 44, child: CustomPaint(painter: CarromCoinPainter('q')))),
        ]),
      ),
    ];
  }
}

class _Outlined extends StatelessWidget {
  const _Outlined(this.text, this.size, this.color);
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: color, fontSize: size, height: 1.2, fontWeight: FontWeight.w800, decoration: TextDecoration.none, shadows: const [Shadow(color: Color(0xCC3A0A02), offset: Offset(0, 4), blurRadius: 3)]));
}

class _MenuButton extends StatelessWidget {
  const _MenuButton(this.onTap);
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 80,
          height: 80,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE25A), Color(0xFFFDB913)]),
            border: Border.fromBorderSide(BorderSide(color: Color(0xFFFFF07A), width: 4)),
            boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 4))],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 3; i++)
              Container(width: 36, height: 6, margin: const EdgeInsets.symmetric(vertical: 3), decoration: BoxDecoration(color: const Color(0xFF9A4A06), borderRadius: BorderRadius.circular(3))),
          ]),
        ),
      );
}

class _Tip extends StatelessWidget {
  const _Tip(this.text, {this.arrow = true});
  final String text;
  final bool arrow;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        if (arrow) const CustomPaint(size: Size(34, 17), painter: _ArrowUp()) else const SizedBox(height: 17),
        Container(
          constraints: const BoxConstraints(minWidth: 456),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
          decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(22)),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: const TextStyle(color: _cream, fontSize: 43, height: 1.25, fontWeight: FontWeight.w400, decoration: TextDecoration.none))),
        ),
      ]);
}

class _ArrowUp extends CustomPainter {
  const _ArrowUp();
  @override
  void paint(Canvas c, Size s) => c.drawPath(
      Path()
        ..moveTo(0, s.height + 1)
        ..lineTo(s.width / 2, 0)
        ..lineTo(s.width, s.height + 1)
        ..close(),
      Paint()..color = Colors.black);
  @override
  bool shouldRepaint(_ArrowUp o) => false;
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter();
  @override
  void paint(Canvas c, Size s) {
    final outer = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));
    c.drawRRect(outer, Paint()..color = const Color(0xFF6B1D0C));
    final inner = outer.deflate(11);
    c.drawRRect(inner, Paint()..shader = ui.Gradient.linear(inner.outerRect.topCenter, inner.outerRect.bottomCenter, const [Color(0xFF7E240F), Color(0xFFA23A14)]));
    c.drawRRect(inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = const Color(0x55D0702A));
  }

  @override
  bool shouldRepaint(_TrackPainter o) => false;
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.left);
  final double left;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 7);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..color = left < .25 ? const Color(0xFFFF5A24) : const Color(0xFFFFF200);
    c.drawArc(r, -math.pi / 2 + math.pi * 2 * (1 - left), math.pi * 2 * left, false, p);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.left != left;
}

// ---------------------------------------------------------------------- the board (painted once)

/// The finished board as one picture, drawn once and then only stamped. Drawing its hundreds of wood-grain
/// lines again on every frame ran small phones out of memory (the app closed when Carrom opened in a room).
ui.Image? _board;
const double _boardPad = 40, _boardPx = 836; // room for the drop shadow; pixels across
ui.Image _boardImage() => _board ??= () {
      const side = 1116 + _boardPad * 2;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..scale(_boardPx / side);
      c.translate(_boardPad, _boardPad);
      _paintBoard(c);
      final picture = rec.endRecording();
      final image = picture.toImageSync(_boardPx.toInt(), _boardPx.toInt());
      picture.dispose();
      return image;
    }();

class CarromBoardPainter extends CustomPainter {
  const CarromBoardPainter();
  @override
  void paint(Canvas c, Size s) {
    final pad = _boardPad * s.width / 1116;
    c.drawImageRect(_boardImage(), const Rect.fromLTWH(0, 0, _boardPx, _boardPx), Rect.fromLTWH(-pad, -pad, s.width + pad * 2, s.width + pad * 2), Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(CarromBoardPainter o) => false;
}

void _paintBoard(Canvas c) {
    c.save();
    const all = Rect.fromLTWH(0, 0, 1116, 1116);
    final outer = RRect.fromRectAndRadius(all, const Radius.circular(78));
    c.drawRRect(outer.shift(const Offset(0, 16)), Paint()
      ..color = const Color(0x77000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    // rim: dark edge, mauve band, dark lip
    void rim(Color edge, Color band) {
      c.drawRRect(outer, Paint()..color = edge);
      c.drawRRect(outer.deflate(5), Paint()..color = band);
      c.drawRRect(outer.deflate(17), Paint()..color = edge);
    }

    rim(const Color(0xFF3A120C), const Color(0xFF6E4640));
    // bright orange corners
    for (final k in const [Offset(0, 0), Offset(1, 0), Offset(0, 1), Offset(1, 1)]) {
      c.save();
      c.clipRect(Rect.fromLTWH(k.dx * (1116 - 145), k.dy * (1116 - 145), 145, 145));
      rim(const Color(0xFFD63D00), const Color(0xFFFF6A08));
      c.restore();
    }

    // wood
    const wood = Rect.fromLTWH(_rim, _rim, _surf, _surf);
    final woodR = RRect.fromRectAndRadius(wood, const Radius.circular(56));
    c.save();
    c.clipRRect(woodR);
    c.drawRect(wood, Paint()..shader = ui.Gradient.radial(wood.center, _surf * .72, const [Color(0xFFE29E76), Color(0xFFD8946C), Color(0xFFC27C55)], const [0, .62, 1]));
    final rnd = math.Random(11);
    for (var i = 0; i < 520; i++) {
      final y = wood.top + rnd.nextDouble() * _surf, x = wood.left - 200 + rnd.nextDouble() * _surf;
      final len = 120 + rnd.nextDouble() * 520, bend = (rnd.nextDouble() - .5) * 9;
      c.drawPath(
          Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x + len / 2, y + bend, x + len, y),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 + rnd.nextDouble() * 3.2
            ..color = (rnd.nextBool() ? const Color(0xFF9A5530) : const Color(0xFFF6BE96)).withValues(alpha: .03 + rnd.nextDouble() * .09));
    }
    // shade along the edges
    c.drawRRect(woodR, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 30
      ..color = const Color(0xB05A2208)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    c.restore();

    c.save();
    c.translate(_rim, _rim);
    _markings(c);
    // pockets
    for (final p in const [Offset(50, 51), Offset(_surf - 50, 51), Offset(50, _surf - 48), Offset(_surf - 50, _surf - 48)]) {
      c.drawCircle(p, 53, Paint()..color = const Color(0x66401405));
      c.drawCircle(p, 50, Paint()..shader = ui.Gradient.radial(p, 50, const [Color(0xFF333333), Color(0xFF1B1B1B), Color(0xFF0A0A0A)], const [0, .65, 1]));
    }
    c.restore();
    c.restore();
}

void _markings(Canvas c) {
    const brown = Color(0xFF93502F);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round
      ..color = brown;
    final fill = Paint()..color = brown;
    const mid = Offset(_surf / 2, _surf / 2);
    // the four base lines with a ringed orange dot at each end
    for (var k = 0; k < 4; k++) {
      c.save();
      c.translate(mid.dx, mid.dy);
      c.rotate(k * math.pi / 2);
      c.translate(-mid.dx, -mid.dy);
      c.drawLine(const Offset(242, 132), const Offset(830, 132), line);
      c.drawLine(const Offset(242, 206), const Offset(830, 206), line);
      for (final x in const [242.0, 830.0]) {
        c.drawCircle(Offset(x, 169), 37, line);
        c.drawCircle(Offset(x, 169), 26, Paint()..color = const Color(0xFFC45E00));
      }
      c.restore();
    }
    void head(Offset tip, double ang) {
      c.drawPath(
          Path()
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(tip.dx - math.cos(ang - .42) * 28, tip.dy - math.sin(ang - .42) * 28)
            ..lineTo(tip.dx - math.cos(ang) * 17, tip.dy - math.sin(ang) * 17)
            ..lineTo(tip.dx - math.cos(ang + .42) * 28, tip.dy - math.sin(ang + .42) * 28)
            ..close(),
          fill);
    }

    // corner arrows and curved double arrows, drawn for the top-left and mirrored
    for (final m in const [Offset(1, 1), Offset(-1, 1), Offset(1, -1), Offset(-1, -1)]) {
      c.save();
      c.translate(mid.dx, mid.dy);
      c.scale(m.dx, m.dy);
      c.translate(-mid.dx, -mid.dy);
      final thin = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..color = brown;
      c.drawLine(const Offset(362, 363), const Offset(128, 128), thin);
      head(const Offset(120, 120), -math.pi * .75);
      const o = Offset(326, 328);
      c.drawArc(Rect.fromCircle(center: o, radius: 52), -math.pi / 2, math.pi * 1.5, false, thin);
      head(o + const Offset(-16, -52), math.pi);
      head(o + const Offset(-52, -16), -math.pi / 2);
      c.restore();
    }
    // centre ring and eight thin spikes
    c.drawCircle(mid, 168, line..strokeWidth = 3.6);
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final len = i.isEven ? 167.0 : 158.0;
      final dir = Offset(math.cos(a), math.sin(a)), side = Offset(-math.sin(a), math.cos(a)) * (i.isEven ? 11 : 13);
      final tip = mid + dir * len;
      c.drawPath(Path()..addPolygon([mid + side, tip, mid], true), Paint()..color = const Color(0xFF9C5A36));
      c.drawPath(Path()..addPolygon([mid - side, tip, mid], true), Paint()..color = const Color(0xFFB8744C));
    }
}

// ---------------------------------------------------------------------- coins and striker

/// Draws a coin ('w', 'b', 'q') or the striker ('s') filling a circle of radius [r] at [o].
void paintCarromCoin(Canvas c, Offset o, double r, String kind) {
  c.save();
  c.translate(o.dx, o.dy);
  c.scale(r / 100);
  if (kind == 's') {
    c.drawCircle(Offset.zero, 100, Paint()..color = const Color(0xFFE9D9CF));
    c.drawCircle(Offset.zero, 93, Paint()..shader = ui.Gradient.radial(const Offset(-30, -35), 140, const [Color(0xFFFFFFFF), Color(0xFFF7ECE6)]));
    const red = Color(0xFFE0454B);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..color = red;
    c.drawCircle(Offset.zero, 77, ring);
    final sun = Path();
    for (var i = 0; i < 32; i++) {
      final a = i * math.pi / 16, rr = i.isEven ? 70.0 : 45.0;
      final p = Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? sun.moveTo(p.dx, p.dy) : sun.lineTo(p.dx, p.dy);
    }
    c.drawPath(sun..close(), ring);
    c.drawCircle(Offset.zero, 34, ring..strokeWidth = 3);
    const green = Color(0xFF86B62C);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      c.drawCircle(Offset(math.cos(a) * 17, math.sin(a) * 17), 8, Paint()..color = green);
    }
    c.drawCircle(Offset.zero, 12, Paint()..color = green);
    c.drawCircle(Offset.zero, 5, Paint()..color = const Color(0xFFF4F9E0));
  } else {
    final (Color rim, Color top, Color low, Color groove, Color lift) = switch (kind) {
      'w' => (const Color(0xFFD9B483), const Color(0xFFFFF1D6), const Color(0xFFF6DDB4), const Color(0xFFD6AF7D), const Color(0xFFFFF8EA)),
      'b' => (const Color(0xFF111111), const Color(0xFF474747), const Color(0xFF272727), const Color(0xFF121212), const Color(0xFF5C5C5C)),
      _ => (const Color(0xFF93060C), const Color(0xFFF2222A), const Color(0xFFCF0A12), const Color(0xFF9A040B), const Color(0xFFFF5A5F)),
    };
    c.drawCircle(Offset.zero, 100, Paint()..color = rim);
    c.drawCircle(const Offset(0, -3), 91, Paint()..shader = ui.Gradient.linear(const Offset(0, -94), const Offset(0, 88), [top, low]));
    for (final g in const [64.0, 36.0]) {
      c.drawCircle(const Offset(0, -3), g, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = groove);
      c.drawCircle(const Offset(0, 2), g, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = lift.withValues(alpha: .75));
    }
  }
  c.restore();
}

class CarromCoinPainter extends CustomPainter {
  const CarromCoinPainter(this.kind);
  final String kind;
  @override
  void paint(Canvas c, Size s) => paintCarromCoin(c, s.center(Offset.zero), s.width / 2 * .94, kind);
  @override
  bool shouldRepaint(CarromCoinPainter o) => o.kind != kind;
}

/// Each piece (with its shadow) is drawn into a picture once; moving it is then just a stamp.
final Map<String, ui.Image> _sprites = {};
const double _spriteR = 64, _spriteBox = 160;
ui.Image _sprite(String kind) => _sprites.putIfAbsent(kind, () {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      const mid = Offset(_spriteBox / 2, _spriteBox / 2);
      c.drawCircle(mid + const Offset(3, 9), _spriteR, Paint()
        ..color = const Color(0x77401603)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      paintCarromCoin(c, mid, _spriteR, kind);
      return rec.endRecording().toImageSync(_spriteBox.toInt(), _spriteBox.toInt());
    });

class _PiecesPainter extends CustomPainter {
  _PiecesPainter(this.scene, this.spin) : super(repaint: Listenable.merge([scene, spin]));
  final ValueListenable<CarromScene> scene;
  final Animation<double> spin;

  @override
  void paint(Canvas c, Size size) {
    final s = scene.value;
    Offset at(Offset p) => const Offset(_rim, _rim) + (s.flip ? Offset(1 - p.dx, 1 - p.dy) : p) * _surf;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    void stamp(String kind, Offset o, double r, double sink) {
      if (sink >= 1) return;
      final half = _spriteBox / 2 * r / _spriteR * (1 - .45 * sink);
      paint.color = Color.fromRGBO(0, 0, 0, 1 - sink * sink);
      c.drawImageRect(_sprite(kind), const Rect.fromLTWH(0, 0, _spriteBox, _spriteBox), Rect.fromCircle(center: o, radius: half), paint);
    }

    final st = s.striker;
    final o = st == null ? null : at(st);
    final sr = s.strikerR * _surf;
    if (o != null && s.glow) _glow(c, o, sr, spin.value);
    for (final p in s.pieces) {
      stamp(p.kind, at(p.pos), s.coinR * _surf, p.sink);
    }
    if (o != null) {
      if (s.aimAng != null && s.aimPow != null && s.aimPow! > .02) _aim(c, s, at);
      stamp('s', o, sr, s.strikerSink);
    }
  }

  /// Yellow ring with four little turning arrows round the striker that is about to shoot.
  void _glow(Canvas c, Offset o, double r, double turn) {
    final rr = r * 1.36;
    c.drawCircle(o, rr, Paint()..color = const Color(0xB3FF9D00));
    c.drawCircle(o, rr, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = const Color(0x99FFE600)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = const Color(0xFFFFD400);
    c.drawCircle(o, rr, ring);
    for (var i = 0; i < 4; i++) {
      final a = turn * math.pi * 2 + i * math.pi / 2;
      final p = o + Offset(math.cos(a), math.sin(a)) * rr;
      final along = Offset(-math.sin(a), math.cos(a)), out = Offset(math.cos(a), math.sin(a));
      c.drawPath(Path()..addPolygon([p + along * 13, p + out * 9, p - out * 9], true), Paint()..color = const Color(0xFFFFF200));
    }
  }

  /// Dotted line forwards while pulling: up to the first coin in the way, and where that coin will go.
  void _aim(Canvas c, CarromScene s, Offset Function(Offset) at) {
    final st = s.striker!;
    final dir = Offset(math.cos(s.aimAng!), math.sin(s.aimAng!));
    final d = s.flip ? -dir : dir;
    var t = double.infinity;
    Offset? hit;
    final both = s.coinR + s.strikerR;
    for (final p in s.pieces) {
      final m = st - p.pos;
      final b = m.dx * dir.dx + m.dy * dir.dy;
      final disc = b * b - (m.distanceSquared - both * both);
      if (disc < 0) continue;
      final tt = -b - math.sqrt(disc);
      if (tt > 0 && tt < t) {
        t = tt;
        hit = p.pos;
      }
    }
    final from = at(st);
    final len = (hit != null ? t : .15 + .55 * s.aimPow!) * _surf;
    final col = Color.lerp(Colors.white, const Color(0xFFFF3B1F), s.aimPow!)!;
    final dot = Paint()..color = col;
    for (var x = s.strikerR * _surf + 20; x < len; x += 30) {
      c.drawCircle(from + d * x, 6, dot);
    }
    // power ring
    c.drawCircle(from, s.strikerR * _surf * (1.35 + s.aimPow!), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = col.withValues(alpha: .8));
    if (hit == null) return;
    final ghost = st + dir * t;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white;
    c.drawCircle(at(ghost), s.strikerR * _surf, line);
    var go = (hit - ghost) / (hit - ghost).distance;
    if (s.flip) go = -go;
    c.drawLine(at(hit) + go * (s.coinR * _surf), at(hit) + go * 320, line..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_PiecesPainter o) => true;
}
