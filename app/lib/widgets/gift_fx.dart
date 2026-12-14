import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'gift_3d.dart';
import 'svga_player.dart';

import 'package:lottie/lottie.dart';

import '../screens/games_kit.dart' show Sfx;
import '../theme.dart';
import 'real_fx.dart';

/// SVGA gifts that ship inside the app (more can be added from admin with an .svga animation).
const svgaGifts = {
  'crown_shower': 'assets/svga/crown_shower.svga',
  'crystal_rose': 'assets/svga/crystal_rose.svga', // svgastore.com free pack
  'heart_balloons': 'assets/svga/heart_balloons.svga', // svgastore.com free pack
  'celestial_angel': 'assets/svga/celestial_angel.svga', // free pack from Rezvi
};

/// how long the built-in SVGA gifts run (ms), so the show lasts as long as the animation
const _svgaLength = {'crown_shower': 4400, 'crystal_rose': 4800, 'heart_balloons': 9300, 'celestial_angel': 9700};

String? svgaSourceOf(Map gift) {
  final a = '${gift['animation_url'] ?? ''}';
  if (a.toLowerCase().split('?').first.endsWith('.svga')) return a;
  return svgaGifts['${gift['id']}'];
}

/// Built-in look for each gift when the admin has not uploaded an icon or animation.
const giftLook = <String, (IconData, List<Color>)>{
  'rose': (Icons.local_florist, [Color(0xFFFF6B8B), Color(0xFFB0123C)]),
  'coffee': (Icons.coffee, [Color(0xFFD9A066), Color(0xFF6B3A12)]),
  'kiss': (Icons.favorite, [Color(0xFFFF7AA2), Color(0xFFC9184A)]),
  'perfume': (Icons.spa, [Color(0xFFE9C9FF), Color(0xFF7B3FB8)]),
  'teddy': (Icons.toys, [Color(0xFFD9A066), Color(0xFF8A5A2B)]),
  'ring': (Icons.diamond, [Color(0xFFBFEFFF), Color(0xFF3D8BD9)]),
  'crown': (Icons.workspace_premium, [Color(0xFFF0D9A6), Color(0xFFB8924F)]),
  'royal_carriage': (Icons.workspace_premium, [Color(0xFFFFD86B), Color(0xFFB8860B)]),
  'car': (Icons.directions_car, [Color(0xFFFF5E5E), Color(0xFF8A0F0F)]),
  'falcon': (Icons.flutter_dash, [Color(0xFFF0D9A6), Color(0xFF8A6A2B)]),
  'yacht': (Icons.sailing, [Color(0xFFBFEFFF), Color(0xFF1F5FA8)]),
  'jet': (Icons.flight, [Color(0xFFE6E6E6), Color(0xFF5A6B80)]),
  'palace': (Icons.castle, [Color(0xFFF0D9A6), Color(0xFF8A2B4F)]),
  'dragon': (Icons.whatshot, [Color(0xFF7CF5B5), Color(0xFF0F6B45)]),
  'phoenix': (Icons.local_fire_department, [Color(0xFFFFC46B), Color(0xFFC9300F)]),
  'snowflake': (Icons.ac_unit, [Color(0xFFE6F7FF), Color(0xFF5AB2E6)]),
  'moon': (Icons.nightlight_round, [Color(0xFFFFF3C4), Color(0xFFC9A23A)]),
  'firework': (Icons.celebration, [Color(0xFFFFD36B), Color(0xFFE6398F)]),
};

/// Gifts with bundled 3D art (assets/gifts/<id>.webp) and full-screen animations (anim_<id>.webp).
const _bundledGifts = {
  'royal_carriage',
  'crown_shower', 'crystal_rose', 'heart_balloons', 'celestial_angel', 'dolphin3d', 'whale3d', 'horse3d', 'trex3d',
  'rose', 'coffee', 'kiss', 'perfume', 'teddy', 'snowflake', 'moon', 'firework', 'ring', 'crown', 'car', 'falcon', 'yacht', 'jet', 'palace', 'dragon', 'phoenix',
  'lipstick', 'chocolate', 'cake', 'champagne', 'handbag', 'watch', 'briefcase', 'gold_bars', 'diamond', 'ferris', 'treasure', 'throne', 'helicopter',
  'castle', 'cruise', 'galaxy_rocket', 'lucky_coin', 'lucky_clover', 'lucky_box', 'lucky_star', 'friend_cheers', 'friend_band', 'friend_trophy',
  'friend_boombox', 'cp_letter', 'cp_lock', 'cp_rings', 'cp_swans', 'cp_cake', 'cp_castle', 'vip_crown', 'vip_car', 'vip_sceptre', 'vip_palace',
};
// the photo-real icons replaced the old cartoon models, so the big show uses the 3D turn of the icon for every gift
const _animatedGifts = <String>{};

