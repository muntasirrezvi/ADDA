import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

/// The prototype's Event page: the Weekend Gala. Every Friday 00:00 to Saturday 22:00 (Dhaka time)
/// the top 3 gifters and the top 3 hosts win the prizes below; the server pays them when it ends.
class GalaScreen extends StatefulWidget {
  const GalaScreen({super.key});
  @override
  State<GalaScreen> createState() => _GalaScreenState();
}

class _GalaScreenState extends State<GalaScreen> with SingleTickerProviderStateMixin {
  static const _boards = ['gifters', 'hosts'];
  static const _prizeArt = {'carriage': 'em-carriage', 'framewing': 'me-framewing', 'starmedal': 'em-starmedal'};
  static const _prizeBg = [
    [Color(0xFF6B4A14), Color(0xFF2A1A08)],
    [Color(0xFF3A3F4A), Color(0xFF14161A)],
    [Color(0xFF5A2F14), Color(0xFF1F0F07)],
  ];

  int _board = 0;
  Map<String, dynamic>? _d;
  Object? _err;
  int _left = 0;
  Timer? _tick;
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  bool get _live => _d?['live'] == true;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _d == null) return;
      if (_left > 0) {
        setState(() => _left--);
      } else {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _bob.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('gala_state', {'p_board': _boards[_board]});
      if (!mounted || r is! Map) return;
      setState(() {
        _d = Map<String, dynamic>.from(r);
        _err = null;
        _left = ((_live ? _d!['ends_in'] : _d!['starts_in']) as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
  }

  String get _time {
    final s = _left;
    String two(int v) => v.toString().padLeft(2, '0');
    final h = s ~/ 3600;
    // a live gala can run 46 hours: show whole hours, as a clock
    if (_live || h < 24) return '${two(h)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
    return '${h ~/ 24} days ${h % 24} h';
  }

  Widget _hero() => Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: cssGradient(160, const [Color(0xF03A1460), Color(0xF0140D1A)]),
          border: Border.all(color: const Color(0x66E8C47C)),
          boxShadow: const [BoxShadow(color: Color(0x55E8C47C), blurRadius: 44, offset: Offset(0, 26), spreadRadius: -28)],
        ),
        child: Stack(children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0, -.64), radius: .75, colors: [const Color(0xFFE8C47C).withValues(alpha: .33), const Color(0x00E8C47C)])),
            ),
          ),
          Column(children: [
            AnimatedBuilder(
              animation: _bob,
              builder: (_, c) => Transform.translate(offset: Offset(0, math.sin(_bob.value * 2 * math.pi) * 5), child: c),
              child: Image.asset('assets/ui/em-trophycup.webp', width: 120, height: 120, fit: BoxFit.contain),
            ),
            const SizedBox(height: 2),
            Text(_live ? 'LIVE NOW · EVERY WEEKEND' : 'EVERY WEEKEND · FRI–SAT', style: jost(10, FontWeight.w800, U.gold).copyWith(letterSpacing: 1)),
            const SizedBox(height: 6),
            Text('Weekend Gala', textAlign: TextAlign.center, style: cinzel(26, U.ink)),
            const SizedBox(height: 4),
            Text('Send gifts in any room. Top gifters and hosts win big.', textAlign: TextAlign.center, style: jost(12, FontWeight.w400, const Color(0xFFD9CDB5))),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0x88000000), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x22FFFFFF))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/ui/em-hourglass.webp', width: 26, height: 26),
                const SizedBox(width: 8),
                Text(_live ? 'Ends in' : 'Starts in', style: jost(11, FontWeight.w500, U.mute)),
                const SizedBox(width: 8),
                Text(_time, style: (_live || _left < 86400 ? cinzel(18, U.ink) : jost(16, FontWeight.w800, U.ink)).copyWith(letterSpacing: .7)),
              ]),
            ),
          ]),
        ]),
      );

  Widget _prize(Map p, int i) => Container(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: cssGradient(160, _prizeBg[i]),
          border: Border.all(color: const Color(0x26FFFFFF)),
        ),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(8)),
            child: Text(['1ST', '2ND', '3RD'][i], style: cinzel(11, U.ink)),
          ),
          const SizedBox(height: 4),
          Image.asset('assets/ui/${_prizeArt[p['art']] ?? 'em-starmedal'}.webp', width: 52, height: 52, fit: BoxFit.contain),
          const SizedBox(height: 4),
          Text('${p['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w800)),
          Text('+ ${compact((p['coins'] as num? ?? 0).toInt())} coins', maxLines: 1, style: jost(10, FontWeight.w400, const Color(0xD9FFFFFF))),
        ]),
      );

  Widget _row(Map r) {
    final rank = (r['rank'] as num).toInt();
    return Tap(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: '${r['user_id']}'))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          SizedBox(width: 22, child: Text('$rank', textAlign: TextAlign.center, style: jost(rank <= 3 ? 15 : 13, FontWeight.w900, rank <= 3 ? U.gold : U.mute))),
          const SizedBox(width: 10),
          Avatar(profile: {'username': r['username'], 'avatar_url': r['avatar_url'], 'avatar_preset': r['avatar_preset']}, size: 40, decor: false),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${r['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(14, FontWeight.w800)),
              Text('Lv ${r['user_level'] ?? 1}', style: jost(11, FontWeight.w400, U.mute)),
            ]),
          ),
          Image.asset('assets/ui/x-coin.webp', width: 15, height: 15),
          const SizedBox(width: 4),
          Text(compact((r['score'] as num).toInt()), style: jost(13, FontWeight.w800, U.gold)),
        ]),
      ),
    );
  }

  Widget _mine() {
    final me = Map<String, dynamic>.from(_d?['me'] as Map? ?? const {});
    final rank = me['rank'] as num?;
    final score = (me['score'] as num? ?? 0).toInt();
    final toTop = (me['to_top'] as num? ?? 0).toInt();
    final top = (_d?['top'] as num? ?? 20).toInt();
    final verb = _board == 1 ? 'Get' : 'Send';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xF22A1A08), Color(0xF2140D1A)]),
        border: Border.all(color: const Color(0x66E8C47C)),
      ),
      child: Row(children: [
        SizedBox(width: 34, child: Text(rank == null ? '—' : '#$rank', textAlign: TextAlign.center, style: jost(13, FontWeight.w800, U.gold))),
        const SizedBox(width: 8),
        Avatar(profile: App.i.me.value, size: 36, decor: false),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('You · ${compact(score)}', style: jost(13, FontWeight.w800)),
            Text(toTop <= 0 ? 'You are in the top $top' : '$verb ${compact(toTop)} more to reach top $top', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w400, U.mute)),
          ]),
        ),
        Tap(
          onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(14)),
            child: Text('Send gifts', style: jost(13, FontWeight.w800, U.dark)),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return PageShell(title: 'Event', children: [
        const SizedBox(height: 80),
        Center(child: _err == null ? const CircularProgressIndicator(color: U.gold) : Text(errText(_err!), textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute))),
      ]);
    }
    final prizes = List<Map>.from(d['prizes'] as List? ?? const []);
    final ranks = List<Map>.from(d['ranks'] as List? ?? const []);
    final won = List<Map>.from(d['won'] as List? ?? const []);
    return PageShell(
      title: 'Event',
      bottom: _mine(),
      children: [
        _hero(),
        if (won.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(18)),
              child: Text(
                'You won the last gala: #${won.first['rank']} in ${won.first['board'] == 'hosts' ? 'Top hosts' : 'Top gifters'}. Your prize is in your wallet and backpack.',
                style: jost(13, FontWeight.w700, U.dark),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
          child: Row(children: [
            Expanded(child: Text('Rewards', style: jost(16, FontWeight.w800))),
            Text('Top 3', style: jost(12, FontWeight.w700, U.gold)),
          ]),
        ),
        Row(children: [
          for (var i = 0; i < 3 && i < prizes.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _prize(prizes[i], i)),
          ],
        ]),
        const SizedBox(height: 16),
        AuthSeg(labels: const ['Top gifters', 'Top hosts'], index: _board, gold: true, onChanged: (i) {
          setState(() => _board = i);
          _load();
        }),
        const SizedBox(height: 10),
        if (ranks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Text(_live ? 'No gifts yet. Be the first!' : 'The next gala has not started yet.', textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute)),
          )
        else
          Group([for (final r in ranks) _row(r)]),
      ],
    );
  }
}
