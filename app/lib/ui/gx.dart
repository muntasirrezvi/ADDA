// The parts the design's table games share (".gx" in the design): stage art, top bar with the logo,
// info pills, the four side buttons, chip tray and the "Last" strip.
import 'package:flutter/material.dart';

import '../screens/games_kit.dart' show Sfx, showGameTop30;
import '../services/api.dart';
import '../widgets/common.dart' show Avatar;
import 'game_top.dart';
import 'tokens.dart';

const _gold = Color(0xFFFFE3A0);
const _edge = Color(0x66E8C47C);
const _glass = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x14FFFFFF), Color(0x8C000000)]);
const _tray = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE62A1A10), Color(0xF00D0806)]);

BoxDecoration gxGlass([double r = 14]) => BoxDecoration(gradient: _glass, borderRadius: BorderRadius.circular(r), border: Border.all(color: _edge));
BoxDecoration gxTray([double r = 20]) => BoxDecoration(gradient: _tray, borderRadius: BorderRadius.circular(r), border: Border.all(color: const Color(0xAAE8C47C), width: 1.5));

/// full screen stage: the painted backdrop, darkened at top and bottom
class GxStage extends StatelessWidget {
  const GxStage({super.key, required this.bg, required this.child, this.shade = const Color(0xFF0A0318), this.base = const Color(0xFF1A0634)});
  final String bg;
  final Widget child;
  final Color shade, base;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: base,
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/ui/$bg.webp', fit: BoxFit.cover),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, .18, .4, .7, 1],
                colors: [shade.withValues(alpha: .8), shade.withValues(alpha: .33), shade.withValues(alpha: 0), shade.withValues(alpha: .2), shade.withValues(alpha: .87)],
              ),
            ),
          ),
          SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: child))),
        ]),
      );
}

Widget _goldBtn(Widget child, VoidCallback onTap, String label, {double size = 40}) => Semantics(
      button: true,
      label: label,
      child: Tap(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(center: Alignment(-.3, -.45), radius: .85, colors: [Color(0xFFFFF3C4), Color(0xFFD8A547), Color(0xFF7A5214)], stops: [0, .46, 1]),
            boxShadow: [BoxShadow(color: Color(0xFF4A2F08), offset: Offset(0, 4)), BoxShadow(color: Color(0x88000000), offset: Offset(0, 8), blurRadius: 10, spreadRadius: -3)],
          ),
          child: child,
        ),
      ),
    );

const _ink = Color(0xFF3A2404);

class GxTop extends StatelessWidget {
  const GxTop({super.key, required this.logo, required this.onRules});
  final String logo;
  final VoidCallback onRules;
  @override
  Widget build(BuildContext context) => Row(children: [
        _goldBtn(const Icon(Icons.chevron_left_rounded, color: _ink, size: 28), () => Navigator.maybePop(context), 'Back'),
        const SizedBox(width: 8),
        Expanded(child: Image.asset('assets/ui/$logo.webp', height: 52, fit: BoxFit.contain)),
        const SizedBox(width: 8),
        ValueListenableBuilder<bool>(
          valueListenable: Sfx.mutedNow,
          builder: (_, m, __) => _goldBtn(Icon(m ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: _ink, size: 21), () => Sfx.setMuted(!m), 'Sound'),
        ),
        const SizedBox(width: 8),
        _goldBtn(const Text('?', style: TextStyle(color: _ink, fontSize: 19, fontWeight: FontWeight.w900)), onRules, 'How to play'),
      ]);
}

