import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Makes every screen fit every device. The screens are drawn for a phone that is
/// 390 wide and at least 700 tall; on anything smaller the whole app is scaled down,
/// on anything bigger it is scaled up, and on tablets it sits in a centred column.
class FitSpec {
  const FitSpec(this.scale, this.width, this.height);
  /// how much bigger (or smaller) than the drawing everything is shown
  final double scale;
  /// the size the screens are laid out in
  final double width, height;

  static FitSpec of(Size screen) {
    final w = screen.width, h = screen.height;
    if (w <= 0 || h <= 0) return const FitSpec(1, 390, 700);
    final tablet = math.min(w, h) >= 600;
    final scale = tablet ? math.min(w / 430, h / 760).clamp(1.0, 1.5) : math.max(.55, math.min(w / 390, h / 700));
    return FitSpec(scale, math.min(w / scale, tablet ? 480 : 520), h / scale);
  }
}

class FitScreen extends StatelessWidget {
  const FitScreen({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final f = FitSpec.of(mq.size);
    final side = math.max(0.0, (mq.size.width - f.width * f.scale) / 2);
    // system bars and keyboard, in the drawing's own units; side bars already covered by the empty margin don't count
    EdgeInsets inner(EdgeInsets e) => EdgeInsets.fromLTRB(math.max(0, e.left - side) / f.scale, e.top / f.scale, math.max(0, e.right - side) / f.scale, e.bottom / f.scale);
    return ColoredBox(
      color: const Color(0xFF07060A),
      child: Center(
        child: SizedBox(
          width: f.width * f.scale,
          height: mq.size.height,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: f.width,
              height: f.height,
              child: MediaQuery(
                data: mq.copyWith(
                  size: Size(f.width, f.height),
                  devicePixelRatio: mq.devicePixelRatio * f.scale,
                  padding: inner(mq.padding),
                  viewPadding: inner(mq.viewPadding),
                  viewInsets: inner(mq.viewInsets),
                  textScaler: mq.textScaler.clamp(minScaleFactor: .9, maxScaleFactor: 1.1),
                ),
                child: ClipRect(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
