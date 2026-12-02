import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx;
import '../services/api.dart';
import 'common.dart';
import 'gift_fx.dart' show MetalText;
import 'real_fx.dart';
import 'svga_player.dart';

/// Entrances sold in the store. The stronger the entrance, the more premium it is.
///  1 Star Shine    — big banner, metal Lv text and sparks
///  2 Silver Racer  — silver supercar drives in
///  3 Ruby Storm    — ruby supercar, winged Lv emblem, light burst
///  4 Black Gold    — black-gold supercar, room dims, twinkles
///  5 Golden Legend — gold supercar, golden rays, energy ring and real gold confetti rain (premium)
///  3 Spirit Fox     — a glowing fox runs in and looks around, blue light burst
///  6 Royal Emperor — gold supercar, crown, real fireworks, gold confetti and fanfare (premium, VIP 3+)
/// Silver gets a blue energy ring, Ruby a red spark burst, Black Gold sparks and rising fire embers.
const entranceTiers = {'ent_spark': 1, 'ent_silver': 2, 'ent_ruby': 3, 'ent_fox': 3, 'ent_flame_car': 4, 'ent_black': 4, 'ent_gold': 5, 'ent_royal': 6};
/// entrances that are SVGA files (svgastore.com free pack)
const _svgaEntrances = {'ent_flame_car': 'assets/svga/flame_car.svga'};
/// rendered 3D art for each entrance (assets/entrance/<folder>/f_01..60.webp)
const _art = {'ent_silver': 'silver', 'ent_ruby': 'ruby', 'ent_fox': 'fox', 'ent_black': 'black', 'ent_gold': 'gold', 'ent_royal': 'gold'};
/// animals have no headlights
const _animals = {'ent_fox'};
/// real filmed effects when the entrance arrives: (burst at the car, effects over the whole room)
const _entRealFx = <String, (String?, List<String>)>{
  'ent_silver': ('ring', []),
  'ent_ruby': ('redburst', []),
  'ent_fox': ('blueburst', []),
  'ent_black': ('redburst', ['embers']),
  'ent_gold': ('ring', ['goldrain']),
  'ent_royal': ('blueburst', ['goldrain', 'fireworks']),
};

/// Entrance someone has on right now (null = the free one).
String? activeEntrance(Map<String, dynamic>? p) {
  final id = p?['entrance_id'] as String?;
  final until = DateTime.tryParse('${p?['entrance_until']}');
  if (id == null || until == null || until.isBefore(DateTime.now())) return null;
  return id;
}

/// Little picture of an entrance for the store.
String entranceThumb(String id) => 'assets/entrance/thumb_$id.webp';

/// "X joined the room". Free: a banner (and a "Lv.N" for level 10+). Bought entrances are much bigger.
class EntryShow extends StatefulWidget {
  const EntryShow({super.key, required this.row, required this.onDone, this.entrance});
  final Map<String, dynamic> row;
  final VoidCallback onDone;
  /// show this entrance instead of the person's own (store preview)
  final String? entrance;
  @override
  State<EntryShow> createState() => _EntryShowState();
}

class _EntryShowState extends State<EntryShow> {
  @override
  Widget build(BuildContext context) {
    final p = Profiles.get(widget.row['user_id'] as String?);
    final id = widget.entrance ?? activeEntrance(p);
    final tier = entranceTiers[id] ?? 0;
    if (_svgaEntrances[id] != null) return _SvgaEntrance(profile: p, source: _svgaEntrances[id]!, onDone: widget.onDone);
    if (tier >= 2 && _art[id] != null) return _CarEntrance(profile: p, tier: tier, art: _art[id]!, animal: _animals.contains(id), fx: _entRealFx[id], onDone: widget.onDone);
    return _LightEntrance(profile: p, star: tier == 1, onDone: widget.onDone);
  }
}

class _LightEntrance extends StatefulWidget {
  const _LightEntrance({required this.profile, required this.star, required this.onDone});
  final Map<String, dynamic>? profile;
  final bool star;
  final VoidCallback onDone;
  @override
  State<_LightEntrance> createState() => _LightEntranceState();
}

