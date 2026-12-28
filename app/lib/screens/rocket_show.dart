import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart' show Sfx;

/// The collect animation of a Room Rocket level: countdown, lift-off, a flight that is different
/// for every level, then the winner's photo in that level's winged frame.

const rocketNames = ['SPARK', 'COMET', 'NEBULA', 'PHOENIX', 'TITAN'];
const rocketTint = [Color(0xFF2B7BFF), Color(0xFFFF5A2B), Color(0xFF8A3BFF), Color(0xFFFFAE1F), Color(0xFFE9C46A)];

/// card picture of a level
String rocketCard(int level) => 'assets/rocket/card${level.clamp(1, 5)}.webp';

/// canvas pixels per art pixel (the art is 1024 wide, the canvas 720)
const _k = 720 / 1024;

class _Spec {
  const _Spec(this.rocket, this.nozzle, this.flames, this.hole, {this.parts = const {}});
  final Rect rocket; // where the rocket sits in the 1024×1536 art
  final Offset nozzle; // the point the rocket is moved and turned around
  final List<(double, double, double)> flames; // x, y, width (art pixels)
  final (double, double, double) hole; // photo hole of the winged frame: x, y, radius (fractions)
  final Map<String, Rect> parts;
}

const _specs = <_Spec>[
  _Spec(Rect.fromLTWH(341, 274, 340, 665), Offset(511, 925), [(511, 915, 38)], (.5, .4707, .2307)),
  _Spec(Rect.fromLTWH(419, 180, 184, 580), Offset(510, 760), [(510, 750, 34), (334, 862, 18), (668, 862, 18)], (.501, .5177, .217),
      parts: {'boostl': Rect.fromLTWH(290, 543, 121, 328), 'boostr': Rect.fromLTWH(606, 539, 119, 334)}),
  _Spec(Rect.fromLTWH(0, 330, 1024, 760), Offset(512, 960), [(452, 880, 16), (575, 880, 16), (512, 950, 22)], (.4989, .4865, .2207)),
  _Spec(Rect.fromLTWH(63, 169, 897, 841), Offset(512, 960), [(512, 940, 40)], (.5, .4989, .205), parts: {'escort': Rect.fromLTWH(164, 679, 64, 122)}),
  _Spec(Rect.fromLTWH(249, 144, 518, 776), Offset(512, 885), [(400, 882, 30), (512, 882, 42), (622, 882, 30)], (.4893, .4932, .1832)),
];

Future<ui.Image> _load(String asset) async {
  final data = await rootBundle.load(asset);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  return (await codec.getNextFrame()).image;
}

/// the pictures one level's animation needs
Future<Map<String, ui.Image>> loadRocketImages(int l) async {
  final names = {
    'plate': 'assets/rocket/plate$l.webp',
    'rocket': 'assets/rocket/rocket$l.webp',
    'crest': 'assets/rocket/crest$l.webp',
    for (final p in _specs[l - 1].parts.keys) p: 'assets/rocket/$p$l.webp',
  };
  final out = <String, ui.Image>{};
  for (final e in names.entries) {
    try {
      out[e.key] = await _load(e.value);
    } catch (_) {}
  }
  return out;
}

/// Plays the animation for [level]; [coins] is what was just collected.
Future<void> showRocketCollect(BuildContext context, {required int level, required int coins}) => Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, __, ___) => RocketCollectShow(level: level.clamp(1, 5), coins: coins),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );

class RocketCollectShow extends StatefulWidget {
  const RocketCollectShow({super.key, required this.level, required this.coins, this.from = 0, this.images});
  final int level, coins;
  final double from; // seconds, for screenshots
  final Map<String, ui.Image>? images; // already loaded (screenshot tests)
  @override
  State<RocketCollectShow> createState() => _RocketCollectShowState();
}

