// Room Support, as approved in the preview: the floating button, and the page with
// "My Room", "All Levels" and "Partners". No server calls here, so tests can draw it.
import 'dart:async';

import 'package:flutter/material.dart';

const _gold = Color(0xFFFFD76A), _head = Color(0xFFFFE3A3), _mute = Color(0xFFB9ABD3), _green = Color(0xFF3FD6A8);
const _goldGrad = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE7A8), Color(0xFFE9A93C)]);

/// 1,200M · 2.74M · 500K · 273.33K — never rounded up
String supportCoins(num v) {
  String cut(int unit) {
    final hundredths = v.toInt() * 100 ~/ unit;
    final whole = '${hundredths ~/ 100}'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final rest = (hundredths % 100).toString().padLeft(2, '0').replaceAll(RegExp(r'0+$'), '');
    return rest.isEmpty ? whole : '$whole.$rest';
  }

  if (v >= 1000000) return '${cut(1000000)}M';
  if (v >= 1000) return '${cut(1000)}K';
  return '${v.toInt()}';
}

String supportMedal(int level) => 'assets/ui/rs-${level <= 4 ? 'bronze' : level <= 8 ? 'silver' : level <= 12 ? 'gold' : 'diamond'}.webp';

String supportLeft(Object? iso, DateTime now) {
  final end = DateTime.tryParse('${iso ?? ''}');
  if (end == null) return '';
  final d = end.difference(now);
  if (d.isNegative) return 'ending';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.inDays > 0 ? '${d.inDays}d ' : ''}${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

num _n(Object? v) => v is num ? v : 0;
Widget _img(String name, double size) => Image.asset(name.startsWith('assets/') ? name : 'assets/ui/$name.webp', width: size, height: size, fit: BoxFit.contain);
Text _t(String s, double size, [Color c = const Color(0xFFF6EFE0), FontWeight w = FontWeight.w600, TextAlign? a]) =>
    Text(s, textAlign: a, style: TextStyle(fontFamily: 'Jost', fontSize: size, color: c, fontWeight: w, height: 1.3, decoration: TextDecoration.none));

Widget _progress(double p, double h) => Container(
      height: h,
      decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(h)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: p.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_green, _gold]),
            borderRadius: BorderRadius.circular(h),
            boxShadow: const [BoxShadow(color: Color(0x66FFD76A), blurRadius: 8)],
          ),
        ),
      ),
    );

/// the chest button that floats in the room
class SupportButtonFace extends StatelessWidget {
  const SupportButtonFace({super.key, required this.data});
  final Map<String, dynamic>? data;

  @override
  Widget build(BuildContext context) {
    final levels = List<Map>.from(data?['levels'] as List? ?? const []);
    final lv = _n(data?['level']).toInt();
    final next = lv < levels.length ? levels[lv] : null;
    var p = next == null ? 1.0 : 0.0;
    if (next != null) {
      final a = _n(data?['users']) / (_n(next['users']) == 0 ? 1 : _n(next['users']));
      final b = _n(data?['coins']) / (_n(next['coins']) == 0 ? 1 : _n(next['coins']));
      p = (a.clamp(0, 1) + b.clamp(0, 1)) / 2;
    }
    final choose = data?['can_pick'] == true;
    return Container(
      width: 76,
      height: 98,
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF25B2F10), Color(0xF224124A)]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x77FFCF6B), blurRadius: 14), BoxShadow(color: Color(0xAA5A3A00), offset: Offset(0, 4))],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(width: 61, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _img('rs-chest', 46),
        FittedBox(fit: BoxFit.scaleDown, child: _t('Room Support', 10, _head, FontWeight.w800)),
        const SizedBox(height: 3),
        _progress(p, 5),
        const SizedBox(height: 1),
        _t(choose ? 'Pick partners' : next == null ? 'Lv $lv · top' : 'Lv $lv → ${lv + 1}', 9, choose ? _gold : _mute, FontWeight.w700),
      ])),
      ),
    );
  }
}

