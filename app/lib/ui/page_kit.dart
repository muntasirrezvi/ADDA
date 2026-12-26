// Page frame, grouped rows and switch used by the plain pages of the approved design.
import 'motion.dart';
import 'package:flutter/material.dart';

import 'auth_kit.dart';
import 'tokens.dart';

class PageShell extends StatelessWidget {
  const PageShell({super.key, required this.title, required this.children, this.trailing, this.bottom});
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  /// stays at the bottom of the screen
  final Widget? bottom;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: AuthBg(
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: AuthHeader(title, trailing: trailing)),
            Expanded(child: Stagger(builder: (_, pop) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [for (var i = 0; i < children.length; i++) pop(i, children[i])]))),
            if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: bottom!),
          ]),
        ),
      );
}

class PageLabel extends StatelessWidget {
  const PageLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(2, 18, 2, 8), child: Text(text, style: jost(12, FontWeight.w700, const Color(0xFFE9DFCC))));
}

/// Rows stacked in one rounded box with thin lines between them.
class Group extends StatelessWidget {
  const Group(this.rows, {super.key});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Rim(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: cssGradient(165, const [Color(0xE62A1747), Color(0xE6160D28), Color(0xE60F0A1C)], const [0, .55, 1]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(height: 1, color: Color(0x0FFFFFFF)), rows[i]],
          ]),
        ),
      );
}

/// Picture, title, small line, then a switch, a value or an arrow.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.icon, required this.title, this.sub, this.trailing, this.onTap, this.danger = false, this.prefix = 'x'});
  final String prefix;
  final String icon;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Bob(phase: (title.length % 3) / 3, child: Image.asset('assets/ui/$prefix-$icon.webp', width: 34, height: 34)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: jost(14, FontWeight.w700, danger ? const Color(0xFFFF8AA5) : U.ink)),
                  if (sub != null) Text(sub!, style: jost(11, FontWeight.w400, U.mute, 1.4)),
                ]),
              ),
              const SizedBox(width: 8),
              trailing ?? const Icon(Icons.chevron_right_rounded, color: U.mute, size: 20),
            ]),
          ),
        ),
      );
}

class GoldSwitch extends StatelessWidget {
  const GoldSwitch({super.key, required this.on, this.onChanged});
  final bool on;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on,
        child: GestureDetector(
          onTap: onChanged == null ? null : () => onChanged!(!on),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 50,
            height: 30,
            padding: const EdgeInsets.all(3),
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              gradient: on ? const LinearGradient(colors: [U.gold, Color(0xFFA8792F)]) : null,
              color: on ? null : const Color(0x22FFFFFF),
              boxShadow: on ? const [BoxShadow(color: Color(0x882EE6C5), blurRadius: 12)] : null,
            ),
            child: Container(width: 24, height: 24, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white)),
          ),
        ),
      );
}

/// The glass segmented control: the chosen part is gold.
class Seg extends StatelessWidget {
  const Seg(this.labels, {super.key, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: glass(18),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Tap(
                onTap: () => onChanged(i),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: i == index ? BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: U.gbtn, boxShadow: const [BoxShadow(color: Color(0x88FFCF6B), blurRadius: 10)]) : null,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(labels[i], style: jost(12, FontWeight.w800, i == index ? U.dark : U.mute))),
                ),
              ),
            ),
        ]),
      );
}

/// A rounded glass card.
class PCard extends StatelessWidget {
  const PCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final box = Container(padding: padding, decoration: glass(22), child: child);
    return onTap == null ? box : Tap(onTap: onTap, child: box);
  }
}
