// A small SVGA 2.x player written for Adda (no extra package).
//
// SVGA is the gift / entrance animation format used by voice-party apps. A 2.x file is a
// zlib-compressed protobuf "MovieEntity": a canvas size, fps, frame count, a set of PNG pictures,
// sprites (each picture's position / size / transform / alpha for every frame) and optional sounds.
// We draw the bitmap sprites; vector shapes and masks are skipped (rare in gift files).
import 'dart:async';
import 'dart:math' as math;
import 'dart:io' show ZLibCodec, File;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../services/room_sound.dart';

// ------------------------------------------------------------------ SVG path (sprite clip masks)
/// Reads an SVG path string (M L H V C S Q T Z, absolute and relative) into a Flutter [Path].
Path svgPath(String d) {
  final path = Path();
  final tok = RegExp(r'[MmLlHhVvCcSsQqTtZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = 'M';
  var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0, lcx = 0.0, lcy = 0.0;
  var last = '';
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double n() => double.tryParse(tok[i++]) ?? 0;
  while (i < tok.length) {
    if (isCmd(tok[i])) cmd = tok[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? cx : 0.0, oy = rel ? cy : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        cx = n() + ox;
        cy = n() + oy;
        path.moveTo(cx, cy);
        sx = cx;
        sy = cy;
        cmd = rel ? 'l' : 'L';
      case 'L':
        cx = n() + ox;
        cy = n() + oy;
        path.lineTo(cx, cy);
      case 'H':
        cx = n() + ox;
        path.lineTo(cx, cy);
      case 'V':
        cy = n() + oy;
        path.lineTo(cx, cy);
      case 'C':
        final x1 = n() + ox, y1 = n() + oy, x2 = n() + ox, y2 = n() + oy;
        cx = n() + ox;
        cy = n() + oy;
        path.cubicTo(x1, y1, x2, y2, cx, cy);
        lcx = x2;
        lcy = y2;
      case 'S':
        final x1 = 'CcSs'.contains(last) ? 2 * cx - lcx : cx, y1 = 'CcSs'.contains(last) ? 2 * cy - lcy : cy;
        final x2 = n() + ox, y2 = n() + oy;
        cx = n() + ox;
        cy = n() + oy;
        path.cubicTo(x1, y1, x2, y2, cx, cy);
        lcx = x2;
        lcy = y2;
      case 'Q':
        lcx = n() + ox;
        lcy = n() + oy;
        cx = n() + ox;
        cy = n() + oy;
        path.quadraticBezierTo(lcx, lcy, cx, cy);
      case 'T':
        lcx = 'QqTt'.contains(last) ? 2 * cx - lcx : cx;
        lcy = 'QqTt'.contains(last) ? 2 * cy - lcy : cy;
        cx = n() + ox;
        cy = n() + oy;
        path.quadraticBezierTo(lcx, lcy, cx, cy);
      case 'Z':
        path.close();
        cx = sx;
        cy = sy;
        if (i < tok.length && !isCmd(tok[i])) i++; // stray number after Z
      default:
        i++;
    }
    last = cmd;
  }
  return path;
}

// ------------------------------------------------------------------ protobuf reading
class _Pb {
  _Pb(this.b);
  final Uint8List b;
  int i = 0;
  bool get more => i < b.length;

  int varint() {
    var r = 0, s = 0;
    while (true) {
      final c = b[i++];
      r |= (c & 0x7f) << s;
      if (c < 0x80) return r;
      s += 7;
    }
  }

  /// next field: (number, wire type)
  (int, int) key() {
    final k = varint();
    return (k >> 3, k & 7);
  }

  Uint8List bytes() {
    final l = varint();
    final v = Uint8List.sublistView(b, i, i + l);
    i += l;
    return v;
  }

  double float() {
    final v = ByteData.sublistView(b, i, i + 4).getFloat32(0, Endian.little);
    i += 4;
    return v;
  }

  void skip(int t) {
    switch (t) {
      case 0:
        varint();
      case 1:
        i += 8;
      case 2:
        i += varint();
      case 5:
        i += 4;
      default:
        throw const FormatException('bad SVGA data');
    }
  }
}

class SvgaFrame {
  double alpha = 0;
  String clip = '';
  Path? _clipPath;
  Path? get clipPath => clip.isEmpty ? null : (_clipPath ??= svgPath(clip));
  double x = 0, y = 0, w = 0, h = 0;
  double a = 1, b = 0, c = 0, d = 1, tx = 0, ty = 0;
}

class SvgaSprite {
  String imageKey = '';
  final frames = <SvgaFrame>[];
}

class SvgaAudio {
  String key = '';
  int startFrame = 0;
  int startTime = 0;
}

/// The parsed file, without decoding the pictures (pure Dart, testable).
class SvgaData {
  String version = '';
  double width = 0, height = 0;
  int fps = 20, frames = 0;
  final images = <String, Uint8List>{};
  final sprites = <SvgaSprite>[];
  final audios = <SvgaAudio>[];

  Duration get duration => Duration(milliseconds: fps <= 0 ? 0 : (frames * 1000 / fps).round());

  static SvgaData parse(Uint8List file) {
    if (file.length > 2 && file[0] == 0x50 && file[1] == 0x4B) {
      throw const FormatException('Old SVGA 1.x files are not supported — export as SVGA 2.x');
    }
    final raw = Uint8List.fromList(ZLibCodec().decode(file));
    final m = SvgaData();
    final p = _Pb(raw);
    while (p.more) {
      final (f, t) = p.key();
      if (f == 1 && t == 2) {
        m.version = String.fromCharCodes(p.bytes());
      } else if (f == 2 && t == 2) {
        final q = _Pb(p.bytes());
        while (q.more) {
          final (g, u) = q.key();
          if (g == 1 && u == 5) {
            m.width = q.float();
          } else if (g == 2 && u == 5) {
            m.height = q.float();
          } else if (g == 3 && u == 0) {
            m.fps = q.varint();
          } else if (g == 4 && u == 0) {
            m.frames = q.varint();
          } else {
            q.skip(u);
          }
        }
      } else if (f == 3 && t == 2) {
        final q = _Pb(p.bytes());
        String? k;
        Uint8List? v;
        while (q.more) {
          final (g, u) = q.key();
          if (g == 1 && u == 2) {
            k = String.fromCharCodes(q.bytes());
          } else if (g == 2 && u == 2) {
            v = q.bytes();
          } else {
            q.skip(u);
          }
        }
        if (k != null && v != null) m.images[k] = v;
      } else if (f == 4 && t == 2) {
        m.sprites.add(_sprite(p.bytes()));
      } else if (f == 5 && t == 2) {
        final q = _Pb(p.bytes());
        final a = SvgaAudio();
        while (q.more) {
          final (g, u) = q.key();
          if (g == 1 && u == 2) {
            a.key = String.fromCharCodes(q.bytes());
          } else if (g == 2 && u == 0) {
            a.startFrame = q.varint();
          } else if (g == 4 && u == 0) {
            a.startTime = q.varint();
          } else {
            q.skip(u);
          }
        }
        m.audios.add(a);
      } else {
        p.skip(t);
      }
    }
    if (m.width <= 0 || m.height <= 0 || m.frames <= 0) throw const FormatException('empty SVGA file');
    return m;
  }

  static SvgaSprite _sprite(Uint8List b) {
    final s = SvgaSprite();
    final p = _Pb(b);
    while (p.more) {
      final (f, t) = p.key();
      if (f == 1 && t == 2) {
        s.imageKey = String.fromCharCodes(p.bytes());
      } else if (f == 2 && t == 2) {
        final fr = SvgaFrame();
        final q = _Pb(p.bytes());
        while (q.more) {
          final (g, u) = q.key();
          if (g == 1 && u == 5) {
            fr.alpha = q.float();
          } else if (g == 4 && u == 2) {
            fr.clip = String.fromCharCodes(q.bytes());
          } else if ((g == 2 || g == 3) && u == 2) {
            final r = _Pb(q.bytes());
            while (r.more) {
              final (h, w) = r.key();
              if (w != 5) {
                r.skip(w);
                continue;
              }
              final v = r.float();
              if (g == 2) {
                switch (h) {
                  case 1:
                    fr.x = v;
                  case 2:
                    fr.y = v;
                  case 3:
                    fr.w = v;
                  case 4:
                    fr.h = v;
                }
              } else {
                switch (h) {
                  case 1:
                    fr.a = v;
                  case 2:
                    fr.b = v;
                  case 3:
                    fr.c = v;
                  case 4:
                    fr.d = v;
                  case 5:
                    fr.tx = v;
                  case 6:
                    fr.ty = v;
                }
              }
            }
          } else {
            q.skip(u);
          }
        }
        s.frames.add(fr);
      } else {
        p.skip(t);
      }
    }
    return s;
  }
}

/// A ready-to-draw movie: parsed data + decoded pictures.
class SvgaMovie {
  SvgaMovie._(this.data, this.pictures);
  final SvgaData data;
  final Map<String, ui.Image> pictures;
  /// large full-screen animation: not kept in memory after it played
  bool isBig = false;

  /// free everything kept (called when Android says memory is low)
  static void clearCache() => _cache.clear();

  static final _cache = <String, Future<SvgaMovie>>{};

  /// [source] is an asset path (assets/...) or an https URL. Results are cached (a few at a time).
  static Future<SvgaMovie> load(String source) {
    final hit = _cache.remove(source);
    if (hit != null) {
      _cache[source] = hit; // most recent last
      return hit;
    }
    final f = _load(source);
    _cache[source] = f;
    // forget failed loads so they can be tried again; big ones are not kept either (the player holds its own copy)
    unawaited(f.then<void>((m) {
      if (m.isBig) _cache.remove(source);
    }, onError: (Object _) {
      _cache.remove(source);
    }));
    while (_cache.length > 5) {
      _cache.remove(_cache.keys.first);
    }
    return f;
  }

  static Future<SvgaMovie> _load(String source) async {
    var big = false;
    final Uint8List bytes;
    if (source.startsWith('http')) {
      final r = await http.get(Uri.parse(source)).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw Exception('download failed');
      bytes = r.bodyBytes;
    } else {
      bytes = (await rootBundle.load(source)).buffer.asUint8List();
    }
    final data = await compute(SvgaData.parse, bytes);
    final pics = <String, ui.Image>{};
    // read the picture sizes first (cheap) so a huge animation can be decoded a bit smaller:
    // big full-screen SVGAs can need 50+ MB of memory at full size, too much for old phones
    final descs = <String, ui.ImageDescriptor>{};
    var bytesNeeded = 0;
    for (final e in data.images.entries) {
      final v = e.value;
      // pictures are PNG/JPEG/WebP; sounds (mp3) share the same table and are skipped here
      final isPic = v.length > 4 &&
          ((v[0] == 0x89 && v[1] == 0x50) || (v[0] == 0xFF && v[1] == 0xD8) || (v[0] == 0x52 && v[1] == 0x49 && v[2] == 0x46 && v[3] == 0x46));
      if (!isPic) continue;
      try {
        final buf = await ui.ImmutableBuffer.fromUint8List(v);
        final d = await ui.ImageDescriptor.encoded(buf);
        buf.dispose();
        descs[e.key] = d;
        bytesNeeded += d.width * d.height * 4;
      } catch (_) {}
    }
    const budget = 22 << 20;
    final k = bytesNeeded > budget ? math.max(.5, math.sqrt(budget / bytesNeeded)) : 1.0;
    for (final e in descs.entries) {
      try {
        final d = e.value;
        final codec = k < 1 ? await d.instantiateCodec(targetWidth: math.max(1, (d.width * k).round()), targetHeight: math.max(1, (d.height * k).round())) : await d.instantiateCodec();
        pics[e.key] = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (_) {}
      e.value.dispose();
    }
    big = bytesNeeded * k * k > (12 << 20);
    return SvgaMovie._(data, pics)..isBig = big;
  }
}

/// Plays an SVGA file once (or [loops] times) and calls [onDone].
class SvgaView extends StatefulWidget {
  const SvgaView({super.key, required this.source, this.loops = 1, this.onDone, this.fit, this.sound = true, this.fallback});
  final String source;
  final int loops; // 0 = forever
  final VoidCallback? onDone;
  /// null = fill a phone-shaped screen for tall animations, fit square/wide ones inside
  final BoxFit? fit;
  final bool sound;
  final Widget? fallback;
  @override
  State<SvgaView> createState() => _SvgaViewState();
}

class _SvgaViewState extends State<SvgaView> with SingleTickerProviderStateMixin {
  SvgaMovie? _m;
  bool _failed = false;
  late final AnimationController _c = AnimationController(vsync: this);
  int _played = 0;
  final _players = <AudioPlayer>[];

  @override
  void initState() {
    super.initState();
    SvgaMovie.load(widget.source).then((m) {
      if (!mounted) return;
      setState(() => _m = m);
      _c.duration = m.data.duration;
      _c.addStatusListener(_status);
      _c.forward(from: 0);
      if (widget.sound && !roomSoundOff.value) _playSounds(m.data);
    }).catchError((Object _) {
      if (!mounted) return;
      setState(() => _failed = true);
      widget.onDone?.call();
    });
  }

  void _status(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    _played++;
    if (widget.loops == 0 || _played < widget.loops) {
      _c.forward(from: 0);
    } else {
      widget.onDone?.call();
    }
  }

  Future<void> _playSounds(SvgaData d) async {
    for (final a in d.audios) {
      final bytes = d.images[a.key];
      if (bytes == null) continue;
      try {
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/svga_${a.key}.mp3');
        if (!await f.exists()) await f.writeAsBytes(bytes);
        final pl = AudioPlayer(handleAudioSessionActivation: false);
        _players.add(pl);
        await pl.setFilePath(f.path);
        await pl.setVolume(.6);
        final wait = d.fps > 0 ? a.startFrame * 1000 ~/ d.fps : 0;
        if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
        if (!mounted) return;
        unawaited(pl.play());
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _c.dispose();
    for (final p in _players) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    if (_failed) return widget.fallback ?? const SizedBox.shrink();
    if (m == null) return const SizedBox.shrink();
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final n = (_c.value * m.data.frames).floor().clamp(0, m.data.frames - 1);
          return CustomPaint(size: Size.infinite, painter: _SvgaPainter(m, n, widget.fit ?? (m.data.height / m.data.width > 1.3 ? BoxFit.cover : BoxFit.contain)));
        },
      ),
    );
  }
}

class _SvgaPainter extends CustomPainter {
  _SvgaPainter(this.m, this.frame, this.fit);
  final SvgaMovie m;
  final int frame;
  final BoxFit fit;

  @override
  void paint(Canvas canvas, Size size) {
    final d = m.data;
    final fs = applyBoxFit(fit, Size(d.width, d.height), size);
    final scale = fs.destination.width / d.width;
    final dx = (size.width - fs.destination.width) / 2, dy = (size.height - fs.destination.height) / 2;
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final s in d.sprites) {
      if (frame >= s.frames.length) continue;
      final f = s.frames[frame];
      if (f.alpha <= .01 || f.w <= 0 || f.h <= 0) continue;
      final img = m.pictures[s.imageKey];
      if (img == null) continue;
      canvas.save();
      canvas.transform(Float64List.fromList([f.a, f.b, 0, 0, f.c, f.d, 0, 0, 0, 0, 1, 0, f.tx, f.ty, 0, 1]));
      final clip = f.clipPath;
      if (clip != null) canvas.clipPath(clip);
      paint.color = Color.fromRGBO(255, 255, 255, f.alpha.clamp(0.0, 1.0));
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(f.x, f.y, f.w, f.h), paint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SvgaPainter o) => o.frame != frame || o.m != m;
}

/// Every SVGA file inside the app, for the SVGA Lab.
const svgaLabFiles = {
  'Crown Shower': 'assets/svga/crown_shower.svga',
  'Crystal Rose': 'assets/svga/crystal_rose.svga',
  'Love Balloons': 'assets/svga/heart_balloons.svga',
  'Flame Supercar': 'assets/svga/flame_car.svga',
  'Gold Flame frame': 'assets/svga/gold_flame_ring.svga',
  'Agent plate': 'assets/svga/agent_plate.svga',
  'Gift banner': 'assets/svga/gift_banner.svga',
  'Great!': 'assets/svga/great.svga',
  'Gift box': 'assets/svga/charge_open.svga',
};

/// Settings → SVGA Lab: play the SVGA files inside the app, or any .svga link, to check them on a phone.
class SvgaLabScreen extends StatefulWidget {
  const SvgaLabScreen({super.key, this.builtIn = const {}});
  final Map<String, String> builtIn;
  @override
  State<SvgaLabScreen> createState() => _SvgaLabScreenState();
}

class _SvgaLabScreenState extends State<SvgaLabScreen> {
  String? _src;
  int _run = 0;
  final _url = TextEditingController();
  String? _info;

  Future<void> _play(String src) async {
    setState(() {
      _src = src;
      _run++;
      _info = 'Loading…';
    });
    try {
      final m = await SvgaMovie.load(src);
      final d = m.data;
      if (mounted && _src == src) {
        setState(() => _info = '${d.width.round()}×${d.height.round()} · ${d.frames} frames @ ${d.fps} fps · ${d.sprites.length} layers · ${d.audios.length} sound');
      }
    } catch (e) {
      if (mounted && _src == src) setState(() => _info = "Couldn't play this file: $e");
    }
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SVGA Lab (test)')),
      body: Column(children: [
        SizedBox(
          height: 46,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
            for (final e in widget.builtIn.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(label: Text(e.key), onPressed: () => _play(e.value)),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(child: TextField(controller: _url, decoration: const InputDecoration(hintText: 'or paste an https://… .svga link'))),
            IconButton(icon: const Icon(Icons.play_arrow), onPressed: () => _url.text.trim().isEmpty ? null : _play(_url.text.trim())),
          ]),
        ),
        if (_info != null) Padding(padding: const EdgeInsets.all(6), child: Text(_info!, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF120E24), borderRadius: BorderRadius.circular(18)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: _src == null
                  ? const Center(child: Text('Pick an animation', style: TextStyle(color: Colors.white54)))
                  : SvgaView(key: ValueKey(_run), source: _src!, loops: 0, fallback: const Center(child: Text('⚠️'))),
            ),
          ),
        ),
      ]),
    );
  }
}