/// balance + two pills; the last one is gold while bets are open
class GxRow extends StatelessWidget {
  const GxRow({super.key, required this.coins, required this.mid, required this.state, this.hot = true});
  final bool hot;
  final int coins;
  final String mid, state;
  Widget _pill(Widget child, {bool hot = false}) => Container(
        height: 32,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: hot
            ? BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE7A8), Color(0xFFC98F34)]),
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [BoxShadow(color: Color(0x88E8C47C), blurRadius: 16)],
              )
            : gxGlass(99),
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      );
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          flex: 5,
          child: _pill(Row(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/ui/g-ui-coins.webp', width: 20, height: 20),
            const SizedBox(width: 5),
            Text(gameNum(coins), style: jost(13, FontWeight.w800, _gold)),
          ])),
        ),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: _pill(Text(mid, style: jost(12, FontWeight.w800, const Color(0xFFF1D9B0))))),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: _pill(Text(state, style: jost(12, FontWeight.w800, hot ? const Color(0xFF231604) : const Color(0xFFF1D9B0))), hot: hot)),
      ]);
}

typedef GxSideItem = ({String label, Widget icon, VoidCallback open});

List<GxSideItem> gxSideItems(BuildContext context, String game, String title) => [
      (label: 'Top 3', icon: Image.asset('assets/ui/g-ui-trophy.webp', width: 22), open: () => showGxSheet(context, 'Top 3 winners', _Top3(game))),
      (label: 'Ranking', icon: const Icon(Icons.leaderboard_rounded, color: _ink, size: 17), open: () => showGameTop30(context, game)),
      (label: 'Records', icon: Image.asset('assets/ui/g-ui-hist.webp', width: 22), open: () => showGxSheet(context, 'My records', _Records(game))),
      (label: 'Players', icon: const Icon(Icons.groups_rounded, color: _ink, size: 18), open: () => showGxSheet(context, 'Players · $title', _Players(game))),
    ];

/// Top 3, Ranking, Records and Players in one row under the board, as in the prototype.
class GxOptions extends StatelessWidget {
  const GxOptions({super.key, required this.game, required this.title});
  final String game, title;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final e in gxSideItems(context, game, title))
          Expanded(
            child: Semantics(
              button: true,
              label: e.label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: e.open,
                child: Column(children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(center: Alignment(-.3, -.45), radius: .85, colors: [Color(0xFFFFF3C4), Color(0xFFD8A547), Color(0xFF6A4510)], stops: [0, .46, 1]),
                      boxShadow: [BoxShadow(color: Color(0xFF3A2404), offset: Offset(0, 3))],
                    ),
                    child: e.icon,
                  ),
                  const SizedBox(height: 5),
                  Text(e.label, style: const TextStyle(color: Color(0xFFFFF3C4), fontSize: 9, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 4)])),
                ]),
              ),
            ),
          ),
      ]);
}

/// the board in the middle with the side buttons on both edges
class GxBoard extends StatelessWidget {
  const GxBoard({super.key, required this.game, required this.title, required this.aspect, required this.child, this.sides = true});
  /// false: the board takes the full width and the buttons go in a GxOptions row below it
  final bool sides;
  final String game, title;
  final double aspect;
  final Widget child;

  Widget _side(Widget icon, String label, VoidCallback onTap) => SizedBox(
        width: 48,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _goldBtn(icon, onTap, label, size: 44),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: jost(9.5, FontWeight.w800, const Color(0xFFFFF3C4)).copyWith(shadows: const [Shadow(blurRadius: 4)]))),
        ]),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        if (!sides) return SizedBox(width: box.maxWidth, height: box.maxWidth / aspect, child: child);
        final w = box.maxWidth - 92;
        return SizedBox(
          height: w / aspect,
          child: Stack(clipBehavior: Clip.none, children: [
            Center(child: SizedBox(width: w, height: w / aspect, child: child)),
            Positioned(
              left: -10,
              top: 0,
              bottom: 0,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                _side(Image.asset('assets/ui/g-ui-trophy.webp', width: 30), 'Top 3', () => showGxSheet(context, 'Top 3 winners', _Top3(game))),
                const SizedBox(height: 14),
                _side(const Icon(Icons.leaderboard_rounded, color: _ink, size: 22), 'Ranking', () => showGameTop30(context, game)),
              ]),
            ),
            Positioned(
              right: -10,
              top: 0,
              bottom: 0,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                _side(Image.asset('assets/ui/g-ui-hist.webp', width: 30), 'Records', () => showGxSheet(context, 'My records', _Records(game))),
                const SizedBox(height: 14),
                _side(const Icon(Icons.groups_rounded, color: _ink, size: 24), 'Players', () => showGxSheet(context, 'Players · $title', _Players(game))),
              ]),
            ),
          ]),
        );
      });
}

