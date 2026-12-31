// The "Me" page as approved on 24 Dec: a stage for your photo and badges, wallet cards, level, medal
// cabinet, gift wall, CP, your items, the store banner and 3D menu tiles. Sizes are the design's px.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'cover.dart';

const _gold = Color(0xFFFFE3A0);
const _dim = Color(0xFFA996BD);
const meBg = Color(0xFF0C0814);

String _art(String n) => 'assets/ui/$n.webp';

Widget meImg(String path, {double? w, double? h, BoxFit fit = BoxFit.contain}) =>
    Image.asset(path, width: w, height: h, fit: fit, errorBuilder: (_, __, ___) => SizedBox(width: w, height: h));

Widget _one(String s, TextStyle style, {Alignment align = Alignment.center}) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: align, child: Text(s, maxLines: 1, style: style));

BoxDecoration meGlass([double r = 22]) => BoxDecoration(
      gradient: cssGradient(160, const [Color(0x17FFFFFF), Color(0x06FFFFFF)]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: const Color(0x1FFFFFFF)),
      boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 26, offset: Offset(0, 12))],
    );

/// A round 3D badge under the name, with its gold name plate.
class MeBadge {
  const MeBadge(this.art, this.label, this.colors, {this.onTap});
  final String art, label;
  final List<Color> colors;
  final VoidCallback? onTap;
}

/// The stage: top bar, photo on a pedestal, name, ID pills and the badge shelf.
class MeHero extends StatelessWidget {
  const MeHero({
    super.key,
    required this.avatar,
    required this.level,
    required this.name,
    required this.pills,
    required this.badges,
    this.verified = false,
    this.staff,
    this.onShare,
    this.onSettings,
    this.onEdit,
    this.below,
    this.cover,
    this.couple,
    this.gender,
  });
  final Widget avatar;
  final int level;
  final String name;
  final List<Widget> pills;
  final List<MeBadge> badges;
  final bool verified;
  final Widget? staff;
  final VoidCallback? onShare, onSettings, onEdit;

  /// bio and "online" line
  final Widget? below;

  /// the person's cover photo, across the top
  final Widget? cover;

  /// 'male' or 'female': its sign beside the name
  final String? gender;

  /// with a CP: the two of them, in place of the pedestal
  final Widget? couple;

