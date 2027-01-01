import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/motion.dart' show Halo;
import '../ui/tokens.dart';
import 'badges.dart';
import 'frame_fx.dart';
import 'svga_player.dart';

export 'badges.dart';
export 'frame_fx.dart' show aiFrames, photoScale, frameScaleFor, FrameFlap, animatedFrames;

/// avatar frames that are SVGA animations (svgastore.com free pack)
const svgaFrames = {
  'frame_rich': 'assets/svga/frame_rich.svga',
  'frame_spring_bunnies': 'assets/svga/frame_spring_bunnies.svga',
  'frame_sapphire_mosque': 'assets/svga/frame_sapphire_mosque.svga',
  'frame_pink_moon': 'assets/svga/frame_pink_moon.svga',
  'frame_top1': 'assets/svga/frame_top1.svga',
  'frame_top2': 'assets/svga/frame_top2.svga',
  'frame_top3': 'assets/svga/frame_top3.svga',
  'pframe_gold_flame': 'assets/svga/gold_flame_ring.svga',
  'pframe_amethyst_crown': 'assets/svga/amethyst_crown_frame.svga',
};

void toast(BuildContext context, String msg, {bool bad = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: bad ? const Color(0xFF3C1520) : C.card,
      duration: const Duration(seconds: 3),
    ));
}

/// Runs an action, showing errors as a snack bar. Returns true on success.
Future<bool> attempt(BuildContext context, Future<void> Function() fn, {String? ok, String Function(Object)? err}) async {
  try {
    await fn();
    if (ok != null && context.mounted) toast(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, err != null ? err(e) : errText(e), bad: true);
    return false;
  }
}

/// User avatar: uploaded photo, otherwise a preset illustrated avatar, otherwise initials.
/// The store frame / crown someone is wearing right now (null when none or expired).
String? activeDecor(Map<String, dynamic>? p, String kind) {
  final id = p?['${kind}_id'] as String?;
  final until = DateTime.tryParse('${p?['${kind}_until'] ?? ''}');
  // only what the person picked themselves is shown: no frame is ever added on its own
  // (the VIP frame and the Super Admin frame are in their store/backpack, to wear when they choose)
  if (id == null || until == null || until.isBefore(DateTime.now())) return null;
  return id;
}

String? activeDecorRaw(Map<String, dynamic>? p, String kind) {
  final id = p?['${kind}_id'] as String?;
  final until = DateTime.tryParse('${p?['${kind}_until'] ?? ''}');
  return id == null || until == null || until.isBefore(DateTime.now()) ? null : id;
}

/// The frame every SVIP level wears for free while VIP is active.
String vipFrame(int v) => v >= 7 ? 'pframe_imperial' : v >= 5 ? 'frame_diamond' : v >= 3 ? 'frame_royal' : 'frame_laurel';

int _px(double v) => v <= 96 ? 96 : v <= 192 ? 192 : v <= 320 ? 320 : 512;

