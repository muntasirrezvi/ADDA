import '../ui/backdrop.dart';
import '../ui/motion.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/tokens.dart';
import 'free_game.dart';
import 'games.dart';
import 'games_kit.dart';
import 'ranking_jackpot.dart';
import 'wallet_screen.dart';

/// The Games tab: coin games anyone can play on their own, and free games to play with friends.
/// Keeps a background when this tab is drawn without a route of its own.
class AuthlessBg extends StatelessWidget {
  const AuthlessBg({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [const Backdrop(), child]);
}

class GamesTab extends StatefulWidget {
  const GamesTab({super.key, required this.openRooms});
  final VoidCallback openRooms;
  @override
  State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  int? _pool;
  int _left = 0;
  Map<String, dynamic> _lobby = const {};
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _jackpot();
    _live();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _left > 0) setState(() => _left--);
    });
  }

  Future<void> _jackpot() async {
    try {
      final r = await App.i.rpc('game_jackpot', {'p_yesterday': false});
      if (mounted && r is Map) {
        setState(() {
          _pool = (r['pool'] as num?)?.toInt();
          _left = (r['ends_in'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _live() async {
    try {
      final r = await App.i.rpc('game_lobby');
      if (mounted && r is Map) setState(() => _lobby = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _play(String key) async {
    final g = luckyGames.where((g) => g.key == key).firstOrNull;
    if (g == null) return;
    final minBet = await gamesGate(context);
    if (minBet == null || !mounted) return;
    Sfx.play('pop');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => g.open(minBet, null)));
    if (mounted) {
      unawaited(_jackpot());
      unawaited(_live());
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, coins, __) => GamesLobby(
          coins: coins,
          pool: _pool,
          left: _left,
          lobby: _lobby,
          onPlay: _play,
          onFriends: widget.openRooms,
          onComputer: (key) => Navigator.push(context, MaterialPageRoute(builder: (_) => FreeGame(game: key))),
          onWallet: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
          onJackpot: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RankingJackpotScreen())),
        ),
      );
}

typedef _Tile = ({String key, String art, String name, String sub, Color color, String? tag});

const _coinTiles = <_Tile>[
  (key: 'crash', art: 'g-t-rocket', name: 'Rocket', sub: 'Cash out any time', color: Color(0xFF5A0F2E), tag: 'HOT'),
  (key: 'greedy', art: 'g-gcloche', name: 'Greedy Royale', sub: 'Up to ×45', color: Color(0xFF0E5C4C), tag: null),
  (key: 'chicken', art: 'g-ck-idle', name: 'Chicken Road', sub: 'Cash out any time', color: Color(0xFF1D5A2C), tag: 'NEW'),
  (key: 'treasure', art: 'g-schest', name: 'Treasure Slots', sub: 'Up to ×250', color: Color(0xFF6B4A06), tag: 'NEW'),
  (key: 'slots777', art: 'g-l77', name: 'Lucky 77', sub: '5 line slot', color: Color(0xFF4A1D86), tag: null),
  (key: 'fruit', art: 'g-fr-straw', name: 'Fruit Party', sub: 'Up to ×45', color: Color(0xFF7A1D3C), tag: null),
  (key: 'car8', art: 'g-car-red', name: 'Luxury Car', sub: 'Up to ×40', color: Color(0xFF5A4012), tag: null),
  (key: 'mines', art: 'g-t-gems', name: 'Gems', sub: 'Cash out', color: Color(0xFF144A7A), tag: null),
  (key: 'sicbo', art: 'g-t-sicbo', name: 'Sic Bo', sub: 'Big · Small', color: Color(0xFF3D2580), tag: null),
  (key: 'superace', art: 'x-gems', name: 'Super Ace', sub: 'Up to ×5', color: Color(0xFF0E6A3A), tag: null),
  (key: 'supergems', art: 'g-sgems', name: 'Super Gems', sub: 'Up to ×15', color: Color(0xFF8A4A12), tag: null),
];

// free games. All can be played against the computer; with friends works where rooms have the game.
const _freeTiles = <({String key, String art, String name, String friends, String solo, Color color, bool rooms})>[
  (key: 'ludo', art: 'g-gm-c-ludo', name: 'Ludo', friends: '2-4 players', solo: 'You vs 3 computers', color: Color(0xFF1D3D7A), rooms: true),
  (key: 'carrom', art: 'g-gm-c-carrom', name: 'Carrom', friends: '1 vs 1', solo: '2 vs 2 with computers', color: Color(0xFF6B4A06), rooms: true),
  (key: 'c29', art: 'g-gm-c-29', name: 'Card 29', friends: '4 players · 2 teams', solo: '2 vs 2 with computers', color: Color(0xFF2A2A6B), rooms: true),
  (key: 'rang', art: 'g-gm-c-color', name: 'Rang Cards', friends: '4 players', solo: 'You vs 3 computers', color: Color(0xFF7A1D3C), rooms: true),
  (key: 'hazari', art: 'g-gm-c-hazari', name: 'Hazari', friends: '4 players · 1000 points', solo: 'You vs 3 computers', color: Color(0xFF5A3A12), rooms: true),
];

// card tables in rooms can be switched off from the console
bool _inRooms(String key, bool rooms) => rooms && (!const ['c29', 'rang', 'hazari'].contains(key) || App.i.feature('online_cards'));

class GamesLobby extends StatefulWidget {
  const GamesLobby({super.key, required this.coins, required this.pool, required this.left, this.lobby = const {}, required this.onPlay, required this.onFriends, required this.onComputer, required this.onWallet, required this.onJackpot});
  final int coins;
  final int? pool;
  final int left;
  final Map<String, dynamic> lobby;
  final ValueChanged<String> onPlay;
  final ValueChanged<String> onComputer;
  final VoidCallback onFriends, onWallet, onJackpot;
  @override
  State<GamesLobby> createState() => _GamesLobbyState();
}

class _GamesLobbyState extends State<GamesLobby> {
  bool _computer = false;

  Widget _mode(String art, String label, bool computer) => Expanded(
        child: Tap(
          onTap: () => setState(() => _computer = computer),
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              gradient: _computer == computer ? const LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)]) : null,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Image.asset('assets/ui/$art.webp', width: 30, height: 30),
              const SizedBox(width: 6),
              Text(label, style: jost(14, FontWeight.w800)),
            ]),
          ),
        ),
      );

  String get _time {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(widget.left ~/ 3600)}:${two(widget.left % 3600 ~/ 60)}:${two(widget.left % 60)}';
  }

  int _count(String field, String key) => ((widget.lobby[field] as Map?)?[key] as num?)?.toInt() ?? 0;

  /// Most played first: who is playing now, then plays this week.
  List<_Tile> get _sorted {
    final order = [for (var i = 0; i < _coinTiles.length; i++) i];
    int score(int i) => _count('playing', _coinTiles[i].key) * 1000000 + _count('popular', _coinTiles[i].key);
    order.sort((a, b) => score(b) != score(a) ? score(b).compareTo(score(a)) : a.compareTo(b));
    return [for (final i in order) _coinTiles[i]];
  }

  String get _wins {
    final names = {for (final t in _coinTiles) t.key: t.name};
    return [
      for (final w in (widget.lobby['wins'] as List? ?? const []))
        '🏆 ${w['name']} won ${compact((w['coins'] as num).toInt())} in ${names[w['game']] ?? 'a game'}',
    ].join('   ·   ');
  }

  Widget _tile(String art, String name, String sub, Color color, String? tag, VoidCallback? onTap, {int playing = 0}) => Semantics(
        button: true,
        label: name,
        child: Tap(
          onTap: onTap,
          child: Rim(radius: 24, child: Container(
            decoration: BoxDecoration(
              gradient: cssGradient(160, [color, const Color(0xFF120D18)], const [0, .88]),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0x1CFFFFFF)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0, -.45), radius: .75, colors: [Color.lerp(color, Colors.white, .12)!.withValues(alpha: .7), color.withValues(alpha: 0)])),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 11),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Expanded(child: Center(child: Opacity(opacity: onTap == null ? .75 : 1, child: Bob(phase: (art.length % 3) / 3, child: Image.asset('assets/ui/$art.webp', width: 88, height: 88, fit: BoxFit.contain))))),
                    const SizedBox(height: 6),
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(15, FontWeight.w800)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, const Color(0xFFE0D8EC))),
                    if (playing > 0)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(10)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF2FE28A), shape: BoxShape.circle)),
                          const SizedBox(width: 5),
                          Text('$playing playing', style: jost(11, FontWeight.w800)),
                        ]),
                      ),
                  ]),
                ),
              ),
              if (tag != null)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: tag == 'SOON' ? const Color(0x26FFFFFF) : null,
                      gradient: tag == 'SOON' ? null : const LinearGradient(colors: [Color(0xFFFF7A1A), Color(0xFFFFB23A)]),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(tag, style: jost(9, FontWeight.w900, tag == 'SOON' ? Colors.white : const Color(0xFF2A1300))),
                  ),
                ),
            ]),
          )),
        ),
      );

  Widget _grid(List<Widget> tiles) => LayoutBuilder(builder: (_, box) {
        final cols = box.maxWidth > 560 ? 3 : 2;
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, height: 186, child: t)]);
      });

  Widget _heading(String title, String sub) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: cinzel(19, U.ink)), Text(sub, style: jost(12, FontWeight.w400, const Color(0xFFE8E0F4)))]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: AuthlessBg(
          child: SafeArea(
            bottom: false,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 120), children: [
              Row(children: [
                Expanded(child: Text('Games', style: cinzel(28, const Color(0xFFFFE3A0)))),
                Tap(
                  onTap: widget.onWallet,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x22FFFFFF))),
                    child: Row(children: [
                      Image.asset('assets/ui/x-coin.webp', width: 20, height: 20),
                      const SizedBox(width: 6),
                      Text(compact(widget.coins), style: jost(14, FontWeight.w800, U.gold)),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Tap(
                onTap: widget.onJackpot,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                  decoration: BoxDecoration(gradient: cssGradient(135, const [Color(0xFF5A3A08), Color(0xFFB07A1E), Color(0xFF4A2A06)]), borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x55FFE9A8))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('RANKING JACKPOT · VIP', style: jost(11, FontWeight.w800, const Color(0xFFFFF3C4))),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(widget.pool == null ? '—' : grouped(widget.pool!), style: cinzel(32, U.ink))),
                        Text('Top 15 share it · ends in $_time', style: jost(12, FontWeight.w400, const Color(0xFFFFF3C4))),
                      ]),
                    ),
                    Image.asset('assets/ui/x-jcrown.webp', width: 84, height: 84),
                  ]),
                ),
              ),
              if (_wins.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x22FFFFFF))),
                  child: Marquee(Text(_wins, maxLines: 1, softWrap: false, style: jost(12, FontWeight.w400, const Color(0xFFE8E0F4)))),
                ),
              _heading('Coin games', 'Play with coins · most played first'),
              _grid([for (final t in _sorted) _tile(t.art, t.name, t.sub, t.color, t.tag, () => widget.onPlay(t.key), playing: _count('playing', t.key))]),
              _heading('Free games', 'Just for fun · no coins at stake'),
              Container(
                padding: const EdgeInsets.all(4),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x22FFFFFF))),
                child: Row(children: [_mode('g-gm-friends', 'With friends', false), _mode('g-gm-robot', 'vs AI', true)]),
              ),
              _grid([
                for (final t in _freeTiles)
                  if (_computer)
                    _tile(t.art, t.name, t.solo, t.color, null, () => widget.onComputer(t.key))
                  else
                    _tile(t.art, t.name, t.friends, t.color, _inRooms(t.key, t.rooms) ? null : 'SOON', _inRooms(t.key, t.rooms) ? widget.onFriends : null),
              ]),
            ]),
          ),
        ),
      );
}