  Widget _round(Widget child, VoidCallback? onTap, String label) => Semantics(
        label: label,
        child: Tap(
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              gradient: cssGradient(180, cover == null ? const [Color(0x26FFFFFF), Color(0x0AFFFFFF)] : const [Color(0x99000000), Color(0x99000000)]),
              border: Border.all(color: const Color(0x2EFFFFFF)),
            ),
            child: child,
          ),
        ),
      );

  Widget _bar({required bool title}) => Row(children: [
        _round(const Icon(Icons.north_east_rounded, color: _gold, size: 20), onShare, 'Share my ID'),
        Expanded(child: title ? _one('MY PROFILE', cinzel(17, _gold).copyWith(letterSpacing: 2)) : const SizedBox()),
        _round(const Icon(Icons.settings_rounded, color: _gold, size: 22), onSettings, 'Settings'),
      ]);

  Widget _lv() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: cssGradient(180, const [Color(0xFF8FE0FF), Color(0xFF3D5AD6)]),
          border: Border.all(color: const Color(0x66FFFFFF), width: 2),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 6))],
        ),
        child: Text('Lv $level', style: jost(14, FontWeight.w900, Colors.white, 1.2)),
      );

  /// the pedestal with the photo and the things floating round it
  Widget _stage() => SizedBox(
                height: 250,
                child: Center(
                  child: SizedBox(
                    width: 320,
                    height: 250,
                    child: Stack(clipBehavior: Clip.none, children: [
                      // the pedestal
                      Positioned(
                        left: 56,
                        top: 188,
                        child: Container(
                          width: 208,
                          height: 44,
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.all(Radius.elliptical(104, 22)),
                            gradient: cssGradient(180, const [Color(0xFF7A48C8), Color(0xFF2A1154)]),
                            border: const Border(top: BorderSide(color: _gold, width: 3)),
                            boxShadow: const [BoxShadow(color: Color(0xFF1A0A36), offset: Offset(0, 11)), BoxShadow(color: Color(0xAA000000), offset: Offset(0, 18), blurRadius: 30)],
                          ),
                        ),
                      ),
                      Positioned(left: 4, top: 44, child: Transform.rotate(angle: -.2, child: meImg(_art('x-gems'), w: 50, h: 50))),
                      Positioned(right: 6, top: 36, child: Transform.rotate(angle: .24, child: meImg(_art('x-coin'), w: 44, h: 44))),
                      Positioned(left: 14, top: 154, child: meImg(_art('me-rose'), w: 44, h: 44)),
                      Positioned(right: 14, top: 146, child: meImg(_art('diamond'), w: 46, h: 46)),
                      Positioned(left: 98, top: 44, child: SizedBox(width: 124, height: 124, child: Center(child: avatar))),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 186,
                        child: Center(child: _lv()),
                      ),
                    ]),
                  ),
                ),
              );

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -.7), radius: 1.1, colors: [Color(0xFF6A2FB0), Color(0xFF32135C), Color(0xFF160B2B), meBg], stops: [0, .42, .72, 1]),
        ),
        child: SafeArea(
          bottom: false,
          child: Stack(children: [
            const Positioned(left: 0, right: 0, top: 0, height: 330, child: CustomPaint(painter: _Burst(Alignment(0, -.05), Color(0x1FFFD98A)))),
            Column(children: [
              if (couple != null) ...[
                if (cover == null) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: _bar(title: true)),
                  const SizedBox(height: 10),
                  SizedBox(height: 140, child: Center(child: couple)),
                ] else
                  CoverTop(cover: cover!, head: _bar(title: false), hero: couple!, heroHeight: 140),
                Padding(padding: const EdgeInsets.only(top: 4, bottom: 10), child: _lv()),
              ] else if (cover == null) ...[
                Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: _bar(title: true)),
                _stage(),
              ] else
                // the photo (its centre 106 down the stage) sits on the lower edge of the cover
                LayoutBuilder(builder: (context, box) {
                  final h = box.maxWidth / coverAspect;
                  return SizedBox(
                    height: h - 106 + 250,
                    child: Stack(children: [
                      Positioned(left: 0, right: 0, top: 0, height: h, child: cover!),
                      Positioned(left: 0, right: 0, top: h - 106, height: 250, child: _stage()),
                      Positioned(left: 14, right: 14, top: 10, child: _bar(title: false)),
                    ]),
                  );
                }),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (staff != null) Padding(padding: const EdgeInsets.only(right: 6), child: staff),
                  Flexible(
                    child: ShaderMask(
                      shaderCallback: (r) => cssGradient(180, const [Colors.white, _gold, Color(0xFFC89A48)], const [0, .55, 1]).createShader(r),
                      child: _one(name, cinzel(28, Colors.white, 1.3)),
                    ),
                  ),
                  if (verified) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.verified, color: Color(0xFF4AA8FF), size: 22)),
                  if (gender == 'male' || gender == 'female') Padding(padding: const EdgeInsets.only(left: 7), child: Image.asset('assets/ui/uc-$gender.webp', width: 24, height: 24, semanticLabel: gender)),
                  if (onEdit != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Semantics(
                        label: 'Edit profile',
                        child: Tap(
                          onTap: onEdit,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0x33FFFFFF))),
                            child: const Icon(Icons.edit_rounded, size: 15, color: _gold),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Wrap(alignment: WrapAlignment.center, spacing: 7, runSpacing: 6, children: pills)),
              if (below != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: below!),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final b in badges) Flexible(child: _Orb(b)),
                ]),
              ),
              const SizedBox(height: 14),
            ]),
          ]),
        ),
      );
}

class MePill extends StatelessWidget {
  const MePill(this.text, {super.key, this.gold = false, this.onTap});
  final String text;
  final bool gold;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: gold ? cssGradient(180, const [Color(0xFFFFE7AE), Color(0xFFD09A44)]) : null,
            color: gold ? null : const Color(0x12FFFFFF),
            border: gold ? null : Border.all(color: const Color(0x24FFFFFF)),
          ),
          child: Text(text, style: jost(12, gold ? FontWeight.w800 : FontWeight.w600, gold ? const Color(0xFF2A1A04) : const Color(0xFFDFD0EE))),
        ),
      );
}

