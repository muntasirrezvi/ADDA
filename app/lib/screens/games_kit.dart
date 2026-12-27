import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api.dart';
import '../services/room_sound.dart';
import '../ui/backdrop.dart' show Fx;
import '../theme.dart';
import '../widgets/common.dart';
import 'wallet_screen.dart';

/// Rendered 3D game art bundled with the app (assets/games/*.webp).
String gameArt(String name) => 'assets/games/$name.webp';

Widget art(String name, {double? size, double? width, double? height, BoxFit fit = BoxFit.contain}) => Image.asset(
      gameArt(name),
      width: width ?? size,
      height: height ?? size,
      fit: fit,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );

/// Short sound effects. Each sound keeps a small pool of players so quick repeats overlap.
class Sfx {
  static final Map<String, List<AudioPlayer>> _pool = {};
  static final Map<String, int> _next = {};
  static bool muted = false;

  /// game sound on/off, remembered on this phone
  static Future<void> setMuted(bool v) async {
    muted = v;
    mutedNow.value = v;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('game_muted', v);
    } catch (_) {}
  }

  static final mutedNow = ValueNotifier<bool>(false);

  static Future<void> loadMuted() async {
    try {
      final sp = await SharedPreferences.getInstance();
      muted = sp.getBool('game_muted') ?? false;
      mutedNow.value = muted;
    } catch (_) {}
  }

  /// Loads the tap sounds ahead of time, so the very first tap in a game is not silent while the file loads.
  static Future<void> preload() async {
    if (Fx.still) return;
    for (final name in const ['pop', 'tick', 'dice', 'whoosh', 'coin', 'win', 'boom']) {
      try {
        final list = _pool.putIfAbsent(name, () => []);
        while (list.length < 3) {
          final p = AudioPlayer(handleAudioSessionActivation: false);
          await p.setAsset('assets/sfx/$name.wav');
          list.add(p);
        }
      } catch (_) {}
    }
  }

  /// [always] plays even when game sound is off (gift sounds in rooms)
  static Future<void> play(String name, {double volume = 1, bool always = false}) async {
    // tests have no sound plugin
    if ((muted && !always) || roomSoundOff.value || Fx.still) return;
    try {
      final list = _pool.putIfAbsent(name, () => []);
      if (list.length < 3) {
        final p = AudioPlayer(handleAudioSessionActivation: false); // never take audio focus: a phone/Messenger call keeps going
        await p.setAsset('assets/sfx/$name.wav');
        list.add(p);
      }
      final i = (_next[name] ?? 0) % list.length;
      _next[name] = i + 1;
      final p = list[i];
      await p.setVolume(volume);
      await p.seek(Duration.zero);
      unawaited(p.play());
    } catch (_) {
      // sound is a nice-to-have; never break a game over it
    }
  }
}

const gameChips = [100000, 500000, 1000000, 5000000, 10000000, 50000000, 100000000, 200000000];
const _chipArt = {100000: 'chip_10k', 500000: 'chip_50k', 1000000: 'chip_100k', 5000000: 'chip_500k', 10000000: 'chip_1m', 50000000: 'chip_5m', 100000000: 'chip_10m', 200000000: 'chip_20m'};

Future<Map<String, dynamic>?> playGame(BuildContext context, String game, {int bet = 0, Map<String, dynamic>? pick, int? roomId}) async {
  try {
    return Map<String, dynamic>.from(await App.i.rpc('play_game', {'p_game': game, 'p_bet': bet, 'p_pick': pick ?? {}, 'p_room': roomId}) as Map);
  } catch (e) {
    if (!context.mounted) return null;
    final msg = errText(e);
    toast(context, msg, bad: true);
    if (msg.toLowerCase().contains('insufficient')) Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
    return null;
  }
}

void settleCoins(Map<String, dynamic> r) => App.i.coins.value = (r['coins'] as num).toInt();