Future<void> showGxSheet(BuildContext context, String title, Widget body) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1B1016),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .7),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: cinzel(16, _gold)),
            const SizedBox(height: 10),
            Flexible(child: SingleChildScrollView(child: body)),
          ]),
        ),
      ),
    );

/// loads one list from the server and shows it
class _Load extends StatefulWidget {
  const _Load(this.load, this.build, this.empty);
  final Future<List> Function() load;
  final Widget Function(List) build;
  final String empty;
  @override
  State<_Load> createState() => _LoadState();
}

class _LoadState extends State<_Load> {
  late final Future<List> _f = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<List>(
        future: _f,
        builder: (_, s) {
          if (s.hasError) return Padding(padding: const EdgeInsets.all(20), child: Text('Could not load. Try again.', textAlign: TextAlign.center, style: jost(13, FontWeight.w600)));
          if (!s.hasData) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: _gold)));
          if (s.data!.isEmpty) return Padding(padding: const EdgeInsets.all(20), child: Text(widget.empty, textAlign: TextAlign.center, style: jost(13, FontWeight.w600)));
          return widget.build(s.data!);
        },
      );
}

Widget _line(String rank, Widget lead, String title, String sub, String value, [Color color = const Color(0xFF7FF0CF)]) => Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x12FFFFFF)))),
      child: Row(children: [
        SizedBox(width: 30, child: Text(rank, style: jost(12, FontWeight.w900, const Color(0xFFFFD98A)))),
        lead,
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w700)),
            Text(sub, style: jost(11, FontWeight.w500, const Color(0xFFD9BF92))),
          ]),
        ),
        Text(value, style: jost(13.5, FontWeight.w800, color)),
      ]),
    );

Widget _face(Map r) => Avatar(profile: Map<String, dynamic>.from(r), size: 36, decor: false);

class _Top3 extends StatelessWidget {
  const _Top3(this.game);
  final String game;
  @override
  Widget build(BuildContext context) => _Load(
        () async => (((await App.i.rpc('game_top30', {'p_game': game, 'p_period': 'today'})) as Map)['top'] as List).take(3).toList(),
        (l) => Column(children: [for (final r in l.cast<Map>()) _line('${r['rank']}', _face(r), '${r['username']}', '${r['wins']} wins today', '+${gameShort(r['won'] as num)}')]),
        'No winners yet today.',
      );
}

class _Records extends StatelessWidget {
  const _Records(this.game);
  final String game;
  @override
  Widget build(BuildContext context) => _Load(
        () async => (await App.i.rpc('game_my_records', {'p_game': game})) as List,
        (l) => Column(children: [
          for (final (i, r) in l.cast<Map>().indexed)
            _line('${i + 1}', Image.asset('assets/ui/g-ui-coins.webp', width: 32), 'Bet ${gameNum(r['bet'] as num)}', (r['win'] as num) > 0 ? 'You won' : 'No win',
                (r['win'] as num) > 0 ? '+${gameShort(r['win'] as num)}' : '−${gameShort(r['bet'] as num)}', (r['win'] as num) > 0 ? const Color(0xFF7FF0CF) : const Color(0xFFFF8AA5)),
        ]),
        'You have not played yet.',
      );
}