class _RocketCollectShowState extends State<RocketCollectShow> with SingleTickerProviderStateMixin {
  static const _len = 11.0;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 11));
  final Map<String, ui.Image> _img = {};
  ui.Image? _photo;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    _img.addAll(widget.images ?? await loadRocketImages(widget.level));
    if (!mounted) return;
    setState(() => _ready = true);
    _c.forward(from: widget.from / _len);
    Sfx.play('g_rocket', always: true);
    _loadPhoto();
  }

  void _loadPhoto() {
    final url = App.i.me.value?['avatar_url'] as String?;
    if (url == null || url.isEmpty) return;
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (mounted) setState(() => _photo = info.image.clone());
      stream.removeListener(l);
    }, onError: (_, __) => stream.removeListener(l));
    stream.addListener(l);
  }

  @override
  void dispose() {
    _c.dispose();
    for (final i in _img.values) {
      i.dispose();
    }
    _photo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xF205071C),
      child: SafeArea(
        child: Center(
          child: AspectRatio(
            aspectRatio: 720 / 1080,
            child: !_ready
                ? const Center(child: CircularProgressIndicator())
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      // a tap on the reward closes it; a tap before that jumps to the reward
                      if (_c.value * _len > 9.1) {
                        Navigator.pop(context);
                      } else if (_c.value * _len > 1) {
                        _c.forward(from: 7.6 / _len);
                      }
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: CustomPaint(
                        painter: _ShowPainter(widget.level, widget.coins, _c, _img, _photo,
                            (App.i.me.value?['username'] as String?) ?? ''),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

double _cl(double x, [double a = 0, double b = 1]) => x < a ? a : (x > b ? b : x);
double _sm(double x) {
  x = _cl(x);
  return x * x * (3 - 2 * x);
}

double _back(double x) {
  x = _cl(x) - 1;
  return 1 + x * x * (2.7 * x + 1.7);
}

double _r(num n) {
  final s = sin(n * 127.1) * 43758.5453;
  return s - s.floorToDouble();
}

class _ShowPainter extends CustomPainter {
  _ShowPainter(this.level, this.coins, this.c, this.img, this.photo, this.name) : super(repaint: c);
  final int level, coins;
  final Animation<double> c;
  final Map<String, ui.Image> img;
  final ui.Image? photo;
  final String name;

  static const w = 720.0, h = 1080.0;
  late Canvas g;
  _Spec get spec => _specs[level - 1];
  Color get tint => rocketTint[level - 1];

  void glow(double x, double y, double r, Color col, [double a = 1]) {
    if (r <= 0 || a <= 0) return;
    g.drawCircle(Offset(x, y), r, Paint()..shader = ui.Gradient.radial(Offset(x, y), r, [col.withValues(alpha: _cl(a)), col.withValues(alpha: 0)]));
  }

  void text(String s, double x, double y, double size, Color col, {FontWeight weight = FontWeight.w800, Color? shadow, double scale = 1}) {
    final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(fontFamily: 'Jost', fontSize: size, fontWeight: weight, color: col, shadows: shadow == null ? null : [Shadow(color: shadow, blurRadius: 24)])),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 660);
    g.save();
    g.translate(x, y);
    g.scale(scale);
    tp.paint(g, Offset(-tp.width / 2, -tp.height / 2));
    g.restore();
  }

  void box(Rect r, double rad, Color col) => g.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rad)), Paint()..color = col);

  void picture(String key, Rect dst, [double alpha = 1]) {
    final i = img[key];
    if (i == null) return;
    g.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), dst,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, _cl(alpha)));
  }

  void plate(double z, [double dy = 0]) => picture('plate', Rect.fromLTWH(w * (1 - z) / 2, h * (1 - z) / 2 + dy, w * z, h * z));

  void stars(double t, double speed, double a) {
    final p = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 120; i++) {
      final y = (_r(i) * h + t * speed * (.4 + _r(i + 9))) % h, x = _r(i + 3) * w, len = 2 + speed * .045 * _r(i + 5);
      p.color = const Color(0xFFBEDCFF).withValues(alpha: _cl(a * (.35 + .65 * _r(i + 7))));
      g.drawRect(Rect.fromLTWH(x, y, 1.6 + _r(i + 1), len), p);
    }
  }

  /// fire under one nozzle, in art coordinates
  void flame(double x, double y, double len, double wd, double t) {
    final f = 1 + .08 * sin(t * 47 + x) + .05 * sin(t * 83);
    final core = level == 3 ? const [Color(0xFF3A8BFF), Color(0xFF7AD8FF), Color(0xFFEFFCFF)] : const [Color(0xFFFF781E), Color(0xFFFFBE46), Color(0xFFFFFADC)];
    const ks = [1.0, .66, .38];
    for (var n = 0; n < 3; n++) {
      final l = len * f * (.55 + .45 * ks[n]), wx = wd * ks[n];
      final path = Path()
        ..moveTo(x - wx, y)
        ..cubicTo(x - wx * 1.3, y + l * .35, x - wx * .3, y + l * .7, x, y + l)
        ..cubicTo(x + wx * .3, y + l * .7, x + wx * 1.3, y + l * .35, x + wx, y);
      g.drawPath(
          path,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(Offset(x, y), Offset(x, y + l), [core[n].withValues(alpha: .95), core[n].withValues(alpha: 0)]));
    }
    final spark = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 18; i++) {
      final p = (t * (1.4 + _r(i)) + _r(i + 2)) % 1;
      spark.color = core[1].withValues(alpha: _cl(1 - p));
      g.drawCircle(Offset(x + (_r(i + 6) - .5) * wd * 4 * p, y + len * p * 1.15), 4.5 * (1 - p) + 1, spark);
    }
    glow(x, y + 30, wd * 4, core[1], .5);
  }

  /// The rocket with its nozzle at canvas point [at]; scale 1 is its size in the card picture.
  void rocket(Offset at, double s, double t, double fire, {double tilt = 0, bool boosters = true, double flap = 1}) {
    g.save();
    g.translate(at.dx, at.dy);
    g.rotate(tilt);
    g.scale(_k * s);
    g.translate(-spec.nozzle.dx, -spec.nozzle.dy);
    for (var i = 0; i < spec.flames.length; i++) {
      final (x, y, wd) = spec.flames[i];
      if (!boosters && level == 2 && i > 0) continue;
      flame(x, y - 8, fire * (i == 0 || level != 2 ? 1 : .6), wd, t);
    }
    if (flap != 1) {
      g.translate(spec.nozzle.dx, 0);
      g.scale(flap, 1);
      g.translate(-spec.nozzle.dx, 0);
    }
    if (boosters) {
      for (final k in const ['boostl', 'boostr']) {
        final r = spec.parts[k];
        if (r != null) picture(k, r);
      }
    }
    picture('rocket', spec.rocket);
    g.restore();
  }

  Offset get home => spec.nozzle * _k;

  @override
  void paint(Canvas canvas, Size size) {
    g = canvas;
    g.save();
    g.scale(size.width / w, size.height / h);
    g.clipRect(const Rect.fromLTWH(0, 0, w, h));
    g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF05071C));
    final t = c.value * _RocketCollectShowState._len;
    if (t < 2.7) {
      countdown(t);
    } else if (t < 4.6) {
      liftOff(t);
    } else if (t < 7.6) {
      flight(t - 4.6, t);
    } else {
      reward(t - 7.6, t);
    }
    g.restore();
  }

  /// rings turning on the ground (level 3)
  void circle(Offset at, double t, double a) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..blendMode = BlendMode.plus;
    g.save();
    g.translate(at.dx, at.dy);
    g.scale(1, .32);
    for (var i = 0; i < 3; i++) {
      final r = 150.0 + i * 85;
      p
        ..strokeWidth = 7 - i * 1.5
        ..color = const Color(0xFFFFD77A).withValues(alpha: _cl(a * (.8 - i * .18)));
      g.drawCircle(Offset.zero, r, p);
      for (var k = 0; k < 10 + i * 4; k++) {
        final an = k / (10 + i * 4) * 2 * pi + t * (i.isEven ? 1.4 : -1.1);
        g.drawCircle(Offset(cos(an), sin(an)) * (r + 22), 5, p);
      }
    }
    g.restore();
  }

  void countdown(double t) {
    final k = t / 2.7, shake = k * k * 7;
    g.save();
    g.translate((_r((t * 60).floor()) - .5) * shake, (_r((t * 60).floor() + 5) - .5) * shake);
    plate(1.0 + .05 * k);
    stars(t, 6, .4);
    if (level == 3) circle(Offset(360, home.dy + 60), t, k);
    glow(360, home.dy + 30, 150 + 260 * k, tint, .25 + .4 * k);
    // exactly where the picture has it, so the card picture comes alive
    rocket(home + Offset(0, sin(t * 3) * 4), 1, t, 90 + 190 * k * k);
    g.restore();
    final n = 3 - (t / .9).floor(), p = (t % .9) / .9, a = 1 - _sm((p - .7) / .3);
    box(const Rect.fromLTWH(294, 54, 132, 132), 66, const Color(0xFF0A1034).withValues(alpha: .8 * a));
    g.drawArc(
        const Rect.fromLTWH(286, 46, 148, 148),
        -pi / 2,
        2 * pi * (1 - p),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = tint.withValues(alpha: a));
    text('$n', 360, 120, 84, Colors.white.withValues(alpha: a), scale: 1.8 - .8 * _back(p * 3));
  }

  void liftOff(double t) {
    final p = (t - 2.7) / 1.9, at = home + Offset(0, -p * p * p * 1300), shake = (1 - p) * 14;
    g.save();
    g.translate((_r((t * 60).floor()) - .5) * shake, (_r((t * 60).floor() + 5) - .5) * shake);
    plate(1.05 + .1 * _sm(p), p * p * 200);
    stars(t, 30 + 500 * p, .6);
    if (level == 3) circle(Offset(360, home.dy + 60 + p * p * 200), t, 1 - p);
    // the blaze left where the rocket stood
    glow(360, home.dy - 180, 340, Color.lerp(tint, Colors.white, .55)!, .75 * _sm(p * 5) * (1 - p * .4));
    glow(360, home.dy + 100, 240 + 300 * _sm(p * 2), const Color(0xFFFFC878), .75 * (1 - p * .5));
    for (var i = 0; i < 22; i++) {
      final q = _cl(p * 1.7 - _r(i) * .5), d = i.isOdd ? 1 : -1;
      if (q > 0) glow(360 + d * (40 + 420 * q * _r(i + 1)), home.dy + 190 + p * p * 200 - 70 * q * _r(i + 2), 60 + 110 * q, const Color(0xFFE1DEF0), .45 * (1 - q));
    }
    if (level == 4) escorts(t, p);
    rocket(at, 1, t, 280 + 400 * _sm(p * 2), flap: level == 4 ? 1 + .07 * sin(t * 14) : 1);
    g.restore();
    final a = _sm((t - 2.7) * 6) * (1 - _sm((t - 4.1) * 2));
    text('LIFT OFF!', 360, 120, 76, Colors.white.withValues(alpha: a), shadow: tint.withValues(alpha: a), scale: _back((t - 2.7) * 3));
    g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFFFF0D7).withValues(alpha: .85 * (1 - _cl((t - 2.7) / .35))));
  }

  void escorts(double t, double p) {
    final r = spec.parts['escort'];
    if (r == null) return;
    for (var i = 0; i < 6; i++) {
      final side = i.isEven ? -1.0 : 1.0, row = i ~/ 2;
      final x = 360 + side * (150 + row * 75), y = 1250 + row * 130 - p * (900 + row * 120) + sin(t * 5 + i) * 8;
      flame(x, y + 40, 130, 9, t + i);
      g.save();
      g.translate(x, y);
      if (side > 0) g.scale(-1, 1);
      picture('escort', Rect.fromCenter(center: Offset.zero, width: r.width * _k * 1.5, height: r.height * _k * 1.5));
      g.restore();
    }
  }

  void sky(List<Color> colors) => g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h), colors, [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]));

  void streaks(double t, Color col, double a) {
    // warp: lines rushing out from the middle
    final p = Paint()
      ..blendMode = BlendMode.plus
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 90; i++) {
      final an = _r(i) * 2 * pi, q = (t * (.7 + _r(i + 1)) + _r(i + 2)) % 1, d = 40 + q * q * 760;
      p
        ..color = col.withValues(alpha: _cl(a * q))
        ..strokeWidth = 1 + 4 * q;
      final dir = Offset(cos(an), sin(an));
      g.drawLine(const Offset(360, 470) + dir * d, const Offset(360, 470) + dir * (d + 20 + 150 * q), p);
    }
  }

  void bolt(double seed, double a) {
    if (a <= 0) return;
    var x = 80 + _r(seed) * 560, y = 0.0;
    final path = Path()..moveTo(x, y);
    for (var i = 0; i < 9; i++) {
      x += (_r(seed + i * 3) - .5) * 130;
      y += 55 + _r(seed + i) * 50;
      path.lineTo(x, y);
    }
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..blendMode = BlendMode.plus;
    g.drawPath(path, p..strokeWidth = 14 ..color = const Color(0xFF8FB8FF).withValues(alpha: a * .35));
    g.drawPath(path, p..strokeWidth = 3.5 ..color = Colors.white.withValues(alpha: a));
  }

  void firework(Offset at, double q, Color col) {
    if (q <= 0 || q >= 1) return;
    final p = Paint()
      ..blendMode = BlendMode.plus
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4 * (1 - q) + 1
      ..color = col.withValues(alpha: 1 - q);
    final r = 190 * (1 - pow(1 - q, 3).toDouble());
    for (var i = 0; i < 26; i++) {
      final dir = Offset(cos(i / 26 * 2 * pi), sin(i / 26 * 2 * pi));
      g.drawLine(at + dir * (r * .6) + Offset(0, q * q * 70), at + dir * r + Offset(0, q * q * 90), p);
    }
    glow(at.dx, at.dy, 120, col, .6 * (1 - q));
  }

  void flight(double u, double t) {
    final enter = _sm(u), exit = _sm((u - 2.2) / .8);
    final sway = Offset(sin(u * 2.1) * 46 * (1 - exit), sin(u * 5) * 10);
    // nozzle path: in from below, hold, leave through the top
    var at = Offset(360, 1750 - enter * 900 - exit * exit * 1500) + sway;
    var s = .92 - .25 * exit, tilt = cos(u * 2.1) * .06 * (1 - exit), fire = 420 + 280 * exit, flap = 1.0;
    var boosters = true;
    switch (level) {
      case 2: // sunset clouds, the boosters fall away, lightning
        sky(const [Color(0xFF1B1440), Color(0xFF7A2E55), Color(0xFFE2662F), Color(0xFFFFB45A)]);
        for (var i = 0; i < 22; i++) {
          final y = (_r(i) * 1500 + u * (320 + 300 * _r(i + 1))) % 1500 - 200;
          glow(_r(i + 2) * 720, y, 90 + 150 * _r(i + 3), i.isEven ? const Color(0xFFFF9A5A) : const Color(0xFF8A3A70), .55);
        }
        stars(t, 500, .35);
        for (final at0 in const [.45, 1.55, 2.35]) {
          final q = u - at0;
          if (q > 0 && q < .3) bolt(at0 * 37, 1 - q / .3);
        }
        boosters = u < 1.2;
      case 3: // magic circle, a flash of transformation, then warp
        sky(const [Color(0xFF07021A), Color(0xFF2A0C62), Color(0xFF07021A)]);
        glow(360, 470, 560, const Color(0xFF8A3BFF), .55);
        streaks(u, const Color(0xFFC9A6FF), _sm(u * 2));
        final warp = _sm((u - 1.9) / 1.0);
        circle(Offset(360, 930 + warp * 500), t, 1 - warp);
        at = Offset.lerp(Offset(360, 1600 - enter * 760) + sway * .5, const Offset(360, 470), warp * warp)!;
        s = (.86 + .12 * _back((u - 1.1) * 3) * (u > 1.1 ? 1 : 0)) * (1 - warp * warp * .97);
        tilt = 0;
      case 4: // wings beating, the escort fleet, then a dive into the golden galaxy
        sky(const [Color(0xFF1C0A02), Color(0xFF6A3A06), Color(0xFF1C0A02)]);
        for (var i = 0; i < 70; i++) {
          final an = i * .42 + u * 1.3, d = 20.0 + i * 8;
          glow(360 + cos(an) * d, 420 + sin(an) * d * .55, 36 + i * 1.3, const Color(0xFFFFC23C), .22);
        }
        stars(t, 420, .8);
        final dive = _sm((u - 2.0) / 1.0);
        escorts(t, _cl(u / 2.4) * (1 - dive * .2));
        at = Offset.lerp(Offset(360, 1650 - enter * 820) + sway, const Offset(360, 420), dive * dive)!;
        s = .82 * (1 - dive * dive * .96);
        flap = 1 + .1 * sin(u * 9);
        tilt = sin(u * 3) * .05 * (1 - dive);
        glow(360, 420, 120 + 420 * dive, const Color(0xFFFFE9B0), dive);
      case 5: // climbing far away until it is a star, which bursts into fireworks
        sky(const [Color(0xFF020B33), Color(0xFF0B2A7A), Color(0xFF3A6AC8)]);
        stars(t, 260, .8);
        final far = _sm((u - .6) / 1.7);
        at = Offset.lerp(Offset(360, 1600 - enter * 760) + sway * .5, const Offset(360, 250), far)!;
        s = .9 * (1 - far * .97);
        fire = 520;
        tilt = 0;
        final q = u - 2.3;
        if (q > 0) {
          glow(360, 250, 520 * _sm(q * 3), Colors.white, 1 - _sm(q / .7));
          firework(const Offset(360, 250), q / .7, const Color(0xFFFFE08A));
          firework(const Offset(170, 420), (q - .15) / .7, const Color(0xFF6AB8FF));
          firework(const Offset(560, 380), (q - .28) / .7, const Color(0xFFFF7AD8));
          firework(const Offset(250, 640), (q - .4) / .6, const Color(0xFF8AFFC0));
          firework(const Offset(500, 610), (q - .45) / .55, const Color(0xFFFFB45A));
        }
      default: // level 1: into the stars, past a planet
        sky(const [Color(0xFF03041A), Color(0xFF12236B)]);
        glow(120, 260 + u * 60, 300, const Color(0xFF5A46DC), .35);
        glow(640, 700 + u * 50, 340, const Color(0xFF1E82FF), .3);
        stars(t, 900, .9);
        final gy = 1330 + u * 130;
        glow(360, gy, 620, const Color(0xFF50AAFF), .75);
        g.drawCircle(Offset(360, gy), 400, Paint()..color = const Color(0xFF0B1D55));
        g.drawCircle(
            Offset(360, gy),
            400,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..color = const Color(0xFF6FC0FF));
    }
    if (level == 5 ? u < 2.35 : s > .06) {
      for (var i = 1; i < 8; i++) {
        glow(at.dx, at.dy + i * 70 * s, (52 - i * 5) * s, Color.lerp(tint, Colors.white, .5)!, .22);
      }
      rocket(at, s, t, fire, tilt: tilt, boosters: boosters, flap: flap);
    }
    if (level == 2 && u >= 1.2) {
      // the two boosters tumble away
      final q = u - 1.2;
      for (final (k, side) in const [('boostl', -1.0), ('boostr', 1.0)]) {
        final r = spec.parts[k]!;
        final o = (r.center - spec.nozzle) * (_k * .92);
        g.save();
        g.translate(at.dx + o.dx + side * q * 190, 850 + o.dy + q * q * 520);
        g.rotate(side * q * 2.4);
        picture(k, Rect.fromCenter(center: Offset.zero, width: r.width * _k * .92, height: r.height * _k * .92));
        g.restore();
      }
      glow(at.dx, at.dy - 120, 260, const Color(0xFFFFE0A0), 1 - q * 3);
    }
    if (level == 3) glow(at.dx, at.dy - 280 * s, 460, Colors.white, u > 1.0 && u < 1.6 ? 1 - ((u - 1.2).abs() / .4) : 0);
    final a = _sm(u);
    box(const Rect.fromLTWH(220, 34, 280, 54), 27, tint.withValues(alpha: a));
    text('LV $level · ${rocketNames[level - 1]}', 360, 61, 27, (level >= 4 ? const Color(0xFF231500) : Colors.white).withValues(alpha: a));
    g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white.withValues(alpha: _sm((u - 2.65) / .35)));
  }

  void reward(double u, double t) {
    plate(1.15);
    g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF070923).withValues(alpha: .76));
    stars(t, 25, .7);
    g.save();
    g.translate(360, 380);
    g.rotate(t * .18);
    final ray = Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(470, 0), [tint.withValues(alpha: .3), tint.withValues(alpha: 0)]);
    final beam = Path()
      ..moveTo(0, 0)
      ..lineTo(470, -38)
      ..lineTo(470, 38)
      ..close();
    for (var i = 0; i < 14; i++) {
      g.rotate(2 * pi / 14);
      g.drawPath(beam, ray);
    }
    g.restore();
    if (level == 5) {
      for (var i = 0; i < 4; i++) {
        firework(Offset(i.isEven ? 120 : 600, i < 2 ? 190 : 560), ((u + i * .37) % 1.5) / 1.1, rocketTint[(i + 2) % 5]);
      }
    }
    final crest = img['crest'];
    if (crest != null) {
      final z = _back(u / .55), cw = 600 * z, ch = cw * crest.height / crest.width;
      // the photo sits in the hole of the frame
      final (hx, hy, hr) = spec.hole;
      final full = 600 * crest.height / crest.width;
      final at = Offset(360 - 300 + hx * 600, 380 - full / 2 + hy * full);
      final pos = Offset(360, 380) + (at - const Offset(360, 380)) * z;
      final r = hr * cw;
      if (r > 0) {
        g.drawCircle(pos, r + 2, Paint()..color = const Color(0xFF3B2F75));
        final ph = photo;
        if (ph != null) {
          g.save();
          g.clipPath(Path()..addOval(Rect.fromCircle(center: pos, radius: r + 1)));
          final side = min(ph.width, ph.height).toDouble();
          g.drawImageRect(ph, Rect.fromCenter(center: Offset(ph.width / 2, ph.height / 2), width: side, height: side),
              Rect.fromCircle(center: pos, radius: r + 1), Paint()..filterQuality = FilterQuality.medium);
          g.restore();
        } else {
          text(name.isEmpty ? 'A' : name.characters.first.toUpperCase(), pos.dx, pos.dy, 90, Colors.white, scale: _cl(z));
        }
      }
      picture('crest', Rect.fromCenter(center: const Offset(360, 380), width: cw, height: ch));
    }
    final a = _sm((u - .35) * 3);
    text(name, 360, 690, 56, Colors.white.withValues(alpha: a));
    final n = (coins * _sm((u - .5) / 1.3)).round();
    text('+${grouped(n)} coins', 360, 775, 76, C.gold.withValues(alpha: a), shadow: const Color(0xFFFFB300).withValues(alpha: a));
    text('Lv $level ${rocketNames[level - 1]} reward', 360, 845, 28, const Color(0xFFB9C4F5).withValues(alpha: a), weight: FontWeight.w500);
    final ok = _sm((u - 1.5) * 2.5);
    box(const Rect.fromLTWH(210, 900, 300, 88), 44, const Color(0xFFFFC928).withValues(alpha: ok));
    text('OK', 360, 944, 42, const Color(0xFF23180A).withValues(alpha: ok));
    g.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white.withValues(alpha: 1 - _cl(u / .45)));
  }

  @override
  bool shouldRepaint(_ShowPainter o) => o.photo != photo || o.img != img || o.coins != coins;
}
