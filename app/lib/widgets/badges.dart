import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../services/api.dart';

/// ID level of a profile row (activity level). Rows from older lists only carry wealth_level,
/// so the cached profile is checked before falling back to it.
int levelOf(Map<String, dynamic>? p) {
  if (p == null) return 1;
  final own = p['user_level'] as num?;
  if (own != null) return own.toInt();
  final id = (p['id'] ?? p['user_id']) as String?;
  final cached = Profiles.get(id)?['user_level'] as num?;
  if (cached != null) return cached.toInt();
  return (p['wealth_level'] as num?)?.toInt() ?? 1;
}

/// "SVIP 1" … "SVIP 10" — one picture badge per level (assets/levels/svipN.webp)
String vipLabel(int lv) => 'SVIP$lv';

/// The glow colour of each SVIP badge picture, matching its colour.
const svipGlow = <int, Color>{
  1: Color(0xFFFFB13D), 2: Color(0xFF4FA8FF), 3: Color(0xFFD45CFF), 4: Color(0xFF3FE07A), 5: Color(0xFF4FD8FF),
  6: Color(0xFFFF4FA8), 7: Color(0xFFFFC94A), 8: Color(0xFF3FD07A), 9: Color(0xFFB0B0B0), 10: Color(0xFFA8E8FF),
};

String svipAsset(int lv) => 'assets/levels/svip${lv.clamp(1, 10)}.webp';

/// Room / staff role badges (owner, admin, host) — tiger shield pictures.
const roleBadgeInfo = <String, (String, String)>{
  'owner': ('Room Owner', 'Shown to the person who owns this room.'),
  'admin': ('Admin', 'Given by the room owner to a room admin, or to Adda staff admins.'),
  'host': ('Official Host', 'Given by Adda to approved official hosts.'),
};

class RoleBadge extends StatelessWidget {
  const RoleBadge(this.role, {super.key, this.height = 22, this.tap = true});
  final String role;
  final double height;
  final bool tap;
  @override
  Widget build(BuildContext context) {
    final pic = _PictureBadge(asset: 'assets/badges/role_$role.webp', height: height, glow: const Color(0xFFFFC94A));
    if (!tap) return pic;
    final info = roleBadgeInfo[role];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showBadgeFull(context, image: 'assets/badges/role_$role.webp', title: info?.$1 ?? role, how: info?.$2 ?? ''),
      child: pic,
    );
  }
}

/// A badge opened big over the whole screen: the picture, its stars, its name and how to win it.
Future<void> showBadgeFull(BuildContext context, {String? image, Widget? art, required String title, String how = '', int? stars, Color glow = const Color(0xFFFFC94A)}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'badge',
    barrierColor: Colors.black.withValues(alpha: .88),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, __) => _BadgeFull(image: image, art: art, title: title, how: how, stars: stars, glow: glow),
    transitionBuilder: (_, a, __, child) => Transform.scale(scale: .6 + .4 * Curves.easeOutBack.transform(a.value), child: Opacity(opacity: a.value, child: child)),
  );
}

class _BadgeFull extends StatefulWidget {
  const _BadgeFull({this.image, this.art, required this.title, required this.how, this.stars, required this.glow});
  final String? image;
  final Widget? art;
  final String title, how;
  final int? stars;
  final Color glow;
  @override
  State<_BadgeFull> createState() => _BadgeFullState();
}