/// Gifts with a rendered 3D animation (frame by frame): folder, number of frames, full screen (9:16) or square.
const _seqGifts = <String, (String, int, bool)>{
  'car': ('assets/entrance/ruby', 60, true),
  'vip_car': ('assets/entrance/gold', 60, true),
  'treasure': ('assets/gifts/seq_treasure', 48, false),
};

/// Plays numbered frames once (24 fps) and holds the last one.
class SeqPlayer extends StatefulWidget {
  const SeqPlayer({super.key, required this.folder, required this.frames, this.fit = BoxFit.contain});
  final String folder;
  final int frames;
  final BoxFit fit;
  @override
  State<SeqPlayer> createState() => _SeqPlayerState();
}

class _SeqPlayerState extends State<SeqPlayer> with SingleTickerProviderStateMixin {
  late final List<ImageProvider> _f = [for (var i = 1; i <= widget.frames; i++) AssetImage('${widget.folder}/f_${i.toString().padLeft(2, '0')}.webp')];
  late final AnimationController _a = AnimationController(vsync: this, duration: Duration(milliseconds: (widget.frames / 24 * 1000).round()));
  late final FrameWindow _w = FrameWindow(_f);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _w.prime(context, wait: const Duration(milliseconds: 1500)).whenComplete(() => mounted ? _a.forward() : null);
  }

  @override
  void dispose() {
    _a.dispose();
    // let go of the decoded frames: a full sequence is tens of MB and old phones run out of memory
    _w.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, __) {
          final i = (_a.value * (widget.frames - 1)).round();
          _w.at(context, i);
          return Image(image: _f[i], fit: widget.fit, gaplessPlayback: true);
        },
      );
}

class GiftIcon extends StatelessWidget {
  const GiftIcon({super.key, required this.gift, this.size = 44});
  final Map<String, dynamic> gift;
  final double size;
  @override
  Widget build(BuildContext context) {
    final url = gift['icon_url'] as String?;
    final id = '${gift['id']}';
    final look = giftLook[id] ?? (Icons.card_giftcard, const [C.gold, C.gold2]);
    final fallback = ShaderMask(
      shaderCallback: (r) => LinearGradient(colors: look.$2, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r),
      child: Icon(look.$1, size: size, color: Colors.white),
    );
    if (url != null && url.isNotEmpty) {
      return CachedNetworkImage(imageUrl: url, width: size, height: size, memCacheWidth: size.isFinite ? (size * 3).round().clamp(96, 600) : null, fit: BoxFit.contain, errorWidget: (_, __, ___) => fallback);
    }
    if (_bundledGifts.contains(id)) {
      return Image.asset('assets/gifts/$id.webp', width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => fallback);
    }
    return fallback;
  }
}

class GiftShow {
  GiftShow({required this.gift, required this.from, required this.to, required this.qty, this.fromId, this.toId});
  final Map<String, dynamic> gift;
  final String from;
  final String to;
  final String? fromId;
  final String? toId;
  final int qty;
}

/// Gift animations, played one after another: small gifts fly to the person who receives them;
/// big gifts take over the room with a 3D animation.
class GiftStage extends StatefulWidget {
  const GiftStage({super.key, required this.controller});
  final GiftStageController controller;
  @override
  State<GiftStage> createState() => _GiftStageState();
}

/// Room effects switches (Tools → Effect), like Viya: gift animations, vehicle/entrance animations and
/// moving room themes can each be turned off on this phone (helps slower phones).
class RoomEffects {
  static final gifts = ValueNotifier<bool>(true);
  static final mounts = ValueNotifier<bool>(true);
  static final theme = ValueNotifier<bool>(true);

  /// true while every effect is on
  static bool get allOn => gifts.value && mounts.value && theme.value;

  static Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final old = sp.getBool('room_effects') ?? true; // the single switch of older versions
      gifts.value = sp.getBool('fx_gifts') ?? old;
      mounts.value = sp.getBool('fx_mounts') ?? old;
      theme.value = sp.getBool('fx_theme') ?? old;
    } catch (_) {}
  }

  static Future<void> set(ValueNotifier<bool> which, bool v) async {
    which.value = v;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(identical(which, gifts) ? 'fx_gifts' : identical(which, mounts) ? 'fx_mounts' : 'fx_theme', v);
    } catch (_) {}
  }
}

class GiftStageController {
  _GiftStageState? _s;
  final _queue = <GiftShow>[];

  /// Where a person sits on screen (global coordinates), if they are on a seat.
  Offset? Function(String uid)? seatPos;

  void play(GiftShow g) {
    if (!RoomEffects.gifts.value) return; // gift effects switched off on this phone
    if (_queue.length > 20) return; // drop floods
    _queue.add(g);
    _s?._next();
  }
}