class _LightEntranceState extends State<_LightEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200), animationBehavior: AnimationBehavior.preserve);
  static final _sparks = List.generate(26, (i) {
    final r = math.Random(i * 13 + 5);
    return [r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()];
  });

  @override
  void initState() {
    super.initState();
    if (widget.star) Sfx.play('entrance_star', volume: .7, always: true);
    _a.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final lv = levelOf(p);
    final vip = vipLevelOf(p);
    // free: colour by level, "Lv.N" from level 10; the Star Shine entrance is always gold with the big text
    final tier = widget.star ? 3 : (lv >= 40 ? 2 : (lv >= 10 ? 1 : 0));
    const frames = [
      [Color(0xFF1E8C6E), Color(0xFF0B3D33), Color(0xFF7CF5B5)],
      [Color(0xFF4A2BC2), Color(0xFF1A0E52), Color(0xFFB9A6FF)],
      [Color(0xFFB0122B), Color(0xFF4A0611), Color(0xFFFFC94A)],
      [Color(0xFFE9B949), Color(0xFF6B4A12), Color(0xFFFFF3B0)],
    ];
    final f = frames[tier];
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return AnimatedBuilder(
          animation: _a,
          builder: (_, __) {
            final t = _a.value;
            // banner: fly in from the right, hold, fly out to the left
            final inT = Curves.easeOutCubic.transform((t / .18).clamp(0.0, 1.0));
            final outT = Curves.easeInCubic.transform(((t - .8) / .2).clamp(0.0, 1.0));
            final x = w * (1 - inT) - w * 1.1 * outT;
            final shine = ((t - .15) / .5).clamp(0.0, 1.0);
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: x + 10,
                top: 0,
                width: w - 20,
                child: _banner(p, lv, f, shine),
              ),
              if (tier >= 1) Positioned.fill(top: 80, child: _levelShow(lv, f, t, vip: vip, big: widget.star)),
            ]);
          },
        );
      }),
    );
  }

  Widget _banner(Map<String, dynamic>? p, int lv, List<Color> f, double shine) {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(colors: [f[0], f[1], f[1].withValues(alpha: .0)], stops: const [0, .6, 1]),
        border: Border.all(color: f[2].withValues(alpha: .9), width: 1.5),
        boxShadow: [BoxShadow(color: f[0].withValues(alpha: .6), blurRadius: 16)],
      ),
      child: Stack(children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(23),
            child: FractionalTranslation(
              translation: Offset(-1 + shine * 2, 0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .28), Colors.white.withValues(alpha: 0)], stops: const [.35, .5, .65]),
                ),
              ),
            ),
          ),
        ),
        Row(children: [
          const SizedBox(width: 3),
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: f[2], width: 2)),
            child: Avatar(profile: p, size: 38),
          ),
          const SizedBox(width: 8),
          LevelBadge(lv),
          if (isPremium(p)) ...[const SizedBox(width: 4), VipBadge(p)],
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${p?['username'] ?? 'Someone'}', style: TextStyle(color: f[2], fontWeight: FontWeight.w900)),
                const TextSpan(text: '  joined the room', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, shadows: [Shadow(color: Colors.black54, blurRadius: 4)]),
            ),
          ),
          const SizedBox(width: 30),
        ]),
      ]),
    );
  }

  /// Big metallic "Lv.N" with light sweep and sparks.
  Widget _levelShow(int lv, List<Color> f, double t, {int vip = 0, bool big = false}) {
    final appear = Curves.elasticOut.transform(((t - .05) / .35).clamp(0.0, 1.0));
    final fade = 1 - ((t - .75) / .25).clamp(0.0, 1.0);
    final sweep = ((t - .2) / .5).clamp(0.0, 1.0);
    return Opacity(
      opacity: fade,
      child: Align(
        alignment: const Alignment(0, .35),
        child: Transform.scale(
          scale: .4 + .6 * appear,
          child: SizedBox(
            width: 260,
            height: 120,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              // glow plate
              Container(
                width: 220,
                height: 70,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(40),
                  gradient: RadialGradient(colors: [f[2].withValues(alpha: .45), f[0].withValues(alpha: 0)]),
                ),
              ),
              CustomPaint(size: const Size(260, 120), painter: _SparkPainter(_sparks, t, f[2], big ? 2.2 : 1)),
              MetalText(vip > 0 ? 'VIP $vip' : 'Lv.$lv', size: 64, sweep: sweep, tint: f[2]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.sparks, this.t, this.color, [this.spread = 1]);
  final List<List<double>> sparks;
  final double t;
  final Color color;
  final double spread;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    for (final p in sparks) {
      final life = ((t - p[2] * .4) / .6).clamp(0.0, 1.0);
      if (life <= 0 || life >= 1) continue;
      final a = p[0] * math.pi * 2;
      final d = (20 + life * (60 + p[1] * 90)) * spread;
      final pos = c + Offset(math.cos(a) * d * 1.4, math.sin(a) * d * .6);
      final r = (1 - life) * (2 + p[3] * 3);
      canvas.drawCircle(pos, r * 2.2, Paint()..color = color.withValues(alpha: .25 * (1 - life)));
      canvas.drawCircle(pos, r, Paint()..color = Colors.white.withValues(alpha: 1 - life));
    }
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.t != t;
}


// ---------------------------------------------------------------------------------------------- car entrances
// headlight positions (fraction of the 9:16 frame) for each of the 60 rendered frames: [lx, ly, rx, ry]
const _heads = <List<double>>[[-0.111, 0.450, -0.019, 0.449], [-0.095, 0.451, 0.002, 0.450], [-0.077, 0.453, 0.025, 0.452], [-0.059, 0.454, 0.048, 0.453], [-0.039, 0.455, 0.073, 0.454], [-0.018, 0.457, 0.099, 0.455], [0.003, 0.458, 0.126, 0.457], [0.026, 0.460, 0.154, 0.458], [0.049, 0.462, 0.184, 0.460], [0.073, 0.464, 0.214, 0.462], [0.098, 0.466, 0.245, 0.463], [0.124, 0.468, 0.277, 0.465], [0.151, 0.470, 0.309, 0.467], [0.177, 0.472, 0.342, 0.469], [0.205, 0.474, 0.375, 0.471], [0.232, 0.476, 0.408, 0.473], [0.260, 0.479, 0.441, 0.475], [0.287, 0.481, 0.474, 0.477], [0.314, 0.483, 0.506, 0.479], [0.340, 0.486, 0.536, 0.480], [0.365, 0.488, 0.566, 0.482], [0.390, 0.491, 0.594, 0.484], [0.413, 0.493, 0.620, 0.486], [0.434, 0.494, 0.644, 0.487], [0.453, 0.496, 0.666, 0.488], [0.470, 0.498, 0.685, 0.489], [0.486, 0.499, 0.702, 0.490], [0.499, 0.500, 0.717, 0.491], [0.510, 0.501, 0.729, 0.491], [0.518, 0.502, 0.738, 0.492], [0.525, 0.503, 0.746, 0.492], [0.530, 0.503, 0.752, 0.492], [0.533, 0.503, 0.755, 0.492], [0.534, 0.503, 0.757, 0.492], [0.534, 0.503, 0.758, 0.492], [0.533, 0.503, 0.758, 0.492], [0.532, 0.503, 0.758, 0.492], [0.530, 0.502, 0.757, 0.491], [0.528, 0.502, 0.756, 0.491], [0.526, 0.501, 0.755, 0.490], [0.527, 0.509, 0.756, 0.497], [0.528, 0.515, 0.757, 0.502], [0.529, 0.517, 0.758, 0.504], [0.529, 0.515, 0.758, 0.502], [0.528, 0.512, 0.757, 0.499], [0.528, 0.510, 0.757, 0.498], [0.528, 0.510, 0.757, 0.498], [0.528, 0.512, 0.757, 0.499], [0.528, 0.513, 0.757, 0.500], [0.528, 0.513, 0.757, 0.500], [0.528, 0.513, 0.757, 0.500], [0.528, 0.512, 0.757, 0.499], [0.528, 0.512, 0.757, 0.499], [0.528, 0.512, 0.757, 0.499], [0.528, 0.512, 0.757, 0.500], [0.528, 0.512, 0.757, 0.500], [0.528, 0.512, 0.757, 0.500], [0.528, 0.512, 0.757, 0.500], [0.528, 0.512, 0.757, 0.500], [0.528, 0.512, 0.757, 0.499]];

class _CarEntrance extends StatefulWidget {
  const _CarEntrance({required this.profile, required this.tier, required this.art, required this.animal, required this.onDone, this.fx});
  final String art;
  final (String?, List<String>)? fx;
  final bool animal;
  final Map<String, dynamic>? profile;
  final int tier;
  final VoidCallback onDone;
  @override
  State<_CarEntrance> createState() => _CarEntranceState();
}

class _CarEntranceState extends State<_CarEntrance> with SingleTickerProviderStateMixin {
  static const _carStart = .25; // seconds before the car shows up
  static const _fps = 24.0;
  static const _stopFrame = 40;
  late final double _secs = widget.tier >= 6 ? 7.0 : widget.tier >= 5 ? 6.2 : 5.6;
  late final AnimationController _a = AnimationController(vsync: this, duration: Duration(milliseconds: (_secs * 1000).round()), animationBehavior: AnimationBehavior.preserve);
  late final List<ImageProvider> _frames = [
    for (var i = 1; i <= 60; i++) AssetImage('assets/entrance/${widget.art}/f_${i.toString().padLeft(2, '0')}.webp'),
  ];
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    // the real effects play when the car stops; start decoding them now
    final fx = widget.fx;
    if (fx != null) precacheRealFx(context, [if (fx.$1 != null) fx.$1!, ...fx.$2]);
    // decode the frames first so the car moves smoothly
    Future.wait([for (final f in _frames) precacheImage(f, context).catchError((_) {})]).timeout(const Duration(seconds: 3), onTimeout: () => []).whenComplete(() {
      if (!mounted) return;
      Sfx.play(widget.animal ? 'entrance_star' : 'entrance_car', volume: .8, always: true);
      if (widget.tier >= 6) Future.delayed(const Duration(milliseconds: 1900), () => Sfx.play('entrance_royal', volume: .8, always: true));
      _a.forward().whenComplete(widget.onDone);
    });
  }

  @override
  void dispose() {
    _a.dispose();
    // free the 60 decoded car frames (memory on old phones)
    for (final f in _frames) {
      f.evict();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final lv = levelOf(p);
    final vip = vipLevelOf(p);
    final tier = widget.tier;
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final fh = w * 16 / 9; // frames are 9:16, fit to width
        final top = ((h - fh) / 2).clamp(-fh * .1, h);
        return AnimatedBuilder(
          animation: _a,
          builder: (_, __) {
            final s = _a.value * _secs;
            final frame = ((s - _carStart) * _fps).floor().clamp(0, 59);
            final stopAt = _carStart + _stopFrame / _fps;
            final since = s - stopAt;
            final out = 1 - ((s - (_secs - .7)) / .7).clamp(0.0, 1.0);
            final hd = _heads[frame];
            // a little shake when the gold cars stop
            final shake = tier >= 5 && since > 0 && since < .35 ? math.sin(since * 90) * 5 * (1 - since / .35) : 0.0;
            return Opacity(
              opacity: out,
              child: Transform.translate(
                offset: Offset(shake, 0),
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CarFxBack(t: s, stopAt: stopAt, tier: tier, top: top, fh: fh, vp: Offset(hd[0] * w, top + hd[1] * fh)),
                    ),
                  ),
                  if (s >= _carStart)
                    Positioned(left: 0, right: 0, top: top, height: fh, child: Image(image: _frames[frame], fit: BoxFit.fill, gaplessPlayback: true)),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CarFxFront(
                        t: s,
                        stopAt: stopAt,
                        tier: tier,
                        lights: widget.animal ? const [] : [Offset(hd[0] * w, top + hd[1] * fh), Offset(hd[2] * w, top + hd[3] * fh)],
                        near: (frame / _stopFrame).clamp(0.0, 1.0),
                        center: Offset(w / 2, top + fh * .49),
                      ),
                    ),
                  ),
                  // real filmed effects once it arrives: a light burst at the car, then rain / fireworks over the room
                  if (widget.fx != null && since > -.05) ...[
                    for (final n in widget.fx!.$2)
                      if (n == 'fireworks')
                        Positioned(left: 0, right: 0, top: h * .02, height: w * 9 / 16 * 1.25, child: const RealFx('fireworks', loop: true))
                      else
                        Positioned.fill(child: RealFx(n, loop: true, opacity: .9)),
                    if (widget.fx!.$1 != null) RealBurst(widget.fx!.$1!, center: Offset(w / 2, top + fh * .49), size: w * 1.1),
                  ],
                  if (tier >= 3 && since > 0) Positioned(left: 0, right: 0, top: top + fh * .62, child: _emblem(lv, vip, since)),
                  if (tier == 2 && since > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: top + fh * .62,
                      child: Center(child: Transform.scale(scale: Curves.elasticOut.transform((since / .7).clamp(0.0, 1.0)), child: SizedBox(width: 200, height: 70, child: MetalText(vip > 0 ? vipLabel(vip) : 'Lv.$lv', size: 50, sweep: ((since - .3) / 1.2).clamp(0.0, 1.0), tint: const Color(0xFFE8EEF6))))),
                    ),
                  if (since > .25)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: top + fh * .79,
                      child: Transform.translate(
                        offset: Offset(-w * (1 - Curves.easeOutCubic.transform(((since - .25) / .5).clamp(0.0, 1.0))), 0),
                        child: Center(child: _nameplate(p, lv, ((since - 1.2) / .8).clamp(0.0, 1.0))),
                      ),
                    ),
                ]),
              ),
            );
          },
        );
      }),
    );
  }

  Widget _emblem(int lv, int vip, double since) {
    final pop = Curves.elasticOut.transform((since / .8).clamp(0.0, 1.0));
    final gold = widget.tier >= 5;
    return Center(
      child: Transform.scale(
        scale: .3 + .7 * pop,
        child: SizedBox(
          width: 330,
          height: 110,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Positioned(left: 0, top: 0, child: Image.asset('assets/entrance/wing.webp', width: 130)),
            Positioned(right: 0, top: 0, child: Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(-1, 1, 1), child: Image.asset('assets/entrance/wing.webp', width: 130))),
            Positioned(
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xF22E0E46),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFF5C864), width: 2.5),
                  boxShadow: [BoxShadow(color: (gold ? const Color(0xFFFFC94A) : const Color(0xFFB36BFF)).withValues(alpha: .55), blurRadius: 22)],
                ),
                child: SizedBox(width: 150, height: 58, child: MetalText(vip > 0 ? vipLabel(vip) : 'Lv.$lv', size: 46, sweep: ((since - .4) / 1.2).clamp(0.0, 1.0))),
              ),
            ),
            if (widget.tier >= 6)
              Positioned(
                top: -38 + 30 * (1 - Curves.bounceOut.transform(((since - .3) / .8).clamp(0.0, 1.0))),
                child: Opacity(opacity: ((since - .3) / .2).clamp(0.0, 1.0), child: const Text('👑', style: TextStyle(fontSize: 46))),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _nameplate(Map<String, dynamic>? p, int lv, double shine) {
    final tier = widget.tier;
    final colors = switch (tier) {
      2 => const [Color(0xFF6E7C92), Color(0xFF2C3442)],
      3 => const [Color(0xFFB0122B), Color(0xFF4A0611)],
      4 => const [Color(0xFF2A2030), Color(0xFF0E0A12)],
      _ => const [Color(0xFFD9A23A), Color(0xFF6B4A12)],
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(29),
        gradient: LinearGradient(colors: colors),
        border: Border.all(color: const Color(0xFFF5C864), width: 2),
        boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .6), blurRadius: 18)],
      ),
      child: Stack(children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(29),
            child: FractionalTranslation(
              translation: Offset(-1 + shine * 2, 0),
              child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .35), Colors.white.withValues(alpha: 0)], stops: const [.35, .5, .65]))),
            ),
          ),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 4),
          Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFE9A8), width: 2)), child: Avatar(profile: p, size: 48)),
          const SizedBox(width: 10),
          Flexible(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p?['username'] ?? 'Someone'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, shadows: [Shadow(color: Colors.black54, blurRadius: 4)])),
              Text(tier >= 6 ? 'the emperor has arrived' : widget.animal ? 'arrived with the spirit fox' : 'drove in · joined the room', style: const TextStyle(color: Color(0xFFFFE1A0), fontSize: 11.5, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(width: 8),
          LevelBadge(lv),
          if (isPremium(p)) ...[const SizedBox(width: 4), VipBadge(p)],
          const SizedBox(width: 14),
        ]),
      ]),
    );
  }
}