/// Real casino chips to pick the bet with.
class ChipBar extends StatelessWidget {
  const ChipBar({super.key, required this.value, required this.onChanged, required this.minBet});
  final int value;
  final int minBet;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 70,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        for (final c in gameChips.where((c) => c >= minBet))
          GestureDetector(
            onTap: () {
              Sfx.play('tick');
              onChanged(c);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              margin: const EdgeInsets.only(right: 6),
              width: 62,
              transform: Matrix4.translationValues(0, value == c ? -6 : 0, 0),
              child: Stack(alignment: Alignment.center, children: [
                if (value == c)
                  Container(width: 56, height: 56, decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: C.gold.withValues(alpha: .8), blurRadius: 16)])),
                art(_chipArt[c]!, size: 60),
                Text(compact(c), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF241A0C))),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Dark felt table with a soft spotlight, used behind every game.
class Felt extends StatelessWidget {
  const Felt({super.key, required this.color, required this.child, this.edge = const Color(0xFF070504)});
  final Color color;
  final Color edge;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(center: const Alignment(0, -.35), radius: 1.15, colors: [Color.lerp(color, Colors.white, .08)!, color, edge], stops: const [0, .55, 1]),
        ),
        child: CustomPaint(painter: _GrainPainter(), child: child),
      );
}

class _GrainPainter extends CustomPainter {
  static final _r = math.Random(3);
  static final _pts = List.generate(900, (_) => Offset(_r.nextDouble(), _r.nextDouble()));
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Colors.white.withValues(alpha: .025);
    for (final o in _pts) {
      canvas.drawCircle(Offset(o.dx * size.width, o.dy * size.height), .8, p);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class GameScaffold extends StatelessWidget {
  const GameScaffold({super.key, required this.title, required this.color, required this.child, this.help});
  final String title;
  final Color color;
  final Widget child;
  final String? help;
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(title),
          actions: [
            if (help != null)
              IconButton(
                icon: const Icon(Icons.help_outline, color: Colors.white70),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(title: Text(title, style: serif(22)), content: Text(help!), actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold))),
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(child: ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => CoinText(compact(c)))),
            ),
          ],
        ),
        body: Felt(color: color, child: SafeArea(child: child)),
      );
}

/// Big gold action button with a press-down 3D feel.
class PressButton extends StatefulWidget {
  const PressButton({super.key, required this.label, required this.onTap, this.busy = false, this.color = C.gold, this.height = 54});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final Color color;
  final double height;
  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final off = widget.onTap == null || widget.busy;
    final base = off ? Colors.grey.shade700 : widget.color;
    final dark = Color.lerp(base, Colors.black, .45)!;
    return GestureDetector(
      onTapDown: off ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: off
          ? null
          : (_) {
              setState(() => _down = false);
              widget.onTap!();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: widget.height,
        margin: EdgeInsets.only(top: _down ? 5 : 0, bottom: _down ? 0 : 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.height / 2),
          gradient: LinearGradient(colors: [Color.lerp(base, Colors.white, .35)!, base, dark], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          boxShadow: [
            BoxShadow(color: dark, offset: Offset(0, _down ? 0 : 5)),
            BoxShadow(color: base.withValues(alpha: off ? 0 : .4), blurRadius: 18, offset: const Offset(0, 8)),
          ],
        ),
        alignment: Alignment.center,
        child: widget.busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: 1, color: Color(0xFF1A1206))),
      ),
    );
  }
}

/// Win/lose pop-up with a burst of 3D coins on a win.
/// "Top 3 Winners": a small podium (2nd · 1st · 3rd) with each winner's photo and name only — no amounts,
/// no IDs. Used in every game's result popup.
class TopWinnersPodium extends StatelessWidget {
  const TopWinnersPodium(this.top, {super.key, this.accent = const Color(0xFFFFC94A)});
  final List<Map> top;
  final Color accent;
  @override
  Widget build(BuildContext context) {
    final list = top.take(3).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    const medal = [Color(0xFFFFD23F), Color(0xFFD9DEE8), Color(0xFFE09A5A)];
    Widget one(int i) {
      final first = i == 0;
      final size = first ? 58.0 : 46.0;
      return Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (first) const Icon(Icons.emoji_events, color: Color(0xFFFFD23F), size: 20) else const SizedBox(height: 12),
          Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: medal[i],
                boxShadow: [BoxShadow(color: medal[i].withValues(alpha: .55), blurRadius: first ? 14 : 8)],
              ),
              child: Avatar(profile: Map<String, dynamic>.from(list[i]), size: size, decor: false),
            ),
            Positioned(
              bottom: -8,
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: medal[i], border: Border.all(color: const Color(0xFF2A0A0C), width: 2)),
                child: Text('${i + 1}', style: const TextStyle(color: Color(0xFF2A0A0C), fontWeight: FontWeight.w900, fontSize: 11, height: 1.1)),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Text('${list[i]['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: TextStyle(color: first ? const Color(0xFFFFE08A) : Colors.white, fontWeight: FontWeight.w800, fontSize: first ? 13 : 12)),
        ]),
      );
    }

    final order = [if (list.length > 1) 1, 0, if (list.length > 2) 2];
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: .5)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Top 3 Winners', style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [for (final i in order) one(i)]),
      ]),
    );
  }
}

