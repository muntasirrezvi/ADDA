import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/gift_fx.dart';
import '../widgets/mic_count.dart';
import 'home_screen.dart' show HomeData;
import 'room_screen.dart' show RoomBackground;

/// What the settings page can ask the room to do. The room screen owns the real work.
class RoomSettingsActions {
  const RoomSettingsActions({
    required this.room,
    required this.isOwner,
    required this.isAdmin,
    required this.freeMic,
    required this.onAdmins,
    required this.onPassword,
    required this.onNotice,
    required this.onPk,
    required this.onStats,
    required this.onInvite,
    required this.onTheme,
    required this.onSeats,
    required this.onFreeMic,
    required this.onMuteAll,
    required this.onClose,
    required this.onMore,
  });
  final Map<String, dynamic>? Function() room;
  final bool isOwner, isAdmin;
  final bool Function() freeMic;
  final Future<void> Function() onAdmins, onPassword, onNotice, onPk, onStats, onInvite, onClose, onMore;
  final Future<bool> Function(Map<String, dynamic> theme) onTheme;
  final Future<bool> Function(int mics) onSeats;
  final Future<void> Function(bool free) onFreeMic;
  final Future<bool> Function(bool muted) onMuteAll;
}

/// The prototype's Room settings page: the room card, eight Manage tiles, seats on stage,
/// room themes, switches and Close room.
class RoomSettingsScreen extends StatefulWidget {
  const RoomSettingsScreen({super.key, required this.a});
  final RoomSettingsActions a;
  @override
  State<RoomSettingsScreen> createState() => _RoomSettingsScreenState();
}

class _RoomSettingsScreenState extends State<RoomSettingsScreen> {
  // host + mics: 5, 9, 13, 17 and 21 seats; the last two are for Adda Plus
  static const _seats = [(4, '5', false), (8, '9', false), (12, '13', false), (16, '17', true), (20, '21', true)];
  final _themesKey = GlobalKey();
  Map<String, dynamic> _info = const {};
  bool _mutedAll = false;

  RoomSettingsActions get a => widget.a;
  Map<String, dynamic> get _room => a.room() ?? const {};