class _Orb extends StatelessWidget {
  const _Orb(this.b);
  final MeBadge b;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: b.onTap,
        child: SizedBox(
          width: 72,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 72,
              height: 82,
              child: Stack(alignment: Alignment.topCenter, children: [
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: cssGradient(160, b.colors),
                    border: Border.all(color: const Color(0xAAFFE3A0), width: 2),
                    boxShadow: [const BoxShadow(color: Color(0xBB000000), blurRadius: 16, offset: Offset(0, 8)), BoxShadow(color: b.colors.first.withValues(alpha: .55), blurRadius: 14)],
                  ),
                  child: meImg(b.art, w: 48, h: 48),
                ),
                Positioned(
                  bottom: 8,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: cssGradient(180, const [Color(0xFFFFE7AE), Color(0xFFC8933E)])),
                      child: _one(b.label, jost(9.5, FontWeight.w800, const Color(0xFF261703), 1.2)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Following · Fans · Friends · Visitors · Charm.
class MeStats extends StatelessWidget {
  const MeStats(this.items, {super.key});
  final List<(String, String, VoidCallback?)> items;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: meGlass(),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Tap(
                onTap: items[i].$3,
                child: Container(
                  decoration: i == 0 ? null : const BoxDecoration(border: Border(left: BorderSide(color: Color(0x17FFFFFF)))),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(children: [_one(items[i].$1, jost(18, FontWeight.w800, U.ink, 1.25)), _one(items[i].$2, jost(10.5, FontWeight.w500, _dim))]),
                ),
              ),
            ),
        ]),
      );
}

class _Button extends StatelessWidget {
  const _Button(this.label, this.onTap, {this.ghost = false});
  final String label;
  final VoidCallback onTap;
  final bool ghost;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: ghost ? null : cssGradient(180, const [Color(0xFFFFF0C4), Color(0xFFE0AC52)]),
            color: ghost ? const Color(0x17FFFFFF) : null,
            border: ghost ? Border.all(color: const Color(0x33FFFFFF)) : null,
            boxShadow: ghost ? null : const [BoxShadow(color: Color(0xFF8A5D1E), offset: Offset(0, 4)), BoxShadow(color: Color(0x88000000), blurRadius: 14, offset: Offset(0, 8))],
          ),
          child: Text(label, style: jost(13, FontWeight.w900, ghost ? U.ink : const Color(0xFF2A1A04), 1.3)),
        ),
      );
}

/// The big coin card with the diamond and VIP tiles under it.
class MeWallet extends StatelessWidget {
  const MeWallet({super.key, required this.coins, required this.diamonds, required this.vip, required this.onRecharge, required this.onHistory, required this.onExchange, required this.onVip});
  final String coins, diamonds, vip;
  final VoidCallback onRecharge, onHistory, onExchange, onVip;

  Widget _tile(String label, String art, String value, String action, List<Color> bg, Color accent, VoidCallback onTap) => Expanded(
        child: Tap(
          onTap: onTap,
          child: Container(
            height: 112,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: cssGradient(145, bg),
              border: Border.all(color: accent.withValues(alpha: .35)),
              boxShadow: [BoxShadow(color: bg.first.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 12))],
            ),
            child: Stack(children: [
              Positioned(right: 2, top: 2, child: meImg(art, w: 72, h: 72)),
              Positioned(left: 14, top: 12, right: 60, child: _one(label, jost(10, FontWeight.w800, const Color(0xA8FFFFFF)).copyWith(letterSpacing: 1.6), align: Alignment.centerLeft)),
              Positioned(left: 14, right: 14, bottom: 34, child: _one(value, jost(22, FontWeight.w900, const Color(0xFFEAF2FF), 1.2), align: Alignment.centerLeft)),
              Positioned(left: 14, bottom: 10, child: Text(action, style: jost(12, FontWeight.w800, accent))),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          height: 150,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: cssGradient(125, const [Color(0xFF8A5D14), Color(0xFF4A2D08), Color(0xFF1F1204)], const [0, .45, 1]),
            border: Border.all(color: const Color(0x66FFD978)),
            boxShadow: const [BoxShadow(color: Color(0x666B470F), blurRadius: 30, offset: Offset(0, 16))],
          ),
          child: Stack(children: [
            Positioned(right: -4, top: 6, child: meImg(_art('x-coinstack'), w: 136, h: 136)),
            Positioned(
              left: 18,
              top: 16,
              right: 110,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _one('MY WALLET · COINS', jost(10.5, FontWeight.w800, const Color(0xA8FFFFFF)).copyWith(letterSpacing: 2), align: Alignment.centerLeft),
                SizedBox(height: 52, child: _one(coins, jost(36, FontWeight.w900, _gold, 1.2), align: Alignment.centerLeft)),
              ]),
            ),
            Positioned(left: 18, bottom: 18, child: Row(children: [_Button('+ Recharge', onRecharge), const SizedBox(width: 8), _Button('History', onHistory, ghost: true)])),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          _tile('DIAMONDS', _art('x-crystal'), diamonds, 'Exchange ›', const [Color(0xFF1D5AA0), Color(0xFF0D1A3E)], const Color(0xFF7FD3FF), onExchange),
          const SizedBox(width: 12),
          _tile('VIP', _art('x-crown'), vip, 'Upgrade ›', const [Color(0xFF6A2A9A), Color(0xFF1E0D36)], const Color(0xFFD1A3FF), onVip),
        ]),
      ]);
}