/// The game's top 3 winners (today), loaded for a result popup.
class _TopWinnersLoader extends StatelessWidget {
  const _TopWinnersLoader(this.game);
  final String game;
  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
        future: App.i.rpc('game_top_winners', {'p_game': game}).catchError((_) => const []),
        builder: (_, snap) {
          final top = (snap.data is List ? snap.data as List : const []).whereType<Map>().toList();
          if (top.isEmpty) return const SizedBox.shrink();
          return Padding(padding: const EdgeInsets.only(top: 10), child: TopWinnersPodium(top, accent: C.gold));
        },
      );
}

Future<void> resultPopup(BuildContext context, {required bool win, required int amount, String? note, String? image, String? game}) async {
  Sfx.play(win ? 'win' : 'lose');
  if (win) Future.delayed(const Duration(milliseconds: 250), () => Sfx.play('coin'));
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'result',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 520),
    pageBuilder: (_, __, ___) => const SizedBox(),
    transitionBuilder: (ctx, a, _, __) {
      final t = Curves.elasticOut.transform(a.value);
      return Stack(alignment: Alignment.center, children: [
        if (win) Positioned.fill(child: IgnorePointer(child: CoinShower(progress: a.value))),
        Transform.scale(
          scale: .4 + .6 * t,
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: Container(
                width: 280,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: win ? const [Color(0xFF4A3412), Color(0xFF15100A)] : const [Color(0xFF2A2026), Color(0xFF120D10)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: win ? C.gold : Colors.white24, width: 2),
                  boxShadow: win ? [BoxShadow(color: C.gold.withValues(alpha: .5), blurRadius: 34)] : null,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (image != null) art(image, size: 96) else art(win ? 'coins_pile' : 'coin', size: 96),
                  const SizedBox(height: 6),
                  Text(win ? 'You won!' : 'So close!', style: serif(26, color: win ? C.gold : Colors.white)),
                  const SizedBox(height: 6),
                  if (win) CountUp(amount, size: 24) else const Text('Luck changes fast — try again', style: TextStyle(color: C.mute)),
                  if (note != null) ...[const SizedBox(height: 6), Text(note, textAlign: TextAlign.center, style: const TextStyle(color: C.mute, fontSize: 12))],
                  if (game != null) _TopWinnersLoader(game),
                ]),
              ),
            ),
          ),
        ),
      ]);
    },
  );
}

/// Number that counts up to [value].
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.size = 20, this.prefix = '+'});
  final int value;
  final double size;
  final String prefix;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => CoinText('$prefix${grouped(v.round())}', size: size),
      );
}

/// Rendered gold coins raining down with spin (scaleX flip gives the 3D turn).
class CoinShower extends StatelessWidget {
  const CoinShower({super.key, required this.progress, this.count = 26});
  final double progress;
  final int count;
  static final _r = math.Random(11);
  static final _seeds = List.generate(40, (_) => [_r.nextDouble(), _r.nextDouble(), _r.nextDouble(), _r.nextDouble()]);
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      return Stack(children: [
        for (var i = 0; i < count; i++)
          () {
            final s = _seeds[i];
            final t = ((progress * 1.4) - s[1] * .4).clamp(0.0, 1.0);
            final x = s[0] * box.maxWidth;
            final y = -60 + t * (box.maxHeight * (.55 + s[2] * .5));
            final size = 26 + s[3] * 26;
            return Positioned(
              left: x,
              top: y,
              child: Opacity(
                opacity: (1 - (t - .8).clamp(0.0, 1.0) * 5).clamp(0.0, 1.0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .002)
                    ..rotateY(t * 14 + s[3] * 6)
                    ..rotateZ(s[2]),
                  child: art('coin', size: size),
                ),
              ),
            );
          }(),
      ]);
    });
  }
}