class _BadgeFullState extends State<_BadgeFull> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final side = math.min(w * .78, 340.0);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(children: [
          Positioned.fill(child: GestureDetector(onTap: () => Navigator.pop(context))),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: side,
                height: side,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, child) => Stack(alignment: Alignment.center, children: [
                    // slow turning rays behind the badge
                    Transform.rotate(
                      angle: _c.value * 2 * math.pi,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(colors: [
                            for (var i = 0; i < 12; i++) ...[widget.glow.withValues(alpha: .28), Colors.transparent],
                            widget.glow.withValues(alpha: .28),
                          ]),
                        ),
                      ),
                    ),
                    Container(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [widget.glow.withValues(alpha: .45), Colors.transparent]))),
                    Transform.scale(scale: 1 + .04 * math.sin(_c.value * 4 * math.pi), child: child),
                  ]),
                  child: Padding(
                    padding: EdgeInsets.all(side * .1),
                    child: widget.art != null ? FittedBox(child: widget.art) : Image.asset(widget.image!, fit: BoxFit.contain, filterQuality: FilterQuality.high),
                  ),
                ),
              ),
              if (widget.stars != null)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < 3; i++) Icon(Icons.star, size: 30, color: i < widget.stars! ? const Color(0xFFFFD36B) : Colors.white24),
                ]),
              const SizedBox(height: 8),
              Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
              if (widget.how.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(34, 8, 34, 0),
                  child: Text(widget.how, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
                ),
            ]),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 28), onPressed: () => Navigator.pop(context)),
          ),
        ]),
      ),
    );
  }
}

/// A pill that floats gently and has a light sweeping across it, so badges feel alive.
class LiveBadge extends StatefulWidget {
  const LiveBadge({super.key, required this.colors, required this.child, this.border, this.glow, this.radius = 20, this.padding, this.bob = true});
  final List<Color> colors;
  final Widget child;
  final Color? border;
  final Color? glow;
  final double radius;
  final EdgeInsets? padding;
  final bool bob;
  @override
  State<LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<LiveBadge> with SingleTickerProviderStateMixin {
  // each badge starts at a different point so a row of them does not move in lock-step
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..value = math.Random().nextDouble()
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.value;
          final dy = widget.bob ? math.sin(t * 2 * math.pi) * 1.2 : 0.0;
          final sweep = -1.5 + t * 4; // light band position, mostly off-badge
          return Transform.translate(
            offset: Offset(0, dy),
            child: Container(
              padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: widget.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(widget.radius),
                border: Border.all(color: widget.border ?? Colors.white.withValues(alpha: .55), width: .8),
                boxShadow: widget.glow == null ? null : [BoxShadow(color: widget.glow!.withValues(alpha: .35 + .25 * math.sin(t * 2 * math.pi).abs()), blurRadius: 6)],
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius),
                gradient: LinearGradient(
                  begin: Alignment(sweep - .35, -1),
                  end: Alignment(sweep + .35, 1),
                  colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: .45), Colors.white.withValues(alpha: 0)],
                ),
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

class _Tier {
  const _Tier(this.name, this.colors, this.icon, this.dark, this.glow);
  final String name;
  final List<Color> colors;
  final IconData icon;
  final bool dark;
  final Color? glow;
}

// a new look every 10 levels; inside a tier every level shows its own number
const _tiers = [
  _Tier('Sprout', [Color(0xFF3CC79A), Color(0xFF16624C)], Icons.eco, false, null),
  _Tier('Bronze', [Color(0xFFE0A06A), Color(0xFF7A4520)], Icons.shield, false, null),
  _Tier('Silver', [Color(0xFFE4ECF5), Color(0xFF7D8DA3)], Icons.shield_moon, true, null),
  _Tier('Gold', [Color(0xFFFFE7A0), Color(0xFFC08A2E)], Icons.star, true, Color(0xFFFFC94A)),
  _Tier('Sapphire', [Color(0xFF6FB6FF), Color(0xFF1C3E9E)], Icons.diamond, false, Color(0xFF4C8DFF)),
  _Tier('Amethyst', [Color(0xFFC08BFF), Color(0xFF4A1B8C)], Icons.auto_awesome, false, Color(0xFFB36BFF)),
  _Tier('Ruby', [Color(0xFFFF6B88), Color(0xFF8A1030)], Icons.local_fire_department, false, Color(0xFFFF4E6A)),
  _Tier('Emerald', [Color(0xFF6CF0C2), Color(0xFF0C6B57)], Icons.spa, false, Color(0xFF3FE0A8)),
  _Tier('Royal', [Color(0xFFFFD36B), Color(0xFFB0285A), Color(0xFF4A1B8C)], Icons.workspace_premium, false, Color(0xFFFFB84A)),
  _Tier('Legend', [Color(0xFFFF4E6A), Color(0xFFFFD36B), Color(0xFF4CD6FF), Color(0xFFB36BFF)], Icons.emoji_events, false, Color(0xFFFFFFFF)),
];

/// one look per 10 levels; Lv 71–99 all wear the Royal badge, Lv 100+ the Legend one
_Tier _tierFor(int level) => level >= 100 ? _tiers.last : level >= 71 ? _tiers[8] : _tiers[(level.clamp(1, 100) ~/ 10).clamp(0, _tiers.length - 1)];
List<Color> levelTierColors(int level) => _tierFor(level).colors;
String levelTierName(int level) => _tiers.isEmpty ? '' : _tierFor(level).name;

/// The Lv badge: every level has its own badge, and its look changes every 10 levels.
class LevelBadgeLive extends StatelessWidget {
  const LevelBadgeLive(this.level, {super.key, this.big = false});
  final int level;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final t = _tierFor(level);
    final fg = t.dark ? const Color(0xFF2A1A06) : Colors.white;
    return LiveBadge(
      colors: t.colors,
      glow: t.glow,
      bob: level >= 30,
      padding: EdgeInsets.symmetric(horizontal: big ? 9 : 6, vertical: big ? 3 : 1.5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        // the level's own emblem (a new design every 10 levels)
        Image.asset(levelEmblemAsset(level), width: big ? 18 : 13, height: big ? 18 : 13, filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => Icon(t.icon, size: big ? 14 : 10.5, color: fg)),
        const SizedBox(width: 2),
        Text('Lv$level', style: TextStyle(fontSize: big ? 12 : 9.5, fontWeight: FontWeight.w900, color: fg, height: 1.1)),
      ]),
    );
  }
}