/// Behind the car: room dims, speed lines, floor glow, golden rays.
class _CarFxBack extends CustomPainter {
  _CarFxBack({required this.t, required this.stopAt, required this.tier, required this.top, required this.fh, required this.vp});
  final double t, stopAt, top, fh;
  final int tier;
  final Offset vp;
  static final _streaks = List.generate(46, (i) {
    final r = math.Random(i * 31 + 7);
    return [r.nextDouble() * math.pi * 2, r.nextDouble(), .6 + r.nextDouble() * .8];
  });

  @override
  void paint(Canvas c, Size s) {
    // dim the room
    final dim = (t / .35).clamp(0.0, 1.0) * (tier >= 4 ? .6 : .42);
    c.drawRect(Offset.zero & s, Paint()..color = Color.fromRGBO(4, 2, 10, dim));
    // golden rays turning slowly behind everything (gold entrances)
    if (tier >= 5 && t > stopAt - .2) {
      final k = ((t - stopAt + .2) / .6).clamp(0.0, 1.0);
      final cen = Offset(s.width / 2, top + fh * .47);
      final paint = Paint()..color = const Color(0xFFFFD36B).withValues(alpha: .16 * k);
      for (var i = 0; i < 16; i++) {
        final a = i / 16 * math.pi * 2 + t * .35;
        final path = Path()
          ..moveTo(cen.dx, cen.dy)
          ..lineTo(cen.dx + math.cos(a - .07) * 900, cen.dy + math.sin(a - .07) * 900)
          ..lineTo(cen.dx + math.cos(a + .07) * 900, cen.dy + math.sin(a + .07) * 900)
          ..close();
        c.drawPath(path, paint);
      }
    }
    // speed lines while the car is fast
    final speed = t < stopAt ? math.pow((1 - (t / stopAt)).clamp(0.0, 1.0), .8).toDouble() : 0.0;
    if (speed > .02) {
      final p = Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final st in _streaks) {
        final r0 = ((st[1] + t * 1.8 * st[2]) % 1.0) * 700;
        final r1 = r0 + 90 * st[2] * speed;
        p.color = const Color(0xFFDCC8FF).withValues(alpha: .65 * speed);
        c.drawLine(vp + Offset(math.cos(st[0]) * r0, math.sin(st[0]) * r0), vp + Offset(math.cos(st[0]) * r1, math.sin(st[0]) * r1), p);
      }
    }
    // coloured glow on the floor
    final k = ((t - .6) / .9).clamp(0.0, 1.0);
    final col = switch (tier) { 2 => const Color(0xFF8FB8FF), 3 => const Color(0xFFFF3B5C), 4 => const Color(0xFFAA5AFF), _ => const Color(0xFFFFC94A) };
    c.drawOval(Rect.fromCenter(center: Offset(s.width / 2, top + fh * .6), width: s.width * .95, height: fh * .2),
        Paint()
          ..color = col.withValues(alpha: .45 * k)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
  }

