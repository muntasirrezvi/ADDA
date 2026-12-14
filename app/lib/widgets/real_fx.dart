import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Filmed / rendered effects (fire, fireworks, petals, gold confetti, light bursts) that play over the room.
/// Each one is a transparent frame sequence in assets/fx/<name>/f_01.webp ... made by tool/make_fx.py
/// from royalty-free Pixabay clips, so they look real instead of drawn.
class FxClip {
  const FxClip(this.frames, this.fps, this.aspect);
  final int frames;
  final double fps;

  /// width / height
  final double aspect;
}

const realFx = <String, FxClip>{
  'hearts': FxClip(48, 16, 9 / 16), // red hearts falling
  'petals': FxClip(48, 16, 9 / 16), // rose petals falling
  'goldrain': FxClip(36, 12, 9 / 16), // gold confetti rain
  'embers': FxClip(48, 16, 9 / 16), // fire embers and smoke rising
  'flame': FxClip(32, 16, 9 / 16), // flames along the bottom
  'fireworks': FxClip(36, 12, 16 / 9), // real fireworks in the sky
  'blueburst': FxClip(26, 20, 1), // blue light explosion
  'redburst': FxClip(43, 24, 1), // red spark explosion
  'ring': FxClip(48, 20, 1), // blue energy ring
};

/// Keeps only a few frames of a frame-by-frame animation decoded: the next [ahead] frames are
/// prepared while it plays, frames already shown are let go. Holding all 60 frames of an entrance
/// (plus its effects) at once took 100+ MB and old phones closed the app.
class FrameWindow {
  FrameWindow(this.frames, {this.ahead = 10, this.behind = 2, this.loopFrom});
  final List<ImageProvider> frames;
  final int ahead;
  final int behind;
  /// for animations that repeat a part (helicopter, yacht, rain): the first frame of that part
  final int? loopFrom;
  final _held = <int>{};
  int _at = -999;

  int _wrap(int j) {
    final n = frames.length;
    if (j < n) return j;
    final lf = loopFrom;
    if (lf == null) return n - 1;
    return lf + (j - lf) % (n - lf);
  }

  void _hold(BuildContext c, int j) {
    if (_held.add(j)) precacheImage(frames[j], c).catchError((_) {});
  }

  /// decode the first frames; finishes when they are ready (or after [wait])
  Future<void> prime(BuildContext c, {Duration wait = const Duration(milliseconds: 900)}) {
    final first = [for (var j = 0; j < math.min(ahead, frames.length); j++) j];
    for (final j in first) {
      _held.add(j);
    }
    return Future.wait([for (final j in first) precacheImage(frames[j], c).catchError((_) {})]).timeout(wait, onTimeout: () => []);
  }

  /// call with the frame being shown now
  void at(BuildContext c, int i) {
    if (i == _at) return;
    _at = i;
    final keep = <int>{for (var j = i - behind; j <= i + ahead; j++) if (j >= 0) _wrap(j)};
    for (final j in keep) {
      _hold(c, j);
    }
    for (final j in _held.where((j) => !keep.contains(j)).toList()) {
      _held.remove(j);
      frames[j].evict();
    }
  }

  void dispose() {
    for (final f in frames) {
      f.evict();
    }
    _held.clear();
  }
}

List<ImageProvider> _framesOf(String name) {
  final c = realFx[name]!;
  return [for (var i = 1; i <= c.frames; i++) AssetImage('assets/fx/$name/f_${i.toString().padLeft(2, '0')}.webp')];
}

/// Start decoding an effect early (e.g. when an entrance begins) so it plays smoothly later.
void precacheRealFx(BuildContext context, Iterable<String> names) {
  for (final n in names) {
    if (!realFx.containsKey(n)) continue;
    // only the first frames; the rest are prepared while it plays (see FrameWindow)
    for (final f in _framesOf(n).take(8)) {
      precacheImage(f, context).catchError((_) {});
    }
  }
}

/// Plays one real effect. Rain-type effects loop; bursts play once and disappear.
class RealFx extends StatefulWidget {
  const RealFx(this.name, {super.key, this.loop = false, this.fit = BoxFit.cover, this.alignment = Alignment.center, this.opacity = 1});
  final String name;
  final bool loop;
  final BoxFit fit;
  final Alignment alignment;
  final double opacity;

  @override
  State<RealFx> createState() => _RealFxState();
}

