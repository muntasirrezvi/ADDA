// The profile design approved on 2 Jan: cover with the name on it, photo beside the badges, the glowing
// card with the numbers and buttons, and the 3D ranking medals. Everything is drawn 390 wide and scaled
// to the screen ([Fit390]), so no phone or tablet can push it out of shape.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'backdrop.dart' show Fx;
import 'cover.dart';
import 'tokens.dart';

const _design = 390.0;

bool _still(BuildContext c) => Fx.still || MediaQuery.maybeDisableAnimationsOf(c) == true;

/// Lays [child] out 390 wide and scales it to the width it gets.
class Fit390 extends StatelessWidget {
  const Fit390({super.key, required this.child});
  final Widget child;
  @override
  // tablets and landscape: never wider than the app's own column
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: U.maxWidth),
          child: SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: _design,
                // the phone's own font size may grow text a little, not so much that it breaks a button
                child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child),
              ),
            ),
          ),
        ),
      );
}

Widget _one(String s, TextStyle style) => FittedBox(fit: BoxFit.scaleDown, child: Text(s, maxLines: 1, style: style));

/// Cover photo fading into the page, with the buttons over it and the name on its lower edge.
class ProfileCover extends StatelessWidget {
  const ProfileCover({super.key, required this.head, required this.name, this.cover});
  final Widget head, name;
  final Widget? cover;

  Widget _fade(Widget child, List<double> stops, List<Color> colors) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors, stops: stops).createShader(r),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    const clear = Color(0x00000000), solid = Color(0xFF000000);
    final photo = cover;
    return SizedBox(
      height: photo == null ? 112 : 200,
      child: Stack(clipBehavior: Clip.none, children: [
        if (photo != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 216,
            child: _fade(
              ClipRect(
                child: Stack(fit: StackFit.expand, children: [
                  ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18, tileMode: TileMode.clamp), child: photo),
                  const ColoredBox(color: Color(0x66000000)),
                  Positioned(left: 0, right: 0, top: 24, height: _design / coverAspect, child: _fade(photo, const [0, .1, .72, 1], const [clear, solid, solid, clear])),
                ]),
              ),
              const [0, .6, 1],
              const [solid, solid, clear],
            ),
          ),
        Positioned(left: 14, right: 14, top: 10, child: head),
        Positioned(left: 12, right: 12, bottom: 0, height: 48, child: Center(child: name)),
      ]),
    );
  }
}

class ProfileName extends StatelessWidget {
  const ProfileName(this.name, {super.key, this.verified = false, this.trailing});
  final String name;
  final bool verified;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: _one(name, jost(30, FontWeight.w900, Colors.white).copyWith(shadows: const [Shadow(color: Color(0xCC000000), offset: Offset(0, 2)), Shadow(color: Colors.black, blurRadius: 18)])),
        ),
        if (verified) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.verified, color: Color(0xFF4D9BFF), size: 22)),
        if (trailing != null) Padding(padding: const EdgeInsets.only(left: 8), child: trailing),
      ]);
}

/// A glossy rounded name plate: level, SVIP, ID and so on.
class ProfilePill extends StatelessWidget {
  const ProfilePill(this.text, {super.key, this.icon, this.colors = const [Color(0xFF34333E), Color(0xFF17161D)], this.color = Colors.white, this.lead, this.onTap});
  final String text;
  final String? icon, lead;
  final List<Color> colors;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: colors),
            border: Border.all(color: const Color(0x55FFFFFF)),
            boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 9, offset: Offset(0, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Padding(padding: const EdgeInsets.only(right: 4), child: Image.asset(icon!, height: 24, errorBuilder: (_, __, ___) => const SizedBox())),
            if (lead != null) Padding(padding: EdgeInsets.only(right: text.isEmpty ? 0 : 9), child: Text(lead!, maxLines: 1, style: jost(12, FontWeight.w800, const Color(0xFFFFD66B), 1.2))),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w800, color, 1.2).copyWith(shadows: const [Shadow(color: Color(0x99000000), blurRadius: 3)]))),
          ]),
        ),
      );
}

/// The photo on the left, the badges beside it. With a couple the two photos take the middle instead.
class ProfileInfo extends StatelessWidget {
  const ProfileInfo({super.key, required this.avatar, required this.pills, required this.meta, this.idPill, this.couple});
  final Widget avatar;
  final List<Widget> pills, meta;
  final Widget? idPill, couple;