class VipBadgeLive extends StatelessWidget {
  const VipBadgeLive(this.level, {super.key, this.big = false});
  final int level;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final lv = level.clamp(1, 10);
    // one picture per SVIP level (Rezvi's SVIP 6 badge, recoloured for each level)
    return _PictureBadge(asset: svipAsset(lv), height: big ? 34 : 22, glow: svipGlow[lv]!);
  }
}

class HonorInfo {
  const HonorInfo(this.title, this.short, this.icon);
  final String title;
  final String short;
  final IconData icon;
}

const honors = {
  'top_gifter': HonorInfo('Top gift sender', 'Gifter', Icons.card_giftcard),
  'top_charm': HonorInfo('Top gift receiver', 'Charm', Icons.favorite),
  'top_gamer': HonorInfo('Top game player', 'Gamer', Icons.sports_esports),
  'top_winner': HonorInfo('Biggest winner', 'Winner', Icons.emoji_events),
  'top_sender': HonorInfo('Top coin sender', 'Sender', Icons.send),
};

const _rankColors = {
  1: [Color(0xFFFFF0B0), Color(0xFFE0A93A), Color(0xFF9A6410)],
  2: [Color(0xFFF4F7FB), Color(0xFFAAB6C6), Color(0xFF6B7A90)],
  3: [Color(0xFFF2C29A), Color(0xFFB8733E), Color(0xFF6E3C17)],
};

/// Weekly honour: "#1 Gifter", gold / silver / bronze.
class HonorBadge extends StatelessWidget {
  const HonorBadge(this.badge, this.rank, {super.key, this.big = false});
  final String badge;
  final int rank;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final h = honors[badge];
    if (h == null) return const SizedBox.shrink();
    final colors = _rankColors[rank] ?? _rankColors[3]!;
    final fg = rank == 3 ? Colors.white : const Color(0xFF2A1A06);
    return LiveBadge(
      colors: colors,
      glow: colors[1],
      border: Colors.white.withValues(alpha: .8),
      padding: EdgeInsets.symmetric(horizontal: big ? 9 : 5, vertical: big ? 3 : 1.5),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(h.icon, size: big ? 14 : 10.5, color: fg),
        const SizedBox(width: 2),
        Text(big ? '#$rank ${h.title}' : '#$rank ${h.short}', style: TextStyle(fontSize: big ? 12 : 9, fontWeight: FontWeight.w900, color: fg, height: 1.1)),
      ]),
    );
  }
}