class _GiftStageState extends State<GiftStage> with TickerProviderStateMixin {
  GiftShow? _now;
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200), animationBehavior: AnimationBehavior.preserve);
  final _rnd = Random();
  List<_P> _ps = [];
  String _theme = 'sparkle';
  bool _big = false;
  Offset? _target;
  int _playId = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._s = this;
    _a.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => _now = null);
        _next();
      }
    });
    _next();
  }

  void _next() {
    if (!mounted || _now != null || widget.controller._queue.isEmpty) return;
    final g = widget.controller._queue.removeAt(0);
    final id = '${g.gift['id']}';
    final price = (g.gift['price'] as num?)?.toInt() ?? 0;
    final big = price >= 1000000 || _seqGifts.containsKey(id) || models3d.containsKey(id) || svgaSourceOf(g.gift) != null || id == 'galaxy_rocket' || (g.gift['animation_url'] as String? ?? '').isNotEmpty;
    _ps = List.generate(big ? 120 : 40, (_) => _P(_rnd));
    _theme = _themeFor(id);
    _big = big;
    _playId++;
    // where the small gift flies to (local coordinates of this stage)
    _target = null;
    final box = context.findRenderObject() as RenderBox?;
    final pos = g.toId == null ? null : widget.controller.seatPos?.call(g.toId!);
    if (box != null && box.attached && box.hasSize && pos != null) _target = box.globalToLocal(pos);
    _a.duration = Duration(milliseconds: id == 'royal_carriage' ? 6600 : svgaSourceOf(g.gift) != null ? (_svgaLength[id] ?? 6000) : models3d.containsKey(id) ? 6500 : big ? (_animatedGifts.contains(id) || _seqGifts.containsKey(id) ? 4400 : 3600) : 1900);
    if (g.qty >= 777 && _a.duration!.inMilliseconds < 4200) _a.duration = const Duration(milliseconds: 4200); // room for the 777 show
    Sfx.play(giftSound(id, price), volume: big ? 1 : .8, always: true);
    setState(() => _now = g);
    _a.forward(from: 0);
  }

  @override
  void dispose() {
    widget.controller._s = null;
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = _now;
    if (g == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        return AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final show = _big ? _bigShow(g, box.biggest) : _flyShow(g, box.biggest);
            if (g.qty < 777) return show;
            return Stack(fit: StackFit.expand, children: [show, Combo777(t: _a.value, from: g.from)]);
          },
        );
      }),
    );
  }

  // ---------------------------------------------------------------- small gifts: fly to the receiver
  Widget _flyShow(GiftShow g, Size size) {
    final t = _a.value;
    final start = Offset(size.width / 2, size.height - 90);
    final end = _target ?? Offset(size.width / 2, size.height * .42);
    final mid = Offset((start.dx + end.dx) / 2 + (end.dx > start.dx ? -60 : 60), min(start.dy, end.dy) - 120);
    // 0-.15 pop up · .15-.7 fly along an arc · .7-1 burst at the receiver
    final fly = Curves.easeInOutCubic.transform(((t - .15) / .55).clamp(0.0, 1.0));
    Offset bez(double u) => start * ((1 - u) * (1 - u)) + mid * (2 * u * (1 - u)) + end * (u * u);
    final p = bez(fly);
    final pop = Curves.elasticOut.transform((t / .22).clamp(0.0, 1.0));
    final scale = t < .15 ? .3 + 1.2 * pop : (t < .7 ? 1.5 - .7 * fly : .8 * (1 - ((t - .7) / .3).clamp(0.0, 1.0)));
    final burst = ((t - .66) / .34).clamp(0.0, 1.0);
    const size0 = 90.0;
    return Stack(children: [
      // glowing trail
      if (t > .15 && t < .75)
        CustomPaint(size: size, painter: _Trail([for (var k = 0; k < 10; k++) bez((fly - k * .035).clamp(0.0, 1.0))], _colorFor(g))),
      if (burst > 0) Positioned.fill(child: CustomPaint(painter: _Burst.at(_ps, burst, giftLook[g.gift['id']]?.$2 ?? const [C.gold, C.gold2], 'sparkle', center: end, radius: 110))),
      Positioned(
        left: p.dx - size0 / 2,
        top: p.dy - size0 / 2,
        child: Transform.scale(scale: scale.clamp(0.0, 2.0), child: SizedBox(width: size0, height: size0, child: GiftIcon(gift: g.gift, size: size0))),
      ),
      // combo bar on the left like a live stream
      Positioned(left: 8, top: size.height * .52, child: _comboBar(g, t)),
    ]);
  }

  Widget _comboBar(GiftShow g, double t) {
    final inT = Curves.easeOutBack.transform((t / .2).clamp(0.0, 1.0));
    final outT = ((t - .85) / .15).clamp(0.0, 1.0);
    return Opacity(
      opacity: (1 - outT).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(-260 * (1 - inT), 0),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(colors: [Color(0xEE6A1B9A), Color(0x006A1B9A)]),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(g.from, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                Text('to ${g.to}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE07A), fontSize: 11)),
              ]),
            ),
            const SizedBox(width: 6),
            GiftIcon(gift: g.gift, size: 36),
            const SizedBox(width: 4),
            Transform.scale(
              scale: 1 + .4 * (1 - Curves.easeOut.transform(((t - .2) / .2).clamp(0.0, 1.0))),
              child: Text('×${g.qty}', style: const TextStyle(color: Color(0xFFFFD54F), fontSize: 24, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, shadows: [Shadow(color: Colors.black54, blurRadius: 4)])),
            ),
          ]),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- big gifts: the whole room
  Widget _bigShow(GiftShow g, Size size) {
    final t = _a.value;
    final id = '${g.gift['id']}';
    final colors = giftLook[id]?.$2 ?? const [C.gold, C.gold2];
    final fadeIn = Curves.easeOut.transform((t / .1).clamp(0.0, 1.0));
    final fadeOut = 1 - Curves.easeIn.transform(((t - .86) / .14).clamp(0.0, 1.0));
    final anim = g.gift['animation_url'] as String?;
    final title = Curves.elasticOut.transform(((t - .08) / .4).clamp(0.0, 1.0));
    Widget hero;
    final svga = svgaSourceOf(g.gift);
    if (svga != null) {
      // SVGA gifts fill the whole room (they are made for a phone-sized canvas)
      return IgnorePointer(
        child: Opacity(
          opacity: (fadeIn * fadeOut).clamp(0.0, 1.0),
          child: Stack(fit: StackFit.expand, children: [
            SvgaView(key: ValueKey('svga$_playId'), source: svga, fallback: Center(child: GiftIcon(gift: g.gift, size: 240))),
            Positioned(
              left: 0,
              right: 0,
              bottom: size.height * .2,
              child: Center(child: Transform.scale(scale: title, child: _bigTitle(g, colors, size))),
            ),
          ]),
        ),
      );
    }
    if (anim != null && anim.endsWith('.json')) {
      hero = Lottie.network(anim, repeat: false, errorBuilder: (_, __, ___) => GiftIcon(gift: g.gift, size: 260));
    } else if (anim != null && anim.isNotEmpty) {
      hero = CachedNetworkImage(imageUrl: anim, errorWidget: (_, __, ___) => GiftIcon(gift: g.gift, size: 260));
    } else if (id == 'galaxy_rocket') {
      // the rocket rumbles on the pad, then blasts off out of the top of the room
      final lift = Curves.easeInCubic.transform(((t - .35) / .5).clamp(0.0, 1.0));
      final shake = t < .38 ? sin(t * 140) * 4 * (t / .38) : 0.0;
      hero = Transform.translate(
        offset: Offset(shake, -lift * size.height * 1.1),
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Positioned(bottom: -size.height * .18, child: CustomPaint(size: Size(160, size.height * .4), painter: RocketFlame(t, (t / .3).clamp(0.0, 1.0)))),
          GiftIcon(gift: g.gift, size: 250),
        ]),
      );
    } else if (id == 'royal_carriage') {
      hero = RoyalCarriage(key: ValueKey('carriage$_playId'), t: t, width: size.width);
    } else if (models3d.containsKey(id)) {
      // live 3D model (flutter_3d_controller)
      hero = Gift3D(key: ValueKey('3d$_playId'), giftId: id);
    } else if (_seqGifts.containsKey(id)) {
      final q = _seqGifts[id]!;
      hero = SeqPlayer(key: ValueKey('seq$_playId'), folder: q.$1, frames: q.$2, fit: q.$3 ? BoxFit.fitWidth : BoxFit.contain);
    } else if (_animatedGifts.contains(id)) {
      // pre-rendered 3D animation; a new key restarts it every time
      hero = Image.asset('assets/gifts/anim_$id.webp', key: ValueKey('anim$_playId'), fit: BoxFit.contain, gaplessPlayback: false, errorBuilder: (_, __, ___) => GiftIcon(gift: g.gift, size: 260));
    } else {
      final scale = Curves.elasticOut.transform((t / .45).clamp(0.0, 1.0));
      hero = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..rotateY((1 - Curves.easeOutCubic.transform((t / .4).clamp(0.0, 1.0))) * pi * 1.6 + sin(t * pi * 4) * .12)
          ..scale(.2 + .8 * scale),
        child: GiftIcon(gift: g.gift, size: 260),
      );
    }
    final heroSize = min(size.width * .95, size.height * .55);
    return Opacity(
      opacity: (fadeIn * fadeOut).clamp(0.0, 1.0),
      child: Stack(fit: StackFit.expand, children: [
        Container(decoration: BoxDecoration(gradient: RadialGradient(colors: [colors.first.withValues(alpha: .38), Colors.black.withValues(alpha: .7)], radius: .95))),
        CustomPaint(painter: _Rays(t, colors.first)),
        CustomPaint(painter: _Burst(_ps, t, colors, _theme)),
        // real filmed effects behind the gift (fireworks, flames, light bursts)
        for (final fx in giftRealFx[id]?.$1 ?? const <String>[]) giftFxLayer(fx, size, ValueKey('fx$_playId$fx')),
        if (id == 'royal_carriage' && (anim == null || anim.isEmpty))
          Positioned.fill(child: hero)
        else if ((_seqGifts[id]?.$3 ?? false) && (anim == null || anim.isEmpty))
          Align(alignment: const Alignment(0, -.2), child: SizedBox(width: size.width, height: size.width * 16 / 9, child: hero))
        else
        Align(
          alignment: const Alignment(0, -.12),
          child: Container(
            width: heroSize,
            height: heroSize,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [colors.first.withValues(alpha: .35), colors.first.withValues(alpha: 0)])),
            child: hero,
          ),
        ),
        // real filmed effects in front of the gift (petals, hearts, gold confetti, embers)
        for (final fx in giftRealFx[id]?.$2 ?? const <String>[]) giftFxLayer(fx, size, ValueKey('fx$_playId$fx')),
        // gift name in metallic letters
        Align(
          alignment: const Alignment(0, .5),
          child: Transform.scale(scale: .3 + .7 * title, child: _metalTitle('${g.gift['name']}', t)),
        ),
        // who sent it to whom
        Align(
          alignment: const Alignment(0, .7),
          child: _bigTitle(g, colors, size),
        ),
      ]),
    );
  }

  Widget _bigTitle(GiftShow g, List<Color> colors, [Size? size]) => Container(
            constraints: BoxConstraints(maxWidth: (size ?? MediaQuery.of(context).size).width - 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xCC3A0A12), Color(0xCC8A0E12), Color(0xCC3A0A12)]),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: const Color(0xFFFFC94A), width: 1.5),
            ),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: g.from, style: const TextStyle(color: Color(0xFFFFE07A), fontWeight: FontWeight.w800)),
                const TextSpan(text: '  sent  '),
                TextSpan(text: '${g.gift['name']} ×${g.qty}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const TextSpan(text: '  to  '),
                TextSpan(text: g.to, style: const TextStyle(color: Color(0xFFFFE07A), fontWeight: FontWeight.w800)),
              ]),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          );

  Widget _metalTitle(String text, double t) => MetalText(text, size: 46, sweep: ((t - .25) / .5).clamp(0.0, 1.0));

  Color _colorFor(GiftShow g) => (giftLook[g.gift['id']]?.$2 ?? const [C.gold]).first;
}