  @override
  bool shouldRepaint(_CarFxBack o) => o.t != t;
}

/// In front of the car: headlight flares, the burst when it stops, sparks and twinkles.
class _CarFxFront extends CustomPainter {
  _CarFxFront({required this.t, required this.stopAt, required this.tier, required this.lights, required this.near, required this.center});
  final double t, stopAt, near;
  final int tier;
  final List<Offset> lights;
  final Offset center;
  static final _sparks = List.generate(70, (i) {
    final r = math.Random(i * 17 + 3);
    final a = math.pi * (1.05 + r.nextDouble() * .9);
    final v = 4 + r.nextDouble() * 9;
    return [math.cos(a) * v, math.sin(a) * v, 1.5 + r.nextDouble() * 2, r.nextDouble()];
  });
  static final _stars = List.generate(24, (i) {
    final r = math.Random(i * 7 + 11);
    return [r.nextDouble(), r.nextDouble() * .75, r.nextDouble() * 6.28, 2 + r.nextDouble() * 3];
  });

  @override
  void paint(Canvas c, Size s) {
    final since = t - stopAt;
    final k = since * 24; // frames since stop
    // headlights; they flash twice after the car stops
    final flash = (k >= 3 && k < 5) || (k >= 9 && k < 11) ? 1.6 : 1.0;
    final r = (4 + 9 * near) * flash;
    for (final l in lights) {
      c.drawCircle(l, r * 2.6, Paint()
        ..color = const Color(0xFFB4D2FF).withValues(alpha: .45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 1.6));
      c.drawCircle(l, r * .9, Paint()..color = Colors.white.withValues(alpha: .95));
      c.drawLine(l - Offset(r * 4, 0), l + Offset(r * 4, 0), Paint()
        ..color = const Color(0xFFAACBFF).withValues(alpha: .6)
        ..strokeWidth = math.max(1, r / 5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    }
    if (since < 0) return;
    // ring + flash at the moment it stops
    if (k < 14) {
      final f = 1 - k / 14;
      final rr = 20 + k * 22;
      c.drawOval(Rect.fromCenter(center: center, width: rr * 2, height: rr), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFFFD278).withValues(alpha: .9 * f));
      c.drawOval(Rect.fromCenter(center: center, width: 180 * f, height: 110 * f), Paint()
        ..color = const Color(0xFFFFE6AA).withValues(alpha: .7 * f)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30));
    }
    // sparks fly up and fall
    final count = tier >= 4 ? 70 : tier >= 3 ? 45 : 25;
    for (final sp in _sparks.take(count)) {
      final a = (1 - k / 45).clamp(0.0, 1.0);
      if (a <= 0) break;
      final pos = center + Offset(sp[0] * k * 3, sp[1] * k * 3 + .35 * k * k);
      final col = sp[3] < .4 ? const Color(0xFFFFDC78) : sp[3] < .75 ? Colors.white : const Color(0xFFC88CFF);
      c.drawCircle(pos, sp[2], Paint()..color = col.withValues(alpha: a));
    }
    // twinkles
    if (tier >= 4) {
      final p = Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final st in _stars) {
        final a = ((math.sin(t * 6 + st[2]) + 1) / 2) * (since / .3).clamp(0.0, 1.0);
        final L = st[3] * (1 + a);
        final o = Offset(st[0] * s.width, st[1] * s.height);
        p.color = const Color(0xFFFFEBB4).withValues(alpha: .85 * a);
        c.drawLine(o - Offset(L * 2, 0), o + Offset(L * 2, 0), p);
        c.drawLine(o - Offset(0, L * 2), o + Offset(0, L * 2), p);
      }
    }
    // gold confetti and fireworks for the gold entrances are real filmed effects (see real_fx.dart)
  }

  @override
  bool shouldRepaint(_CarFxFront o) => o.t != t;
}