/// Gentle idle float so rendered objects never look like flat stickers.
class Floaty extends StatefulWidget {
  const Floaty({super.key, required this.child, this.amp = 4, this.period = 2200, this.phase = 0, this.tilt = .04});
  final Widget child;
  final double amp;
  final int period;
  final double phase;
  final double tilt;
  @override
  State<Floaty> createState() => _FloatyState();
}

class _FloatyState extends State<Floaty> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.period))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final a = (_c.value + widget.phase) * 2 * math.pi;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0015)
              ..translate(0.0, math.sin(a) * widget.amp)
              ..rotateY(math.sin(a) * widget.tilt * 3)
              ..rotateX(math.cos(a) * widget.tilt),
            child: child,
          );
        },
      );
}

/// Soft elliptical contact shadow under a floating object.
class GroundShadow extends StatelessWidget {
  const GroundShadow({super.key, required this.width, this.opacity = .45});
  final double width;
  final double opacity;
  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width * .22,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.all(Radius.elliptical(width, width * .22)),
          gradient: RadialGradient(colors: [Colors.black.withValues(alpha: opacity), Colors.transparent]),
        ),
      );
}


/// Games that place the sound / top-winners bar themselves in an empty spot (so it never covers a slot).
const hudPlacedByGame = {'greedy', 'carwheel', 'luxcar', 'fruit', 'fruit777', 'slots777', 'crash', 'mines', 'sicbo', 'superace', 'supergems'};

/// Sound switch and today's top 3 winners, floating at the top of every game
/// (games in [hudPlacedByGame] put a [GameHudBar] where they have room instead).
class GameHud extends StatelessWidget {
  const GameHud({super.key, required this.game, required this.child});
  final String game;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (hudPlacedByGame.contains(game)) return child;
    final top = MediaQuery.of(context).padding.top;
    return Stack(fit: StackFit.expand, children: [
      child,
      Positioned(top: top + 50, left: 0, right: 0, child: Center(child: GameHudBar(game: game))),
    ]);
  }
}

/// The bar itself: sound on/off, top-30 list, and today's top winners taking turns.
class GameHudBar extends StatefulWidget {
  const GameHudBar({super.key, required this.game, this.maxText});
  final String game;
  final double? maxText;
  @override
  State<GameHudBar> createState() => _GameHudBarState();
}