/// Honour badges someone holds right now (best first).
List<Widget> honorBadges(Map<String, dynamic>? p, {int max = 2, bool big = false}) {
  final list = (p?['badges'] as List?) ?? const [];
  return [
    for (final b in list.take(max))
      if (b is Map && honors.containsKey(b['b'])) HonorBadge('${b['b']}', (b['r'] as num?)?.toInt() ?? 3, big: big),
  ];
}


/// Emblem picture for a level: one design for each 10 levels (Lv 1-9, 10-19 ... 90-99, 100).
String levelEmblemAsset(int level) => 'assets/levels/tier_${(level.clamp(1, 100) ~/ 10).clamp(0, 9)}.webp';

/// A level's own badge: the emblem of its 10-level group, its number on a ribbon, and one star for
/// each level inside the group, so every level from 1 to 100 looks different.
class LevelEmblem extends StatelessWidget {
  const LevelEmblem(this.level, {super.key, this.size = 64, this.locked = false});
  final int level;
  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final t = _tierFor(level);
    final stars = level % 10;
    Widget body = SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned.fill(child: Image.asset(levelEmblemAsset(level), fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
        if (stars > 0)
          for (var i = 0; i < stars; i++)
            Builder(builder: (_) {
              // stars on an arc over the top of the emblem
              final a = math.pi * (1.15 + .7 * (stars == 1 ? .5 : i / (stars - 1)));
              return Positioned(
                left: size / 2 + math.cos(a) * size * .44 - size * .06,
                top: size / 2 + math.sin(a) * size * .44 - size * .06,
                child: Icon(Icons.star, size: size * .12, color: const Color(0xFFFFE07A), shadows: const [Shadow(color: Colors.black54, blurRadius: 2)]),
              );
            }),
        Positioned(
          bottom: -size * .02,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: size * .1, vertical: size * .015),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: t.colors.length > 1 ? t.colors : [t.colors.first, t.colors.first]),
              borderRadius: BorderRadius.circular(size * .2),
              border: Border.all(color: Colors.white.withValues(alpha: .8), width: .8),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 3, offset: Offset(0, 1))],
            ),
            child: Text('Lv $level', style: TextStyle(fontSize: size * .16, fontWeight: FontWeight.w900, color: t.dark ? const Color(0xFF2A1A06) : Colors.white, height: 1.1)),
          ),
        ),
      ]),
    );
    if (locked) {
      body = Opacity(
        opacity: .45,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]),
          child: body,
        ),
      );
    }
    return body;
  }
}


/// A picture badge that breathes gently and catches a light now and then.
class _PictureBadge extends StatefulWidget {
  const _PictureBadge({required this.asset, required this.height, this.glow = const Color(0xFFE04AC0)});
  final String asset;
  final double height;
  final Color glow;
  @override
  State<_PictureBadge> createState() => _PictureBadgeState();
}

class _PictureBadgeState extends State<_PictureBadge> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(widget.asset, height: widget.height, filterQuality: FilterQuality.medium);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value * 2 * math.pi;
          // flickering fire-like aura behind the badge: a blurred, tinted copy that breathes unevenly
          final flick = .55 + .25 * math.sin(t * 3) + .2 * math.sin(t * 7.3);
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Transform.translate(
              offset: Offset(0, -widget.height * .04 * flick),
              child: Transform.scale(
                scale: 1.08 + .06 * flick,
                child: Opacity(
                  opacity: (.35 + .35 * flick).clamp(0, 1),
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: widget.height * .09, sigmaY: widget.height * .12),
                    child: ColorFiltered(colorFilter: ColorFilter.mode(widget.glow, BlendMode.srcATop), child: img),
                  ),
                ),
              ),
            ),
            // the badge itself, exactly as drawn: a light shake and a slow breath
            Transform.rotate(
              angle: .045 * math.sin(t * 2) * (math.sin(t) > 0 ? 1 : .4),
              child: Transform.scale(scale: 1 + .035 * math.sin(t), child: img),
            ),
          ]);
        },
      ),
    );
  }
}

