// Adda Plus: what the plan will include. Buying is not open yet, so nothing here takes money.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';

class PlusScreen extends StatefulWidget {
  const PlusScreen({super.key});
  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  int _plan = 0;

  bool get _isPlus => DateTime.tryParse('${App.i.me.value?['plus_until'] ?? ''}')?.isAfter(DateTime.now()) ?? false;

  Future<void> _claimFrame() => attempt(context, () async {
        await App.i.rpc('plus_claim_frame');
        await App.i.reloadMe();
      }, ok: 'This month\'s frame is in your backpack');

  static const _groups = [
    ('Chat', [('chat', 'Unlimited messages', 'Free: 20 to each person'), ('audio', 'Audio calls', 'Call anyone from inbox'), ('video', 'Video calls', 'See each other live'), ('trans', 'Auto translate', 'Read messages in your language')]),
    ('Privacy', [('seen', 'Who saw your profile', 'Names and photos of visitors'), ('ghost', 'Hidden visits', 'Look around without showing your name')]),
    ('Your style', [('name', 'Coloured name and badge', 'You shine in every room'), ('fr-heart', 'Frame of the month', 'New every month, yours forever'), ('g-castle', 'Plus gifts', '3 gifts only members can send')]),
    ('Your room', [('voice', 'Voice changer', '6 fun voices for the mic'), ('room', 'Up to 21 seats', 'Free rooms have 13'), ('lock', 'Private room', 'Lock it with a password'), ('theme', 'Moving themes', 'Aurora, fireflies and ocean')]),
    ('Every month', [('coins', '100,000 bonus coins', 'For games and small gifts')]),
  ];

  Widget _planCard(int i, String price, String sub, [String? tag]) => Expanded(
        child: Tap(
          onTap: () => setState(() => _plan = i),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: _plan == i ? cssGradient(150, const [Color(0x55E8C47C), Color(0x664A1A6B)]) : null,
                color: _plan == i ? null : const Color(0x12FFFFFF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _plan == i ? U.gold : const Color(0x1AFFFFFF), width: _plan == i ? 2 : 1),
              ),
              child: Column(children: [Text(price, style: jost(23, FontWeight.w800)), Text(sub, style: jost(11, FontWeight.w400, U.mute))]),
            ),
            if (tag != null)
              Positioned(
                top: -9,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(color: U.gold, borderRadius: BorderRadius.circular(10)),
                  child: Text(tag, style: jost(10, FontWeight.w800, const Color(0xFF2A1A04))),
                ),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => PageShell(
        title: 'Adda Plus',
        bottom: const AuthButton('Coming soon', onTap: null),
        children: [
          Center(child: Image.asset('assets/ui/pl-badge.webp', height: 170)),
          Center(child: Text('Adda Plus', style: cinzel(28, U.ink, 1.3))),
          Center(child: Text('Chat without limits, call anyone and stand out.', textAlign: TextAlign.center, style: jost(13, FontWeight.w400, U.mute))),
          const PageLabel('Choose a plan'),
          Row(children: [_planCard(0, '\$4.99', '1 month · ৳599'), const SizedBox(width: 10), _planCard(1, '\$12.99', '3 months · ৳1,559', 'SAVE 13%')]),
          const SizedBox(height: 6),
          for (final g in _groups) ...[
            PageLabel(g.$1),
            Group([
              for (final b in g.$2)
                SettingRow(
                  icon: b.$1,
                  prefix: 'pl',
                  title: b.$2,
                  sub: b.$3,
                  onTap: b.$1 == 'fr-heart' && _isPlus ? _claimFrame : null,
                  trailing: Text(b.$1 == 'fr-heart' && _isPlus ? 'Get' : 'Plus', style: jost(11, FontWeight.w800, U.gold)),
                )
            ]),
          ],
        ],
      );
}
