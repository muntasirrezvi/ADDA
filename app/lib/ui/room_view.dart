// The voice room of the approved "Adda 3D" design. Everything here is presentational: RoomScreen feeds it
// with live data and test/ui_preview_test.dart feeds it with samples. Sizes are the prototype's CSS px.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

Widget roomIcon(String name, [double size = 18, Color? color]) => Image.asset('assets/ui/$name.webp', width: size, height: size, color: color, filterQuality: FilterQuality.medium);

/// The frosted panel used for the room name, the notice and the typing pill.
BoxDecoration glass(double radius) => BoxDecoration(
      gradient: cssGradient(160, const [Color(0xC32B2040), Color(0xB81D1131), Color(0xB81B0F30)], const [0, .6, 1]),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0x30FFFFFF)),
      boxShadow: const [BoxShadow(color: Color(0x99000000), offset: Offset(0, 8), blurRadius: 16, spreadRadius: -10)],
    );

/// Page layout: header, notice, stage (host, seats), chat, bottom bar, plus the floating side buttons.
class RoomView extends StatelessWidget {
  const RoomView({super.key, required this.header, this.banners = const [], required this.stage, required this.chat, required this.bar, this.right = const []});
  final Widget header;
  final List<Widget> banners;
  final Widget stage;
  final Widget chat;
  final Widget bar;
  /// treasure, lucky bag, games: stacked above the gift button
  final List<Widget> right;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        Column(children: [header, ...banners, stage, Expanded(child: chat), bar]),
        if (right.isNotEmpty)
          Positioned(
            right: 8,
            bottom: 66,
            // a short phone draws them a little smaller, so they do not cover the seats
            child: Transform.scale(
              scale: MediaQuery.sizeOf(context).height < 700 ? .84 : 1,
              alignment: Alignment.bottomRight,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final w in right) Padding(padding: const EdgeInsets.only(top: 8), child: w),
              ]),
            ),
          ),
      ]);
}

class RoundGlassButton extends StatelessWidget {
  const RoundGlassButton({super.key, required this.icon, this.onTap, this.size = 36, this.iconSize = 18, this.color, this.fill, this.label});
  final String icon;
  final VoidCallback? onTap;
  final double size, iconSize;
  final Color? color, fill;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: Tap(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              gradient: fill != null ? null : const RadialGradient(center: Alignment(-.3, -.5), radius: .9, colors: [Color(0x40FFFFFF), Color(0x10FFFFFF)], stops: [0, .6]),
              border: Border.all(color: const Color(0x30FFFFFF)),
              boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3))],
            ),
            alignment: Alignment.center,
            child: roomIcon(icon, iconSize, color),
          ),
        ),
      );
}

class RoomHeader extends StatelessWidget {
  const RoomHeader({super.key, required this.name, required this.id, required this.listeners, required this.top, this.onName, this.onPeople, this.onFollow, this.canEdit = false, required this.onMore, required this.onExit});
  final String name, id, listeners;
  /// today's top gifters
  final Widget top;
  final VoidCallback? onName, onPeople, onFollow;
  /// the room menu, and the power button (leave or minimise)
  final VoidCallback onMore, onExit;
  final bool canEdit;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
              height: 44,
              padding: const EdgeInsets.fromLTRB(10, 3, 5, 3),
              decoration: glass(24),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    GestureDetector(
                      onTap: onName,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12.5, FontWeight.w800, U.ink, 1.3))),
                        if (canEdit) const Padding(padding: EdgeInsets.only(left: 3), child: Icon(Icons.edit, size: 10, color: U.gold)),
                      ]),
                    ),
                    GestureDetector(
                      onTap: onPeople,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text('ID $id · $listeners', maxLines: 1, overflow: TextOverflow.clip, softWrap: false, style: jost(10, FontWeight.w400, U.mute, 1.3))),
                        const SizedBox(width: 3),
                        roomIcon('eye', 12),
                      ]),
                    ),
                  ]),
                ),
                if (onFollow != null) ...[
                  const SizedBox(width: 6),
                  Tap(
                    onTap: onFollow,
                    child: Container(width: 26, height: 26, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg), alignment: Alignment.center, child: roomIcon('i-plus', 15, U.dark)),
                  ),
                ],
              ]),
              ),
            ),
          ),
          const SizedBox(width: 5),
          top,
          const SizedBox(width: 5),
          RoundGlassButton(icon: 'i-more', size: 32, iconSize: 16, label: 'Room menu', onTap: onMore),
          const SizedBox(width: 4),
          RoundGlassButton(icon: 'i-power', size: 32, iconSize: 16, label: 'Leave or minimise', onTap: onExit),
        ]),
      );
}

