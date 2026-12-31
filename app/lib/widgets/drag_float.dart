import 'package:flutter/material.dart';

/// A floating room button (rocket, games) the person can drag anywhere on the screen.
/// Put it in a Positioned.fill inside the room Stack; only the button itself takes touches.
/// The spot is remembered while the app runs (per [id]).
class DragFloat extends StatefulWidget {
  const DragFloat({super.key, required this.id, required this.child, required this.start, this.size = const Size(64, 80), this.snap = false});

  /// when let go it slides to the nearer side of the screen
  final bool snap;
  final String id;
  final Widget child;

  /// where it starts, from the screen size (top-left corner of the button)
  final Offset Function(Size screen) start;

  /// rough size of the button, to keep it on screen
  final Size size;

  static final Map<String, Offset> _saved = {};

  @override
  State<DragFloat> createState() => _DragFloatState();
}

class _DragFloatState extends State<DragFloat> {
  Offset? _pos;
  bool _dragging = false;

  Offset _clamp(Offset o, Size s) {
    final pad = MediaQuery.paddingOf(context);
    return Offset(
      o.dx.clamp(0.0, (s.width - widget.size.width).clamp(0.0, double.infinity)),
      o.dy.clamp(pad.top + 50, (s.height - widget.size.height - pad.bottom - 56).clamp(pad.top + 50, double.infinity)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final s = Size(box.maxWidth, box.maxHeight);
      final pos = _clamp(_pos ?? DragFloat._saved[widget.id] ?? widget.start(s), s);
      return Stack(children: [
        Positioned(
          left: pos.dx,
          top: pos.dy,
          child: GestureDetector(
            onPanStart: (_) => setState(() => _dragging = true),
            onPanUpdate: (d) => setState(() => _pos = _clamp(pos + d.delta, s)),
            onPanEnd: (_) => setState(() {
              _dragging = false;
              var p = _pos;
              if (p == null) return;
              if (widget.snap) p = _pos = Offset(p.dx + widget.size.width / 2 < s.width / 2 ? 0 : s.width - widget.size.width, p.dy);
              DragFloat._saved[widget.id] = p;
            }),
            child: AnimatedScale(scale: _dragging ? 1.12 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
          ),
        ),
      ]);
    });
  }
}
