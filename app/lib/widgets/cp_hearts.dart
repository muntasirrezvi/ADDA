import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';

/// When a CP couple sits side by side: a 3D heart between their seats, tied to both with coloured ropes.
class CpHearts extends StatefulWidget {
  const CpHearts({super.key, required this.seated, required this.seatKeys, required this.child, this.ring = 0, this.pairs});

  /// seat number → the person on it
  final Map<int, String> seated;
  /// the widget of each seat's photo, used to find where it is on screen
  final Map<int, GlobalKey> seatKeys;
  /// number of seats when they sit in a circle (the last one is next to No.1), otherwise 0
  final int ring;
  /// fixed couples (screenshot tests); normally read from the server
  final List<(String, String)>? pairs;
  final Widget child;

  /// Seats that are neighbours by number: No.n and No.n+1, the host and the Super Mic.
  static bool neighbours(int a, int b, int ring) {
    final (x, y) = a < b ? (a, b) : (b, a);
    return (x == 0 && y == 99) || (x > 0 && y - x == 1) || (ring > 2 && x == 1 && y == ring);
  }

  @override
  State<CpHearts> createState() => _CpHeartsState();
}

class _CpHeartsState extends State<CpHearts> {
  List<(String, String)> _pairs = const [];
  List<_Bond> _bonds = const [];
  String _asked = '';
  Timer? _again;

  @override
  void initState() {
    super.initState();
    _load();
    // two people can become CP while they are already sitting
    if (widget.pairs == null) _again = Timer.periodic(const Duration(seconds: 30), (_) => _load(force: true));
  }

  @override
  void didUpdateWidget(CpHearts old) {
    super.didUpdateWidget(old);
    _load();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (widget.pairs != null) {
      _pairs = widget.pairs!;
      return;
    }
    final ids = widget.seated.values.toSet().toList()..sort();
    final key = ids.join(',');
    if (!force && key == _asked) return;
    _asked = key;
    if (ids.length < 2) return;
    try {
      final rows = await db.from('relationships').select('from_id,to_id').eq('kind', 'cp').eq('status', 'accepted').inFilter('from_id', ids).inFilter('to_id', ids);
      if (mounted) setState(() => _pairs = [for (final r in rows) ('${r['from_id']}', '${r['to_id']}')]);
    } catch (_) {
      _asked = ''; // try again with the next change
    }
  }

  /// after the seats are laid out: find each couple that sits together
  void _place() {
    if (!mounted) return;
    final base = context.findRenderObject() as RenderBox?;
    if (base == null || !base.hasSize) return;
    final seatOf = {for (final e in widget.seated.entries) e.value: e.key};
    Rect? rectOf(int seat) {
      final box = widget.seatKeys[seat]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      return box.localToGlobal(Offset.zero, ancestor: base) & box.size;
    }

    final out = <_Bond>[];
    for (final (a, b) in _pairs) {
      final sa = seatOf[a], sb = seatOf[b];
      if (sa == null || sb == null || !CpHearts.neighbours(sa, sb, widget.ring)) continue;
      final ra = rectOf(sa), rb = rectOf(sb);
      if (ra == null || rb == null) continue;
      // the end of one row and the start of the next are not side by side
      if (widget.ring == 0 && (ra.center.dy - rb.center.dy).abs() > 14) continue;
      out.add(ra.center.dx <= rb.center.dx ? _Bond(ra, rb) : _Bond(rb, ra));
    }
    if (out.length != _bonds.length || Iterable<int>.generate(out.length).any((i) => out[i] != _bonds[i])) {
      setState(() => _bonds = out);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _place());
    return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      widget.child,
      for (final b in _bonds) Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: _CpBondView(bond: b)))),
    ]);
  }
}

/// A couple sitting together: the two seat photos the ropes are tied to.
class _Bond {
  const _Bond(this.left, this.right);
  final Rect left, right;
  @override
  bool operator ==(Object other) => other is _Bond && other.left == left && other.right == right;
  @override
  int get hashCode => Object.hash(left, right);
}

/// The 3D heart half way between the two, swinging and beating, with a coloured rope from each of them.
class _CpBondView extends StatefulWidget {
  const _CpBondView({required this.bond});
  final _Bond bond;
  @override
  State<_CpBondView> createState() => _CpBondViewState();
}