class _Trail extends CustomPainter {
  _Trail(this.pts, this.color);
  final List<Offset> pts;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < pts.length; i++) {
      final f = 1 - i / pts.length;
      canvas.drawCircle(pts[i], 16 * f, Paint()..color = color.withValues(alpha: .25 * f)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(pts[i], 4 * f, Paint()..color = Colors.white.withValues(alpha: .8 * f));
    }
  }

  @override
  bool shouldRepaint(_Trail o) => true;
}

class _P {
  _P(Random r)
      : angle = r.nextDouble() * pi * 2,
        speed = .25 + r.nextDouble() * .75,
        size = 2 + r.nextDouble() * 5,
        spin = r.nextDouble(),
        color = r.nextInt(3);
  final double angle, speed, size, spin;
  final int color;
}

String _themeFor(String id) {
  if (const ['rose', 'kiss', 'perfume', 'teddy', 'ring'].contains(id)) return 'petals';
  if (const ['dragon', 'phoenix'].contains(id)) return 'fire';
  if (id == 'snowflake') return 'snow';
  if (const ['firework', 'moon'].contains(id)) return 'firework';
  return 'sparkle';
}

/// Rotating light rays behind big gifts.
class _Rays extends CustomPainter {
  _Rays(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.longestSide;
    canvas.save();
    canvas.translate(c.dx, c.dy - 30);
    canvas.rotate(t * pi * .8);
    final paint = Paint()..shader = RadialGradient(colors: [color.withValues(alpha: .5), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset.zero, radius: r * .6));
    for (var i = 0; i < 12; i++) {
      final a = i * pi / 6;
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(cos(a - .09) * r, sin(a - .09) * r)
        ..lineTo(cos(a + .09) * r, sin(a + .09) * r)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Rays old) => true;
}

class _Burst extends CustomPainter {
  _Burst(this.ps, this.t, this.colors, [this.theme = 'sparkle']) : center = null, radius = null;
  _Burst.at(this.ps, this.t, this.colors, this.theme, {this.center, this.radius});
  final List<_P> ps;
  final double t;
  final List<Color> colors;
  final String theme;
  final Offset? center;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (theme == 'petals') return _petals(canvas, size, const [Color(0xFFFF4D6D), Color(0xFFFF8FA3), Color(0xFFC9184A)]);
    if (theme == 'snow') return _fall(canvas, size, const [Colors.white, Color(0xFFDDF3FF)], round: true);
    if (theme == 'fire') return _embers(canvas, size);
    final c = center ?? size.center(Offset.zero);
    final maxR = radius ?? size.shortestSide * .75;
    final palette = [...colors, C.gold];
    for (final p in ps) {
      final d = Curves.easeOutCubic.transform(t) * maxR * p.speed;
      final pos = c + Offset(cos(p.angle), sin(p.angle)) * d + Offset(0, t * t * 120);
      final paint = Paint()..color = palette[p.color % palette.length].withValues(alpha: (1 - t).clamp(0.0, 1.0));
      if (p.spin > .5) {
        canvas.drawCircle(pos, p.size, paint);
      } else {
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(t * 8 * p.spin);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size * 2, height: p.size), paint);
        canvas.restore();
      }
    }
  }

  // rose petals drifting down with a sway and spin
  void _petals(Canvas canvas, Size size, List<Color> cs) {
    for (final p in ps) {
      final y = -40 + (size.height + 80) * ((t * (0.6 + p.speed * .6) + p.spin) % 1.0);
      final x = size.width * ((p.angle / (2 * pi)) + .06 * sin(t * 6 + p.angle * 3));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 5 * (p.spin - .5) + p.angle);
      final paint = Paint()..color = cs[p.color % cs.length].withValues(alpha: .9 * (1 - t * .6));
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: p.size * 3.2, height: p.size * 2), paint);
      canvas.drawOval(Rect.fromCenter(center: Offset(p.size * .4, 0), width: p.size * 1.2, height: p.size * .6), Paint()..color = Colors.white.withValues(alpha: .25));
      canvas.restore();
    }
  }

  void _fall(Canvas canvas, Size size, List<Color> cs, {bool round = false}) {
    for (final p in ps) {
      final y = -20 + (size.height + 40) * ((t * (0.4 + p.speed * .5) + p.spin) % 1.0);
      final x = size.width * ((p.angle / (2 * pi)) + .03 * sin(t * 4 + p.angle * 5));
      canvas.drawCircle(Offset(x, y), p.size * .9, Paint()..color = cs[p.color % cs.length].withValues(alpha: .85));
    }
  }

  // glowing embers rising from the bottom
  void _embers(Canvas canvas, Size size) {
    for (final p in ps) {
      final y = size.height + 20 - (size.height + 40) * ((t * (0.5 + p.speed * .7) + p.spin) % 1.0);
      final x = size.width * ((p.angle / (2 * pi)) + .04 * sin(t * 8 + p.angle * 4));
      final c = [const Color(0xFFFFD36B), const Color(0xFFFF7A1A), const Color(0xFFFF3D00)][p.color % 3];
      canvas.drawCircle(Offset(x, y), p.size * 1.6, Paint()
        ..color = c.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawCircle(Offset(x, y), p.size * .7, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(_Burst old) => true;
}


/// Gold metallic letters drawn with gradient paint (no extra layers, light on cheap phones).
class MetalText extends StatelessWidget {
  const MetalText(this.text, {super.key, this.size = 46, this.sweep = -1, this.tint = const Color(0xFFFFD54F)});
  final String text;
  final double size;
  final double sweep;
  final Color tint;
  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: size, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: .5, height: 1.1);
    final w = text.length * size * .62;
    final rect = Rect.fromLTWH(0, 0, w, size * 1.2);
    final gold = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [const Color(0xFFFFFDF0), tint, const Color(0xFFB8741A), const Color(0xFFFFE9A8), const Color(0xFF8A5A0A)],
      stops: const [0, .35, .55, .7, 1],
    ).createShader(rect);
    return FittedBox(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Stack(children: [
          Text(text, style: base.copyWith(foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = size * .13..color = const Color(0xFF3A1A00))),
          Text(text, style: base.copyWith(foreground: Paint()..shader = gold)),
          if (sweep >= 0 && sweep <= 1)
            Text(text,
                style: base.copyWith(
                    foreground: Paint()
                      ..shader = LinearGradient(
                        begin: Alignment(-1.5 + sweep * 3, -.4),
                        end: Alignment(-1 + sweep * 3, .4),
                        colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .85), Colors.white.withValues(alpha: 0)],
                      ).createShader(rect))),
        ]),
      ),
    );
  }
}