class _GameHudBarState extends State<GameHudBar> {
  List<Map<String, dynamic>> _top = [];
  Timer? _t;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    Sfx.loadMuted();
    _load();
    _t = Timer.periodic(const Duration(seconds: 3), (n) {
      if (!mounted) return;
      if (n.tick % 5 == 0) _load(); // fresh winners every 15s
      if (_top.length > 1) setState(() => _i = (_i + 1) % _top.length);
    });
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('game_top_winners', {'p_game': widget.game});
      if (mounted && r is List) setState(() => _top = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _showAll() => showGameTop30(context, widget.game);

  @override
  Widget build(BuildContext context) {
    final w = _top.isEmpty ? null : _top[_i.clamp(0, _top.length - 1)];
    return Material(
      type: MaterialType.transparency,
      child: Container(
        height: 26,
        padding: const EdgeInsets.only(left: 2, right: 8),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x55FFD36B))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder<bool>(
            valueListenable: Sfx.mutedNow,
            builder: (_, m, __) => InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Sfx.setMuted(!m),
              child: Padding(padding: const EdgeInsets.all(4), child: Icon(m ? Icons.volume_off : Icons.volume_up, size: 16, color: m ? Colors.white54 : C.gold)),
            ),
          ),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: _showAll,
            child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.emoji_events, size: 16, color: C.gold)),
          ),
          if (w != null) ...[
            Container(width: 1, height: 14, color: Colors.white24, margin: const EdgeInsets.only(right: 6)),
            GestureDetector(
              onTap: _showAll,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (c, a) => SlideTransition(position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: c)),
                child: ConstrainedBox(
                  key: ValueKey(_i),
                  constraints: BoxConstraints(maxWidth: widget.maxText ?? MediaQuery.of(context).size.width * .6),
                  child: Text(
                    '${const ['🥇', '🥈', '🥉'][_i.clamp(0, 2)]} ${w['username']} won ${compact((w['win'] as num?) ?? 0)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}


/// Top 30 winners of one game, today or this week. Everyone's wins count, in a room or in the Games tab.
Future<void> showGameTop30(BuildContext context, String game) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141019),
      builder: (_) => _Top30(game: game),
    );

class _Top30 extends StatefulWidget {
  const _Top30({required this.game});
  final String game;
  @override
  State<_Top30> createState() => _Top30State();
}

class _Top30State extends State<_Top30> {
  String _period = 'today';
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _d = null);
    try {
      final r = await App.i.rpc('game_top30', {'p_game': widget.game, 'p_period': _period});
      if (mounted) setState(() => _d = Map<String, dynamic>.from(r as Map));
    } catch (_) {
      if (mounted) setState(() => _d = const {'top': []});
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = List<Map<String, dynamic>>.from(((_d?['top'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
    final me = _d?['me'] as Map?;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .72,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 10),
          const Text('Top 30 winners 🏆', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'today', label: Text('Today')), ButtonSegment(value: 'week', label: Text('This week'))],
            selected: {_period},
            showSelectedIcon: false,
            onSelectionChanged: (v) {
              _period = v.first;
              _load();
            },
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _d == null
                ? const Center(child: CircularProgressIndicator())
                : rows.isEmpty
                    ? const Center(child: Text('No winners yet — be the first!', style: TextStyle(color: C.mute)))
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          final rank = (r['rank'] as num).toInt();
                          final mine = r['user_id'] == myId;
                          return Container(
                            color: mine ? C.gold.withValues(alpha: .12) : null,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            child: Row(children: [
                              SizedBox(
                                width: 34,
                                child: rank <= 3
                                    ? Text(const ['🥇', '🥈', '🥉'][rank - 1], style: const TextStyle(fontSize: 22))
                                    : Text('$rank', style: const TextStyle(fontWeight: FontWeight.w900, color: C.mute)),
                              ),
                              Avatar(profile: r, size: 36, decor: false),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${r['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                                  Text('${r['wins']} wins · best ${compact((r['best'] as num?) ?? 0)}', style: const TextStyle(fontSize: 11, color: C.mute)),
                                ]),
                              ),
                              CoinText(compact((r['won'] as num?) ?? 0)),
                            ]),
                          );
                        },
                      ),
          ),
          if (_d != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.black26,
              child: Text(
                me == null ? 'You have no wins here ${_period == 'today' ? 'today' : 'this week'} yet' : 'You: #${me['rank']} · won ${compact((me['won'] as num?) ?? 0)}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, color: C.gold),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A game's icon like on a real games lobby: a small glossy rounded square with the 3D art,
/// the name under it, and a LIVE tag for live games.
class GameIcon extends StatelessWidget {
  const GameIcon({super.key, required this.title, required this.image, required this.color, required this.onTap, this.sub, this.size = 66});
  final String title, image;
  final String? sub;
  final Color color;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) {
    final live = (sub ?? '').toLowerCase().startsWith('live');
    return GestureDetector(
      onTap: () {
        Sfx.play('pop');
        onTap();
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: size,
          height: size,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size * .26),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0xFFFFE9A8), const Color(0xFFC98A1E)]),
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: .5), blurRadius: 10, offset: const Offset(0, 4)),
                  const BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 2)),
                ],
              ),
              padding: const EdgeInsets.all(2),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(size * .24),
                  gradient: RadialGradient(center: const Alignment(0, -.35), radius: 1.0, colors: [Color.lerp(color, Colors.white, .3)!, color, Color.lerp(color, Colors.black, .6)!]),
                ),
                child: Stack(fit: StackFit.expand, children: [
                  Padding(padding: EdgeInsets.all(size * .1), child: art(image, fit: BoxFit.contain)),
                  // glass highlight
                  Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      height: size * .42,
                      margin: EdgeInsets.symmetric(horizontal: size * .06, vertical: size * .03),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(size * .22), bottom: Radius.circular(size * .5)),
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .32), Colors.white.withValues(alpha: 0)]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            if (live)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white, width: 1)),
                  child: const Text('LIVE', style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: size + 14,
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: Colors.white)),
        ),
      ]),
    );
  }
}
