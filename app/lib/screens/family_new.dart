// Create a family, as in the approved prototype: preview, badge, name, tag, minimum level, slogan, who can join.
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'wallet_screen.dart';

class FamilyNewScreen extends StatefulWidget {
  const FamilyNewScreen({super.key});
  @override
  State<FamilyNewScreen> createState() => _FamilyNewScreenState();
}

class _FamilyNewScreenState extends State<FamilyNewScreen> {
  static const cost = 10000000;
  static const _emblems = ['shieldfam', 'trophycup', 'starmedal', 'swords', 'crystal', 'heroglobe'];
  static const _levels = [(0, 'Any level'), (5, 'Lv 5+'), (10, 'Lv 10+'), (20, 'Lv 20+')];
  static const _join = [('open', 'Anyone'), ('apply', 'With approval'), ('invite', 'Invite only')];
  final _name = TextEditingController(), _tag = TextEditingController(), _slogan = TextEditingController();
  String _emblem = 'shieldfam', _mode = 'apply';
  int _level = 10;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _tag.dispose();
    _slogan.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim(), tag = _tag.text.trim();
    if (name.length < 3) return toast(context, 'Name your family (at least 3 characters)', bad: true);
    if (tag.length < 2) return toast(context, 'Add a short tag of 2 to 4 letters', bad: true);
    if (App.i.coins.value < cost) {
      toast(context, 'Not enough coins', bad: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      return;
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await App.i.rpc('family_create', {
        'p_name': name,
        'p_tag': tag,
        'p_notice': _slogan.text.trim(),
        'p_emblem': _emblem,
        'p_min_level': _level,
        'p_join_mode': _mode,
      });
      await App.i.refreshWallet();
      await App.i.reloadMe();
    }, ok: '$name is ready');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget _field(TextEditingController c, String hint, int max, {bool caps = false}) => TextField(
        controller: c,
        maxLength: max,
        textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: hint, counterText: '', isDense: true),
      );

  Widget _chip(bool on, String text, VoidCallback tap) => Tap(
        onTap: tap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(gradient: on ? U.gg : null, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x55E8C47C))),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: jost(12, FontWeight.w800, on ? U.dark : U.ink))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tag = _tag.text.trim().toUpperCase();
    return PageShell(
      title: 'Create a family',
      bottom: Tap(
        onTap: _busy ? null : _create,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(18)),
          child: Text(_busy ? 'Creating…' : 'Create family · 10M', style: jost(14, FontWeight.w800, U.dark)),
        ),
      ),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: cssGradient(165, const [Color(0xE62A1747), Color(0xE60F0A1C)]), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x55E8C47C))),
          child: Column(children: [
            Image.asset('assets/ui/em-$_emblem.webp', width: 96, height: 96),
            const SizedBox(height: 6),
            Text(_name.text.trim().isEmpty ? 'Your family name' : _name.text.trim(), textAlign: TextAlign.center, style: cinzel(20, U.ink, 1.2)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(8)),
              child: Text(tag.isEmpty ? 'TAG' : tag, style: jost(11, FontWeight.w800, U.dark)),
            ),
            const SizedBox(height: 6),
            Text(_slogan.text.trim().isEmpty ? 'Your family slogan shows here' : _slogan.text.trim(), textAlign: TextAlign.center, style: jost(11.5, FontWeight.w400, U.mute)),
          ]),
        ),
        const PageLabel('Family badge'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in _emblems)
            Tap(
              onTap: () => setState(() => _emblem = e),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0x14FFFFFF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _emblem == e ? U.gold : const Color(0x1AFFFFFF), width: _emblem == e ? 1.8 : 1),
                ),
                child: Image.asset('assets/ui/em-$e.webp', width: 44, height: 44),
              ),
            ),
        ]),
        const PageLabel('Family name'),
        _field(_name, 'e.g. Royal Squad', 16),
        const PageLabel('Short tag'),
        _field(_tag, 'RSQ', 4, caps: true),
        const PageLabel('Minimum level'),
        Row(children: [
          for (final l in _levels) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _chip(_level == l.$1, l.$2, () => setState(() => _level = l.$1)))),
        ]),
        const PageLabel('Slogan'),
        _field(_slogan, 'Together we rise', 40),
        const PageLabel('Who can join'),
        Row(children: [
          for (final j in _join) Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: _chip(_mode == j.$1, j.$2, () => setState(() => _mode = j.$1)))),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x55E8C47C))),
          child: Row(children: [
            Image.asset('assets/ui/x-coinstack.webp', width: 40, height: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ONE-TIME COST', style: jost(11, FontWeight.w700, U.mute)),
                Text('10,000,000 coins', style: jost(13, FontWeight.w800)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('Your balance', style: jost(11, FontWeight.w400, U.mute)),
              ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, v, __) => Text(grouped(v), style: jost(14, FontWeight.w800))),
            ]),
          ]),
        ),
      ],
    );
  }
}