/// An SVGA entrance: the animation plays across the room with "<name> joined the room" under it.
class _SvgaEntrance extends StatefulWidget {
  const _SvgaEntrance({required this.profile, required this.source, required this.onDone});
  final Map<String, dynamic>? profile;
  final String source;
  final VoidCallback onDone;
  @override
  State<_SvgaEntrance> createState() => _SvgaEntranceState();
}

class _SvgaEntranceState extends State<_SvgaEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5400), animationBehavior: AnimationBehavior.preserve)
    ..forward().whenComplete(widget.onDone);

  @override
  void initState() {
    super.initState();
    Sfx.play('entrance_car', volume: .8, always: true);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final w = MediaQuery.of(context).size.width;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, child) {
          final t = _a.value;
          final fade = (t < .06 ? t / .06 : (t > .9 ? (1 - t) / .1 : 1.0)).clamp(0.0, 1.0);
          return Opacity(opacity: fade, child: child);
        },
        child: Align(
          alignment: const Alignment(0, -.15),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: w, height: w * 300 / 720, child: SvgaView(source: widget.source, loops: 2, fit: BoxFit.contain)),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xEE8A1E06), Color(0xCC3A0A02)]),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFFFB347), width: 1.5),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Avatar(profile: p, size: 34),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: w * .6),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${p?['username'] ?? 'Someone'}', style: const TextStyle(color: Color(0xFFFFD36B), fontWeight: FontWeight.w900)),
                      const TextSpan(text: '  joined the room', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