  Widget _rows(WrapAlignment align) {
    final cross = align == WrapAlignment.center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    return Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
      Wrap(alignment: align, spacing: 7, runSpacing: 7, children: pills),
      if (idPill != null) Padding(padding: const EdgeInsets.only(top: 9), child: idPill),
      if (meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 9), child: Wrap(alignment: align, crossAxisAlignment: WrapCrossAlignment.center, spacing: 7, runSpacing: 4, children: meta)),
    ]);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: couple != null
            ? Column(children: [
                SizedBox(height: 140, width: double.infinity, child: Center(child: couple)),
                const SizedBox(height: 6),
                _rows(WrapAlignment.center),
              ])
            : Row(children: [
                SizedBox(width: 128, height: 140, child: Center(child: avatar)),
                const SizedBox(width: 10),
                Expanded(child: _rows(WrapAlignment.start)),
              ]),
      );
}

/// One number with its 3D icon.
class VipStat {
  const VipStat(this.icon, this.value, this.label, {this.gold = false, this.onTap});
  final String icon, value, label;
  final bool gold;
  final VoidCallback? onTap;
}

enum OrbColor { blue, green, violet, pink }

const _orbs = {
  OrbColor.blue: (Color(0xFF6FD0FF), Color(0xFF2470EE), Color(0xFF123A8A)),
  OrbColor.green: (Color(0xFF7EF0A8), Color(0xFF13A85A), Color(0xFF08582F)),
  OrbColor.violet: (Color(0xFFD39BFF), Color(0xFF8438E8), Color(0xFF44178A)),
  OrbColor.pink: (Color(0xFFFF9AC0), Color(0xFFEE2F74), Color(0xFF8A1040)),
};

/// A round coloured button under the card.
class VipAction {
  const VipAction(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final OrbColor color;
  final VoidCallback onTap;
}

/// The big gold button, glowing with a light that sweeps across it.
class ProfileGoldButton extends StatefulWidget {
  const ProfileGoldButton({super.key, required this.label, required this.icon, required this.onTap, this.height = 52, this.size = 18});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final double height, size;
  @override
  State<ProfileGoldButton> createState() => _ProfileGoldButtonState();
}

class _ProfileGoldButtonState extends State<ProfileGoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  }

  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final glow = math.sin(_c.value * math.pi);
              final sweep = (_c.value / .55).clamp(0.0, 1.0);
              return Container(
                height: widget.height,
                transform: Matrix4.translationValues(0, _down ? 4 : 0, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF8A5A14), offset: Offset(0, _down ? 1 : 5)),
                    BoxShadow(color: const Color(0xFFFFC04A).withValues(alpha: .7 * glow), blurRadius: 26),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(fit: StackFit.expand, children: [
                    const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFEDB8), Color(0xFFE6B450)]), border: Border(top: BorderSide(color: Colors.white, width: 2)))),
                    FractionalTranslation(
                      translation: Offset(-.35 + 1.4 * sweep, 0),
                      child: const FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: .22,
                        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x00FFFFFF), Color(0xD0FFFFFF), Color(0x00FFFFFF)]))),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(widget.icon, size: widget.size + 5, color: const Color(0xFF2A1B00)),
                            const SizedBox(width: 8),
                            Text(widget.label, style: jost(widget.size, FontWeight.w900, const Color(0xFF2A1B00), 1.2)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      );
}

