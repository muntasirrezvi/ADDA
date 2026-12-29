import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../services/api.dart';

/// A small double heart between two seats when a CP couple sits side by side.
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
  List<Rect> _hearts = const [];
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

  /// after the seats are laid out: put a heart half way between each couple that sits together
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

    final out = <Rect>[];
    for (final (a, b) in _pairs) {
      final sa = seatOf[a], sb = seatOf[b];
      if (sa == null || sb == null || !CpHearts.neighbours(sa, sb, widget.ring)) continue;
      final ra = rectOf(sa), rb = rectOf(sb);
      if (ra == null || rb == null) continue;
      // the end of one row and the start of the next are not side by side
      if (widget.ring == 0 && (ra.center.dy - rb.center.dy).abs() > 14) continue;
      final w = (min(ra.width, rb.width) * .44).clamp(22.0, 36.0);
      out.add(Rect.fromCenter(center: Offset.lerp(ra.center, rb.center, .5)!, width: w, height: w * .84));
    }
    if (out.length != _hearts.length || Iterable<int>.generate(out.length).any((i) => out[i] != _hearts[i])) {
      setState(() => _hearts = out);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _place());
    return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      widget.child,
      for (final r in _hearts)
        Positioned.fromRect(
          rect: r,
          child: IgnorePointer(child: Image.asset('assets/ui/x-cphearts.webp', fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
        ),
    ]);
  }
}
