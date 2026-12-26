// The 7-day check-in page of the approved design. Pure picture: the data and the claim come from outside.
import 'package:flutter/material.dart';
import 'motion.dart';

import 'auth_kit.dart';
import 'page_kit.dart';
import 'tokens.dart';

String _n(num v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

class CheckinDay {
  const CheckinDay(this.day, this.amount, this.state);
  final int day;
  final num amount;
  /// claimed, today or upcoming
  final String state;
}

class CheckinView extends StatelessWidget {
  const CheckinView({super.key, required this.days, required this.claimed, required this.busy, required this.waitText, this.onClaim});
  final List<CheckinDay> days;
  final bool claimed;
  final bool busy;
  final String waitText;
  final VoidCallback? onClaim;

  static const _art = ['coin', 'coin', 'coin', 'coinstack', 'coinstack', 'luckybag', 'chest'];

  Widget _card(CheckinDay d, {bool wide = false}) {
    final got = d.state == 'claimed';
    final today = d.state == 'today';
    final img = Image.asset('assets/ui/x-${got ? 'check' : _art[(d.day - 1).clamp(0, 6)]}.webp', width: wide ? 56 : 40, height: wide ? 56 : 40);
    final amount = FittedBox(fit: BoxFit.scaleDown, child: Text(wide ? '${_n(d.amount)} coins' : _n(d.amount), style: jost(wide ? 18 : 13, FontWeight.w800)));
    return Opacity(
      opacity: got ? .55 : 1,
      child: Rim(radius: 18, child: Container(
        height: 104,
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
        decoration: BoxDecoration(
          gradient: cssGradient(
            140,
            today ? const [Color(0x66E8C47C), Color(0x0FFFFFFF)] : wide ? const [Color(0xFF4A1A6B), Color(0xFF1A0D2A)] : const [Color(0x12FFFFFF), Color(0x0AFFFFFF)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: today ? U.gold : wide ? const Color(0x66B27CFF) : const Color(0x1AFFFFFF)),
          boxShadow: today ? const [BoxShadow(color: Color(0x99E8C47C), blurRadius: 18, spreadRadius: -6)] : null,
        ),
        child: wide
            ? Row(children: [
                img,
                const SizedBox(width: 10),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Day ${d.day} · big gift', style: jost(11, FontWeight.w400, U.mute)), amount])),
              ])
            : Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Day ${d.day}', style: jost(11, FontWeight.w400, U.mute)), img, amount]),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = days.where((d) => d.state == 'today').firstOrNull;
    final streak = today?.day ?? days.where((d) => d.state == 'claimed').length;
    return PageShell(
      title: 'Daily check-in',
      bottom: AuthButton(claimed || today == null ? 'Next reward in $waitText' : 'Claim ${_n(today.amount)} coins', busy: busy, onTap: claimed || today == null ? null : onClaim),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: cssGradient(135, const [Color(0xE63A2410), Color(0xE6140D1A)]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0x22FFFFFF)),
            boxShadow: const [BoxShadow(color: Color(0x66E8C47C), blurRadius: 30, offset: Offset(0, 16), spreadRadius: -18)],
          ),
          child: Row(children: [
            Image.asset('assets/ui/x-checkin.webp', width: 84, height: 84),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('STREAK', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
                Text('Day $streak', style: cinzel(28, U.ink, 1.2)),
                Text('Come back every day. Miss one and it starts again.', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(children: [
            Text('Free coins every day', style: jost(12, FontWeight.w700, U.mute)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(8)),
              child: Text('FREE', style: jost(10, FontWeight.w800, U.dark)),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (_, box) {
          final w = (box.maxWidth - 24) / 4;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in days) SizedBox(width: d.day == 7 ? w * 2 + 8 : w, child: _card(d, wide: d.day == 7)),
          ]);
        }),
      ],
    );
  }
}
