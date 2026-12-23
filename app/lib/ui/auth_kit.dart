// The signed-out screens' pieces (intro, sign in, sign up, reset), as in the approved design.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

/// The purple night background behind every signed-out screen.
class AuthBg extends StatelessWidget {
  const AuthBg({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(children: [
        const Positioned.fill(child: ColoredBox(color: U.bg)),
        const Positioned.fill(child: Image(image: AssetImage('assets/ui/bg.webp'), fit: BoxFit.cover, alignment: Alignment.topCenter)),
        Positioned.fill(child: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: U.maxWidth), child: child)))),
      ]);
}

/// Back button and the shining page title.
class AuthHeader extends StatelessWidget {
  const AuthHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Tap(
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(center: Alignment(-.3, -.5), colors: [Color(0x40FFFFFF), Color(0x10FFFFFF)]),
                border: Border.all(color: const Color(0x30FFFFFF)),
                boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3))],
              ),
              child: const Icon(Icons.chevron_left_rounded, color: U.ink, size: 24),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ShaderMask(
              shaderCallback: (r) => cssGradient(100, const [Color(0xFFFFF4D1), Color(0xFFFFD98A), Colors.white, Color(0xFFE8C47C), Color(0xFFFFF4D1)], const [.2, .35, .45, .55, .8]).createShader(r),
              child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(title, style: cinzel(24, Colors.white, 1.4))),
            ),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

BoxDecoration glass([double radius = 18, bool focus = false]) => BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xE6281C40), Color(0xD91B0F30)]),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: focus ? const Color(0x88E8C47C) : const Color(0x30FFFFFF)),
    );

/// A glass text box.
class AuthField extends StatefulWidget {
  const AuthField({super.key, required this.controller, required this.hint, this.icon, this.password = false, this.keyboard, this.autofill, this.onSubmitted, this.maxLength, this.height = 56, this.prefix});
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final bool password;
  final TextInputType? keyboard;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  final double height;
  final Widget? prefix;
  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  final _f = FocusNode();
  bool _hide = true;
  @override
  void initState() {
    super.initState();
    _f.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minHeight: widget.height),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: glass(widget.height >= 56 ? 18 : 16, _f.hasFocus),
        child: Row(children: [
          if (widget.icon != null) ...[Icon(widget.icon, color: U.mute, size: 22), const SizedBox(width: 12)],
          if (widget.prefix != null) ...[widget.prefix!, const SizedBox(width: 10)],
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _f,
              obscureText: widget.password && _hide,
              keyboardType: widget.keyboard,
              autofillHints: widget.autofill,
              onSubmitted: widget.onSubmitted,
              maxLength: widget.maxLength,
              style: jost(16),
              cursorColor: U.gold,
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: widget.hint,
                hintStyle: jost(16, FontWeight.w400, const Color(0x99A69B8B)),
              ),
            ),
          ),
          if (widget.password)
            Tap(onTap: () => setState(() => _hide = !_hide), child: Padding(padding: const EdgeInsets.all(4), child: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: U.mute, size: 20))),
        ]),
      );
}

/// The raised gold button.
class AuthButton extends StatelessWidget {
  const AuthButton(this.label, {super.key, this.onTap, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .4 : 1,
        child: Tap(
          onTap: busy ? null : onTap,
          child: Container(
            height: 50,
            margin: const EdgeInsets.only(bottom: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999), boxShadow: U.gbtnShadow),
            child: busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: U.dark))
                : Text(label, style: jost(16, FontWeight.w800, const Color(0xFF2B1803), 1.3)),
          ),
        ),
      );
}

/// Two or three choices in one glass bar. [gold] paints the chosen one gold.
class AuthSeg extends StatelessWidget {
  const AuthSeg({super.key, required this.labels, required this.index, required this.onChanged, this.gold = false});
  final List<String> labels;
  final int index;
  final bool gold;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: glass(16),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Tap(
                onTap: () => onChanged(i),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: i != index
                      ? null
                      : BoxDecoration(gradient: gold ? U.gbtn : null, color: gold ? null : const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(12)),
                  child: Text(labels[i], style: jost(14, FontWeight.w700, i != index ? U.mute : (gold ? const Color(0xFF2B1803) : U.gold))),
                ),
              ),
            ),
        ]),
      );
}

/// The turning ring of friends around the golden microphone.
class MicOrbit extends StatelessWidget {
  const MicOrbit({super.key, this.scale = 1, this.turn});
  final double scale;
  /// fixed angle for still pictures (tests)
  final double? turn;

  Widget _ring(double t) {
    const tilt = 14 * math.pi / 180;
    final items = <(double, Widget)>[
      (
        0,
        Positioned(
          left: 40,
          top: 15,
          width: 220,
          height: 220,
          child: Transform.translate(offset: Offset(0, -14 * math.sin(t * math.pi * 4).abs()), child: const Image(image: AssetImage('assets/ui/a-mic.webp'))),
        ),
      ),
      for (var i = 0; i < 6; i++)
        () {
          final a = (i / 6 + t) * 2 * math.pi;
          final z = math.cos(a) * 128 * math.cos(tilt);
          final p = 800 / (800 - z);
          final size = 46 * p;
          final x = 150 + math.sin(a) * 128 * p;
          final y = 135 + math.cos(a) * 128 * math.sin(tilt) * p;
          return (
            z,
            Positioned(
              left: x - size / 2,
              top: y - size / 2,
              width: size,
              height: size,
              child: Container(
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg, boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 14, offset: Offset(0, 8), spreadRadius: -4)]),
                padding: const EdgeInsets.all(2),
                child: ClipOval(child: Image(image: AssetImage('assets/ui/a-av$i.webp'), fit: BoxFit.cover)),
              ),
            ),
          );
        }(),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return Stack(clipBehavior: Clip.none, children: [for (final e in items) e.$2]);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 300 * scale,
        height: 270 * scale,
        child: FittedBox(
          child: SizedBox(width: 300, height: 270, child: turn != null ? _ring(turn!) : Loop(seconds: 16, builder: (_, t, __) => _ring(t))),
        ),
      );
}

/// A large 3D picture inside a glowing ring.
class AuthArt extends StatelessWidget {
  const AuthArt(this.asset, {super.key, this.color = U.gold, this.size = 120});
  final String asset;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 180,
        child: Stack(alignment: Alignment.center, children: [
          Container(width: 190, height: 190, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [color.withValues(alpha: .4), color.withValues(alpha: 0)]))),
          Container(width: 176, height: 176, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color.withValues(alpha: .5), width: 1.5))),
          Image.asset(asset, width: size, height: size, fit: BoxFit.contain),
        ]),
      );
}

/// The square tick box.
class TickBox extends StatelessWidget {
  const TickBox(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          gradient: on ? U.gg : null,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: on ? Colors.transparent : const Color(0x88E8C47C), width: 2),
        ),
        child: on ? const Icon(Icons.check_rounded, size: 16, color: U.dark) : null,
      );
}
