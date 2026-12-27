import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import 'casino_fx.dart' show CoinBurst;
import 'games_kit.dart';

/// Chip values for the live games (no maximum: the big chips go up to 100M).
const casinoChips = [10000, 50000, 100000, 500000, 1000000, 5000000, 10000000, 50000000, 100000000, 500000000, 1000000000];

Color chipColor(int v) {
  if (v >= 100000000) return const Color(0xFF111111);
  if (v >= 50000000) return const Color(0xFF0E7C86);
  if (v >= 10000000) return const Color(0xFFB8860B);
  if (v >= 5000000) return const Color(0xFF6A1B9A);
  if (v >= 1000000) return const Color(0xFF1565C0);
  if (v >= 500000) return const Color(0xFFE65100);
  if (v >= 100000) return const Color(0xFF8E24AA);
  if (v >= 50000) return const Color(0xFFC62828);
  if (v >= 10000) return const Color(0xFFEF6C00);
  if (v >= 5000) return const Color(0xFF1E88E5);
  return const Color(0xFF2E9D3A);
}

/// A casino chip drawn in code, so any value has one.
class PokerChip extends StatelessWidget {
  const PokerChip({super.key, required this.value, this.size = 56, this.selected = false});
  final int value;
  final double size;
  final bool selected;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: size,
        height: size,
        transform: Matrix4.translationValues(0, selected ? -6 : 0, 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            if (selected) const BoxShadow(color: Color(0xCCFFE07A), blurRadius: 14, spreadRadius: 2),
            const BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 3)),
          ],
        ),
        child: CustomPaint(painter: _ChipPainter(chipColor(value)), child: Center(
          child: Padding(
            padding: EdgeInsets.all(size * .2),
            child: FittedBox(child: Text(compact(value), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, shadows: [Shadow(color: Colors.black54, blurRadius: 3)]))),
          ),
        )),
      );
}

class _ChipPainter extends CustomPainter {
  _ChipPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(c, r, Paint()..shader = RadialGradient(colors: [Color.lerp(color, Colors.white, .25)!, color, Color.lerp(color, Colors.black, .35)!], stops: const [0, .7, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    final edge = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = r * .2;
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * .88), a, math.pi / 9, false, edge);
    }
    canvas.drawCircle(c, r * .66, Paint()..color = Colors.white.withValues(alpha: .9)..style = PaintingStyle.stroke..strokeWidth = r * .05);
    canvas.drawCircle(c, r * .62, Paint()..color = Color.lerp(color, Colors.black, .15)!);
  }

  @override
  bool shouldRepaint(_ChipPainter o) => o.color != color;
}

/// Rounded gold-trimmed panel used by the casino games.
class GoldPanel extends StatelessWidget {
  const GoldPanel({super.key, required this.child, this.color = const Color(0xFF5A2A3A), this.padding = const EdgeInsets.all(10)});
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, .08)!, color]),
          border: Border.all(color: const Color(0xFFE9B949), width: 2),
          boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: child,
      );
}

/// Five treasure chests that open as you bet more today. Tap a glowing chest to collect it.
/// Game reward chests. They open by themselves: once today's bets reach a chest's target the coins are added
/// on the server and the chest pops open here.
class ChestBar extends StatefulWidget {
  const ChestBar({super.key, required this.state, required this.onClaim, this.brown = false});
  final Map<String, dynamic>? state;
  /// Greedy's brown wooden panel instead of the gold-trimmed one
  final bool brown;
  final void Function(int level) onClaim;
  @override
  State<ChestBar> createState() => _ChestBarState();
}

class _ChestBarState extends State<ChestBar> {
  Set<int>? _seen;

  Set<int> _opened(Map<String, dynamic>? s) => {for (final o in (s?['opened'] as List? ?? const [])) (o as num).toInt()};

