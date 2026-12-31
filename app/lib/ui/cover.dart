// The profile cover photo: the banner on a profile and the screen where it is chosen and framed.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'kit.dart';
import 'tokens.dart';

/// Width to height of a cover photo (the shape of a Facebook cover).
const double coverAspect = 820 / 312;

/// Banner with [head] (buttons) over it and [hero] (the photo or the couple) half on it.
class CoverTop extends StatelessWidget {
  const CoverTop({super.key, required this.cover, required this.head, required this.hero, required this.heroHeight});
  final Widget cover;
  final Widget head;
  final Widget hero;
  final double heroHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final h = box.maxWidth / coverAspect;
        return SizedBox(
          width: box.maxWidth,
          height: h + heroHeight / 2,
          child: Stack(children: [
            Positioned(left: 0, right: 0, top: 0, height: h, child: cover),
            Positioned(left: 0, right: 0, top: h - heroHeight / 2, height: heroHeight, child: Center(child: hero)),
            Positioned(left: 14, right: 14, top: 10, child: head),
          ]),
        );
      });
}

/// The part of a picture that shows in the frame: the frame is always filled, never past an edge.
Rect coverCrop(Size image, double zoom, Offset center) {
  var w = image.width, h = image.width / coverAspect;
  if (h > image.height) {
    h = image.height;
    w = h * coverAspect;
  }
  w /= zoom;
  h /= zoom;
  final x = center.dx.clamp(w / 2, image.width - w / 2);
  final y = center.dy.clamp(h / 2, image.height - h / 2);
  return Rect.fromCenter(center: Offset(x.toDouble(), y.toDouble()), width: w, height: h);
}

/// The chosen part of the picture as a PNG.
Future<Uint8List> renderCover(ui.Image image, Rect src, {int width = 1230}) async {
  final w = math.min(width, src.width.round()).clamp(1, width);
  final h = math.max(1, (w / coverAspect).round());
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImageRect(image, src, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.high);
  final picture = rec.endRecording();
  final out = await picture.toImage(w, h);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.image, this.src);
  final ui.Image image;
  final Rect src;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(image, src, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    final line = Paint()..color = const Color(0x55FFFFFF);
    for (var i = 1; i < 3; i++) {
      canvas.drawRect(Rect.fromLTWH(size.width * i / 3, 0, 1, size.height), line);
      canvas.drawRect(Rect.fromLTWH(0, size.height * i / 3, size.width, 1), line);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.image != image || old.src != src;
}

/// Pick a photo, drag and zoom it into the frame, save. Also removes the cover.
class CoverScreen extends StatefulWidget {
  const CoverScreen({super.key, this.current, this.initial, required this.pick, required this.onSave, this.onRemove});

  /// the cover in use now, if any
  final Widget? current;

  /// a photo already chosen in the gallery
  final Uint8List? initial;
  final Future<Uint8List?> Function() pick;
  final Future<bool> Function(Uint8List png) onSave;
  final Future<bool> Function()? onRemove;

  @override
  State<CoverScreen> createState() => _CoverScreenState();
}

class _CoverScreenState extends State<CoverScreen> {
  ui.Image? _image;
  double _zoom = 1, _zoomStart = 1;
  Offset _center = Offset.zero;
  bool _busy = false;

  static const double _maxZoom = 4;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) _show(widget.initial!);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _show(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return frame.image.dispose();
      setState(() {
        _image?.dispose();
        _image = frame.image;
        _zoom = 1;
        _center = Offset(frame.image.width / 2, frame.image.height / 2);
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Could not open that photo')));
    }
  }

  Size get _size => Size(_image!.width.toDouble(), _image!.height.toDouble());

  Future<void> _other() async {
    final b = await widget.pick();
    if (b != null) await _show(b);
  }

  Future<void> _run(Future<bool> Function() job) async {
    setState(() => _busy = true);
    final ok = await job();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  Widget _button(String label, IconData icon, Color color, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Tap(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(16)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(label, style: jost(14, FontWeight.w700, color)),
            ]),
          ),
        ),
      );

  Widget _frame() {
    final image = _image;
    if (image == null) {
      return AspectRatio(
        aspectRatio: coverAspect,
        child: widget.current ?? const ColoredBox(color: Color(0x14FFFFFF), child: Icon(Icons.image_outlined, color: U.mute, size: 40)),
      );
    }
    return LayoutBuilder(builder: (context, box) {
      final src = coverCrop(_size, _zoom, _center);
      return GestureDetector(
        onScaleStart: (_) => _zoomStart = _zoom,
        onScaleUpdate: (d) => setState(() {
          _zoom = (_zoomStart * d.scale).clamp(1.0, _maxZoom);
          final now = coverCrop(_size, _zoom, _center);
          // the picture follows the finger
          _center = now.center - d.focalPointDelta * (now.width / box.maxWidth);
          _center = coverCrop(_size, _zoom, _center).center;
        }),
        child: SizedBox(
          width: box.maxWidth,
          height: box.maxWidth / coverAspect,
          child: CustomPaint(
            foregroundPainter: _Edge(),
            painter: _CropPainter(image, src),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _image != null && !_busy;
    return Scaffold(
      backgroundColor: const Color(0xFF141016),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: U.maxWidth),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 14, 0),
                child: Row(children: [
                  IconButton(tooltip: 'Close', onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close, color: U.ink)),
                  Expanded(child: Text('Cover photo', textAlign: TextAlign.center, style: jost(18, FontWeight.w800))),
                  Tap(
                    onTap: ready ? () => _run(() async => widget.onSave(await renderCover(_image!, coverCrop(_size, _zoom, _center)))) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: ready ? const Color(0xFF22C39A) : const Color(0x33FFFFFF)),
                      child: Text(_busy ? '…' : 'Save', style: jost(13, FontWeight.w800, Colors.white)),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(children: [
                      if (_image != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Drag and zoom to adjust', style: jost(13, FontWeight.w500, U.mute))),
                      _frame(),
                      if (_image != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                          child: Row(children: [
                            const Icon(Icons.remove, color: U.mute),
                            Expanded(child: Slider(value: _zoom, min: 1, max: _maxZoom, activeColor: const Color(0xFFFFE3A0), onChanged: (v) => setState(() => _zoom = v))),
                            const Icon(Icons.add, color: U.mute),
                          ]),
                        ),
                    ]),
                  ),
                ),
              ),
              _button(_image == null && widget.current == null ? 'Choose a photo' : 'Choose another photo', Icons.photo_library_outlined, U.ink, _busy ? null : _other),
              if (widget.onRemove != null) _button('Remove cover', Icons.delete_outline, const Color(0xFFFF8A8A), _busy ? null : () => _run(widget.onRemove!)),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Edge extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
        (Offset.zero & size).deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFE3A0),
      );
  @override
  bool shouldRepaint(_Edge old) => false;
}