class MePlus extends StatelessWidget {
  const MePlus({super.key, required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: cssGradient(110, const [Color(0xFF4B1D8F), Color(0xFF2A0F52), Color(0xFF6B4A14)], const [0, .55, 1]),
            border: Border.all(color: const Color(0x55FFD978)),
            boxShadow: const [BoxShadow(color: Color(0x663B1475), blurRadius: 28, offset: Offset(0, 14))],
          ),
          child: Row(children: [
            meImg(_art('pl-badge'), w: 70, h: 70),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Adda Plus', style: cinzel(17, _gold, 1.3)),
                Text('Unlimited chat · calls · monthly coins', style: jost(11.5, FontWeight.w500, const Color(0xFFD9C8EE))),
              ]),
            ),
            const SizedBox(width: 8),
            _Button(active ? 'Open' : 'Get', onTap),
          ]),
        ),
      );
}

class MeSection extends StatelessWidget {
  const MeSection(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 11),
        child: Row(children: [
          Expanded(child: _one(title, cinzel(15, const Color(0xFFFFE9BD), 1.3).copyWith(letterSpacing: 1), align: Alignment.centerLeft)),
          if (action != null) Tap(onTap: onTap, child: Text('$action ›', style: jost(11.5, FontWeight.w700, const Color(0xFFC89A48)))),
        ]),
      );
}

class MeLevel extends StatelessWidget {
  const MeLevel({super.key, required this.level, required this.xpText, required this.xp, required this.wealthLabel, required this.wealthText, required this.wealth, required this.onTap});
  final int level;
  final String xpText, wealthLabel, wealthText;
  final double xp, wealth;
  final VoidCallback onTap;

  Widget _bar(String l, String r, double v, List<Color> c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(children: [
          Row(children: [
            Flexible(child: _one(l, jost(12, FontWeight.w700), align: Alignment.centerLeft)),
            const SizedBox(width: 6),
            Expanded(child: _one(r, jost(10.5, FontWeight.w500, _dim), align: Alignment.centerRight)),
          ]),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 10,
              color: const Color(0x77000000),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(widthFactor: v.clamp(0, 1).toDouble(), child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: c), borderRadius: BorderRadius.circular(8)), child: const SizedBox.expand())),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
          decoration: meGlass(),
          child: Row(children: [
            SizedBox(
              width: 86,
              height: 86,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: xp.clamp(0, 1).toDouble(), strokeWidth: 8, color: const Color(0xFF7FD3FF), backgroundColor: const Color(0x17FFFFFF))),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$level', style: cinzel(25, U.ink, 1.1)),
                  Text('LEVEL', style: jost(9, FontWeight.w700, _dim).copyWith(letterSpacing: 2)),
                ]),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(children: [
                _bar('User level', xpText, xp, const [Color(0xFF7FD3FF), Color(0xFF3D5AD6)]),
                _bar(wealthLabel, wealthText, wealth, const [Color(0xFFFFD166), Color(0xFFFF4F7B)]),
              ]),
            ),
          ]),
        ),
      );
}

