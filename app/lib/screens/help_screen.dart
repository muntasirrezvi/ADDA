import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import 'report_screen.dart';
import 'support_screen.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';

const _topics = [
  ('x-wallet', 'Coins & top-up', 'coin'),
  ('x-shieldfam', 'Account & ban', 'ban'),
  ('x-giftbox', 'Gifts & income', 'earn'),
  ('dice', 'Games', 'game'),
  ('x-mic', 'Rooms', 'room'),
  ('x-warn', 'Report a user', 'report'),
];

const _faqs = [
  ('What is Adda Plus?', 'A paid plan with unlimited inbox messages, inbox audio and video calls and extra perks. The Adda Plus page shows the price and the full list.'),
  ('How many free messages can I send?', 'When the free limit is on, you can send 20 messages to each person in the inbox. Adda Plus has no limit.'),
  ('How do I buy coins?', 'Open Wallet. You can buy from an Official Agent, or pay with bKash, bank or card. 1,000,000 coins cost \$0.99.'),
  ('Can I withdraw coins?', 'No. Coins stay in the app and cannot be turned into money.'),
  ('How does Invite and earn work?', 'Friends who sign up with your code earn you a share of the coins they buy. The Invite page shows the rate and what you have earned. The Adda team pays it by hand.'),
  ('Are the games for real money?', 'No. Coin games are just for fun. Coins never turn back into money.'),
  ('How do I report a user or a room?', 'Open the profile or the room, open the menu and choose Report. A moderator checks every report.'),
  ('I was banned or muted. What now?', 'Send an appeal: on the suspended screen, or with the appeal button here while you are muted. The Adda team reviews every appeal.'),
];

/// Help and support: topics, common questions and a way to reach the team.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});
  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final support = '${App.i.settings['support_contact'] ?? 'support@adda.app'}';
    final q = _q.text.trim().toLowerCase();
    final found = [for (final f in _faqs) if (q.isEmpty || '${f.$1} ${f.$2}'.toLowerCase().contains(q)) f];
    return PageShell(
      title: 'Help & support',
      bottom: Tap(
        onTap: () => launchUrl(Uri.parse(support.contains('@') ? 'mailto:$support' : support), mode: LaunchMode.externalApplication),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), gradient: U.gbtn, boxShadow: U.gbtnShadow),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/ui/x-headset.webp', width: 24, height: 24),
            const SizedBox(width: 8),
            Text('Contact support', style: jost(14, FontWeight.w800, U.dark)),
          ]),
        ),
      ),
      children: [
        PCard(
          child: Row(children: [
            Image.asset('assets/ui/x-headset.webp', width: 56, height: 56),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('How can we help?', style: jost(18, FontWeight.w800)),
                Text(support, style: jost(12, FontWeight.w400, U.mute)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        TextField(controller: _q, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Search help articles', prefixIcon: Icon(Icons.search))),
        const PageLabel('Topics'),
        for (var row = 0; row < 2; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (var i = row * 3; i < row * 3 + 3; i++) ...[
                if (i % 3 != 0) const SizedBox(width: 8),
                Expanded(
                  child: PCard(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    onTap: () => setState(() => _q.text = _topics[i].$3),
                    child: Column(children: [
                      Image.asset('assets/ui/${_topics[i].$1}.webp', width: 44, height: 44),
                      const SizedBox(height: 6),
                      Text(_topics[i].$2, maxLines: 2, textAlign: TextAlign.center, style: jost(11, FontWeight.w700, U.ink, 1.25)),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        if (App.i.feature('support_tickets'))
          PCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen())),
            child: Row(children: [
              Image.asset('assets/ui/x-headset.webp', width: 32, height: 32),
              const SizedBox(width: 10),
              Expanded(child: Text('Write to us and read replies', style: jost(14, FontWeight.w800))),
              const Icon(Icons.chevron_right, color: U.gold),
            ]),
          ),
        const PageLabel('Common questions'),
        if (found.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text('No article found. Contact support below.', textAlign: TextAlign.center, style: jost(13, FontWeight.w400, U.mute))),
        if (DateTime.tryParse('${App.i.me.value?['muted_until'] ?? ''}')?.isAfter(DateTime.now()) == true)
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportScreen(appeal: true))), child: Text('You are muted. Send an appeal', style: jost(13, FontWeight.w700, U.ink, 1.25))),
        for (final f in found)
          Container(
            key: ValueKey(f.$1),
            margin: const EdgeInsets.only(bottom: 8),
            clipBehavior: Clip.antiAlias,
            decoration: glass(16),
            child: Material(
              color: Colors.transparent,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: U.gold,
                collapsedIconColor: U.gold,
                title: Text(f.$1, style: jost(13, FontWeight.w700)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(f.$2, style: jost(12.5, FontWeight.w400, const Color(0xFFE9DFCC), 1.55))],
              ),
            ),
          ),
      ],
    );
  }
}