/// Each gift has its own sound so people in the room can tell what was sent without looking.
const _giftSounds = {
  'rose': 'g_chime', 'snowflake': 'g_sparkle', 'lipstick': 'g_kiss', 'kiss': 'g_kiss', 'coffee': 'g_sip',
  'friend_cheers': 'g_clink', 'champagne': 'g_champagne', 'cake': 'g_party', 'chocolate': 'g_heart', 'perfume': 'g_sparkle',
  'teddy': 'g_heart', 'moon': 'g_harp', 'handbag': 'g_sparkle', 'ring': 'g_sparkle', 'watch': 'g_sparkle', 'diamond': 'g_sparkle',
  'cp_letter': 'g_heart', 'cp_lock': 'g_heart', 'cp_rings': 'g_bells', 'cp_swans': 'g_harp', 'cp_cake': 'g_bells', 'cp_castle': 'g_bells',
  'friend_band': 'g_chime', 'friend_trophy': 'g_fanfare', 'friend_boombox': 'g_boombox',
  'lucky_coin': 'g_coins', 'lucky_clover': 'g_chime', 'lucky_box': 'g_coins', 'lucky_star': 'g_sparkle',
  'crown': 'g_fanfare', 'vip_crown': 'g_fanfare', 'throne': 'g_fanfare', 'vip_sceptre': 'g_fanfare', 'celestial_angel': 'g_fanfare', 'palace': 'g_fanfare', 'vip_palace': 'g_fanfare', 'castle': 'g_musicbox',
  'briefcase': 'g_coins', 'gold_bars': 'g_coins', 'treasure': 'g_coins', 'firework': 'g_firework', 'ferris': 'g_musicbox',
  'car': 'g_engine', 'vip_car': 'g_engine', 'yacht': 'g_boat', 'cruise': 'g_boat', 'helicopter': 'g_heli', 'jet': 'g_jet',
  'royal_carriage': 'g_carriage', 'galaxy_rocket': 'g_rocket', 'dragon': 'g_roar', 'phoenix': 'g_phoenix', 'falcon': 'g_phoenix',
};

