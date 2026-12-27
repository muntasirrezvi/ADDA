// Adda Plus: what you get, and buying it with bKash, bank or card.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'wallet_screen.dart';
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

  Future<void> _buy() async {
    final plan = _plan == 0 ? 'plus1' : 'plus3';
    var methods = <Map<String, dynamic>>[];
    await attempt(context, () async => methods = List<Map<String, dynamic>>.from(await App.i.rpc('topup_methods') as List));
    if (!mounted) return;
    await showPayMethods(
      context,
      title: _plan == 0 ? 'Adda Plus · 1 month' : 'Adda Plus · 3 months',
      price: _plan == 0 ? '৳599  ·  \$4.99' : '৳1,559  ·  \$12.99',
      methods: methods,
      onAgent: (m) => attempt(context, () async {
        final o = Map<String, dynamic>.from(await App.i.rpc('create_plus_order', {'p_plan': plan, 'p_method': m}) as Map);
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => TopupOrderScreen(order: o)));
        await App.i.reloadMe();
        if (mounted) setState(() {});
      }),
    );
  }

  Future<void> _claimBonus() => attempt(context, () async {
        await App.i.rpc('plus_claim_bonus');
        await App.i.refreshWallet();
      }, ok: '1,000,000 bonus coins are in your wallet');

  static const _groups = [
    ('Chat', [('chat', 'Unlimited messages', 'Free: 20 to each person'), ('audio', 'Audio calls', 'Call anyone from inbox'), ('video', 'Video calls', 'See each other live'), ('trans', 'Auto translate', 'Read messages in your language')]),
    ('Privacy', [('seen', 'Who saw your profile', 'Names and photos of visitors'), ('ghost', 'Hidden visits', 'Look around without showing your name')]),
    ('Your style', [('name', 'Coloured name and badge', 'You shine in every room'), ('fr-heart', 'Frame of the month', 'New every month, yours forever'), ('g-castle', 'Plus gifts', '3 gifts only members can send')]),
    ('Your room', [('voice', 'Voice changer', '6 fun voices for the mic'), ('room', 'Up to 21 seats', 'Free rooms have 13'), ('lock', 'Private room', 'Lock it with a password'), ('theme', 'Moving themes', 'Aurora, fireflies and ocean')]),
    ('Every month', [('coins', '1,000,000 bonus coins', 'For games and small gifts')]),
  ];

  /// Perks still switched off in the console are not shown, so nobody pays for them.
  static const _switched = {'trans': 'translate', 'ghost': 'hidden_visits', 'voice': 'voice_changer', 'room': 'big_room', 'lock': 'private_plus'};
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await App.i.loadSettings();
    try {
      final r = await db.from('user_prefs').select('hidden_visits').eq('user_id', myId!).maybeSingle();
      _hidden = r?['hidden_visits'] == true;
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _toggleHidden() => attempt(context, () async {
        await App.i.rpc('set_hidden_visits', {'p_on': !_hidden});
        if (mounted) setState(() => _hidden = !_hidden);
      });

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
        bottom: AuthButton(_isPlus ? 'Add more time' : 'Get Adda Plus', onTap: _buy),
        children: [
          Center(child: Image.asset('assets/ui/pl-badge.webp', height: 170)),
          Center(child: Text('Adda Plus', style: cinzel(28, U.ink, 1.3))),
          Center(child: Text('Chat without limits, call anyone and stand out.', textAlign: TextAlign.center, style: jost(13, FontWeight.w400, U.mute))),
          const PageLabel('Choose a plan'),
          Row(children: [_planCard(0, '\$4.99', '1 month · ৳599'), const SizedBox(width: 10), _planCard(1, '\$12.99', '3 months · ৳1,559', 'SAVE 13%')]),
          const SizedBox(height: 6),
          for (final g in _groups.map((g) => (g.$1, [for (final b in g.$2) if (_switched[b.$1] == null || App.i.feature(_switched[b.$1]!)) b])).where((g) => g.$2.isNotEmpty)) ...[
            PageLabel(g.$1),
            Group([
              for (final b in g.$2)
                SettingRow(
                  icon: b.$1,
                  prefix: 'pl',
                  title: b.$2,
                  sub: b.$3,
                  onTap: !_isPlus ? null : b.$1 == 'fr-heart' ? _claimFrame : b.$1 == 'coins' ? _claimBonus : b.$1 == 'ghost' ? _toggleHidden : null,
                  trailing: Text(b.$1 == 'ghost' && _isPlus ? (_hidden ? 'On' : 'Off') : (b.$1 == 'fr-heart' || b.$1 == 'coins') && _isPlus ? 'Get' : 'Plus', style: jost(11, FontWeight.w800, U.gold)),
                )
            ]),
          ],
        ],
      );
}