class _Players extends StatelessWidget {
  const _Players(this.game);
  final String game;
  @override
  Widget build(BuildContext context) => _Load(
        () async => (await App.i.rpc('game_players', {'p_game': game})) as List,
        (l) => Column(children: [for (final (i, r) in l.cast<Map>().indexed) _line('${i + 1}', _face(r), '${r['username']}', r['recent'] == true ? 'betting now' : 'played just now', '')]),
        'Nobody has played in the last half hour.',
      );
}

/// two boxes under the board: "My bet" and "Live pool"
/// the same "my records" sheet for screens with the other top bar
void showMyRecords(BuildContext context, String game) => showGxSheet(context, 'My records', _Records(game));

class GxInfo extends StatelessWidget {
  const GxInfo({super.key, required this.left, required this.leftValue, required this.right, required this.rightValue});
  final String left, leftValue, right, rightValue;
  Widget _box(String l, String v) => Expanded(
        child: Container(
          height: 31,
          alignment: Alignment.center,
          decoration: gxGlass(),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(l, style: jost(10.5, FontWeight.w700, const Color(0xFFD9BF92))),
              const SizedBox(width: 6),
              Text(v, style: cinzel(13, _gold)),
            ]),
          ),
        ),
      );
  @override
  Widget build(BuildContext context) => Row(children: [_box(left, leftValue), const SizedBox(width: 8), _box(right, rightValue)]);
}

const _chipArt = ['chgreen', 'chblue', 'chnavy', 'chpurple', 'chred', 'chblack'];

/// the tray of 3D chips; the chosen one is lifted and ringed
class GxChips extends StatelessWidget {
  const GxChips({super.key, required this.values, required this.selected, required this.onPick, this.keyFor});
  /// lets a game find a chip on screen (for chips that fly to the board)
  final Key Function(int value)? keyFor;
  final List<int> values;
  final int selected;
  final ValueChanged<int> onPick;

  Widget _chip(int i) {
    final v = values[i], on = v == selected;
    return Semantics(
      key: keyFor?.call(v),
      button: true,
      selected: on,
      label: 'Chip ${gameShort(v)}',
      child: GestureDetector(
        onTap: () {
          Sfx.play('pop', volume: .5);
          onPick(v);
        },
        child: AnimatedScale(
          scale: on ? 1.08 : 1,
          duration: const Duration(milliseconds: 180),
          child: Container(
            width: 54,
            height: 54,
            decoration: on
                ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFE7A8), width: 2), boxShadow: const [BoxShadow(color: Color(0xAAFFD98A), blurRadius: 14, blurStyle: BlurStyle.outer)])
                : null,
            child: Stack(alignment: Alignment.center, children: [
              Image.asset('assets/ui/g-${_chipArt[i % _chipArt.length]}.webp', width: 54, height: 54),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(gameShort(v), style: jost(11.5, FontWeight.w900).copyWith(shadows: const [Shadow(offset: Offset(0, 1)), Shadow(blurRadius: 6)])),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: gxTray(),
        child: values.length <= 5
            ? Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < values.length; i++) _chip(i)])
            : ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => Center(child: _chip(i)),
              ),
      );
}

/// "Last" results, newest first
class GxHistory extends StatelessWidget {
  const GxHistory({super.key, required this.images, this.label = 'Last'});
  /// asset paths, newest first
  final List<String> images;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: gxTray(16),
        child: Row(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(label, style: cinzel(13, _gold))),
          const SizedBox(width: 6),
          Expanded(
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (i, a) in images.take(15).indexed)
                Center(
                  child: Container(
                    width: 38,
                    height: 38,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x66000000),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: i == 0 ? const Color(0xFFFFE7A8) : const Color(0x44FFD98A)),
                    ),
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                      Image.asset(a, width: 30, height: 30),
                      if (i == 0)
                        Positioned(
                          top: -1,
                          right: -2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                            decoration: BoxDecoration(color: const Color(0xFFFF3B5C), borderRadius: BorderRadius.circular(4)),
                            child: Text('NEW', style: jost(7, FontWeight.w900)),
                          ),
                        ),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      );
}