  @override
  void didUpdateWidget(ChestBar old) {
    super.didUpdateWidget(old);
    final now = _opened(widget.state);
    if (widget.state != null && _seen != null) {
      final fresh = now.difference(_seen!);
      final rewards = [for (final r in (widget.state?['rewards'] as List? ?? const [])) (r as num).toInt()];
      for (final lv in fresh) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showChestPop(context, lv, lv - 1 < rewards.length ? rewards[lv - 1] : 0);
        });
      }
    }
    if (widget.state != null) _seen = now;
  }

  @override
  void initState() {
    super.initState();
    if (widget.state != null) _seen = _opened(widget.state);
  }

  @override
  Widget build(BuildContext context) {
    final onClaim = widget.onClaim;
    final s = widget.state;
    final bet = (s?['bet'] as num? ?? 0).toInt();
    final levels = [for (final l in (s?['levels'] as List? ?? const [10000000, 100000000, 500000000, 1000000000, 5000000000])) (l as num).toInt()];
    final rewards = [for (final r in (s?['rewards'] as List? ?? const [])) (r as num).toInt()];
    final opened = {for (final o in (s?['opened'] as List? ?? const [])) (o as num).toInt()};
    // progress across equal steps, so the small chests are easy to see
    var progress = 0.0;
    for (var i = 0; i < levels.length; i++) {
      final lo = i == 0 ? 0 : levels[i - 1];
      if (bet >= levels[i]) {
        progress = (i + 1) / levels.length;
      } else {
        progress += ((bet - lo) / (levels[i] - lo)).clamp(0.0, 1.0) / levels.length;
        break;
      }
    }
    final brown = widget.brown;
    Widget panel(Widget child) => brown
        ? Container(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB67A2C), Color(0xFF6F4313)]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: child,
          )
        : GoldPanel(padding: const EdgeInsets.fromLTRB(8, 8, 8, 6), child: child);
    return panel(
      SizedBox(
        height: 92,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          return Stack(children: [
            Positioned(
              left: w * .06,
              right: w * .06,
              top: 34,
              child: Container(
                height: 10,
                decoration: BoxDecoration(color: brown ? const Color(0xFF3D2307) : Colors.black38, borderRadius: BorderRadius.circular(brown ? 9 : 6)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(brown ? 9 : 6), gradient: LinearGradient(colors: brown ? const [Color(0xFFFFD84A), Color(0xFFFF8A1A)] : const [Color(0xFFFFE07A), Color(0xFFE9A92A)]))),
                ),
              ),
            ),
            for (var i = 0; i < levels.length; i++)
              Positioned(
                left: w * (.1 + i * .2) - 30,
                top: 0,
                width: 60,
                child: GestureDetector(
                  onTap: () {
                    if (opened.contains(i + 1)) {
                      toast(context, 'Already collected today');
                    } else if (bet >= levels[i]) {
                      onClaim(i + 1);
                    } else {
                      toast(context, 'Play ${compact(levels[i] - bet)} more today — it opens by itself${i < rewards.length ? ' (+${compact(rewards[i])} coins)' : ''}');
                    }
                  },
                  child: Column(children: [
                    _ChestIcon(level: i + 1, ready: bet >= levels[i] && !opened.contains(i + 1), opened: opened.contains(i + 1)),
                    const SizedBox(height: 4),
                    Text(compact(levels[i]), style: TextStyle(color: Colors.white, fontWeight: brown ? FontWeight.w900 : FontWeight.w800, fontSize: 13)),
                  ]),
                ),
              ),
          ]);
        }),
      ),
    );
  }
}

class _ChestIcon extends StatefulWidget {
  const _ChestIcon({required this.level, required this.ready, required this.opened});
  final int level;
  final bool ready;
  final bool opened;
  @override
  State<_ChestIcon> createState() => _ChestIconState();
}

class _ChestIconState extends State<_ChestIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget img = art('chest_${widget.level}', size: 52);
    if (widget.opened) img = Opacity(opacity: .45, child: img);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.scale(
        scale: widget.ready ? 1 + .08 * _c.value : 1,
        child: Container(
          decoration: widget.ready ? BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: const Color(0xFFFFE07A).withValues(alpha: .5 + .4 * _c.value), blurRadius: 18)]) : null,
          child: child,
        ),
      ),
      child: Stack(alignment: Alignment.center, children: [
        img,
        if (widget.opened) const Icon(Icons.check_circle, color: Color(0xFF6BE675), size: 22),
      ]),
    );
  }
}

