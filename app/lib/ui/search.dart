// Search from the Home header: live rooms by name or host, people you know, or anyone by ID number.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/profile_screen.dart';
import '../screens/room_screen.dart';
import '../services/api.dart';
import 'auth_kit.dart';
import 'page_kit.dart';
import 'tokens.dart';
import '../widgets/common.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.rooms});
  final List<Map<String, dynamic>> rooms;
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _people = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _find(String q) async {
    final out = <Map<String, dynamic>>[];
    try {
      final r = await App.i.rpc('my_people', {'p_q': q});
      out.addAll((r as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
      final id = int.tryParse(q);
      if (id != null && out.isEmpty) {
        final f = await App.i.rpc('find_user', {'p_public': id});
        if (f is Map) out.add(Map<String, dynamic>.from(f));
      }
    } catch (_) {}
    if (mounted && q == _q.text.trim()) setState(() => _people = out);
  }

  void _changed(String v) {
    final q = v.trim();
    setState(() => _people = []);
    _debounce?.cancel();
    if (q.isNotEmpty) _debounce = Timer(const Duration(milliseconds: 350), () => _find(q));
  }

  int _tab = 0;
  List<String> _recent = [];
  static const _trending = ['Talk', 'Music', 'Friends', 'Gaming', 'Poetry', 'Party'];

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _recent = p.getStringList('search_recent') ?? []);
    }).catchError((_) {});
  }

  Future<void> _remember() async {
    final q = _q.text.trim();
    if (q.length < 2) return;
    _recent = [q, ..._recent.where((x) => x != q)].take(6).toList();
    try {
      (await SharedPreferences.getInstance()).setStringList('search_recent', _recent);
    } catch (_) {}
  }

  void _set(String v) {
    _q.text = v;
    _changed(v);
    setState(() {});
  }

  Widget _chip(String label) => Tap(
        onTap: () => _set(label),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: glass(12),
          child: Text(label, style: jost(12, FontWeight.w700)),
        ),
      );

  Widget _head(String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
        child: Row(children: [Expanded(child: Text(text, style: jost(14, FontWeight.w800))), if (trailing != null) trailing]),
      );

  void _openRoom(Map<String, dynamic> r) {
    _remember();
    openRoom(context, (r['id'] as num).toInt());
  }

  Widget _face(Map<String, dynamic> r, double size) => Avatar(profile: {'username': r['owner_name'], 'avatar_url': r['owner_avatar'], 'avatar_preset': r['owner_preset']}, size: size, decor: false);

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final rooms = widget.rooms.where((r) => '${r['name']} ${r['owner_name']} ${r['topic']} ${r['id']}'.toLowerCase().contains(q)).toList();
    final showRooms = _tab != 2 && rooms.isNotEmpty, showPeople = _tab != 1 && _people.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBg(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(children: [
              Semantics(
                label: 'Back',
                child: Tap(
                  onTap: () => Navigator.maybePop(context),
                  child: Container(width: 40, height: 40, decoration: glass(20), child: const Icon(Icons.chevron_left_rounded, color: U.ink)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: _q, autofocus: true, onChanged: (v) => setState(() => _changed(v)), onSubmitted: (_) => _remember(), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Rooms, people or ID', isDense: true))),
            ]),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Seg(const ['All', 'Rooms', 'People'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              if (q.isEmpty) ...[
                if (_recent.isNotEmpty) ...[
                  _head('Recent', trailing: Tap(
                    onTap: () {
                      setState(() => _recent = []);
                      SharedPreferences.getInstance().then((p) => p.remove('search_recent')).catchError((_) => false);
                    },
                    child: Text('Clear', style: jost(12, FontWeight.w700, U.gold)),
                  )),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final r in _recent) _chip(r)]),
                ],
                _head('Trending now'),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final t in _trending) _chip(t)]),
                if (widget.rooms.isNotEmpty) ...[
                  _head('Hot rooms'),
                  SizedBox(
                    height: 140,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final r in widget.rooms.take(10))
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Tap(
                            onTap: () => _openRoom(r),
                            child: Container(
                              width: 130,
                              padding: const EdgeInsets.all(10),
                              decoration: glass(18),
                              child: Column(children: [
                                _face(r, 58),
                                const Spacer(),
                                Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w800)),
                                Text('${r['owner_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(10.5, FontWeight.w500, U.mute)),
                              ]),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ],
              ] else ...[
                if (showRooms) ...[
                  _head('Rooms'),
                  Group([
                    for (final r in rooms.take(30))
                      ListTile(
                        leading: _face(r, 44),
                        title: Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w800)),
                        subtitle: Text('${r['owner_name']} · ${r['language']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, U.mute)),
                        trailing: const Icon(Icons.graphic_eq, color: U.gold),
                        onTap: () => _openRoom(r),
                      ),
                  ]),
                ],
                if (showPeople) ...[
                  _head('People'),
                  Group([
                    for (final p in _people)
                      ListTile(
                        leading: Avatar(profile: p, size: 44),
                        title: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(13.5, FontWeight.w800)),
                        subtitle: p['public_id'] == null ? null : Text('ID ${p['public_id']}', style: jost(11, FontWeight.w400, U.mute)),
                        onTap: () {
                          _remember();
                          Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: p['id'] as String)));
                        },
                      ),
                  ]),
                ],
                if (!showRooms && !showPeople) Padding(padding: const EdgeInsets.all(30), child: Text('No match. Try a room name, a person or an ID.', textAlign: TextAlign.center, style: jost(13, FontWeight.w400, U.mute))),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