String giftSound(String id, int price) => _giftSounds[id] ?? (price >= 10000000 ? 'g_fanfare' : price >= 1000000 ? 'g_sparkle' : 'g_chime');


/// Rocket exhaust: a flickering flame with sparks and smoke.
class RocketFlame extends CustomPainter {
  RocketFlame(this.t, this.power);
  final double t, power;
  @override
  void paint(Canvas c, Size s) {
    if (power <= 0) return;
    final top = Offset(s.width / 2, 0);
    final len = s.height * (.55 + .45 * power) * (1 + .08 * sin(t * 90));
    for (final (w, col, blur) in [
      (.9, const Color(0xFFFF4A1A), 26.0),
      (.6, const Color(0xFFFFB02E), 14.0),
      (.3, const Color(0xFFFFF4C2), 6.0),
    ]) {
      final half = s.width * w / 2;
      final path = Path()
        ..moveTo(top.dx - half * .55, top.dy)
        ..quadraticBezierTo(top.dx - half, top.dy + len * .35, top.dx, top.dy + len)
        ..quadraticBezierTo(top.dx + half, top.dy + len * .35, top.dx + half * .55, top.dy)
        ..close();
      c.drawPath(path, Paint()
        ..color = col.withValues(alpha: .9 * power)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    }
    final r = Random(7);
    for (var i = 0; i < 40; i++) {
      final ph = (r.nextDouble() + t * (2 + r.nextDouble() * 2)) % 1.0;
      final x = top.dx + (r.nextDouble() - .5) * s.width * (.3 + ph);
      final y = top.dy + ph * len * 1.3;
      final smoke = i % 3 == 0;
      c.drawCircle(Offset(x, y), smoke ? 10 + ph * 26 : 1.5 + r.nextDouble() * 2,
          Paint()..color = (smoke ? const Color(0xFFBBB3C9) : const Color(0xFFFFE08A)).withValues(alpha: (smoke ? .25 : .9) * (1 - ph) * power));
    }
  }

  @override
  bool shouldRepaint(RocketFlame o) => o.t != t;
}


/// The x777 combo show: golden rays, raining 7s and a big pulsing "777 COMBO".
class Combo777 extends StatelessWidget {
  const Combo777({super.key, required this.t, required this.from});
  final double t;
  final String from;
  @override
  Widget build(BuildContext context) {
    final inT = Curves.elasticOut.transform((t / .3).clamp(0.0, 1.0));
    final outT = ((t - .85) / .15).clamp(0.0, 1.0);
    final pulse = 1 + .06 * sin(t * pi * 10);
    return Opacity(
      opacity: (1 - outT).clamp(0.0, 1.0),
      child: Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: _Rays777(t)),
        Align(
          alignment: const Alignment(0, -.25),
          child: Transform.scale(
            scale: (inT * pulse).clamp(0.0, 1.6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ShaderMask(
                shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF3B0), Color(0xFFFFC83D), Color(0xFFFF6BD5)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
                child: const Text('777', style: TextStyle(fontSize: 92, height: 1, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: Colors.white, shadows: [Shadow(color: Color(0xFFFF2E93), blurRadius: 24)])),
              ),
              const Text('COMBO!', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, color: Color(0xFFFFE27A), letterSpacing: 3, shadows: [Shadow(color: Colors.black87, blurRadius: 8)])),
              const SizedBox(height: 4),
              Text(from, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, shadows: [Shadow(color: Colors.black, blurRadius: 6)])),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Rays777 extends CustomPainter {
  _Rays777(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * .38);
    final r = size.longestSide;
    final fade = (t / .15).clamp(0.0, 1.0);
    final p = Paint()..color = const Color(0xFFFFD36B).withValues(alpha: .16 * fade);
    for (var i = 0; i < 16; i++) {
      final a = i * pi / 8 + t * 1.6;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * cos(a - .09), c.dy + r * sin(a - .09))
        ..lineTo(c.dx + r * cos(a + .09), c.dy + r * sin(a + .09))
        ..close();
      canvas.drawPath(path, p);
    }
    // raining 7s (fixed seeds so they fall smoothly)
    final rnd = Random(777);
    for (var i = 0; i < 28; i++) {
      final x = rnd.nextDouble() * size.width;
      final speed = .6 + rnd.nextDouble() * .8;
      final y = ((rnd.nextDouble() + t * speed) % 1.0) * (size.height + 60) - 40;
      final tp = TextPainter(
        text: TextSpan(text: '7', style: TextStyle(fontSize: 18 + rnd.nextDouble() * 18, fontWeight: FontWeight.w900, color: [const Color(0xFFFFD36B), const Color(0xFFFF6BD5), const Color(0xFF7CF5FF)][i % 3].withValues(alpha: .85 * fade))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x, y));
    }
  }

