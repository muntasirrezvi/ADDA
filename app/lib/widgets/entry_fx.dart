import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx;
import '../services/api.dart';
import 'common.dart';
import 'gift_fx.dart' show MetalText;
import 'real_fx.dart';
import 'svga_player.dart';

/// Entrances sold in the store. All are rendered from real 3D models (media/game-art/real_entrance.py).
/// The stronger the entrance, the more premium it is.
///  2 Cheetah Rush   — a real cheetah sprints across the room
///  2 Silver Racer   — silver Audi R8 drives in, blue energy ring
///  3 Ruby Storm     — ruby R8, winged Lv emblem, red light burst
///  3 Black Panther  — a black panther sprints across, blue light burst
///  4 Black Gold     — black R8, room dims, sparks and rising fire embers
///  4 Sky Hawk       — a helicopter flies in and hovers
///  4 Fighter Jet    — an F/A-18 sweeps past and climbs away
///  5 Luxury Yacht   — a yacht sails in on its own patch of sea (premium)
///  5 Golden Legend  — gold R8, golden rays and real gold confetti rain (premium)
///  5 Falcon Rocket  — a Falcon 9 lifts off through the room, fireworks (premium)
///  6 Royal Emperor  — gold R8, crown, real fireworks, gold confetti and fanfare (premium, VIP 3+)
const entranceTiers = {
  'ent_p_supercar': 4, 'ent_p_carriage': 5, 'ent_p_jet': 6, 'ent_p_yacht': 5, 'ent_p_chopper': 3, 'ent_p_pink': 4, 'ent_p_balloon': 3, 'ent_p_suv': 4,
  'ent_spark': 2, 'ent_silver': 2, 'ent_ruby': 3, 'ent_fox': 3, 'ent_flame_car': 4, 'ent_black': 4, 'ent_heli': 4, 'ent_jet': 4,
  'ent_yacht': 5, 'ent_gold': 5, 'ent_rocket': 5, 'ent_royal': 6, 'ent_tiger': 5,
  'ent_magic_door': 3, 'ent_city_car': 3, 'ent_super_bike': 4, 'ent_yellow_ferrari': 5, 'ent_premium_3d': 6, 'ent_special_vip': 6,
  'ent_red_dragon': 5, 'ent_sky_eagle': 5, 'ent_golden_bike': 5, 'ent_admin': 6, 'ent_white_swan': 5,
};
/// one-picture entrances (AI art): (picture, sound, line under the name, glow colour, effects)
const _stillEntrances = <String, (String, String, String, Color, List<String>)>{
  'ent_p_supercar': ('assets/entrance/ent_p_supercar.webp', 'entrance_royal', 'drove in by black supercar', Color(0xFFE8C47C), ['goldrain']),
  'ent_p_carriage': ('assets/entrance/ent_p_carriage.webp', 'entrance_royal', 'arrived in the royal carriage', Color(0xFFFFD98A), ['goldrain', 'fireworks']),
  'ent_p_jet': ('assets/entrance/ent_p_jet.webp', 'entrance_royal', 'flew in by private jet', Color(0xFF9FD8FF), ['fireworks']),
  'ent_p_yacht': ('assets/entrance/ent_p_yacht.webp', 'entrance_star', 'sailed in on a luxury yacht', Color(0xFF7FE3FF), ['goldrain']),
  'ent_p_chopper': ('assets/entrance/ent_p_chopper.webp', 'entrance_royal', 'rode in on a gold chopper', Color(0xFFFFB347), ['embers']),
  'ent_p_pink': ('assets/entrance/ent_p_pink.webp', 'entrance_star', 'drove in by pink convertible', Color(0xFFFF8AC8), []),
  'ent_p_balloon': ('assets/entrance/ent_p_balloon.webp', 'entrance_star', 'floated in by gold balloon', Color(0xFFFFD98A), ['goldrain']),
  'ent_p_suv': ('assets/entrance/ent_p_suv.webp', 'entrance_royal', 'pulled up in a black SUV', Color(0xFFE8C47C), []),
  'ent_yellow_ferrari': ('assets/entrance/yellow_ferrari.webp', 'entrance_royal', 'roared in by yellow Ferrari', Color(0xFFFFD21A), ['goldrain']),
  'ent_super_bike': ('assets/entrance/super_bike.webp', 'entrance_royal', 'rode in on a super bike', Color(0xFFB06AFF), ['embers']),
  'ent_magic_door': ('assets/entrance/magic_door.webp', 'entrance_star', 'came through the Magic Door', Color(0xFFB06AFF), ['goldrain']),
  'ent_city_car': ('assets/entrance/city_car.webp', 'entrance_star', 'drove in by city car', Color(0xFFFF4A4A), []),
  'ent_premium_3d': ('assets/entrance/premium_3d.webp', 'g_roar', 'flew in on the golden dragon', Color(0xFFFFA21A), ['embers', 'fireworks']),
  'ent_special_vip': ('assets/entrance/special_vip.webp', 'entrance_royal', 'the VIP carriage has arrived', Color(0xFFE0B0FF), ['goldrain', 'fireworks']),
};
/// entrances that are SVGA files (svgastore.com free pack)
const _svgaEntrances = {
  'ent_flame_car': 'assets/svga/flame_car.svga',
  'ent_red_dragon': 'assets/svga/red_dragon.svga',
  'ent_sky_eagle': 'assets/svga/sky_eagle.svga',
  'ent_golden_bike': 'assets/svga/golden_bike.svga',
  'ent_admin': 'assets/svga/admin_entrance.svga',
  'ent_white_swan': 'assets/svga/white_swan_moon.svga', // from Rezvi
};
/// how each SVGA entrance is shown: (picture height / width, how long, times played, play the car sound).
/// Rezvi's files are played exactly as given (their own pictures, colours and music); only the flame car,
/// which has no music of its own, gets the engine sound.
const _svgaEntranceSpec = <String, (double, int, int, bool)>{
  'ent_flame_car': (300 / 720, 5400, 2, true),
  'ent_red_dragon': (1280 / 720, 6700, 1, false),
  'ent_sky_eagle': (1334 / 750, 5200, 1, false),
  'ent_golden_bike': (1334 / 750, 6200, 1, false),
  'ent_admin': (68 / 310, 6200, 2, false),
  'ent_white_swan': (1280 / 720, 5200, 1, false), // 80 frames at 20 fps, then holds the last one
};
/// rendered 3D art for each entrance (assets/entrance/<folder>/f_01..60.webp)
const _art = {
  'ent_spark': 'cheetah', 'ent_silver': 'silver', 'ent_ruby': 'ruby', 'ent_fox': 'panther', 'ent_black': 'black', 'ent_gold': 'gold',
  'ent_royal': 'gold', 'ent_heli': 'heli', 'ent_jet': 'jet', 'ent_yacht': 'yacht', 'ent_rocket': 'rocket',
};
/// only the cars have headlights
const _noLights = {'ent_spark', 'ent_fox', 'ent_heli', 'ent_jet', 'ent_yacht', 'ent_rocket'};
/// these keep moving on the spot after they arrive: frames 41..60 repeat
const _hover = {'heli', 'yacht'};
/// these show no big level text
const _noLevel = {'ent_spark'};
/// sound for each entrance (cars: the engine)
const _sound = {'ent_spark': 'g_roar', 'ent_fox': 'g_roar', 'ent_heli': 'g_heli', 'ent_jet': 'g_jet', 'ent_yacht': 'g_boat', 'ent_rocket': 'g_rocket'};
/// the line under the name
const _arrived = {
  'ent_spark': 'raced in with a cheetah',
  'ent_fox': 'arrived with the black panther',
  'ent_heli': 'flew in by helicopter',
  'ent_jet': 'flew in by fighter jet',
  'ent_yacht': 'sailed in on a luxury yacht',
  'ent_rocket': 'launched in by rocket',
  'ent_royal': 'the emperor has arrived',
};
/// real filmed effects when the entrance arrives: (burst at the car, effects over the whole room)
const _entRealFx = <String, (String?, List<String>)>{
  'ent_spark': ('ring', []),
  'ent_silver': ('ring', []),
  'ent_ruby': ('redburst', []),
  'ent_fox': ('blueburst', []),
  'ent_black': ('redburst', ['embers']),
  'ent_heli': ('ring', []),
  'ent_jet': ('redburst', []),
  'ent_yacht': ('blueburst', ['goldrain']),
  'ent_gold': ('ring', ['goldrain']),
  'ent_rocket': ('ring', ['fireworks']),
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
    if (_svgaEntrances[id] != null) return _SvgaEntrance(profile: p, source: _svgaEntrances[id]!, spec: _svgaEntranceSpec[id] ?? (300 / 720, 5400, 2, true), onDone: widget.onDone);
    if (id == 'ent_tiger') return _TigerEntrance(profile: p, onDone: widget.onDone);
    final still = _stillEntrances[id];
    if (still != null) return _StillEntrance(profile: p, asset: still.$1, sound: still.$2, line: still.$3, glow: still.$4, fx: still.$5, onDone: widget.onDone);
    // SVIP without a bought entrance: their level's banner slides in with their name
    final vip = vipLevelOf(p);
    if (id == null && widget.entrance == null && vip > 0) return _BannerEntrance(profile: p, asset: 'assets/entrance/svip${vip.clamp(1, 10)}_banner.webp', onDone: widget.onDone);
    if (tier >= 2 && _art[id] != null) return _CarEntrance(profile: p, id: id!, tier: tier, art: _art[id]!, animal: _noLights.contains(id), fx: _entRealFx[id], onDone: widget.onDone);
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
const _heads = <List<double>>[[-0.109, 0.439, -0.014, 0.438], [-0.09, 0.441, 0.01, 0.439], [-0.071, 0.443, 0.035, 0.441], [-0.05, 0.445, 0.061, 0.443], [-0.028, 0.447, 0.088, 0.445], [-0.005, 0.449, 0.117, 0.447], [0.02, 0.451, 0.147, 0.449], [0.045, 0.454, 0.178, 0.451], [0.072, 0.456, 0.211, 0.454], [0.099, 0.459, 0.244, 0.456], [0.127, 0.462, 0.279, 0.459], [0.156, 0.465, 0.314, 0.462], [0.186, 0.468, 0.35, 0.464], [0.216, 0.472, 0.387, 0.467], [0.247, 0.475, 0.423, 0.47], [0.278, 0.478, 0.46, 0.473], [0.309, 0.482, 0.497, 0.476], [0.34, 0.486, 0.533, 0.479], [0.371, 0.489, 0.569, 0.482], [0.4, 0.493, 0.603, 0.485], [0.429, 0.497, 0.636, 0.488], [0.457, 0.5, 0.667, 0.491], [0.483, 0.504, 0.697, 0.494], [0.507, 0.507, 0.723, 0.496], [0.529, 0.509, 0.748, 0.498], [0.548, 0.512, 0.77, 0.5], [0.566, 0.514, 0.789, 0.501], [0.581, 0.517, 0.805, 0.503], [0.593, 0.519, 0.819, 0.504], [0.603, 0.52, 0.83, 0.505], [0.611, 0.522, 0.838, 0.506], [0.616, 0.523, 0.844, 0.507], [0.62, 0.523, 0.849, 0.507], [0.621, 0.524, 0.851, 0.507], [0.621, 0.524, 0.852, 0.507], [0.621, 0.524, 0.852, 0.507], [0.619, 0.524, 0.852, 0.507], [0.617, 0.524, 0.85, 0.507], [0.614, 0.524, 0.849, 0.507], [0.613, 0.523, 0.848, 0.506], [0.614, 0.53, 0.85, 0.512], [0.616, 0.536, 0.852, 0.518], [0.617, 0.538, 0.853, 0.519], [0.617, 0.536, 0.853, 0.517], [0.616, 0.533, 0.852, 0.514], [0.616, 0.531, 0.851, 0.513], [0.615, 0.531, 0.851, 0.513], [0.616, 0.533, 0.851, 0.515], [0.616, 0.534, 0.852, 0.516], [0.616, 0.534, 0.852, 0.516], [0.616, 0.534, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515], [0.616, 0.533, 0.852, 0.515]];

class _CarEntrance extends StatefulWidget {
  const _CarEntrance({required this.profile, required this.id, required this.tier, required this.art, required this.animal, required this.onDone, this.fx});
  final String id;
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
  late final FrameWindow _w = FrameWindow(_frames, ahead: 12, loopFrom: _hover.contains(widget.art) ? 40 : null);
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
    _w.prime(context, wait: const Duration(seconds: 2)).whenComplete(() {
      if (!mounted) return;
      Sfx.play(_sound[widget.id] ?? 'entrance_car', volume: .8, always: true);
      if (widget.tier >= 6) Future.delayed(const Duration(milliseconds: 1900), () => Sfx.play('entrance_royal', volume: .8, always: true));
      _a.forward().whenComplete(widget.onDone);
    });
  }

  @override
  void dispose() {
    _a.dispose();
    // free the decoded car frames (memory on old phones)
    _w.dispose();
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
            final raw = ((s - _carStart) * _fps).floor();
            // helicopter and yacht keep moving on the spot: frames 41..60 repeat
            final frame = raw < 0 ? 0 : raw <= 59 ? raw : _hover.contains(widget.art) ? 40 + (raw - 40) % 20 : 59;
            _w.at(context, frame);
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
                  if (tier >= 3 && since > 0) Positioned(left: 0, right: 0, top: top + fh * .62, child: _emblem(p, lv, vip, since)),
                  if (tier == 2 && since > 0 && !_noLevel.contains(widget.id))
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

  Widget _emblem(Map<String, dynamic>? p, int lv, int vip, double since) {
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
            // the person's photo in a gold ring between the wings (like Yari's SVIP entrance)
            Positioned(
              top: -26,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF1B8), Color(0xFFD9A23A), Color(0xFF8A5A12)]),
                  boxShadow: [BoxShadow(color: (gold ? const Color(0xFFFFC94A) : const Color(0xFFB36BFF)).withValues(alpha: .7), blurRadius: 18)],
                ),
                child: Avatar(profile: p, size: 70),
              ),
            ),
            if (widget.tier >= 6)
              Positioned(
                top: -74 + 30 * (1 - Curves.bounceOut.transform(((since - .3) / .8).clamp(0.0, 1.0))),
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
              Text(_arrived[widget.id] ?? 'drove in · joined the room', style: const TextStyle(color: Color(0xFFFFE1A0), fontSize: 11.5, fontWeight: FontWeight.w700)),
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
  const _SvgaEntrance({required this.profile, required this.source, required this.spec, required this.onDone});
  final Map<String, dynamic>? profile;
  final String source;
  final (double, int, int, bool) spec;
  final VoidCallback onDone;
  @override
  State<_SvgaEntrance> createState() => _SvgaEntranceState();
}

