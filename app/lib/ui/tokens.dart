// Colours, type and shared pieces of the approved "Adda 3D" design. Sizes are the prototype's CSS px.
import 'motion.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

class U {
  static const bg = Color(0xFF07060A);
  static const ink = Color(0xFFF6EFE3);
  static const mute = Color(0xFFA69B8B);
  static const gold = Color(0xFFE8C47C);
  static const ruby = Color(0xFFFF4F7B);
  static const dark = Color(0xFF231604);
  /// the app column never grows wider than this (tablets, foldables)
  static const maxWidth = 430.0;
  static const gg = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF1C9), gold, Color(0xFFA8792F)], stops: [0, .45, 1]);
  static const gbtn = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF6D6), Color(0xFFF4CF7D), Color(0xFFD9A441), Color(0xFFB07A2A)], stops: [0, .38, .62, 1]);
  static const gbtnShadow = [
    BoxShadow(color: Color(0xCCFFB94D), offset: Offset(0, 14), blurRadius: 26, spreadRadius: -8),
    BoxShadow(color: Color(0xFF7A4F17), offset: Offset(0, 5)),
  ];
}

/// The CSS `linear-gradient(<deg>deg, …)`.
LinearGradient cssGradient(double deg, List<Color> colors, [List<double>? stops]) {
  final r = deg * math.pi / 180;
  final d = Alignment(math.sin(r), -math.cos(r));
  return LinearGradient(begin: -d, end: d, colors: colors, stops: stops);
}

TextStyle jost(double size, [FontWeight w = FontWeight.w400, Color color = U.ink, double height = 1.45]) =>
    TextStyle(fontFamily: 'Jost', fontSize: size, fontWeight: w, color: color, height: height, leadingDistribution: TextLeadingDistribution.even, decoration: TextDecoration.none);

TextStyle cinzel(double size, [Color color = U.ink, double height = 1.1]) =>
    TextStyle(fontFamily: 'Cinzel', fontSize: size, fontWeight: FontWeight.w700, color: color, height: height, leadingDistribution: TextLeadingDistribution.even);

/// Small press-down feedback.
class Tap extends StatefulWidget {
  const Tap({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedScale(scale: _down ? .93 : 1, duration: const Duration(milliseconds: 160), curve: _down ? Curves.easeOut : const Cubic(.3, 1.6, .5, 1), child: widget.onTap == null ? widget.child : Ripple(child: widget.child)),
        ),
      );
}

/// Repeats 0→1 and hands the value to [builder].
class Loop extends StatefulWidget {
  const Loop({super.key, required this.seconds, required this.builder, this.child, this.reverse = false});
  final double seconds;
  final bool reverse;
  final Widget? child;
  final Widget Function(BuildContext, double, Widget?) builder;
  @override
  State<Loop> createState() => _LoopState();
}

class _LoopState extends State<Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: (widget.seconds * 1000).round()))..repeat(reverse: widget.reverse);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _c, child: widget.child, builder: (c, child) => widget.builder(c, _c.value, child));
}
