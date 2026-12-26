// Three welcome slides shown once, before the first sign in.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/auth_kit.dart';
import '../ui/tokens.dart';

/// Shows the slides the first time, then [child] for ever after.
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child});
  final Widget child;
  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  static bool? _seen;

  @override
  void initState() {
    super.initState();
    if (_seen == null) {
      SharedPreferences.getInstance().then((p) => p.getBool('seen_intro') ?? false).catchError((_) => true).then((v) {
        if (mounted) setState(() => _seen = v);
      });
    }
  }

  void _done() {
    setState(() => _seen = true);
    SharedPreferences.getInstance().then((p) => p.setBool('seen_intro', true)).catchError((_) => false);
  }

  @override
  Widget build(BuildContext context) => switch (_seen) {
        null => const ColoredBox(color: U.bg),
        true => widget.child,
        false => IntroSlides(onDone: _done),
      };
}

class IntroSlides extends StatefulWidget {
  const IntroSlides({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<IntroSlides> createState() => _IntroSlidesState();
}

class _IntroSlidesState extends State<IntroSlides> {
  static const _slides = [
    ('a-hero1', Color(0x88B27CFF), 'Talk. Sing. Party.', 'Join live voice rooms with friends and new people, any time of day.'),
    ('a-hero2', Color(0x88E8C47C), 'Gifts that shine', 'Send 3D gifts, win rewards every day and climb the rankings.'),
    ('a-hero3', Color(0x77FFB36B), 'One world, one Adda', 'Meet people from Bangladesh, the Middle East and all of Asia.'),
  ];
  final _pc = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _next() {
    if (_i == _slides.length - 1) return widget.onDone();
    _pc.nextPage(duration: const Duration(milliseconds: 550), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: AuthBg(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Column(children: [
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: widget.onDone, child: Text('Skip', style: jost(14, FontWeight.w700, U.mute)))),
              Expanded(
                child: PageView(
                  controller: _pc,
                  onPageChanged: (i) => setState(() => _i = i),
                  children: [
                    for (final s in _slides)
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Flexible(
                          child: DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [s.$2, s.$2.withValues(alpha: 0)], stops: const [0, .7])),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: Loop(seconds: 4, builder: (_, t, __) => Transform.translate(offset: Offset(0, -8 * (1 - (2 * t - 1).abs())), child: Image.asset('assets/ui/${s.$1}.webp'))),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(s.$3, textAlign: TextAlign.center, style: cinzel(28, U.ink, 1.25)),
                        const SizedBox(height: 8),
                        Text(s.$4, textAlign: TextAlign.center, style: jost(14, FontWeight.w400, U.mute, 1.5)),
                      ]),
                  ],
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var k = 0; k < _slides.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: k == _i ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
                    decoration: BoxDecoration(color: k == _i ? U.gold : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(4)),
                  ),
              ]),
              AuthButton(_i == _slides.length - 1 ? 'Get started' : 'Next', onTap: _next),
              TextButton(onPressed: widget.onDone, child: Text('I already have an account', style: jost(13, FontWeight.w600, U.mute))),
            ]),
          ),
        ),
      );
}
