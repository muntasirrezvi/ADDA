// The moving background of the approved design, and the Graphics quality choice that controls it.
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tokens.dart';

/// Graphics quality: 'auto', 'low', 'mid' or 'high', saved on the phone.
/// Low: floating objects only. Medium: adds light rays and star dust. High: adds the colour glows.
class Fx {
  static const choices = ['auto', 'low', 'mid', 'high'];
  static final pref = ValueNotifier<String>('auto');

  /// What Auto means on this phone: weak phones get Low, the rest Medium.
  static String get auto => Platform.numberOfProcessors <= 4 ? 'low' : 'mid';
  static String get level => pref.value == 'auto' ? auto : pref.value;

  /// picture tests stay still
  static final bool still = Platform.environment.containsKey('FLUTTER_TEST');

  static Future<void> load() async {
    final v = (await SharedPreferences.getInstance()).getString('adda_fx');
    if (v != null && choices.contains(v)) pref.value = v;
  }

  static Future<void> set(String v) async {
    pref.value = v;
    (await SharedPreferences.getInstance()).setString('adda_fx', v);
  }
}

/// Marks a part of the app that already has the [Backdrop] behind it, so it is not drawn twice.
class BackdropScope extends InheritedWidget {
  const BackdropScope({super.key, required super.child});
  @override
  bool updateShouldNotify(BackdropScope oldWidget) => false;
}

/// Page picture plus the moving layers. Put it behind a screen.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key});
  @override
  Widget build(BuildContext context) => context.getInheritedWidgetOfExactType<BackdropScope>() != null ? const SizedBox.shrink() : const Stack(fit: StackFit.expand, children: [
        ColoredBox(color: U.bg),
        Image(image: AssetImage('assets/ui/bg.webp'), fit: BoxFit.cover, alignment: Alignment.topCenter),
        IgnorePointer(child: ExcludeSemantics(child: _Motion())),
      ]);
}

class _Motion extends StatefulWidget {
  const _Motion();
  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> with SingleTickerProviderStateMixin {
  static const _cycle = 600; // seconds
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: _cycle), animationBehavior: AnimationBehavior.preserve);

  @override
  void initState() {
    super.initState();
    if (!Fx.still) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // the phone's "remove animations" setting is respected
    if (Fx.still || MediaQuery.maybeDisableAnimationsOf(context) == true) return const SizedBox.shrink();
    return ValueListenableBuilder<String>(
      valueListenable: Fx.pref,
      builder: (_, __, ___) {
        final level = Fx.level;
        return LayoutBuilder(
          builder: (_, box) => RepaintBoundary(
            child: ClipRect(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, __) {
                  final t = _c.value * _cycle;
                  return Stack(fit: StackFit.expand, children: [
                    if (level != 'low') CustomPaint(painter: _SkyPainter(t, glows: level == 'high')),
                    for (var i = 0; i < _floats.length; i++) _floating(i, t, box.biggest),
                  ]);
                },
              ),
            ),
          ),
        );
      },
    );
  }

  static const _floats = ['coin', 'giftbox', 'crystal', 'rose', 'star', 'heart', 'diamond', 'coinstack'];

  /// One object rising from below the screen to above it, turning as it goes.
  Widget _floating(int i, double t, Size s) {
    final far = i % 3 == 0;
    final size = (far ? 22 : 34 + (i * 7) % 22).toDouble();
    final seconds = (far ? 26 : 16 + (i * 5) % 10).toDouble();
    final p = ((t + (i * 3.3) % 20) / seconds) % 1;
    final y = p < .5 ? 1.10 - .65 * (p / .5) : .45 - .70 * ((p - .5) / .5);
    final sway = (i.isOdd ? 1 : -1) * (20 + i * 4) * (p < .5 ? p / .5 : (1 - p) / .5);
    final scale = p < .5 ? .8 + .2 * (p / .5) : 1 - .15 * ((p - .5) / .5);
    return Positioned(
      left: s.width * (((i * 37 + 11) % 92) / 100) + sway,
      top: s.height * y,
      child: Transform.rotate(
        angle: p * 2 * math.pi,
        child: Transform.scale(
          scale: scale,
          child: Image.asset('assets/ui/fl-${_floats[i]}.webp', width: size, height: size, opacity: AlwaysStoppedAnimation(far ? .25 : .45)),
        ),
      ),
    );
  }
}

