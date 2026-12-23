// Shared pieces of the approved design used by several screens.
import 'package:flutter/material.dart';

import 'tokens.dart';

/// The soft purple panel with a thin glowing edge.
BoxDecoration panel([double radius = 22]) => BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xE62A1747), Color(0xE6160D28), Color(0xE60F0A1C)], stops: [0, .55, 1]),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0x40B27CFF)),
      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 8), spreadRadius: -8)],
    );

/// A rich card in one colour, darker towards the bottom (game tiles, balance tiles).
BoxDecoration tint(Color c, [double radius = 22]) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.withValues(alpha: .92), Color.lerp(c, U.bg, .7)!]),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0x2EFFFFFF)),
      boxShadow: [BoxShadow(color: c.withValues(alpha: .45), blurRadius: 18, offset: const Offset(0, 10), spreadRadius: -10)],
    );

/// The gold pill on price and action buttons.
class GoldPill extends StatelessWidget {
  const GoldPill(this.label, {super.key, this.size = 13});
  final String label;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(14)),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: jost(size, FontWeight.w800, U.dark, 1.3))),
      );
}