/// avatar_preset the server gives by gender until the person picks a picture
const defaultAvatars = {90: 'assets/ui/a-av3.webp', 91: 'assets/ui/a-av0.webp'};

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.profile, this.size = 44, this.ring, this.decor = true});
  final Map<String, dynamic>? profile;
  final double size;
  final Color? ring;
  /// show the frame and crown the person bought in the store (only drawn on avatars 30 px and bigger)
  final bool decor;

  @override
  Widget build(BuildContext context) {
    final base = _base(MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.5);
    if (!decor || size < 30) return base;
    final frame = activeDecor(profile, 'frame');
    // crowns are no longer drawn on photos (Rezvi: they never sat right on frames)
    if (frame == null) return size >= 40 ? Halo(child: base) : base;
    final svga = svgaFrames[frame] != null && size >= 40;
    final ps = photoScale(frame, svga: svga);
    final fs = frameScaleFor(frame, svga: svga);
    final fit = frameFit(frame, size);
    if (fit != null) {
      // measured frame: the hole's centre on the photo's centre, the photo filling the hole, the art reaching
      // the same distance for every frame (nothing cut, nothing bigger or smaller than the others)
      return SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: Center(child: SizedBox(width: fit.photo, height: fit.photo, child: FittedBox(child: base)))),
          Positioned(
            left: fit.left,
            top: fit.top,
            width: fit.width,
            height: fit.height,
            // held still: no flapping or growing/shrinking (Rezvi: frames must not change size)
            child: IgnorePointer(
              child: svga
                  // animated SVGA version of the same picture, in the same place
                  ? SvgaView(source: svgaFrames[frame]!, loops: 0, sound: false, fit: BoxFit.contain)
                  : ShinyFrame(asset: 'assets/store/$frame.webp', animate: false),
            ),
          ),
        ]),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        // painted frames have a thicker ring: the photo shrinks a little so the whole thing keeps the same room
        if (ps < 1)
          Positioned.fill(child: Center(child: SizedBox(width: size * ps, height: size * ps, child: FittedBox(child: base))))
        else
          Positioned.fill(child: base),
        Positioned(
            left: -size * (fs - 1) / 2,
            top: -size * (fs - 1) / 2,
            width: size * fs,
            height: size * fs,
            child: IgnorePointer(
              child: svga
                  // animated SVGA frame (only on bigger avatars, small ones show the still picture)
                  ? SvgaView(source: svgaFrames[frame]!, loops: 0, sound: false, fit: BoxFit.contain)
                  // painted frames shine on bigger avatars (seats, profile, cards)
                  // painted frames gently flap their wings on bigger avatars (no light sweep — Rezvi: not wanted)
                  : size >= 40 && !animatedFrames.contains(frame)
                      ? FrameFlap(child: ShinyFrame(asset: 'assets/store/$frame.webp', animate: false))
                      : ShinyFrame(asset: 'assets/store/$frame.webp', animate: false),
            ),
          ),
      ]),
    );
  }

  Widget _base(double dpr) {
    final p = profile;
    final url = p?['avatar_url'] as String?;
    final preset = (p?['avatar_preset'] as num?)?.toInt() ?? 0;
    final name = (p?['username'] as String?) ?? '?';
    // no picture chosen yet: the avatar of their gender, shipped with the app
    final own = (url != null && url.isNotEmpty) ? null : defaultAvatars[preset];
    final src = (url != null && url.isNotEmpty) ? url : 'https://api.dicebear.com/9.x/notionists/png?size=128&backgroundColor=d8b77a,c9506c,2a9d7f,3a2e17&seed=adda$preset${preset == 0 ? name : ''}';
    final fallback = Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(gradient: C.goldGrad, shape: BoxShape.circle),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: TextStyle(fontSize: size * .42, fontWeight: FontWeight.w700, color: const Color(0xFF1A1206))),
    );
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring != null ? 2 : 0),
      decoration: BoxDecoration(shape: BoxShape.circle, border: ring != null ? Border.all(color: ring!, width: 2) : null),
      child: ClipOval(
        child: p == null
            ? Container(color: C.card, child: Icon(Icons.person, color: C.mute, size: size * .5))
            // decode the photo at the size it is shown (a few sizes so the same photo is shared), not at full
            // camera size: a full photo is ~4 MB in memory each, which filled old phones in busy rooms
            : own != null
                ? Image.asset(own, width: size, height: size, fit: BoxFit.cover, cacheWidth: _px(size * dpr), errorBuilder: (_, __, ___) => fallback)
            : previewAvatar != null
                ? Image(image: previewAvatar!(src), width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback)
                : CachedNetworkImage(imageUrl: src, memCacheWidth: _px(size * dpr), fit: BoxFit.cover, placeholder: (_, __) => fallback, errorWidget: (_, __, ___) => fallback),
      ),
    );
  }
}

/// Screenshot tests show fixture faces instead of downloading them. Always null in the app.
@visibleForTesting
ImageProvider Function(String url)? previewAvatar;

/// Built-in cover templates (used when a room has no uploaded image and the template has no image).
const coverTemplates = <String, (List<Color>, IconData)>{
  'lantern': ([Color(0xFF6B3A12), Color(0xFF1A0E06)], Icons.light),
  'dunes': ([Color(0xFFC98A4B), Color(0xFF3A1E0C)], Icons.landscape),
  'lotus': ([Color(0xFFC9506C), Color(0xFF3D0C1C)], Icons.local_florist),
  'neon': ([Color(0xFF6A3DE8), Color(0xFF120A2E)], Icons.nightlife),
  'mic': ([Color(0xFFD8B77A), Color(0xFF3A2A12)], Icons.mic),
  'stars': ([Color(0xFF1F3B73), Color(0xFF070B1A)], Icons.auto_awesome),
  'waves': ([Color(0xFF2A9D7F), Color(0xFF07261E)], Icons.waves),
  'garden': ([Color(0xFF4F8A3B), Color(0xFF0F2108)], Icons.park),
};

const coverPictures = {'lantern': 'em-stage', 'dunes': 'x-controller', 'lotus': 'me-rose', 'neon': 'p-music', 'mic': 'x-mic', 'stars': 'x-galaxy', 'waves': 'x-headset', 'garden': 'x-gems'};

class CoverArt extends StatelessWidget {
  const CoverArt({super.key, this.imageUrl, this.template = 'lantern', this.radius = 16, this.iconSize = 40});
  final String? imageUrl;
  final String template;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = coverTemplates[template] ?? coverTemplates['lantern']!;
    final art = Container(
      decoration: BoxDecoration(gradient: LinearGradient(colors: t.$1, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      alignment: Alignment.center,
      child: FractionallySizedBox(widthFactor: .72, heightFactor: .72, child: Image.asset('assets/ui/${coverPictures[template] ?? 'em-stage'}.webp', fit: BoxFit.contain)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: (imageUrl == null || imageUrl!.isEmpty)
          ? art
          : CachedNetworkImage(imageUrl: imageUrl!, memCacheWidth: 480, fit: BoxFit.cover, placeholder: (_, __) => art, errorWidget: (_, __, ___) => art),
    );
  }
}

class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, this.onTap, this.busy = false, this.icon, this.expand = true});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Opacity(
      opacity: enabled ? 1 : .55,
      // the glow is painted outside the Material, which would cut it into a box
      child: DecoratedBox(
          decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999), boxShadow: U.gbtnShadow),
          child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: enabled ? onTap : null,
            child: Container(
              height: 50,
              width: expand ? double.infinity : null,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              child: busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF1A1206)))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[Icon(icon, color: const Color(0xFF1A1206), size: 20), const SizedBox(width: 8)],
                      Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF1A1206), fontWeight: FontWeight.w800, fontSize: 15))),
                    ]),
            ),
          ),
        ),
        ),
    );
  }
}

