import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/common.dart';
import '../widgets/gift_fx.dart';
import 'games_kit.dart' show Sfx;

/// After a gift is sent, a Combo button lets you send the same gift again with one tap.
/// Each tap sends it again; the count grows (x1, x2, x3 …) and the button stays for a few seconds after the last tap.
class GiftCombo {
  GiftCombo(this.roomId);
  final int roomId;
  final state = ValueNotifier<ComboRun?>(null);
  Timer? _end;
  Future<void> _queue = Future.value();
  static const window = Duration(milliseconds: 4500);

  void begin(Map<String, dynamic> gift, List<String> to, int qty) {
    final cur = state.value;
    if (cur != null && cur.gift['id'] == gift['id'] && cur.to.join() == to.join() && cur.qty == qty) {
      state.value = cur.copy(count: cur.count + 1);
    } else {
      state.value = ComboRun(gift: gift, to: to, qty: qty, count: 1, started: DateTime.now());
    }
    _arm();
  }

  void _arm() {
    _end?.cancel();
    state.value = state.value?.copy(last: DateTime.now());
    _end = Timer(window, () => state.value = null);
  }

  /// one tap on the Combo button
  void tap(BuildContext context) {
    final c = state.value;
    if (c == null) return;
    final cost = (c.gift['price'] as num).toInt() * c.qty * c.to.length;
    if (App.i.coins.value < cost) {
      toast(context, 'Not enough coins', bad: true);
      state.value = null;
      return;
    }
    App.i.coins.value -= cost; // shown at once; the server answer sets the real balance
    state.value = c.copy(count: c.count + 1);
    _arm();
    Sfx.play('pop', volume: .5);
    _queue = _queue.then((_) async {
      try {
        final r = Map<String, dynamic>.from(await App.i.rpc('send_gift', {'p_room': roomId, 'p_receivers': c.to, 'p_gift': c.gift['id'], 'p_qty': c.qty}) as Map);
        App.i.coins.value = (r['coins'] as num).toInt();
      } catch (e) {
        App.i.coins.value += cost;
        state.value = null;
        if (context.mounted) toast(context, errText(e), bad: true);
      }
    });
  }

  void dispose() {
    _end?.cancel();
    state.dispose();
  }
}

class ComboRun {
  ComboRun({required this.gift, required this.to, required this.qty, required this.count, required this.started, DateTime? last}) : last = last ?? DateTime.now();
  final Map<String, dynamic> gift;
  final List<String> to;
  final int qty, count;
  final DateTime started, last;
  ComboRun copy({int? count, DateTime? last}) => ComboRun(gift: gift, to: to, qty: qty, count: count ?? this.count, started: started, last: last ?? this.last);
}

/// The round "xN Combo" button (bottom right) with a countdown ring, plus the "Sent to … xN" banner at the top.
class ComboLayer extends StatelessWidget {
  const ComboLayer({super.key, required this.combo, required this.bottom, required this.top});
  final GiftCombo combo;
  final double bottom, top;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ComboRun?>(
      valueListenable: combo.state,
      builder: (_, c, __) {
        if (c == null) return const SizedBox.shrink();
        return Stack(children: [
          Positioned(left: 8, top: top, child: IgnorePointer(child: _SentBanner(run: c))),
          Positioned(right: 10, bottom: bottom, child: _ComboButton(key: ValueKey(c.started), run: c, onTap: () => combo.tap(context))),
        ]);
      },
    );
  }
}

class _SentBanner extends StatelessWidget {
  const _SentBanner({required this.run});
  final ComboRun run;
  @override
  Widget build(BuildContext context) {
    final first = Profiles.get(run.to.first);
    return TweenAnimationBuilder<double>(
      key: ValueKey(run.started),
      tween: Tween(begin: -1, end: 0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (_, v, child) => FractionalTranslation(translation: Offset(v, 0), child: child),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [const Color(0xFF7A2AE0).withValues(alpha: .95), const Color(0xFFE0409A).withValues(alpha: .7), Colors.transparent]),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('Sent to ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          Avatar(profile: first, size: 26),
          if (run.to.length > 1) Text(' +${run.to.length - 1}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          const SizedBox(width: 6),
          GiftIcon(gift: run.gift, size: 30),
          const SizedBox(width: 6),
          TweenAnimationBuilder<double>(
            key: ValueKey(run.count),
            tween: Tween(begin: 1.8, end: 1),
            duration: const Duration(milliseconds: 360),
            curve: Curves.elasticOut,
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFFF6C8), Color(0xFFFFC23A), Color(0xFFE07A0A)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r),
              child: Text('x${run.count * run.qty}', style: const TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: 24, color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 4)])),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ComboButton extends StatefulWidget {
  const _ComboButton({super.key, required this.run, required this.onTap});
  final ComboRun run;
  final VoidCallback onTap;
  @override
  State<_ComboButton> createState() => _ComboButtonState();
}

class _ComboButtonState extends State<_ComboButton> with TickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: GiftCombo.window, animationBehavior: AnimationBehavior.preserve)..forward();
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 160), animationBehavior: AnimationBehavior.preserve);
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), animationBehavior: AnimationBehavior.preserve)..repeat(reverse: true);

  @override
  void didUpdateWidget(_ComboButton old) {
    super.didUpdateWidget(old);
    if (old.run.last != widget.run.last) _ring.forward(from: 0);
  }

  @override
  void dispose() {
    _ring.dispose();
    _press.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _press.forward(),
      onTapCancel: () => _press.reverse(),
      onTapUp: (_) {
        _press.reverse();
        widget.onTap();
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([_ring, _press, _pulse]),
        builder: (_, __) => Transform.scale(
          scale: (1 - _press.value * .12) * (1 + _pulse.value * .04),
          child: SizedBox(
            width: 86,
            height: 86,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(size: const Size.square(86), painter: _Ring(1 - _ring.value)),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(colors: [Color(0xFFFF8A5A), Color(0xFFF2402A), Color(0xFFB0121E)], center: Alignment(-.3, -.4)),
                  border: Border.all(color: Colors.white.withValues(alpha: .85), width: 2),
                  boxShadow: [BoxShadow(color: const Color(0xFFFF5A3A).withValues(alpha: .5 + .3 * _pulse.value), blurRadius: 16)],
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('x${widget.run.count}', style: const TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: 17, height: 1)),
                  const Text('Combo', style: TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: 15, height: 1.1)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.left);
  final double left;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 3);
    canvas.drawArc(r, 0, 2 * math.pi, false, Paint()..color = Colors.black38..style = PaintingStyle.stroke..strokeWidth = 4);
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * left, false, Paint()..color = const Color(0xFFFFD36B)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_Ring o) => o.left != left;
}