/// Overlapping faces of today's top gifters and the "Top" chip.
class TopGifters extends StatelessWidget {
  const TopGifters({super.key, required this.faces, required this.label, this.onTap});
  final List<Widget> faces; // each 26 px
  final String label;
  final VoidCallback? onTap;
  static const rim = [Color(0xFFFFD98A), Color(0xFFC9D6E3), Color(0xFFE0A27A)];

  @override
  Widget build(BuildContext context) {
    final faces = MediaQuery.sizeOf(context).width < 340 ? this.faces.take(1).toList() : this.faces;
    return Tap(
        onTap: onTap,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (faces.isNotEmpty)
            SizedBox(
              width: 28.0 + 22 * (faces.length - 1),
              height: 28,
              child: Stack(children: [
                for (var i = 0; i < faces.length; i++)
                  Positioned(
                    left: i * 22.0,
                    child: Container(width: 28, height: 28, padding: const EdgeInsets.all(1), decoration: BoxDecoration(shape: BoxShape.circle, color: rim[i % 3]), child: ClipOval(child: faces[i])),
                  ),
              ]),
            ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(9)),
            child: Text(label, style: jost(10, FontWeight.w700)),
          ),
        ]),
      );
  }
}

/// The room's announcement running across a glass strip.
class NoticeBar extends StatelessWidget {
  const NoticeBar(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        decoration: glass(14),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: U.gg),
            child: Text('NOTICE', style: jost(10, FontWeight.w800, U.dark)),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final style = jost(11, FontWeight.w400, const Color(0xFFFFE9B8), 1.2);
              final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, maxLines: 1, textScaler: MediaQuery.textScalerOf(context))..layout();
              final w = tp.width;
              tp.dispose();
              if (w <= box.maxWidth - 16) return Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(text, maxLines: 1, style: style));
              final run = w + box.maxWidth;
              return Loop(
                seconds: math.max(8, run / 40),
                child: OverflowBox(alignment: Alignment.centerLeft, maxWidth: double.infinity, child: Text(text, maxLines: 1, softWrap: false, style: style)),
                builder: (_, t, child) {
                  final at = (t + (box.maxWidth - 8) / run) % 1;
                  return ClipRect(child: Transform.translate(offset: Offset(box.maxWidth - run * at, 0), child: child));
                },
              );
            }),
          ),
        ]),
      );
}

// ---------- seats ----------

/// Ring colours by seat, like the prototype's frames.
const seatRings = [
  [Color(0xFFFFF4D1), Color(0xFFE8C47C), Color(0xFF8A5F22)],
  [Color(0xFFD8F3FF), Color(0xFF3FA9FF), Color(0xFF123A8A)],
  [Color(0xFFFFC2EC), Color(0xFFFF4F7B), Color(0xFF7A0F2C)],
  [Color(0xFFC8FFF0), Color(0xFF22D1A5), Color(0xFF0A5A49)],
  [Color(0xFFE0D4FF), Color(0xFF7C4DFF), Color(0xFF2A1070)],
];

const hostRing = [Color(0xFFFF4F7B), Color(0xFFE8C47C), Color(0xFF7C4DFF), Color(0xFF2EE6C5), Color(0xFFFF4F7B)];

List<Color> seatRing(int seat) => seatRings[(math.max(seat, 1) - 1) % seatRings.length];

/// The turning metallic ring around a photo ([size] is the ring's outer diameter, the photo is 6 px smaller).
class SeatRing extends StatelessWidget {
  const SeatRing({super.key, required this.size, required this.colors, required this.child, this.host = false});
  final double size;
  final List<Color> colors;
  final bool host;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sweep = host ? colors : [...colors, ...colors, colors.first];
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Loop(
          seconds: 4,
          child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: sweep))),
          builder: (_, t, child) => Transform.rotate(angle: t * math.pi * 2, child: child),
        ),
        Container(width: size - 5, height: size - 5, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF110A18))),
        child,
      ]),
    );
  }
}