class _SvgaEntranceState extends State<_SvgaEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: Duration(milliseconds: widget.spec.$2), animationBehavior: AnimationBehavior.preserve)
    ..forward().whenComplete(widget.onDone);

  @override
  void initState() {
    super.initState();
    if (widget.spec.$4) Sfx.play('entrance_car', volume: .8, always: true);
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
            SizedBox(
              width: w,
              height: math.min(w * widget.spec.$1, MediaQuery.of(context).size.height * .78),
              child: SvgaView(source: widget.source, loops: widget.spec.$3, fit: BoxFit.contain),
            ),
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


/// Tiger King entrance: the walking tiger (Rezvi's animation, frame for frame) zooms in with a roar.
class _TigerEntrance extends StatefulWidget {
  const _TigerEntrance({required this.profile, required this.onDone});
  final Map<String, dynamic>? profile;
  final VoidCallback onDone;
  @override
  State<_TigerEntrance> createState() => _TigerEntranceState();
}

class _TigerEntranceState extends State<_TigerEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200), animationBehavior: AnimationBehavior.preserve);

  @override
  void initState() {
    super.initState();
    Sfx.play('g_roar', always: true);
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
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _a,
        builder: (context, _) {
          final t = _a.value;
          final fadeIn = Curves.easeOut.transform((t / .12).clamp(0.0, 1.0));
          final fadeOut = 1 - Curves.easeIn.transform(((t - .86) / .14).clamp(0.0, 1.0));
          final o = fadeIn * fadeOut;
          final zoom = .7 + .3 * Curves.easeOutBack.transform((t / .25).clamp(0.0, 1.0));
          // a second roar shake right after it lands
          final shake = t > .2 && t < .32 ? math.sin(t * 160) * 4 : 0.0;
          return LayoutBuilder(builder: (context, box) {
            final w = math.min(box.maxWidth * .82, 360.0);
            return Opacity(
              opacity: o,
              child: Stack(alignment: Alignment.center, children: [
                Container(color: Colors.black.withValues(alpha: .45)),
                const Positioned.fill(child: RealFx('embers', opacity: .8)),
                Transform.translate(
                  offset: Offset(shake, 0),
                  child: Transform.scale(
                    scale: zoom,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: w,
                        height: w * 438 / 389,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFFFFB347), width: 2.5),
                          boxShadow: [BoxShadow(color: const Color(0xFFFF8A1E).withValues(alpha: .6), blurRadius: 30, spreadRadius: 2)],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.asset('assets/entrance/tiger.webp', fit: BoxFit.cover, gaplessPlayback: true),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFF8A3A00), Color(0xFFE07A10), Color(0xFF8A3A00)]),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: const Color(0xFFFFD36B), width: 1.5),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Avatar(profile: p, size: 34, decor: false),
                          const SizedBox(width: 8),
                          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text('${p?['username'] ?? 'Someone'}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                            const Text('arrived with the Tiger King 🐯', style: TextStyle(fontSize: 11, color: Color(0xFFFFE3B0))),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ]),
            );
          });
        },
      ),
    );
  }
}