/// one slide of the room's event banner
class RoomEvent {
  const RoomEvent(this.art, this.title, this.note, this.colors, this.onTap);
  final String art, title, note;
  final List<Color> colors;
  final VoidCallback onTap;
}

/// The room's floating banner: Room Support, then the daily and weekly events. It turns by itself,
/// a left or right swipe turns it by hand and a tap opens the page that is showing.
/// The grip on top (or a drag up or down) moves it around the room.
class RoomEventBanner extends StatefulWidget {
  const RoomEventBanner({super.key, required this.support, required this.events, required this.onSupport, this.every = const Duration(seconds: 4)});
  final Map<String, dynamic>? support;
  final List<RoomEvent> events;
  final VoidCallback onSupport;
  final Duration every;

  /// room it takes on screen, grip and dots included
  static const size = Size(76, 120);

  @override
  State<RoomEventBanner> createState() => _RoomEventBannerState();
}

class _RoomEventBannerState extends State<RoomEventBanner> {
  int _i = 0, _dir = 1;
  Timer? _auto;

  int get _n => widget.events.length + 1;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  void _restart() {
    _auto?.cancel();
    _auto = Timer.periodic(widget.every, (_) => _turn(1));
  }

  void _turn(int by) {
    if (!mounted) return;
    setState(() {
      _dir = by;
      _i = (_i + by) % _n;
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  Widget _event(RoomEvent e) => Container(
        width: 76,
        height: 98,
        padding: const EdgeInsets.fromLTRB(5, 10, 5, 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: e.colors),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _gold, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x77FFCF6B), blurRadius: 14), BoxShadow(color: Color(0xAA5A3A00), offset: Offset(0, 4))],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _img(e.art, 46),
          const SizedBox(height: 2),
          SizedBox(height: 15, child: FittedBox(fit: BoxFit.scaleDown, child: _t(e.title, 10, _head, FontWeight.w800))),
          SizedBox(height: 13, child: FittedBox(fit: BoxFit.scaleDown, child: _t(e.note, 9, _gold, FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final i = _i % _n;
    final face = i == 0 ? SupportButtonFace(data: widget.support) : _event(widget.events[i - 1]);
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: RoomEventBanner.size.width,
        height: RoomEventBanner.size.height,
        child: Column(children: [
          // the grip has no swipe of its own, so dragging it moves the banner
          SizedBox(
            height: 14,
            child: Center(child: Container(width: 30, height: 5, decoration: BoxDecoration(color: _gold, borderRadius: BorderRadius.circular(3)))),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: i == 0 ? widget.onSupport : widget.events[i - 1].onTap,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v == 0) return;
              _turn(v < 0 ? 1 : -1);
              _restart();
            },
            child: SizedBox(
              height: 98,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                transitionBuilder: (child, a) {
                  final incoming = child.key == ValueKey(i);
                  return FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: Offset((incoming ? _dir : -_dir) * 0.6, 0), end: Offset.zero).animate(a), child: child),
                  );
                },
                child: KeyedSubtree(key: ValueKey(i), child: face),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < _n; k++)
              Container(
                width: k == i ? 9 : 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(color: k == i ? _gold : const Color(0x88FFFFFF), borderRadius: BorderRadius.circular(3)),
              ),
          ]),
        ]),
      ),
    );
  }
}

class RoomSupportView extends StatelessWidget {
  const RoomSupportView({
    super.key,
    required this.data,
    required this.tab,
    required this.onTab,
    required this.onBack,
    required this.now,
    this.selected = const {},
    this.onToggle,
    this.onConfirm,
    this.busy = false,
    this.avatar,
    this.search,
    this.onSearch,
  });
  final Map<String, dynamic>? data;
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onBack;
  final DateTime now;
  final Set<String> selected;
  final ValueChanged<String>? onToggle;
  final VoidCallback? onConfirm;
  final bool busy;
  final Widget Function(Map<String, dynamic> person, double size)? avatar;
  final TextEditingController? search;
  final ValueChanged<String>? onSearch;