  @override
  bool shouldRepaint(_Rays777 old) => old.t != t;
}


/// Golden Royal Horse Carriage: the 8 frames of the original animation play at their own speed as the
/// carriage drives in, then it stops in the middle with golden light and sparkles, and finally drives off.
/// [t] runs 0 → 1 over the whole show (6.6 s).
class RoyalCarriage extends StatefulWidget {
  const RoyalCarriage({super.key, required this.t, required this.width});
  final double t;
  final double width;
  @override
  State<RoyalCarriage> createState() => _RoyalCarriageState();
}

class _RoyalCarriageState extends State<RoyalCarriage> {
  static const _n = 8;
  static const _frameMs = 179; // as in the original video
  static const _total = 6600;
  late final List<ImageProvider> _f = [for (var i = 1; i <= _n; i++) AssetImage('assets/gifts/seq_royal_carriage/f_${i.toString().padLeft(2, '0')}.webp')];
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    for (final f in _f) {
      precacheImage(f, context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.t * _total;
    final w = widget.width;
    // 1) drive in: the original frames, one after another
    final frame = (ms / _frameMs).floor().clamp(0, _n - 1);
    final inEnd = _n * _frameMs; // ~1.4 s
    // 3) drive off to the right after 5.4 s
    final out = Curves.easeInCubic.transform(((ms - 5400) / 1000).clamp(0.0, 1.0));
    // 2) while it waits: a gentle trot (bob) and the light breathing
    final waiting = ms > inEnd && out == 0;
    final bob = waiting ? sin(ms / 1000 * 2 * pi * 2.2) * 5 : 0.0;
    final glow = (ms / inEnd).clamp(0.0, 1.0) * (1 - out) * (0.75 + .25 * sin(ms / 1000 * 2 * pi * 1.3));
    final carW = w * .92;
    return Stack(clipBehavior: Clip.none, children: [
      // golden light behind the carriage
      Align(
        alignment: const Alignment(0, -.12),
        child: Container(
          width: w * 1.2,
          height: w * 1.2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              const Color(0xFFFFE9A0).withValues(alpha: .55 * glow),
              const Color(0xFFFFC233).withValues(alpha: .25 * glow),
              const Color(0x00FFC233),
            ], stops: const [0, .45, 1]),
          ),
        ),
      ),
      // sparkles round the carriage
      Positioned.fill(child: CustomPaint(painter: _RoyalSparkles(ms, glow))),
      Align(
        alignment: const Alignment(0, -.12),
        child: Transform.translate(
          offset: Offset(out * w * 1.3, bob - out * 30),
          child: Transform.scale(
            scale: 1 + out * .25,
            child: SizedBox(
              width: carW,
              height: carW * 480 / 403,
              child: Image(image: _f[frame], fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _RoyalSparkles extends CustomPainter {
  _RoyalSparkles(this.ms, this.k);
  final double ms, k;
  @override
  void paint(Canvas canvas, Size s) {
    if (k <= 0) return;
    final r = Random(7);
    final p = Paint();
    for (var i = 0; i < 46; i++) {
      final x = r.nextDouble() * s.width;
      final y0 = r.nextDouble() * s.height * .8;
      final sp = 20 + r.nextDouble() * 50;
      final y = (y0 + ms / 1000 * sp) % (s.height * .85);
      final tw = .5 + .5 * sin(ms / 1000 * (3 + r.nextDouble() * 5) + i);
      final rad = 1.2 + r.nextDouble() * 2.6;
      p.color = Color.lerp(const Color(0xFFFFF6D0), const Color(0xFFFFC233), r.nextDouble())!.withValues(alpha: (k * tw).clamp(0.0, 1.0));
      // four-point star
      final c = Offset(x, y);
      canvas.drawCircle(c, rad * .7, p);
      final path = Path()
        ..moveTo(c.dx, c.dy - rad * 3)
        ..lineTo(c.dx + rad * .5, c.dy)
        ..lineTo(c.dx, c.dy + rad * 3)
        ..lineTo(c.dx - rad * .5, c.dy)
        ..close()
        ..moveTo(c.dx - rad * 3, c.dy)
        ..lineTo(c.dx, c.dy + rad * .5)
        ..lineTo(c.dx + rad * 3, c.dy)
        ..lineTo(c.dx, c.dy - rad * .5)
        ..close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_RoyalSparkles o) => o.ms != ms || o.k != k;
}
