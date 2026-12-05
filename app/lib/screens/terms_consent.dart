import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'legal_screen.dart';

/// Bump together with app_settings.terms_version when the rules change.
const termsVersion = 2;

/// The short version of the rules, shown before anyone can join.
class TermsRules extends StatelessWidget {
  const TermsRules({super.key});

  static const _can = [
    'Buy coins and use them anywhere in the app',
    'Send gifts to anyone and receive gifts from anyone',
    'Play games for fun and buy themes, frames and entrances',
  ];
  static const _cannot = [
    'Coins, diamonds and game wins have no cash value and cannot be withdrawn',
    'Buying or selling coins or diamonds for money outside the app leads to a ban',
    'No multiple accounts, cheating, bots or fake gifting',
    'No harassment, hate, nudity or sexual content in rooms, chats or reels',
  ];
  static const _rules = [
    'Only approved hosts can withdraw, and only from gifts paid with purchased coins, after a 14-day hold and within weekly limits',
    'Coin purchases are final once delivered',
    'Adda is for adults 18 and older',
  ];

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _group('You can', Icons.check_circle, C.emerald, _can),
          const SizedBox(height: 10),
          _group('You cannot', Icons.cancel, C.ruby, _cannot),
          const SizedBox(height: 10),
          _group('Good to know', Icons.info_outline, C.gold, _rules),
        ]),
      );

  Widget _group(String title, IconData icon, Color color, List<String> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 4),
        for (final t in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 14, color: color)),
              const SizedBox(width: 6),
              Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5, height: 1.35))),
            ]),
          ),
      ]);
}

/// The two boxes. Both must be ticked to continue.
class ConsentBoxes extends StatelessWidget {
  const ConsentBoxes({super.key, required this.agree, required this.adult, required this.onAgree, required this.onAdult});
  final bool agree;
  final bool adult;
  final ValueChanged<bool> onAgree;
  final ValueChanged<bool> onAdult;

  @override
  Widget build(BuildContext context) => Column(children: [
        CheckboxListTile(
          value: agree,
          onChanged: (v) => onAgree(v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: C.gold,
          title: const Text('I have read and agree to the Terms of Service and Privacy Policy', style: TextStyle(fontSize: 13)),
        ),
        CheckboxListTile(
          value: adult,
          onChanged: (v) => onAdult(v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: C.gold,
          title: const Text('I confirm I am 18 years or older', style: TextStyle(fontSize: 13)),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton(onPressed: () => LegalScreen.open(context, terms: true), child: const Text('Read full Terms', style: TextStyle(color: C.mute, fontSize: 12))),
          const Text('·', style: TextStyle(color: C.mute)),
          TextButton(onPressed: () => LegalScreen.open(context), child: const Text('Privacy Policy', style: TextStyle(color: C.mute, fontSize: 12))),
        ]),
      ]);
}

/// Shown to signed-in people who have not accepted the current terms (older accounts, or after a terms update).
class TermsGateScreen extends StatefulWidget {
  const TermsGateScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<TermsGateScreen> createState() => _TermsGateScreenState();
}

class _TermsGateScreenState extends State<TermsGateScreen> {
  bool _agree = false;
  bool _adult = false;
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await App.i.rpc('accept_terms', {'p_version': termsVersion, 'p_adult': true});
      await App.i.reloadMe();
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Before you continue'), automaticallyImplyLeading: false),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Please read the rules of Adda and confirm your age.', style: TextStyle(color: C.mute)),
          const SizedBox(height: 12),
          const TermsRules(),
          const SizedBox(height: 8),
          ConsentBoxes(agree: _agree, adult: _adult, onAgree: (v) => setState(() => _agree = v), onAdult: (v) => setState(() => _adult = v)),
          const SizedBox(height: 8),
          GoldButton(label: 'Continue', busy: _busy, onTap: _agree && _adult ? _accept : null),
          const SizedBox(height: 8),
          Center(child: TextButton(onPressed: () => App.i.signOut(), child: const Text('Sign out', style: TextStyle(color: C.mute)))),
        ]),
      );
}