/// A chest popping open in the middle of the screen with coins flying out.
void showChestPop(BuildContext context, int level, int reward) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  Sfx.play('win');
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 2600),
        onEnd: () {
          e.remove();
          App.i.refreshWallet();
        },
        builder: (_, t, __) {
          final inT = Curves.elasticOut.transform((t / .35).clamp(0, 1));
          final out = t > .8 ? (1 - (t - .8) / .2) : 1.0;
          return Opacity(
            opacity: out.clamp(0, 1),
            child: Container(
              color: Colors.black.withValues(alpha: .45 * out),
              child: Stack(alignment: Alignment.center, children: [
                const Positioned.fill(child: CoinBurst(count: 30, origin: Alignment(0, -.05), big: true)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Transform.scale(scale: .3 + .7 * inT, child: Transform.rotate(angle: math.sin(t * 40) * .08 * (1 - t), child: art('chest_$level', size: 150))),
                  const SizedBox(height: 6),
                  Material(
                    color: Colors.transparent,
                    child: Column(children: [
                      const Text('REWARD BOX OPENED', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: Color(0xFFFFE9A8), fontSize: 16, shadows: [Shadow(color: Colors.black, blurRadius: 6)])),
                      const SizedBox(height: 4),
                      CoinText('+${grouped(reward)}', size: 30),
                      const Text('Collected automatically', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    ),
  );
  overlay.insert(e);
}

/// Collect a chest and show the reward.
Future<Map<String, dynamic>?> claimChest(BuildContext context, String game, int level) async {
  try {
    final r = Map<String, dynamic>.from(await App.i.rpc('game_chest_claim', {'p_game': game, 'p_level': level}) as Map);
    App.i.coins.value = (r['coins'] as num).toInt();
    Sfx.play('coin');
    if (context.mounted) toast(context, 'Chest opened: +${compact(r['reward'] as num)} coins');
    return Map<String, dynamic>.from(r['chests'] as Map);
  } catch (e) {
    if (context.mounted) toast(context, errText(e), bad: true);
    return null;
  }
}

/// Coin balance that counts up or down to the new value, so a win is seen being added.
class LiveCoins extends StatelessWidget {
  const LiveCoins({super.key, this.size = 16, this.short = false});
  final double size;
  /// big balances as "1.08Q"-style short text so a long number never pushes the title off the bar
  final bool short;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, c, __) => TweenAnimationBuilder<double>(
          tween: Tween(end: c.toDouble()),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CoinText(short && v >= 1e7 ? compact(v.round()) : grouped(v.round()), size: size),
        ),
      );
}

/// Adds the server's new balance after the win has been shown on screen.
void coinsAfterReveal(int coins, {int delayMs = 700}) {
  Future.delayed(Duration(milliseconds: delayMs), () => App.i.coins.value = coins);
}

/// "Undo" button for the betting games: a tap takes back your newest bet (then the one before it…),
/// holding it takes back everything.
class UndoBetChip extends StatelessWidget {
  const UndoBetChip({super.key, required this.onUndo, required this.onAll});
  final VoidCallback onUndo, onAll;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onUndo,
        onLongPress: onAll,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFE85A4A), Color(0xFF9A1420)]),
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: const Color(0xFFFFD36B), width: 1.5),
          ),
          child: const Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.undo, size: 18, color: Colors.white),
              SizedBox(width: 4),
              Text('Undo', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
            ]),
            Text('hold: all', style: TextStyle(fontSize: 8.5, color: Colors.white70)),
          ]),
        ),
      );
}

/// How many coins you have on the table this round; counts up and down live as you bet or undo.
class RoundBetPill extends StatelessWidget {
  const RoundBetPill({super.key, required this.total});
  final int total;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black38,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: total > 0 ? const Color(0x99FFD36B) : Colors.white12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('THIS ROUND  ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12)),
          art('coin', size: 15),
          const SizedBox(width: 3),
          TweenAnimationBuilder<double>(
            tween: Tween(end: total.toDouble()),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOut,
            builder: (_, v, __) => Text(grouped(v.round()), style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w900, fontSize: 15)),
          ),
        ]),
      );
}