class MicBadge extends StatelessWidget {
  const MicBadge({super.key, required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? const Color(0xFF22C39A) : const Color(0xFF2A2230), border: Border.all(color: const Color(0xFF110A18), width: 2)),
        alignment: Alignment.center,
        child: roomIcon(on ? 'i-mic' : 'i-micoff', 11),
      );
}

class HostPill extends StatelessWidget {
  const HostPill({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(7)),
        child: Text('HOST', style: jost(9, FontWeight.w800, U.dark, 1.45)),
      );
}

/// Golden wings either side of the host's seat. The right wing is the left one mirrored about its own
/// middle, so the two always sit the same distance from the photo.
class HostWings extends StatelessWidget {
  const HostWings({super.key, required this.child, this.tall = false});
  final Widget child;
  /// phones taller than 780 get the bigger host seat and wings
  final bool tall;
  @override
  Widget build(BuildContext context) {
    final size = tall ? 48.0 : 40.0;
    Widget wing(bool mirror) {
      final w = Loop(
        seconds: 1.2,
        reverse: true,
        child: Image.asset('assets/ui/wing.webp', width: size, height: size),
        builder: (_, t, c) => Transform.rotate(angle: -.1745 * Curves.easeInOut.transform(t), alignment: Alignment.centerRight, child: c),
      );
      return mirror ? Transform.flip(flipX: true, child: w) : w;
    }

    return SizedBox(
      width: tall ? 170 : 146,
      child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
        Positioned(left: 0, top: tall ? 8 : 4, child: wing(false)),
        Positioned(right: 0, top: tall ? 8 : 4, child: wing(true)),
        child,
      ]),
    );
  }
}

/// An empty or locked seat: a soft glass disc with a dashed edge.
class EmptySeat extends StatelessWidget {
  const EmptySeat({super.key, required this.size, this.locked = false});
  final double size;
  final bool locked;
  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: const _Dashed(),
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(center: Alignment(-.3, -.4), radius: .9, colors: [Color(0x26FFFFFF), Color(0x08FFFFFF)])),
          alignment: Alignment.center,
          child: roomIcon(locked ? 'i-lock' : 'i-plus', size * .36, const Color(0xFFA69B8B)),
        ),
      );
}

class _Dashed extends CustomPainter {
  const _Dashed();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x40FFFFFF);
    final r = (Offset.zero & size).deflate(.75);
    for (var i = 0; i < 24; i++) {
      canvas.drawArc(r, i * math.pi / 12, math.pi / 20, false, p);
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => false;
}

/// One seat: photo (with ring), then the name and the gift count under it.
class SeatTile extends StatelessWidget {
  const SeatTile({super.key, required this.photo, required this.name, this.count, this.onTap, this.hostPill = false});
  final Widget photo, name;
  final Widget? count;
  final bool hostPill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          photo,
          if (hostPill) Transform.translate(offset: const Offset(0, -8), child: const HostPill()),
          // a bought frame reaches 3 px below the photo's box: the name starts under it with a small gap,
          // and it is the same for every seat so the names stay in one line
          if (hostPill)
            Transform.translate(offset: const Offset(0, -7), child: Column(mainAxisSize: MainAxisSize.min, children: [name, if (count != null) count!]))
          else ...[const SizedBox(height: 4), name, if (count != null) count!],
        ]),
      );
}

// ---------- chat ----------

/// A chat line: photo, then a bubble with badges, name and text.
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.face, required this.name, required this.body, this.badges = const [], this.decoration, this.textColor, this.onTap, this.spaced = false, this.goldName = false});
  final Widget face; // 28 px
  final String name, body;
  final List<Widget> badges;
  /// the chat bubble the person bought in the store
  final Decoration? decoration;
  final Color? textColor;
  final VoidCallback? onTap;
  final bool spaced;
  /// VIP 7 and above: the name shines in gold
  final bool goldName;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: GestureDetector(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(top: spaced ? 7 : 3, bottom: 3),
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 28, height: 28, child: face),
              const SizedBox(width: 7),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 240),
                  padding: const EdgeInsets.fromLTRB(11, 5, 11, 6),
                  decoration: decoration ??
                      BoxDecoration(
                        color: const Color(0x59000000),
                        borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
                        border: Border.all(color: const Color(0x17FFFFFF)),
                      ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 4, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      ...badges,
                      if (goldName)
                        ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF1C9), Color(0xFFFFC83D), Color(0xFFFF8AA5)]).createShader(r),
                          child: Text(name, style: jost(11.5, FontWeight.w900, Colors.white, 1.35)),
                        )
                      else
                        Text(name, style: jost(11, FontWeight.w700, const Color(0xFFFFE3A0), 1.35)),
                    ]),
                    Text.rich(TextSpan(children: [
                      // "@name" mentions stand out
                      for (final m in RegExp(r'@[^\s@]+|@|[^@]+').allMatches(body))
                        TextSpan(text: m[0], style: m[0]!.length > 1 && m[0]!.startsWith('@') ? const TextStyle(color: Color(0xFFFFD98A), fontWeight: FontWeight.w800) : null),
                    ]), style: jost(13, FontWeight.w400, textColor ?? U.ink, 1.4)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );
}

