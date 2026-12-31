// A profile that has a CP shows the two of them side by side, the ring between.
import 'package:flutter/material.dart';

import 'kit.dart';
import 'tokens.dart';

/// The pair on top of the profile: the person being looked at on the left, their CP on the right.
/// Scales down as one piece on narrow phones, so nothing overlaps differently or gets cut.
class CoupleHeader extends StatelessWidget {
  const CoupleHeader({super.key, required this.owner, required this.partner, this.onPartner});
  final Widget owner;
  final Widget partner;
  final VoidCallback? onPartner;

  static const double photo = 100;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 290,
          height: 140,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Positioned(left: 16, top: 20, width: photo, height: photo, child: Center(child: owner)),
            Positioned(
              right: 16,
              top: 20,
              width: photo,
              height: photo,
              child: Semantics(
                button: true,
                label: 'Open CP profile',
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPartner, child: Center(child: partner)),
              ),
            ),
            // the ring sits on the line through both faces; taps go to whatever is under it
            IgnorePointer(child: Image.asset('assets/ui/cp-ring.webp', width: 86, gaplessPlayback: true)),
          ]),
        ),
      );
}

/// "CP Lv.3 with NAME · 45 days", opens the partner's profile.
class CpBanner extends StatelessWidget {
  const CpBanner({super.key, required this.level, required this.name, required this.days, this.onTap});
  final int level;
  final String name;
  final int days;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: const LinearGradient(colors: [Color(0xFFE8447A), Color(0xFF8B3FD1)]),
              border: Border.all(color: const Color(0x66FFD0E0)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/ui/x-cphearts.webp', width: 30, height: 30),
              const SizedBox(width: 8),
              Text(level > 0 ? 'CP Lv.$level' : 'CP', style: jost(13, FontWeight.w800, Colors.white)),
              const SizedBox(width: 8),
              Flexible(
                child: Text('with $name · $days ${days == 1 ? 'day' : 'days'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12.5, FontWeight.w500, Colors.white)),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 20),
            ]),
          ),
        ),
      );
}

/// ID in a pill; a tap copies it.
class IdPill extends StatelessWidget {
  const IdPill(this.id, {super.key, required this.onCopy});
  final String id;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Copy ID',
        child: GestureDetector(
          onTap: onCopy,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x22FFFFFF))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('ID: $id', style: jost(12, FontWeight.w600, U.mute)),
              const SizedBox(width: 6),
              Icon(Icons.copy_rounded, size: 13, color: U.mute),
            ]),
          ),
        ),
      );
}

/// The CP partner's user id in what `cp_info` answers ('partner' is the id itself), or null without a CP.
String? cpPartner(Object? info) {
  if (info is! Map || info['has'] != true) return null;
  final id = info['partner'];
  return id is String && id.isNotEmpty ? id : null;
}