  List<Map> get _levels => List<Map>.from(data?['levels'] as List? ?? const []);

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment.topCenter, radius: 1.4, colors: [Color(0xFF3A1A6B), Color(0xFF160B2B), Color(0xFF08060F)], stops: [0, .55, 1]),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(children: [
                      _square('‹', onBack),
                      Expanded(child: _t('Room Support', 20, _head, FontWeight.w800, TextAlign.center)),
                      _square('?', () => _rules(context)),
                    ]),
                  ),
                  _tabs(),
                  Expanded(
                    child: data == null
                        ? const Center(child: CircularProgressIndicator(color: _gold))
                        : ListView(key: ValueKey(tab), padding: const EdgeInsets.fromLTRB(12, 10, 12, 20), children: tab == 0 ? _mine() : tab == 1 ? _all() : _partners()),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _square(String s, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33FFFFFF), Color(0x14FFFFFF)]),
            boxShadow: const [BoxShadow(color: Color(0x88000000), offset: Offset(0, 3))],
          ),
          child: _t(s, 19),
        ),
      );

  void _rules(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: const Color(0xFF221238),
          title: _t('How Room Support works', 17, _head, FontWeight.w800),
          content: SingleChildScrollView(
            child: _t(
              '• Counted from Sunday 00:00 to Saturday 23:59, Bangladesh time.\n'
              '• A level needs BOTH targets: room visitors and room coins.\n'
              '• Each visitor counts once a week. The owner is not counted.\n'
              '• Room coins are gifts sent in the room. Lucky gifts and games do not count.\n'
              '• You get one reward: the highest level reached.\n'
              '• After the week ends, the owner chooses partners from everyone who came to the room in those 7 days. '
              'The partner coins are split between them. Once confirmed it cannot be changed. '
              'Coins for places left empty are not paid.\n'
              '• Sunday is closing day. The Adda team checks the targets and sends the rewards, so choose before closing.',
              13,
              const Color(0xFFE6DCF5),
              FontWeight.w500,
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );

  Widget _tabs() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(17)),
        child: Row(children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTab(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: i == tab
                      ? BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(13), boxShadow: const [BoxShadow(color: Color(0xFF7A5410), offset: Offset(0, 3))])
                      : null,
                  child: _t(const ['My Room', 'All Levels', 'Partners'][i], 12.5, i == tab ? const Color(0xFF2A1700) : const Color(0xFFA99CC4), FontWeight.w800, TextAlign.center),
                ),
              ),
            ),
        ]),
      );

  Widget _card(List<Widget> children, {Gradient? gradient}) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        decoration: BoxDecoration(
          gradient: gradient ?? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF34205E), Color(0xFF1B1036)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x2EFFFFFF)),
          boxShadow: const [BoxShadow(color: Color(0x88000000), offset: Offset(0, 4), blurRadius: 8)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _row(String icon, String title, String? sub, String value, {double iconSize = 34, bool dim = false}) => Opacity(
        opacity: dim ? .55 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 36, child: Center(child: _img(icon, iconSize))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _t(title, 13),
                if (sub != null) _t(sub, 11, _mute, FontWeight.w500),
              ]),
            ),
            _t(value, 16, _gold, FontWeight.w800),
          ]),
        ),
      );

  Widget _bar(String icon, String label, num have, num need, String unit, String Function(num) f) {
    final left = need - have;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        _img(icon, 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: _t(label, 12.5)),
              _t(f(have), 12.5, const Color(0xFFF6EFE0), FontWeight.w800),
              _t(' / ${f(need)}', 12.5, const Color(0xFFA99CC4), FontWeight.w500),
            ]),
            const SizedBox(height: 4),
            _progress(need <= 0 ? 1 : have / need, 11),
            const SizedBox(height: 3),
            _t(left > 0 ? '${f(left)} more $unit' : 'Done', 11, left > 0 ? _mute : _green, FontWeight.w500),
          ]),
        ),
      ]),
    );
  }

  List<Widget> _mine() {
    final levels = _levels;
    final lv = _n(data?['level']).toInt();
    final next = lv < levels.length ? levels[lv] : null;
    final cur = lv > 0 && lv <= levels.length ? levels[lv - 1] : null;
    final last = data?['last'] as Map?;
    final lastLv = _n(last?['level']).toInt();
    return [
      Container(
        height: 196,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A0C3A),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0x88FFD76A)),
          boxShadow: const [BoxShadow(color: Color(0xFF5A3A00), offset: Offset(0, 5))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/ui/rs-hero.webp', fit: BoxFit.cover, alignment: Alignment.topCenter),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: const Color(0xD91A0C3A), borderRadius: BorderRadius.circular(17), border: Border.all(color: const Color(0x33FFFFFF))),
              child: Row(children: [
                _img(supportMedal(lv == 0 ? 1 : lv), 48),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    _t('THIS WEEK', 10.5, _mute, FontWeight.w600),
                    FittedBox(fit: BoxFit.scaleDown, child: _t(lv == 0 ? 'No level yet' : 'Level $lv reached', 18, _head, FontWeight.w800)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(10)),
                  child: _t(supportLeft(data?['ends_at'], now), 11.5, const Color(0xFF2A1700), FontWeight.w800),
                ),
              ]),
            ),
          ),
        ]),
      ),
      _card([
        Row(children: [
          Expanded(child: _t(next == null ? 'Top level reached' : 'Next: Level ${lv + 1}', 14, const Color(0xFFF6EFE0), FontWeight.w800)),
          if (next != null) _t('both targets needed', 11, _gold, FontWeight.w700),
        ]),
        if (next != null) ...[
          _bar('rs-people', 'Room visitors', _n(data?['users']), _n(next['users']), 'visitors', (v) => '${v.toInt()}'),
          _bar('rs-coins', 'Room coins', _n(data?['coins']), _n(next['coins']), 'coins', supportCoins),
        ],
      ]),
      _card([
        _t('If the week ends now', 14, const Color(0xFFF6EFE0), FontWeight.w800),
        const SizedBox(height: 4),
        if (cur == null)
          _t('No reward yet. Reach Level 1 first.', 12, _mute, FontWeight.w500)
        else ...[
          _row('x-coin', 'Owner gets', null, supportCoins(_n(cur['owner']))),
          _row('rs-shake', 'Partners share', '${_n(cur['n']).toInt()} partners · ${supportCoins(_n(cur['partner']) ~/ (_n(cur['n']) == 0 ? 1 : _n(cur['n'])))} each', supportCoins(_n(cur['partner']))),
        ],
        if (next != null)
          _row('ld-lock', 'At Level ${lv + 1}', '${_n(next['n']).toInt()} partners · ${supportCoins(_n(next['partner']))} shared', supportCoins(_n(next['owner'])), iconSize: 30, dim: true),
      ]),
      _card([
        Row(children: [
          Expanded(child: _t('Last week', 12.5, const Color(0xFFF6EFE0), FontWeight.w500)),
          _t(
            lastLv == 0 ? 'No level' : 'Level $lastLv · ${last?['rejected'] == true ? 'not approved' : last?['settled'] == true ? 'sent' : 'Sunday closing'}',
            12.5,
            const Color(0xFFF6EFE0),
            FontWeight.w800,
          ),
        ]),
      ]),
      _t('Counted Sun 00:00 – Sat 23:59 (Bangladesh time)\nSunday closing: rewards are checked and sent', 11, const Color(0xFF9D8FBA), FontWeight.w500, TextAlign.center),
    ];
  }

  List<Widget> _all() {
    final levels = _levels;
    final lv = _n(data?['level']).toInt();
    Widget line(List<Widget> cells, {BoxDecoration? box, double height = 40}) => Container(
          height: height,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: box,
          child: Row(children: [
            SizedBox(width: 40, child: Center(child: cells[0])),
            for (var i = 1; i < 5; i++)
              Expanded(flex: const [0, 4, 5, 6, 5][i], child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: cells[i]))),
            SizedBox(width: 36, child: Center(child: cells[5])),
          ]),
        );
    Widget th(String s) => _t(s, 10.5, _gold, FontWeight.w700, TextAlign.center);
    return [
      line([th('Lv'), th('Visitors'), th('Room coins'), th('Owner'), th('Partners\nshared'), th('')], height: 34),
      for (var i = 0; i < levels.length; i++)
        line(
          [
            Stack(alignment: Alignment.center, children: [
              _img(supportMedal(i + 1), 36),
              Text('${i + 1}', style: const TextStyle(fontFamily: 'Jost', fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(blurRadius: 3), Shadow(offset: Offset(0, 1))])),
            ]),
            _t('${_n(levels[i]['users']).toInt()}', 11.5),
            _t(supportCoins(_n(levels[i]['coins'])), 11.5),
            _t(supportCoins(_n(levels[i]['owner'])), 11.5, _gold, FontWeight.w800),
            Column(mainAxisSize: MainAxisSize.min, children: [
              _t(supportCoins(_n(levels[i]['partner'])), 11.5),
              _t('÷ ${_n(levels[i]['n']).toInt()}', 9.5, _mute, FontWeight.w500),
            ]),
            if (i < lv)
              _img('ld-ok', 22)
            else if (i == lv)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                decoration: BoxDecoration(color: _gold, borderRadius: BorderRadius.circular(6)),
                child: _t('NEXT', 8.5, const Color(0xFF2A1700), FontWeight.w900),
              )
            else
              _img('ld-lock', 19),
          ],
          box: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: i < lv
                  ? const [Color(0xFF217A63), Color(0xFF154A45)]
                  : i == lv
                      ? const [Color(0xFF6B4A1E), Color(0xFF3A2838)]
                      : const [Color(0xFF34205E), Color(0xFF21143F)],
            ),
            border: i == lv ? Border.all(color: _gold, width: 1.5) : null,
            boxShadow: const [BoxShadow(color: Color(0x88000000), offset: Offset(0, 3))],
          ),
        ),
      const SizedBox(height: 4),
      _t('You get one reward: the highest level reached', 11, const Color(0xFF9D8FBA), FontWeight.w500, TextAlign.center),
    ];
  }

  List<Widget> _partners() {
    final last = data?['last'] as Map?;
    final lastLv = _n(last?['level']).toInt();
    final n = _n(last?['n']).toInt();
    final each = _n(last?['each']);
    final canPick = data?['can_pick'] == true;
    final picked = data?['picked'] == true;
    final owner = data?['role'] == 'owner';
    final all = List<Map>.from((data?[canPick ? 'candidates' : 'partners'] as List?) ?? const []);
    final q = canPick ? (search?.text.trim().toLowerCase() ?? '') : '';
    final found = [
      for (final p in all)
        if (q.isEmpty || '${p['public_id']}'.contains(q) || '${p['username']}'.toLowerCase().contains(q)) p,
    ];
    // chosen people stay on top; a long week shows 50 and the search finds the rest
    final chosen = [for (final p in all) if (canPick && selected.contains('${p['user_id']}')) p];
    final rest = [for (final p in found) if (!chosen.contains(p)) p];
    final people = [...chosen, ...rest.take(50)];
    final String title, sub;
    if (lastLv == 0) {
      title = 'No partners this week';
      sub = 'Last week the room did not reach Level 1';
    } else if (canPick) {
      title = 'Choose $n partner${n == 1 ? '' : 's'}';
      sub = 'Choose before the Sunday closing';
    } else if (picked) {
      title = 'Partners chosen';
      sub = last?['rejected'] == true
          ? 'The reward was not approved'
          : last?['settled'] == true
              ? 'Rewards were sent'
              : 'The team checks and sends on Sunday';
    } else if (last?['settled'] == true) {
      title = 'No partners chosen';
      sub = last?['rejected'] == true ? 'The reward was not approved' : 'Last week is closed';
    } else {
      title = 'Partners not chosen yet';
      sub = 'The owner chooses them before the Sunday closing';
    }
    return [
      _card(
        [
          Row(children: [
            _img('rs-shake', 80),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (lastLv > 0) _t('LAST WEEK · LEVEL $lastLv', 10.5, _mute),
                _t(title, 19, _head, FontWeight.w800),
                _t(sub, 11, _mute, FontWeight.w500),
              ]),
            ),
          ]),
        ],
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF9A531C), Color(0xFF5A2575), Color(0xFF2A1650)]),
      ),
      if (lastLv > 0)
        _card([
          _row('x-coin', owner ? 'Your owner reward' : 'Owner reward', null, supportCoins(_n(last?['owner']))),
          _row('rs-coins', 'Partner coins', 'split equally between $n', supportCoins(_n(last?['partner']))),
        ]),
      if (lastLv > 0 && (canPick || all.isNotEmpty))
        _card([
          Row(children: [
            Expanded(child: _t(canPick ? 'Visitors · 7 days' : 'Partners', 14, const Color(0xFFF6EFE0), FontWeight.w800)),
            if (canPick) _t('Selected ${selected.length} / $n', 11, _gold, FontWeight.w700),
          ]),
          const SizedBox(height: 8),
          if (canPick && all.isNotEmpty) _search(),
          if (all.isEmpty) _t('Nobody else came to your room in those 7 days.', 12, _mute, FontWeight.w500),
          if (all.isNotEmpty && people.isEmpty) _t('No one with that ID or name came to your room.', 12, _mute, FontWeight.w500),
          for (final p in people) _person(Map<String, dynamic>.from(p), canPick, selected.contains('${p['user_id']}'), each),
          if (rest.length > 50) _t('${rest.length - 50} more. Search by ID to find them.', 11, _mute, FontWeight.w500, TextAlign.center),
        ]),
      if (canPick) ...[
        GestureDetector(
          onTap: selected.isEmpty || busy ? null : onConfirm,
          child: Opacity(
            opacity: selected.isEmpty || busy ? .5 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(gradient: _goldGrad, borderRadius: BorderRadius.circular(19), boxShadow: const [BoxShadow(color: Color(0xFF7A5410), offset: Offset(0, 5))]),
              child: _t('Confirm partners', 15, const Color(0xFF2A1700), FontWeight.w900, TextAlign.center),
            ),
          ),
        ),
        _t('Only people who came to your room can be picked.\nOnce confirmed, no changes. Closing: Sunday.', 11, const Color(0xFF9D8FBA), FontWeight.w500, TextAlign.center),
      ],
    ];
  }

  Widget _search() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: search,
          onChanged: onSearch,
          style: const TextStyle(fontFamily: 'Jost', fontSize: 13.5, color: Color(0xFFF6EFE0)),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Search by user ID or name',
            hintStyle: const TextStyle(fontFamily: 'Jost', fontSize: 13, color: _mute),
            prefixIcon: const Icon(Icons.search, size: 18, color: _mute),
            filled: true,
            fillColor: const Color(0x55000000),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
          ),
        ),
      );

  Widget _person(Map<String, dynamic> p, bool pickable, bool on, num each) {
    final lit = on || !pickable;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: pickable ? () => onToggle?.call('${p['user_id']}') : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          color: lit ? const Color(0xFF1C6B5A) : const Color(0x14FFFFFF),
          border: Border.all(color: lit ? _green : Colors.transparent),
        ),
        child: Row(children: [
          avatar?.call(p, 38) ?? const CircleAvatar(radius: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Jost', fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFFF6EFE0))),
              if (p['public_id'] != null) _t('ID ${p['public_id']}', 11, _mute, FontWeight.w500),
            ]),
          ),
          _t(lit ? supportCoins(each) : '+', lit ? 14 : 20, _gold, FontWeight.w800),
          if (lit) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.check, size: 16, color: _gold)),
        ]),
      ),
    );
  }
}