// ---------- side buttons and bottom bar ----------

/// A round 3D button with a small label (treasure, lucky bag, games, sound).
class SideButton extends StatelessWidget {
  const SideButton({super.key, required this.label, required this.colors, required this.glow, required this.child, this.onTap, this.badge, this.size = 42});
  final String label;
  final List<Color> colors;
  final Color glow;
  final Widget child;
  final VoidCallback? onTap;
  final String? badge;
  final double size;

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: SizedBox(
          width: 56,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: cssGradient(145, colors),
                  boxShadow: [BoxShadow(color: glow.withValues(alpha: .7), offset: const Offset(0, 8), blurRadius: 14, spreadRadius: -6)],
                ),
                foregroundDecoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(center: Alignment(-.4, -.56), radius: .75, colors: [Color(0x77FFFFFF), Color(0x00FFFFFF)], stops: [0, .6])),
                alignment: Alignment.center,
                child: child,
              ),
              if (badge != null)
                Positioned(
                  bottom: -3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(color: U.ruby, borderRadius: BorderRadius.circular(6)),
                    child: Text(badge!, style: jost(8, FontWeight.w800)),
                  ),
                ),
            ]),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.visible, softWrap: false, style: jost(9, FontWeight.w800).copyWith(shadows: const [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 1))])),
          ]),
        ),
      );
}

class RoomBar extends StatelessWidget {
  const RoomBar({super.key, required this.onSay, required this.mic, required this.onEmoji, required this.onSound, this.soundOff = false, required this.onGift});
  final VoidCallback onSay, onEmoji, onSound, onGift;
  /// I muted the whole room for myself
  final bool soundOff;
  /// the seat / mic button (it changes with where I am sitting)
  final Widget mic;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final double d = narrow ? 32 : 36, gap = narrow ? 3 : 5, edge = narrow ? 8 : 12;
    return Padding(
        padding: EdgeInsets.fromLTRB(edge, 4, edge, 10),
        child: Row(children: [
          Expanded(
            child: Tap(
              onTap: onSay,
              child: Container(
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: narrow ? 10 : 14),
                alignment: Alignment.centerLeft,
                decoration: glass(22),
                child: Text('Say hi…', maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: jost(13, FontWeight.w400, U.mute)),
              ),
            ),
          ),
          SizedBox(width: gap),
          SizedBox(width: d, height: d, child: FittedBox(child: mic)),
          SizedBox(width: gap),
          RoundGlassButton(size: d, icon: 'i-smile', label: 'Emoji', onTap: onEmoji),
          SizedBox(width: gap),
          RoundGlassButton(size: d, icon: soundOff ? 'i-mute' : 'i-sound', fill: soundOff ? U.ruby : null, label: soundOff ? 'Room sound on' : 'Mute room', onTap: onSound),
          SizedBox(width: gap),
          GiftButton(onTap: onGift),
        ]),
      );
  }
}

class GiftButton extends StatelessWidget {
  const GiftButton({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Gifts',
        child: Tap(
          onTap: onTap,
          child: Loop(
            seconds: 2,
            child: Center(child: roomIcon('i-gift', 24)),
            builder: (_, t, child) => Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(center: Alignment(-.3, -.4), radius: .85, colors: [Color(0xFFFFD1DC), U.ruby, Color(0xFF7A0F2C)], stops: [0, .55, 1]),
                boxShadow: [
                  BoxShadow(color: U.ruby.withValues(alpha: .5 * (1 - t)), spreadRadius: 12 * t),
                  const BoxShadow(color: Color(0x88FF4F7B), offset: Offset(0, 8), blurRadius: 24),
                ],
              ),
              child: child,
            ),
          ),
        ),
      );
}