/// Official staff badge shown right before the name of Adda admins (role admin = ADMIN, superintendent = OFFICIAL).
/// Staff and people the Super Admin or a moderator made Official: admins, superintendents, and anyone marked official.
/// The role badge a person shows (null = no badge). Role decides it; the Official frame alone gives "Official Admin".
/// Owner = Super Admin · admin = Official Admin · superintendent = Superintendent · bd = BD
/// moderator = Moderator · agent = Official Agent · host = Verified Host
String? roleBadge(Map<String, dynamic>? p) {
  if (p == null) return null;
  // seat/queue rows may not carry is_owner: use the cached full profile
  final full = p.containsKey('is_owner') ? p : (Profiles.get(p['id'] as String?) ?? p);
  final role = '${full['role'] ?? p['role'] ?? ''}';
  if (role == 'admin' && full['is_owner'] == true) return 'super_admin';
  // a badge given on its own by the owner or an admin (role stays the same); 'none' hides it
  final given = full['badge'] ?? p['badge'];
  if (given == 'none') return null;
  if (given is String && _badgeNames.containsKey(given) && given != 'super_admin') return given;
  if (role == 'admin') return 'official';
  const byRole = {'superintendent': 'manager', 'bd': 'bd', 'moderator': 'moderator', 'agent': 'agent', 'host': 'host'};
  if (byRole.containsKey(role)) return byRole[role];
  if (full['official'] == true || p['official'] == true) return 'official';
  return null;
}

bool isStaff(Map<String, dynamic>? p) => roleBadge(p) != null;

const _badgeNames = {
  'super_admin': 'Super Admin',
  'official': 'Official Admin',
  'manager': 'Superintendent',
  'bd': 'BD',
  'moderator': 'Moderator',
  'agent': 'Official Agent',
  'host': 'Verified Host',
};

/// The role badge picture (animated), shown in front of names and on the profile.
class StaffBadge extends StatelessWidget {
  const StaffBadge(this.profile, {super.key, this.height = 16, this.iconOnly = false});
  final Map<String, dynamic>? profile;
  /// the line height the badge sits in (the picture is drawn a bit taller, its crown rises above the text)
  final double height;
  /// small spots (under a mic seat): a smaller badge
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final b = roleBadge(profile);
    if (b == null) return const SizedBox.shrink();
    final h = height * (iconOnly ? 1.5 : 1.75);
    // every badge gets the same box, so an Official Admin badge is exactly as big as a Moderator/BD one
    // and the names next to them line up the same for everyone
    return SizedBox(width: h * 1.4, height: h, child: Image.asset(
      // superintendent role: Rezvi's SUPERINTENDENT badge (key 'manager' kept for saved choices)
      'assets/store/badge_${b == 'manager' ? 'superintendent' : b}.webp',
      width: h * 1.4,
      height: h,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      semanticLabel: _badgeNames[b],
    ));
  }
}

/// A name with the staff badge in front of it (when the person is staff).
/// [iconOnly] (small spots) shows just the shield; it is on by default when the badge is small.
Widget nameWithStaff(Map<String, dynamic>? p, Widget name, {double badge = 16, MainAxisAlignment align = MainAxisAlignment.start, bool? iconOnly}) {
  if (!isStaff(p)) return name;
  return Row(mainAxisSize: align == MainAxisAlignment.center ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: align, children: [
    StaffBadge(p, height: badge, iconOnly: iconOnly ?? badge < 14),
    SizedBox(width: badge * .25),
    Flexible(child: name),
  ]);
}