class _RealFxState extends State<RealFx> with SingleTickerProviderStateMixin {
  late final FxClip _c = realFx[widget.name]!;
  late final List<ImageProvider> _f = _framesOf(widget.name);
  late final FrameWindow _w = FrameWindow(_f, ahead: 8, loopFrom: widget.loop ? 0 : null);
  late final AnimationController _a = AnimationController(vsync: this, duration: Duration(milliseconds: (_c.frames / _c.fps * 1000).round()));
  bool _started = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // wait for the first frames to decode (cheap phones), but never longer than a moment
    _w.prime(context, wait: const Duration(milliseconds: 600)).whenComplete(() {
      if (!mounted) return;
      if (widget.loop) {
        _a.repeat();
      } else {
        _a.forward().whenComplete(() {
          if (mounted) setState(() => _done = true);
        });
      }
    });
  }

  @override
  void dispose() {
    _a.dispose();
    // free the decoded frames (memory on old phones)
    _w.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, __) {
          final i = (_a.value * _c.frames).floor().clamp(0, _c.frames - 1);
          _w.at(context, i);
          // bursts fade out over their last few frames
          final fade = widget.loop ? 1.0 : (1 - ((_a.value - .8) / .2).clamp(0.0, 1.0));
          return Opacity(
            opacity: (widget.opacity * fade).clamp(0.0, 1.0),
            child: Image(image: _f[i], fit: widget.fit, alignment: widget.alignment, gaplessPlayback: true, filterQuality: FilterQuality.medium),
          );
        },
      ),
    );
  }
}

/// A burst (square clip) centred on a point.
class RealBurst extends StatelessWidget {
  const RealBurst(this.name, {super.key, required this.center, required this.size});
  final String name;
  final Offset center;
  final double size;
  @override
  Widget build(BuildContext context) => Positioned(
        left: center.dx - size / 2,
        top: center.dy - size / 2,
        width: size,
        height: size,
        child: RealFx(name, fit: BoxFit.contain),
      );
}

/// Effects that rain down over the screen (confetti, petals, hearts). Switched off for gifts:
/// the gift's own animation plays without anything falling on top of it.
const fallingFx = {'hearts', 'petals', 'goldrain'};

/// Real effects for each big gift: (behind the gift, in front of the gift).
/// Rain effects cover the whole room; bursts sit behind the gift.
const giftRealFx = <String, (List<String>, List<String>)>{
  // love
  'rose': ([], ['petals']),
  'cp_letter': ([], ['petals']),
  'cp_rings': ([], ['petals']),
  'cp_swans': ([], ['petals']),
  'cp_castle': (['fireworks'], ['petals']),
  'cp_cake': ([], ['hearts']),
  'cp_lock': ([], ['hearts']),
  'kiss': ([], ['hearts']),
  'lipstick': ([], ['hearts']),
  'perfume': ([], ['hearts']),
  'teddy': ([], ['hearts']),
  'chocolate': ([], ['hearts']),
  // party
  'firework': (['fireworks'], []),
  'champagne': (['fireworks'], ['goldrain']),
  'cake': (['fireworks'], []),
  'friend_cheers': (['fireworks'], []),
  'friend_band': (['fireworks'], []),
  'friend_boombox': (['fireworks'], []),
  'friend_trophy': (['fireworks'], ['goldrain']),
  // riches
  'diamond': (['ring'], ['goldrain']),
  'ring': (['ring'], []),
  'gold_bars': ([], ['goldrain']),
  'treasure': ([], ['goldrain']),
  'watch': ([], ['goldrain']),
  'handbag': ([], ['goldrain']),
  'briefcase': ([], ['goldrain']),
  'lucky_coin': ([], ['goldrain']),
  'lucky_box': (['blueburst'], ['goldrain']),
  'lucky_star': (['blueburst'], []),
  'lucky_clover': ([], ['goldrain']),
  // royal
  'crown': (['ring'], ['goldrain']),
  'royal_carriage': ([], ['goldrain']),
  'throne': (['fireworks'], ['goldrain']),
  'palace': (['fireworks'], ['goldrain']),
  'castle': (['fireworks'], ['goldrain']),
  'yacht': ([], ['goldrain']),
  'cruise': (['fireworks'], ['goldrain']),
  'ferris': (['fireworks'], []),
  'vip_crown': (['ring'], ['goldrain']),
  'vip_car': (['redburst'], ['goldrain']),
  'vip_sceptre': (['ring'], ['goldrain']),
  'vip_palace': (['fireworks'], ['goldrain']),
  // power
  'car': (['redburst'], []),
  'dragon': (['flame'], ['embers']),
  'phoenix': (['flame'], ['embers']),
  'falcon': (['blueburst'], []),
  'jet': (['blueburst'], []),
  'helicopter': (['blueburst'], []),
  'galaxy_rocket': (['blueburst', 'ring'], []),
  'moon': (['ring'], []),
  'snowflake': (['ring'], []),
};

/// Lays out one real effect for the big gift show.
/// [key] should change for every new gift so one-shot bursts play again.
Widget giftFxLayer(String name, Size size, Key key) {
  switch (name) {
    case 'fireworks':
      return Positioned(left: 0, right: 0, top: size.height * .04, height: size.width * 9 / 16 * 1.25, child: RealFx('fireworks', key: key, loop: true));
    case 'flame':
      return Positioned(left: 0, right: 0, bottom: 0, height: size.height * .55, child: RealFx('flame', key: key, loop: true, alignment: Alignment.bottomCenter));
    case 'blueburst' || 'redburst' || 'ring':
      final s = size.width * 1.05;
      return RealBurst(name, key: key, center: Offset(size.width / 2, size.height * .44 - 20), size: s);
    default:
      return Positioned.fill(child: RealFx(name, key: key, loop: true));
  }
}