/// Every medal on three gold shelves; the ones not won yet are grey.
class MeCabinet extends StatelessWidget {
  const MeCabinet({super.key, required this.medals, required this.onTap});

  /// (art name, medal name, won)
  final List<(String, String, bool)> medals;
  final VoidCallback onTap;

  Widget _medal((String, String, bool) m) {
    Widget pic = meImg(_art('x-${m.$1}'), w: 58, h: 58);
    if (!m.$3) {
      pic = Opacity(opacity: .45, child: ColorFiltered(colorFilter: const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]), child: pic));
    }
    return Column(children: [
      FittedBox(fit: BoxFit.scaleDown, child: pic),
      const SizedBox(height: 4),
      _one(m.$2, jost(9.5, FontWeight.w700, m.$3 ? const Color(0xFFE9DDF6) : const Color(0xFF776786))),
    ]);
  }

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: cssGradient(180, const [Color(0xFF2B1650), Color(0xFF150B29)]), border: Border.all(color: const Color(0x44FFD978))),
          child: Column(children: [
            for (var i = 0; i < medals.length; i += 4) ...[
              Row(children: [for (var j = i; j < i + 4; j++) Expanded(child: j < medals.length ? _medal(medals[j]) : const SizedBox())]),
              Container(
                height: 7,
                margin: const EdgeInsets.fromLTRB(0, 3, 0, 9),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), gradient: cssGradient(180, const [Color(0xFFB98D4A), Color(0xFF5A3D17)]), boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 10, offset: Offset(0, 6))]),
              ),
            ],
          ]),
        ),
      );
}

/// A row of small glowing tiles: gifts received, or the things you are using.
class MeTiles extends StatelessWidget {
  const MeTiles({super.key, required this.tiles, required this.onTap, this.height = 98});

  /// (picture, big line, small line, glow colour)
  final List<(Widget, String, String, Color)> tiles;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final w = (c.maxWidth - 27) / 4;
        return Wrap(spacing: 9, runSpacing: 9, children: [
          for (final t in tiles)
            Tap(
              onTap: onTap,
              child: Container(
                width: w,
                height: height,
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: RadialGradient(center: const Alignment(0, -.25), radius: .9, colors: [t.$4, const Color(0xFF150D24)]),
                  border: Border.all(color: const Color(0x22FFFFFF)),
                  boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 16, offset: Offset(0, 8))],
                ),
                child: Column(children: [
                  Expanded(child: Center(child: t.$1)),
                  _one(t.$2, jost(12, FontWeight.w800, _gold, 1.25)),
                  if (t.$3.isNotEmpty) _one(t.$3, jost(9.5, FontWeight.w500, const Color(0xAAFFFFFF), 1.25)),
                ]),
              ),
            ),
        ]);
      });
}

class MeCp extends StatelessWidget {
  const MeCp({super.key, required this.me, required this.meName, this.partner, this.partnerName, required this.onTap});
  final Widget me;
  final Widget? partner;
  final String meName;
  final String? partnerName;
  final VoidCallback onTap;

  Widget _side(Widget face, String name) => Expanded(child: Column(children: [face, const SizedBox(height: 6), _one(name, jost(12, FontWeight.w700))]));

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: cssGradient(120, const [Color(0xFF5A1640), Color(0xFF24103C)]), border: Border.all(color: const Color(0x33FF8FBF))),
          child: Row(children: [
            _side(me, meName),
            meImg(_art('x-cphearts'), w: 90, h: 76),
            _side(
              partner ?? Container(width: 62, height: 62, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFF8FBF), width: 2)), child: const Icon(Icons.add_rounded, color: Color(0xFFFF8FBF), size: 30)),
              partnerName ?? 'Find your CP',
            ),
          ]),
        ),
      );
}

/// The store banner: a shopping bag with things coming out of it.
class MeStoreBanner extends StatelessWidget {
  const MeStoreBanner({super.key, required this.onTap});
  final VoidCallback onTap;