/// Turning light rays, drifting star dust and (High) soft colour glows.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.t, {required this.glows});
  final double t;
  final bool glows;

  @override
  void paint(Canvas canvas, Size s) {
    if (glows) {
      _glow(canvas, const Offset(50, 90), 360, const Color(0xFF7C2CFF), .45, 16, const Offset(70, 60), 1.25);
      _glow(canvas, Offset(s.width - 10, 460), 320, const Color(0xFFA8792F), .35, 20, const Offset(70, 60), 1.25);
      _glow(canvas, Offset(80, s.height - 60), 280, const Color(0xFFB0154A), .30, 24, const Offset(70, 60), 1.25);
      _glow(canvas, Offset(s.width - 60, s.height * .28 + 150), 300, const Color(0xFFFF2D8F), .34, 14, const Offset(-60, 80), 1.25);
      _glow(canvas, Offset(50, s.height * .94 - 130), 260, const Color(0xFF1FB6FF), .32, 17, const Offset(70, -90), 1.2);
      _glow(canvas, Offset(s.width * .3 + 110, s.height * .5 + 110), 220, const Color(0xFFFFB020), .18, 20, const Offset(-60, 80), 1.25);
    }

    // rays: one full turn a minute, fading out from the centre
    final size = s.width * 1.6;
    final centre = Offset(s.width / 2, -s.height * .3 + size / 2);
    final radius = size * .42;
    final ray = Paint()..shader = const RadialGradient(colors: [Color(0x14FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCircle(center: centre, radius: radius));
    final turn = t / 60 * 2 * math.pi;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    for (var k = 0; k < 20; k++) {
      canvas.drawArc(rect, turn + k * math.pi / 10, math.pi / 30, true, ray);
    }

    // star dust: a repeating tile sliding down
    const tile = Size(220, 260);
    const dots = [
      (.20, .30, 1.5, Color(0xFFFFFFFF)),
      (.70, .60, 1.0, Color(0xFFFFD98A)),
      (.40, .80, 1.5, Color(0xFFC9A7FF)),
      (.85, .20, 1.0, Color(0xFFFFFFFF)),
      (.10, .70, 2.0, Color(0xFFFF9AD5)),
      (.55, .15, 1.0, Color(0xFFFFFFFF)),
    ];
    final slide = (t * s.height * .75 / 28) % tile.height;
    final dot = Paint();
    for (var y = -tile.height + slide; y < s.height; y += tile.height) {
      for (var x = 0.0; x < s.width; x += tile.width) {
        for (final d in dots) {
          dot.color = d.$4.withValues(alpha: .7);
          canvas.drawCircle(Offset(x + d.$1 * tile.width, y + d.$2 * tile.height), d.$3, dot);
        }
      }
    }
  }

  void _glow(Canvas canvas, Offset at, double size, Color color, double alpha, double seconds, Offset move, double grow) {
    // there and back again
    final p = (t / seconds) % 2;
    final k = Curves.easeInOut.transform(p < 1 ? p : 2 - p);
    final c = at + move * k;
    final r = (size / 2 + 55) * (1 + (grow - 1) * k);
    final paint = Paint()
      ..blendMode = BlendMode.screen
      ..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: alpha * .55), color.withValues(alpha: 0)], stops: const [0, .5, 1])
          .createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, paint);
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.t != t || old.glows != glows;
}

/// The Graphics quality card (Settings and game rules).
class FxCard extends StatelessWidget {
  const FxCard({super.key});
  static const _names = {'auto': 'Auto', 'low': 'Low', 'mid': 'Medium', 'high': 'High'};

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: Fx.pref,
        builder: (_, pref, __) => Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A1747), Color(0xFF160D28)]),
            border: Border.all(color: const Color(0x44FFD98A)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x22FFD98A), borderRadius: BorderRadius.circular(14)),
                child: const Text('🎨', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Graphics quality', style: jost(15, FontWeight.w800)),
                  Text('Low = smooth on any phone · High = full effects', style: jost(12, FontWeight.w500, const Color(0xFFB9A9D0))),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              for (final v in Fx.choices)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Semantics(
                      button: true,
                      selected: v == pref,
                      child: Tap(
                        onTap: () => Fx.set(v),
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            color: v == pref ? null : const Color(0x66000000),
                            gradient: v == pref ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE7A8), Color(0xFFC98F34)]) : null,
                            border: Border.all(color: v == pref ? Colors.transparent : const Color(0x55FFD98A)),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(v == 'auto' ? 'Auto (${_names[Fx.auto]})' : _names[v]!, style: jost(12.5, FontWeight.w800, v == pref ? const Color(0xFF2A1700) : const Color(0xFFF3DFC0))),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      );
}