  @override
  void initState() {
    super.initState();
    _load();
    if (HomeData.themes.isEmpty) HomeData.load().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _load() async {
    try {
      final r = await App.i.rpc('room_info', {'p_room': _room['id']});
      if (mounted && r is Map) setState(() => _info = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() f) async {
    await f();
    if (!mounted) return;
    setState(() {});
    await _load();
  }

  int _n(String k) => (_info[k] as num? ?? 0).toInt();

  Widget _hero() {
    final r = _room;
    final cover = '${r['cover_url'] ?? ''}';
    final owner = r['owner_id'] == App.i.me.value?['id'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: cssGradient(135, const [Color(0xE62A1442), Color(0xE6140D1A)]),
        border: Border.all(color: const Color(0x44B27CFF)),
      ),
      child: Row(children: [
        Container(
          width: 84,
          height: 84,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: const Color(0x66000000), border: Border.all(color: const Color(0x22FFFFFF))),
          child: cover.isNotEmpty ? Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Image.asset('assets/ui/em-stage.webp')) : Image.asset('assets/ui/em-stage.webp', fit: BoxFit.cover),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${r['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(18, FontWeight.w800)),
            Text('ID ${r['id']} · Owner: ${owner ? 'you' : (r['owner_name'] ?? 'host')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w400, U.mute)),
            const SizedBox(height: 8),
            Row(children: [
              Image.asset('assets/ui/em-levelbadge.webp', width: 22, height: 22),
              const SizedBox(width: 6),
              Text('Room Lv ${_info['level'] ?? 1}', style: jost(12, FontWeight.w800, U.gold)),
              const SizedBox(width: 6),
              Flexible(child: Text('· ${compact(_n('fans'))} fans', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, U.mute))),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _tile(String art, String name, String sub, Future<void> Function()? onTap) => Tap(
        onTap: onTap == null ? null : () => _run(onTap),
        child: Opacity(
          opacity: onTap == null ? .45 : 1,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: cssGradient(165, const [Color(0x15FFFFFF), Color(0x05FFFFFF)], const [0, .6]),
              border: Border.all(color: const Color(0x17FFFFFF)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/ui/$art.webp', width: 46, height: 46, fit: BoxFit.contain),
              const SizedBox(height: 6),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w700)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(10, FontWeight.w500, U.mute)),
            ]),
          ),
        ),
      );

  Widget _head(String t, [String? s]) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
        child: Row(children: [
          Expanded(child: Text(t, style: jost(16, FontWeight.w800))),
          if (s != null) Text(s, style: jost(12, FontWeight.w700, U.gold)),
        ]),
      );

  Widget _seatsBar() {
    final cur = roomMics(_room);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xD915101A), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x14FFFFFF))),
      child: Row(children: [
        for (final s in _seats)
          Expanded(
            child: Tap(
              onTap: !a.isOwner || s.$1 == cur ? null : () async {
                if (await a.onSeats(s.$1) && mounted) setState(() {});
              },
              child: Container(
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: s.$1 == cur ? U.gbtn : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(s.$2, style: jost(13, FontWeight.w700, s.$1 == cur ? U.dark : U.mute)),
                  if (s.$3 && !App.i.isPlus) ...[
                    const SizedBox(width: 3),
                    Image.asset('assets/ui/x-lock.webp', width: 14, height: 14),
                  ],
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _themes() {
    final cur = '${_room['theme'] ?? 'majlis'}';
    final list = HomeData.themes;
    return GridView.count(
      key: _themesKey,
      crossAxisCount: 5,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 9 / 14,
      children: [
        for (final t in list)
          Tap(
            onTap: !(a.isOwner || a.isAdmin) || t['id'] == cur ? null : () async {
              if (await a.onTheme(t) && mounted) setState(() {});
            },
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: t['id'] == cur ? const Color(0xFFFFD98A) : const Color(0x22FFFFFF), width: 2),
                boxShadow: t['id'] == cur ? const [BoxShadow(color: Color(0x88E8C47C), blurRadius: 14, spreadRadius: -2)] : null,
              ),
              child: Stack(fit: StackFit.expand, children: [
                RoomBackground(themeId: '${t['id']}', image: t['image_url'] as String?),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)]))),
                if (t['owned'] != true) Positioned(right: 4, top: 4, child: Image.asset('assets/ui/x-lock.webp', width: 16, height: 16)),
                Positioned(
                  left: 2,
                  right: 2,
                  bottom: 5,
                  child: Text('${t['name']}', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(9, FontWeight.w800).copyWith(shadows: const [Shadow(blurRadius: 3)])),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _switchRow(String art, String title, String sub, bool on, ValueChanged<bool>? onChanged) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Image.asset('assets/ui/$art.webp', width: 34, height: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: jost(14, FontWeight.w700)),
              Text(sub, style: jost(11, FontWeight.w400, U.mute)),
            ]),
          ),
          Opacity(opacity: onChanged == null ? .5 : 1, child: GoldSwitch(on: on, onChanged: onChanged)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = _room;
    final themeName = HomeData.themes.where((t) => t['id'] == r['theme']).map((t) => '${t['name']}').firstOrNull ?? 'Classic';
    final locked = r['locked'] == true;
    return PageShell(
      title: 'Room settings',
      children: [
        _hero(),
        _head('Manage'),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: .78,
          children: [
            _tile('x-shieldfam', 'Admins', '${_n('admins')} people', a.isAdmin ? a.onAdmins : null),
            _tile('x-lock', 'Password', locked ? 'On' : 'Off', a.isOwner ? a.onPassword : null),
            _tile('x-megaphone', 'Notice', 'Edit', a.isAdmin ? a.onNotice : null),
            _tile('em-stage', 'Theme', themeName, () async {
              final c = _themesKey.currentContext;
              if (c != null) await Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 400), alignment: .3);
            }),
            _tile('x-swords', 'PK battle', 'Start', a.isAdmin ? a.onPk : null),
            _tile('em-ticket', 'Blocked', '${_n('blocked')} users', a.isAdmin ? a.onAdmins : null),
            _tile('x-receipt', 'Room stats', 'Today ${compact(_n('today'))}', a.onStats),
            _tile('x-handshake', 'Invite', 'Share', a.onInvite),
          ],
        ),
        _head('Seats on stage', '17 and 21 with Plus'),
        _seatsBar(),
        _head('Room theme', 'Tap to apply'),
        _themes(),
        const SizedBox(height: 10),
        Group([
          _switchRow('x-mic', 'Free mic', 'Anyone can take an empty seat', a.freeMic(), a.isAdmin ? (v) => _run(() => a.onFreeMic(v)) : null),
          ValueListenableBuilder<bool>(
            valueListenable: RoomEffects.gifts,
            builder: (_, on, __) => _switchRow('x-giftbox', 'Gift and entrance effects', 'Turn off on slow phones', on, (v) async {
              await RoomEffects.set(RoomEffects.gifts, v);
              await RoomEffects.set(RoomEffects.mounts, v);
            }),
          ),
          _switchRow('x-lock', 'Private room', 'Password to join', locked, a.isOwner ? (_) => _run(a.onPassword) : null),
          _switchRow('x-megaphone', 'Mute everyone', 'Only you can talk', _mutedAll, a.isAdmin ? (v) async {
            if (await a.onMuteAll(v) && mounted) setState(() => _mutedAll = v);
          } : null),
        ]),
        const SizedBox(height: 10),
        Tap(
          onTap: a.onMore,
          child: Container(
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x22FFFFFF))),
            child: Text('More options', style: jost(14, FontWeight.w700, U.ink)),
          ),
        ),
        if (a.isOwner) ...[
          const SizedBox(height: 10),
          Tap(
            onTap: a.onClose,
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0x22FF3B5C), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x55FF3B5C))),
              child: Text('Close room', style: jost(14, FontWeight.w700, const Color(0xFFFF8AA5))),
            ),
          ),
        ],
      ],
    );
  }
}