  Widget _at(double x, double y, double w, double h, String art, [double turn = 0]) =>
      Positioned(left: x, top: y, child: Transform.rotate(angle: turn * math.pi / 180, child: meImg(_art(art), w: w, h: h)));

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Adda Store',
        child: Tap(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: 362 / 214,
            child: FittedBox(
              child: Container(
                width: 362,
                height: 214,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const RadialGradient(center: Alignment(.5, 0), radius: .9, colors: [Color(0xFFB0286A), Color(0xFF3A1060), Color(0xFF150A28)], stops: [0, .6, 1]),
                  border: Border.all(color: const Color(0x66FFD978)),
                ),
                child: Stack(children: [
                  const Positioned(left: 170, top: -20, width: 250, height: 250, child: CustomPaint(painter: _Burst(Alignment.center, Color(0x22FFD98A)))),
                  _at(200, 22, 70, 66, 'me-framerose', -14),
                  _at(322, 20, 46, 72, 'me-micdiamond', 14),
                  _at(256, 6, 80, 76, 'me-framewing'),
                  _at(216, 52, 150, 140, 'bag'),
                  _at(174, 140, 108, 68, 'me-sportscar'),
                  _at(310, 138, 60, 66, 'x-giftbox'),
                  Positioned(left: 18, top: 28, child: Text('ADDA\nSTORE', style: cinzel(25, _gold, 1.15))),
                  Positioned(left: 18, top: 98, child: Text('Frames · Cars\nBubbles · Themes', style: jost(11.5, FontWeight.w600, const Color(0xFFF3E3FF), 1.6))),
                  Positioned(left: 18, top: 154, child: _Button('Buy now', onTap)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// One 3D menu tile.
class MeTile {
  const MeTile(this.art, this.title, this.sub, this.color, this.onTap, {this.badge});
  final String art, title, sub;
  final Color color;
  final VoidCallback onTap;
  final String? badge;
}

class MeGrid extends StatelessWidget {
  const MeGrid(this.tiles, {super.key});
  final List<MeTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final w = (c.maxWidth - 24) / 4;
        final box = math.min(70.0, w - 6);
        return Wrap(spacing: 8, runSpacing: 14, children: [
          for (final t in tiles)
            SizedBox(
              width: w,
              child: Tap(
                onTap: t.onTap,
                child: Column(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: box,
                      height: box,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(box * .34),
                        gradient: cssGradient(160, [t.color, Color.lerp(t.color, Colors.black, .45)!]),
                        boxShadow: [BoxShadow(color: Color.lerp(t.color, Colors.black, .45)!, offset: const Offset(0, 5)), const BoxShadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 12))],
                      ),
                      child: meImg(_art(t.art), w: box * .82, h: box * .82),
                    ),
                    if (t.badge != null)
                      Positioned(
                        top: -6,
                        right: -5,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: const Color(0xFFFF3F6C), borderRadius: BorderRadius.circular(10), border: Border.all(color: meBg, width: 2)),
                          child: Text(t.badge!, style: jost(10, FontWeight.w900, Colors.white, 1.1)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  _one(t.title, jost(11.5, FontWeight.w700, U.ink, 1.3)),
                  _one(t.sub, jost(9.5, FontWeight.w500, _dim, 1.3)),
                ]),
              ),
            ),
        ]);
      });
}

/// A glass list of rows with 3D icons: (icon, title, sub, onTap).
class MeList extends StatelessWidget {
  const MeList(this.rows, {super.key});
  final List<(String, String, String, VoidCallback)> rows;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: meGlass(),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++)
            Tap(
              onTap: rows[i].$4,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: i == 0 ? null : const BoxDecoration(border: Border(top: BorderSide(color: Color(0x12FFFFFF)))),
                child: Row(children: [
                  meImg(_art(rows[i].$1), w: 40, h: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(rows[i].$2, style: jost(13.5, FontWeight.w700, U.ink, 1.3)),
                      Text(rows[i].$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(10.5, FontWeight.w500, _dim)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFFC89A48)),
                ]),
              ),
            ),
        ]),
      );
}

/// Soft rays of light fanning out from [center].
class _Burst extends CustomPainter {
  const _Burst(this.center, this.color);
  final Alignment center;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = center.alongSize(size);
    final r = size.shortestSide * .62;
    final paint = Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < 18; i++) {
      final a = i * math.pi / 9;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), a, math.pi / 24, true, paint);
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.color != color || old.center != center;
}
