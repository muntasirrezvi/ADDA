import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/room_support_view.dart';
import '../widgets/common.dart';
import 'events_screen.dart';
import 'gala_screen.dart';
import 'tasks_screen.dart';

/// The Room Support button inside a room. Refreshes when a gift is sent and every half minute.
class RoomSupportButton extends StatefulWidget {
  const RoomSupportButton({super.key, required this.roomId, required this.refresh});
  final int roomId;
  final Listenable refresh;
  @override
  State<RoomSupportButton> createState() => _RoomSupportButtonState();
}

class _RoomSupportButtonState extends State<RoomSupportButton> {
  Map<String, dynamic>? _d;
  Timer? _t, _debounce;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_soon);
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _load());
    _load();
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _load);
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_support', {'p_room': widget.roomId}) as Map);
      if (mounted) setState(() => _d = d);
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_soon);
    _t?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => RoomEventBanner(
        support: _d,
        onSupport: () => showRoomSupport(context, widget.roomId, tab: _d?['can_pick'] == true ? 2 : 0).then((_) => _load()),
        events: [
          RoomEvent('x-calendar', 'Daily Tasks', 'Every day', const [Color(0xF20F6B55), Color(0xF224124A)], () => _go(const TasksScreen())),
          RoomEvent('rw-chest', 'Recharge', 'Every day', const [Color(0xF28A1F3D), Color(0xF224124A)], () => _go(const RechargeEventScreen())),
          RoomEvent('em-trophycup', 'Weekend Gala', 'Every week', const [Color(0xF21F4F9A), Color(0xF224124A)], () => _go(const GalaScreen())),
        ],
      );
}

Future<void> showRoomSupport(BuildContext context, int roomId, {int tab = 0}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RoomSupportPage(roomId: roomId, tab: tab)));

class RoomSupportPage extends StatefulWidget {
  const RoomSupportPage({super.key, required this.roomId, this.tab = 0});
  final int roomId, tab;
  @override
  State<RoomSupportPage> createState() => _RoomSupportPageState();
}

class _RoomSupportPageState extends State<RoomSupportPage> {
  Map<String, dynamic>? _d;
  late int _tab = widget.tab;
  final Set<String> _sel = {};
  final _search = TextEditingController();
  bool _busy = false;
  Timer? _clock, _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _clock?.cancel();
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await App.i.rpc('room_support', {'p_room': widget.roomId}) as Map);
      if (!mounted) return;
      final here = {for (final p in (d['candidates'] as List? ?? const [])) '${(p as Map)['user_id']}'};
      setState(() {
        _d = d;
        _sel.removeWhere((id) => !here.contains(id));
      });
    } catch (e) {
      if (mounted && _d == null) toast(context, errText(e), bad: true);
    }
  }

  void _toggle(String id) {
    final n = ((_d?['last'] as Map?)?['n'] as num?)?.toInt() ?? 0;
    if (!_sel.remove(id)) {
      if (_sel.length >= n) return toast(context, 'You can choose $n');
      _sel.add(id);
    }
    setState(() {});
  }

  Future<void> _confirm() async {
    final n = ((_d?['last'] as Map?)?['n'] as num?)?.toInt() ?? 0;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Confirm partners?'),
        content: Text(_sel.length < n
            ? 'You chose ${_sel.length} of $n. The other shares will not be paid. You cannot change this later.'
            : 'You cannot change this later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    await attempt(context, () async {
      await App.i.rpc('room_support_pick', {'p_room': widget.roomId, 'p_users': _sel.toList()});
    }, ok: 'Partners saved');
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => RoomSupportView(
        data: _d,
        tab: _tab,
        onTab: (i) => setState(() => _tab = i),
        onBack: () => Navigator.of(context).pop(),
        now: DateTime.now(),
        selected: _sel,
        onToggle: _toggle,
        onConfirm: _confirm,
        busy: _busy,
        search: _search,
        onSearch: (_) => setState(() {}),
        avatar: (p, size) => Avatar(profile: p, size: size, decor: false),
      );
}