class _Orb extends StatefulWidget {
  const _Orb(this.a, {this.size = 51, this.named = true});
  final VipAction a;
  final double size;
  final bool named;
  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final (light, mid, dark) = _orbs[widget.a.color]!;
    return Semantics(
      button: true,
      label: widget.a.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.a.onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: widget.size,
            height: widget.size,
            transform: Matrix4.translationValues(0, _down ? 4 : 0, 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(center: const Alignment(-.3, -.56), radius: .95, colors: [const Color(0xCCFFFFFF), light, mid], stops: const [0, .24, 1]),
              boxShadow: [
                BoxShadow(color: dark, offset: Offset(0, _down ? 1 : 5)),
                const BoxShadow(color: Color(0xAA000000), blurRadius: 16, offset: Offset(0, 10)),
                BoxShadow(color: mid.withValues(alpha: .7), blurRadius: 18),
              ],
            ),
            child: Icon(widget.a.icon, color: Colors.white, size: widget.size * .45),
          ),
          if (widget.named)
            Padding(padding: const EdgeInsets.fromLTRB(2, 11, 2, 0), child: _one(widget.a.label, jost(11, FontWeight.w800, Colors.white, 1.3))),
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.s);
  final VipStat s;
  @override
  Widget build(BuildContext context) => Tap(
        onTap: s.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(2, 7, 2, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: s.gold ? const [Color(0xFFA66F1C), Color(0xFF3F2505)] : const [Color(0x2EFFFFFF), Color(0x0FFFFFFF)]),
            border: Border(top: BorderSide(color: s.gold ? const Color(0xFFFFF1C0) : const Color(0x66FFFFFF), width: 1.5)),
            boxShadow: [
              BoxShadow(color: s.gold ? const Color(0xFF2A1802) : const Color(0xFF0A0618), offset: const Offset(0, 5)),
              if (s.gold) const BoxShadow(color: Color(0x99FFB13B), blurRadius: 18) else const BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 9)),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset(s.icon, width: 34, height: 34, errorBuilder: (_, __, ___) => const SizedBox(width: 34, height: 34)),
            SizedBox(
              height: 30,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, s.gold ? const Color(0xFFFFD35C) : const Color(0xFFC9B8FF)], stops: const [.3, 1]).createShader(r),
                  child: Text(s.value, maxLines: 1, style: jost(s.gold ? 25 : 22, FontWeight.w900, Colors.white, 1.15)),
                ),
              ),
            ),
            _one(s.label, jost(10.5, s.gold ? FontWeight.w800 : FontWeight.w600, s.gold ? const Color(0xFFFFE6A8) : const Color(0xFFCFC6F2), 1.4)),
          ]),
        ),
      );
}

/// The glowing card: numbers, the main button and the round buttons. A light runs round its edge and
/// it leans towards the finger.
class VipCard extends StatefulWidget {
  const VipCard({super.key, required this.stats, required this.button, required this.actions, this.note});
  final List<VipStat> stats;
  final Widget? button;
  final List<VipAction> actions;

  /// shown in place of the buttons, e.g. "You blocked this person."
  final String? note;
  @override
  State<VipCard> createState() => _VipCardState();
}

class _VipCardState extends State<VipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 5));
  }

  Offset _lean = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _press(PointerDownEvent e) {
    final box = context.findRenderObject() as RenderBox;
    final p = box.globalToLocal(e.position);
    setState(() => _lean = Offset(p.dx / box.size.width - .5, .5 - p.dy / box.size.height));
  }

  void _release([Object? _]) => setState(() => _lean = Offset.zero);

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A2378), Color(0xFF1A1038), Color(0xFF0E0A1F)], stops: [0, .45, 1]),
      ),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          for (var i = 0; i < widget.stats.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(flex: widget.stats[i].gold ? 135 : 100, child: _StatTile(widget.stats[i])),
          ],
        ]),
        if (widget.note != null)
          Padding(padding: const EdgeInsets.only(top: 16), child: Text(widget.note!, style: jost(13, FontWeight.w700, const Color(0xFFFF8A9A))))
        else ...[
          if (widget.button != null) Padding(padding: const EdgeInsets.only(top: 14), child: widget.button),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final a in widget.actions) Expanded(child: _Orb(a))]),
          ),
        ],
      ]),
    );
    return Listener(
      onPointerDown: _press,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(end: _lean),
        duration: const Duration(milliseconds: 220),
        builder: (_, lean, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0012)
            ..rotateX(lean.dy * .11)
            ..rotateY(lean.dx * .14),
          child: child,
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 14, 10, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [
              BoxShadow(color: Color(0xCC000000), blurRadius: 34, offset: Offset(0, 18)),
              BoxShadow(color: Color(0x55FFB13B), blurRadius: 30),
              BoxShadow(color: Color(0x33B04DFF), blurRadius: 60),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(children: [
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Ring(_c)))),
              RepaintBoundary(child: inner),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.turn) : super(repaint: turn);
  final Animation<double> turn;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = SweepGradient(
          colors: const [Color(0xFFFFE7A3), Color(0xFFFF9D2E), Color(0xFFFF4FA0), Color(0xFF8A5BFF), Color(0xFF3FD0FF), Color(0xFFFFE7A3), Color(0xFFC98A1E), Color(0xFFFFF4C8), Color(0xFFFFE7A3)],
          transform: GradientRotation(turn.value * 2 * math.pi),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}