/// A picture banner (e.g. SVIP 1) that slides in from the left with the person's photo and name on it.
class _BannerEntrance extends StatefulWidget {
  const _BannerEntrance({required this.profile, required this.asset, required this.onDone});
  final Map<String, dynamic>? profile;
  final String asset;
  final VoidCallback onDone;
  @override
  State<_BannerEntrance> createState() => _BannerEntranceState();
}

class _BannerEntranceState extends State<_BannerEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600), animationBehavior: AnimationBehavior.preserve);

  @override
  void initState() {
    super.initState();
    Sfx.play('entrance_royal', volume: .8, always: true);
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
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final w = math.min(box.maxWidth * .96, 460.0);
        final h = w * 342 / 1024;
        return AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final t = _a.value;
            final inX = 1 - Curves.easeOutCubic.transform((t / .18).clamp(0.0, 1.0));
            final outX = Curves.easeInCubic.transform(((t - .84) / .16).clamp(0.0, 1.0));
            final dx = -inX * (box.maxWidth + w) + outX * (box.maxWidth + w);
            final shine = ((t - .2) / .35).clamp(0.0, 1.0);
            return Stack(children: [
              Positioned(
                left: (box.maxWidth - w) / 2 + dx,
                top: box.maxHeight * .18,
                width: w,
                height: h,
                child: Stack(children: [
                  Positioned.fill(child: Image.asset(widget.asset, fit: BoxFit.fill)),
                  // light sweep across the banner once
                  if (shine > 0 && shine < 1)
                    Positioned.fill(
                      child: ShaderMask(
                        blendMode: BlendMode.srcATop,
                        shaderCallback: (r) => LinearGradient(
                          begin: Alignment(-1 + 2.6 * shine - .3, -.3),
                          end: Alignment(-1 + 2.6 * shine + .3, .3),
                          colors: [Colors.transparent, Colors.white.withValues(alpha: .55), Colors.transparent],
                        ).createShader(r),
                        child: Image.asset(widget.asset, fit: BoxFit.fill),
                      ),
                    ),
                  // photo and name in the purple bar
                  Positioned(
                    left: w * .49,
                    right: w * .06,
                    top: h * .36,
                    bottom: h * .2,
                    child: Row(children: [
                      Avatar(profile: p, size: h * .36, decor: false),
                      SizedBox(width: w * .02),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('${p?['username'] ?? 'Someone'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: h * .15, color: const Color(0xFFFFE3A0), shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
                          Text('joined the room', style: TextStyle(fontSize: h * .1, color: Colors.white70)),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
            ]);
          },
        );
      }),
    );
  }
}


/// A vehicle / creature picture that speeds in from the left with speed lines, bobs in the middle with
/// the person's name, then shoots off to the right.
class _StillEntrance extends StatefulWidget {
  const _StillEntrance({required this.profile, required this.asset, required this.sound, required this.line, required this.glow, required this.fx, required this.onDone});
  final Map<String, dynamic>? profile;
  final String asset, sound, line;
  final Color glow;
  final List<String> fx;
  final VoidCallback onDone;
  @override
  State<_StillEntrance> createState() => _StillEntranceState();
}

class _StillEntranceState extends State<_StillEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 5000), animationBehavior: AnimationBehavior.preserve);

  @override
  void initState() {
    super.initState();
    Sfx.play(widget.sound, volume: .85, always: true);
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
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final w = math.min(box.maxWidth * .9, 420.0);
        return AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final t = _a.value;
            final inX = 1 - Curves.easeOutCubic.transform((t / .2).clamp(0.0, 1.0));
            final outX = Curves.easeInCubic.transform(((t - .82) / .18).clamp(0.0, 1.0));
            final dx = -inX * (box.maxWidth + w) + outX * (box.maxWidth + w);
            final moving = inX > .02 || outX > .02;
            final bob = moving ? 0.0 : math.sin(t * 40) * 3;
            final fade = 1 - Curves.easeIn.transform(((t - .9) / .1).clamp(0.0, 1.0));
            return Stack(children: [
              Positioned.fill(child: Opacity(opacity: .35 * fade * (1 - inX), child: const ColoredBox(color: Colors.black))),
              for (final f in widget.fx) Positioned.fill(child: Opacity(opacity: fade * (1 - inX), child: RealFx(f, opacity: .8))),
              Positioned(
                left: (box.maxWidth - w) / 2 + dx,
                top: box.maxHeight * .22 + bob,
                width: w,
                child: Column(children: [
                  Stack(alignment: Alignment.center, children: [
                    // glow pool under it
                    Positioned(
                      bottom: 0,
                      child: Container(
                        width: w * .8,
                        height: w * .12,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(w), boxShadow: [BoxShadow(color: widget.glow.withValues(alpha: .55), blurRadius: 30, spreadRadius: 4)]),
                      ),
                    ),
                    // speed lines while it moves
                    if (moving)
                      Positioned.fill(
                        child: CustomPaint(painter: _SpeedLines(t, widget.glow, inX > .02 ? -1 : 1)),
                      ),
                    Image.asset(widget.asset, width: w, fit: BoxFit.contain),
                  ]),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [Colors.black.withValues(alpha: .75), widget.glow.withValues(alpha: .55), Colors.black.withValues(alpha: .75)]),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: widget.glow, width: 1.5),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Avatar(profile: p, size: 34, decor: false),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('${p?['username'] ?? 'Someone'}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Colors.white)),
                        Text(widget.line, style: const TextStyle(fontSize: 11, color: Color(0xFFFFE3B0))),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]);
          },
        );
      }),
    );
  }
}

class _SpeedLines extends CustomPainter {
  _SpeedLines(this.t, this.c, this.dir);
  final double t;
  final Color c;
  final int dir;
  @override
  void paint(Canvas canvas, Size s) {
    final r = math.Random(7);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 14; i++) {
      final y = s.height * (.15 + .7 * r.nextDouble());
      final len = s.width * (.25 + .35 * r.nextDouble());
      final x0 = dir < 0 ? -len * .2 - s.width * .1 * r.nextDouble() : s.width * (1.05 + .1 * r.nextDouble());
      paint
        ..strokeWidth = 1.5 + 2 * r.nextDouble()
        ..color = (i.isEven ? Colors.white : c).withValues(alpha: .35 + .35 * r.nextDouble());
      canvas.drawLine(Offset(x0, y), Offset(x0 + (dir < 0 ? -len : len), y), paint);
    }
  }

  @override
  bool shouldRepaint(_SpeedLines old) => old.t != t;
}