class CoinText extends StatelessWidget {
  const CoinText(this.text, {super.key, this.size = 14, this.diamond = false});
  final String text;
  final double size;
  final bool diamond;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(diamond ? Icons.diamond : Icons.monetization_on, size: size + 2, color: diamond ? const Color(0xFF8FD3FF) : C.gold),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700)),
      ]);
}

class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, {super.key, this.big = false});
  final int level;
  final bool big;
  @override
  Widget build(BuildContext context) => LevelBadgeLive(level, big: big);
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: serif(19))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!, style: const TextStyle(color: C.gold))),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 44, color: C.mute),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.mute)),
          ]),
        ),
      );
}

Future<String?> askText(BuildContext context, String title, {String hint = '', bool number = false, bool obscure = false, String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: serif(20)),
      content: TextField(
        controller: c,
        autofocus: true,
        obscureText: obscure,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: C.mute))),
        TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('OK', style: TextStyle(color: C.gold))),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Yes', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: serif(20)),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: C.mute))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes, style: TextStyle(color: danger ? C.ruby : C.gold))),
      ],
    ),
  );
  return r ?? false;
}

/// Gold "HOST" pill shown next to the room owner's name inside their room.
class HostTag extends StatelessWidget {
  const HostTag({super.key, this.small = false});
  final bool small;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 5 : 7, vertical: small ? 1 : 2),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFE7A0), Color(0xFFE0A93A), Color(0xFFB37514)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFFF3C8), width: .8),
          boxShadow: const [BoxShadow(color: Color(0x66E0A93A), blurRadius: 6)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/games/crown.webp', width: small ? 10 : 13, height: small ? 10 : 13),
          const SizedBox(width: 2),
          Text('HOST', style: TextStyle(fontSize: small ? 8.5 : 10, fontWeight: FontWeight.w900, letterSpacing: .6, color: const Color(0xFF3A2406))),
        ]),
      );
}

/// Active VIP premium (bought coins in the last few days).
bool isPremium(Map<String, dynamic>? p) {
  final u = DateTime.tryParse('${p?['vip_until'] ?? ''}');
  return u != null && u.isAfter(DateTime.now());
}

int vipLevelOf(Map<String, dynamic>? p) => isPremium(p) ? math.max(1, (p?['vip_level'] as num?)?.toInt() ?? 1) : 0;

/// Gold "VIP n" badge, shown only while premium is active.
class VipBadge extends StatelessWidget {
  const VipBadge(this.profile, {super.key, this.big = false});
  final Map<String, dynamic>? profile;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final lv = vipLevelOf(profile);
    if (lv == 0) return const SizedBox.shrink();
    return VipBadgeLive(lv, big: big);
  }
}

/// Staff who may send coins or diamonds to other people.
bool isStaffRole(Object? role) => const {'agent', 'moderator', 'bd', 'superintendent', 'admin'}.contains(role);

/// Slowly turning light ring behind premium (diamond) frames and crowns, so they stand out at a glance.
class PremiumAura extends StatefulWidget {
  const PremiumAura({super.key});
  @override
  State<PremiumAura> createState() => _PremiumAuraState();
}

class _PremiumAuraState extends State<PremiumAura> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Transform.rotate(
            angle: _c.value * 6.283,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(colors: [
                  const Color(0x008FD3FF),
                  const Color(0xCC8FD3FF),
                  const Color(0x00B07CFF),
                  const Color(0xCCFFD36B),
                  const Color(0x008FD3FF),
                ]),
                boxShadow: [BoxShadow(color: const Color(0xFF8FD3FF).withValues(alpha: .25 + .2 * (0.5 + 0.5 * (1 - (2 * _c.value - 1).abs()))), blurRadius: 14)],
              ),
            ),
          ),
        ),
      );
}


/// Admin mark: a glossy shield, shown instead of the word "ADMIN".
class AdminIcon extends StatelessWidget {
  const AdminIcon({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Admin',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7FD6FF), Color(0xFF2453C9)]),
            border: Border.all(color: Colors.white.withValues(alpha: .9), width: size > 16 ? 1.2 : .8),
            boxShadow: const [BoxShadow(color: Color(0x664CA8FF), blurRadius: 4)],
          ),
          child: Icon(Icons.shield, size: size * .62, color: Colors.white),
        ),
      );
}