/// The slim bar that slides up once the card has scrolled away.
class VipDock extends StatelessWidget {
  const VipDock({super.key, required this.show, required this.button, required this.actions});
  final bool show;
  final Widget button;
  final List<VipAction> actions;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !show,
        child: ExcludeSemantics(
          excluding: !show,
          child: AnimatedSlide(
            offset: Offset(0, show ? 0 : 1.3),
            duration: const Duration(milliseconds: 300),
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xEE140E2C),
                border: Border(top: BorderSide(color: Color(0x88FFD35C))),
                boxShadow: [BoxShadow(color: Color(0xCC000000), blurRadius: 24, offset: Offset(0, -10))],
              ),
              child: SafeArea(
                top: false,
                child: Fit390(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                    child: Row(children: [
                      Expanded(child: button),
                      for (final a in actions) Padding(padding: const EdgeInsets.only(left: 9), child: _Orb(a, size: 40, named: false)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A ranking title the person holds now (or their family).
class Medal {
  const Medal(this.art, this.title, this.rank, this.sub, this.glow);
  final String art, title, rank, sub;
  final Color glow;

  static Medal? honor(String id, int rank) {
    final k = switch (id) {
      'top_charm' => ('charm', 'Charm', 'Charm ranking', const Color(0xFFFF6EAA)),
      'top_gamer' => ('gamer', 'Gamer', 'Gamer ranking', const Color(0xFFAABEFF)),
      'top_gifter' => ('gifter', 'Gifter', 'Gifter ranking', const Color(0xFFFF5A5A)),
      'top_winner' => ('winner', 'Winner', 'Winner ranking', const Color(0xFFFFC850)),
      'top_sender' => ('gifter', 'Sender', 'Coin sender ranking', const Color(0xFFFF9A5A)),
      _ => null,
    };
    return k == null ? null : Medal('assets/ui/md-${k.$1}.webp', k.$2, '#$rank', k.$3, k.$4);
  }

  static Medal family(String tag) => Medal('assets/ui/md-family.webp', 'Family', tag, 'Family title', const Color(0xFFA56EFF));

  /// from a profile row: its ranking badges, then the family
  static List<Medal> of(Map<String, dynamic>? p) => [
        ...((p?['badges'] as List?) ?? const []).whereType<Map>().map((b) => honor('${b['b']}', (b['r'] as num?)?.toInt() ?? 3)).whereType<Medal>(),
        if (p?['family_tag'] != null) family('${p!['family_tag']}'),
      ];
}

/// The medals in a 3D row: swipe to turn, tap the front one to see its back.
class MedalStage extends StatefulWidget {
  const MedalStage(this.medals, {super.key});
  final List<Medal> medals;
  @override
  State<MedalStage> createState() => _MedalStageState();
}

class _MedalStageState extends State<MedalStage> with TickerProviderStateMixin {
  late final AnimationController _pos, _bob, _flip;
  Offset _tilt = Offset.zero;

  int get _n => widget.medals.length;
  bool get _loop => _n > 2;
  int get _cur => _loop ? _pos.value.round() % _n : _pos.value.round().clamp(0, _n - 1);

  @override
  void initState() {
    super.initState();
    _pos = AnimationController.unbounded(vsync: this);
    _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
    _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still(context) ? _bob.stop() : _bob.repeat();
  }

  @override
  void dispose() {
    _pos.dispose();
    _bob.dispose();
    _flip.dispose();
    super.dispose();
  }

  void _to(double v) {
    _flip.reverse();
    _pos.animateTo(_loop ? v : v.clamp(0, _n - 1).toDouble(), duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack);
  }

  double _offset(int i) {
    var d = i - _pos.value;
    if (_loop) {
      d %= _n;
      if (d > _n / 2) d -= _n;
    }
    return d;
  }

  Widget _coin(int i, double d) {
    final m = widget.medals[i];
    final a = d.abs();
    final front = i == _cur;
    final scale = 900 / (900 + math.min(a, 3) * 130);
    final turn = (front ? _flip.value : 0.0) * math.pi;
    final back = turn > math.pi / 2;
    final bob = front ? math.sin(_bob.value * 2 * math.pi) * 5 : 0.0;
    Widget face = back
        ? Transform(
            alignment: Alignment.center,
            transform: Matrix4.rotationY(math.pi),
            child: Stack(alignment: Alignment.center, children: [
              Image.asset('assets/ui/md-back.webp'),
              SizedBox(
                width: 90,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _one(m.rank, jost(30, FontWeight.w900, const Color(0xFF4A2A00), 1.1)),
                  _one(m.title, jost(13, FontWeight.w800, const Color(0xFF4A2A00), 1.2)),
                ]),
              ),
            ]),
          )
        : Image.asset(m.art, filterQuality: FilterQuality.medium);
    if (front && !back && !_still(context)) {
      final x = -2 + 4 * ((_bob.value * 1.5) % 1);
      face = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(begin: Alignment(x - .35, -1), end: Alignment(x + .35, 1), colors: const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)]).createShader(r),
        child: face,
      );
    }
    if (a > .5) face = ColorFiltered(colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: (math.min(a, 2) * .22)), BlendMode.srcATop), child: face);
    return Positioned(
      left: _design / 2 - 72 + d * 112 * scale,
      top: 16 + bob,
      width: 144,
      height: 144,
      child: GestureDetector(
        onTap: () {
          if (!front) {
            _to(_pos.value + d);
          } else {
            _flip.isDismissed || _flip.status == AnimationStatus.reverse ? _flip.forward() : _flip.reverse();
          }
        },
        child: Opacity(
          opacity: a > 2.4 ? 0 : (1 - a * .16).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: scale,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0011)
                ..rotateY(d.clamp(-2.0, 2.0) * .59 + turn + (front ? _tilt.dx * .45 : 0))
                ..rotateX(front ? -_tilt.dy * .38 : 0),
              child: face,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.medals.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _flip.reverse(),
        onHorizontalDragUpdate: (e) => _pos.value -= e.primaryDelta! / 112,
        onHorizontalDragEnd: (e) {
          final fling = (e.primaryVelocity ?? 0) / 900;
          _to((_pos.value - fling.clamp(-1.0, 1.0)).roundToDouble());
        },
        child: Listener(
          onPointerDown: (e) => setState(() => _tilt = Offset(((e.localPosition.dx - _design / 2) / 144).clamp(-1.0, 1.0), ((e.localPosition.dy - 88) / 144).clamp(-1.0, 1.0))),
          onPointerUp: (_) => setState(() => _tilt = Offset.zero),
          onPointerCancel: (_) => setState(() => _tilt = Offset.zero),
          child: SizedBox(
            height: 236,
            child: AnimatedBuilder(
              animation: Listenable.merge([_pos, _bob, _flip]),
              builder: (_, __) {
                if (_cur >= _n) return const SizedBox();
                final m = widget.medals[_cur];
                // farthest first, so the front medal is drawn over the others
                final order = [for (var i = 0; i < _n; i++) (i, _offset(i))]..sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));
                Widget light(double top, double w, double h) => Positioned(
                      left: (_design - w) / 2,
                      top: top,
                      width: w,
                      height: h,
                      child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.elliptical(w / 2, h / 2)), gradient: RadialGradient(colors: [m.glow.withValues(alpha: .5), m.glow.withValues(alpha: 0)]))),
                    );
                return Stack(clipBehavior: Clip.none, children: [
                  light(14, 230, 170),
                  light(150, 190, 34),
                  for (final o in order) _coin(o.$1, o.$2),
                  Positioned(
                    left: 10,
                    right: 10,
                    top: 176,
                    child: Column(children: [
                      _one('${m.rank} ${m.title}', jost(19, FontWeight.w900, Colors.white, 1.35)),
                      _one('${m.sub} · tap to flip${_n > 1 ? ' · swipe' : ''}', jost(11, FontWeight.w600, const Color(0xFFA9A4B8), 1.4)),
                    ]),
                  ),
                  if (_n > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (var i = 0; i < _n; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: i == _cur ? 18 : 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(color: i == _cur ? m.glow : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(9)),
                          ),
                      ]),
                    ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}
