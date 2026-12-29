import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';

/// When a CP couple sits side by side: the animated CP hearts between their seats.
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

/// A couple sitting together: their two seat photos.
class _Bond {
  const _Bond(this.left, this.right);
  final Rect left, right;
  @override
  bool operator ==(Object other) => other is _Bond && other.left == left && other.right == right;
  @override
  int get hashCode => Object.hash(left, right);
}

/// The CP hearts half way between the two: floating, swaying and beating, with sparkles around them.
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
    final w = (min(l.width, r.width) * .66).clamp(28.0, 44.0);
    final h = w * .84;
    final mid = Offset.lerp(l.center, r.center, .5)!;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final a = _t.value * 2 * pi;
        // two quick beats, then rest
        double beat(double from) {
          final x = (_t.value * 2 - from) % 1;
          return x < .18 ? sin(x / .18 * pi) : 0;
        }

        final scale = 1 + .14 * beat(0) + .09 * beat(.22);
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: _SparklePainter(mid, w, _t.value))),
          Positioned.fromRect(
            rect: Rect.fromCenter(center: mid + Offset(0, sin(a) * 3), width: w, height: h),
            child: Transform.rotate(
              angle: sin(a) * .1,
              child: Transform.scale(scale: scale, child: Image.asset('assets/ui/x-cphearts.webp', fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
            ),
          ),
        ]);
      },
    );
  }
}

/// A soft glow behind the hearts and small four-point stars that twinkle in turn around them.
class _SparklePainter extends CustomPainter {
  _SparklePainter(this.mid, this.width, this.t);
  final Offset mid;
  final double width, t;

  /// place around the middle (in heart widths), size, when it twinkles, colour
  static const _stars = [
    (-.60, -.34, .13, .00, Color(0xFFFFF1B8)),
    (.58, -.42, .10, .30, Color(0xFFFFFFFF)),
    (.66, .18, .12, .55, Color(0xFFFF9EC4)),
    (-.52, .34, .09, .75, Color(0xFFFFFFFF)),
    (.04, -.62, .08, .45, Color(0xFFFF9EC4)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final pulse = .5 + .5 * sin(t * 4 * pi);
    canvas.drawCircle(mid, width * .42, Paint()..color = Color.fromRGBO(255, 79, 154, .18 + .14 * pulse)..maskFilter = MaskFilter.blur(BlurStyle.normal, width * .2));
    for (final (dx, dy, r, at, color) in _stars) {
      final x = (t * 2 + at) % 1;
      final k = x < .6 ? sin(x / .6 * pi) : 0.0;
      if (k <= 0) continue;
      final c = mid + Offset(dx * width, dy * width - x * width * .12);
      final s = r * width * (.4 + .6 * k);
      final star = Path()
        ..moveTo(c.dx, c.dy - s)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s)
        ..close();
      canvas.drawPath(star, Paint()..color = color.withOpacity(k));
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.t != t || old.mid != mid || old.width != width;
}