class _CpBondViewState extends State<_CpBondView> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.bond.left, r = widget.bond.right;
    final size = min(l.width, r.width);
    final w = (size * .62).clamp(28.0, 40.0);
    final mid = Offset.lerp(l.center, r.center, .5)!;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final a = _t.value * 2 * pi;
        final at = mid + Offset(sin(a) * 1.8, sin(a * 2) * 2.4 + size * .08);
        // two quick beats, then rest
        double beat(double from) {
          final x = (_t.value * 2 - from) % 1;
          return x < .16 ? sin(x / .16 * pi) : 0;
        }

        final scale = 1 + .13 * beat(0) + .09 * beat(.2);
        final tilt = sin(a) * .09;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fromRect(
            rect: Rect.fromCenter(center: at, width: w * 1.16, height: w * 1.16),
            child: Transform.rotate(
              angle: tilt,
              child: Transform.scale(scale: scale, child: Image.asset('assets/ui/x-cpheart3d.webp', filterQuality: FilterQuality.medium)),
            ),
          ),
          Positioned.fill(child: CustomPaint(painter: _RopePainter(l, r, at, w, _t.value))),
        ]);
      },
    );
  }
}

/// Twisted two-colour ropes from each person to the two sides of the heart.
class _RopePainter extends CustomPainter {
  _RopePainter(this.left, this.right, this.heart, this.width, this.t);
  final Rect left, right;
  final Offset heart;
  final double width, t;

  @override
  void paint(Canvas canvas, Size size) {
    _rope(canvas, left, 1, const Color(0xFFFF3D7F), const Color(0xFFFFD36B), 0);
    _rope(canvas, right, -1, const Color(0xFF7C4DFF), const Color(0xFF45E0FF), .5);
  }

  /// [dir] is 1 for the person on the left, -1 for the one on the right.
  void _rope(Canvas canvas, Rect seat, double dir, Color a, Color b, double phase) {
    final d = min(seat.width, seat.height);
    // from the top of the photo, arching up and down into the heart, so the rope stays in sight
    // even when the seats are close together
    final from = seat.center + Offset(dir * d * .25, -d * .31);
    final to = heart + Offset(-dir * width * .11, -width * .27);
    final gap = (to.dx - from.dx).abs();
    final top = min(from.dy, to.dy) - d * .34 + sin((t + phase) * 2 * pi) * 2.2;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(from.dx + dir * gap * .15, top, to.dx - dir * gap * .15, top, to.dx, to.dy);
    final thick = (d * .09).clamp(3.6, 5.2);
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = c;
    canvas.drawPath(path.shift(const Offset(0, 2)), stroke(const Color(0x66000000), thick + 1)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.drawPath(path, stroke(Color.lerp(a, Colors.black, .45)!, thick + 1.4));
    canvas.drawPath(path, stroke(a, thick));
    for (final m in path.computeMetrics()) {
      // the twist: slanted turns of the second colour
      for (var s = thick * .8; s < m.length - thick * .5; s += thick * 1.5) {
        final tan = m.getTangentForOffset(s)!;
        final along = tan.vector, across = Offset(-along.dy, along.dx);
        final half = along * thick * .32 + across * thick * .46;
        canvas.drawLine(tan.position - half, tan.position + half, stroke(b, thick * .52));
      }
      // light on the top of the rope, and a spark running to the heart
      canvas.drawPath(path.shift(Offset(0, -thick * .24)), stroke(const Color(0x8CFFFFFF), thick * .2));
      final spark = m.getTangentForOffset(m.length * ((t * 2 + phase) % 1))!.position;
      canvas.drawCircle(spark, thick * .75, Paint()..color = const Color(0xCCFFFFFF)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
    }
    // gold rings where the rope is tied
    for (final p in [from, to]) {
      canvas.drawCircle(p, thick * .62, stroke(const Color(0xFF8A5A10), thick * .6));
      canvas.drawCircle(p, thick * .62, stroke(const Color(0xFFFFD36B), thick * .36));
    }
  }

  @override
  bool shouldRepaint(_RopePainter old) => old.t != t || old.heart != heart || old.left != left || old.right != right;
}
