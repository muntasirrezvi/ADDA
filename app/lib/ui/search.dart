// Search from the Home header: live rooms by name or host, people you know, or anyone by ID number.
import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/profile_screen.dart';
import '../screens/room_screen.dart';
import '../services/api.dart';
import '../theme.dart';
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

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final rooms = q.isEmpty ? widget.rooms : widget.rooms.where((r) => '${r['name']} ${r['owner_name']}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(controller: _q, autofocus: true, onChanged: _changed, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Room, name or ID', isDense: true)),
      ),
      body: ListView(children: [
        for (final p in _people)
          ListTile(
            leading: Avatar(profile: p, size: 44),
            title: Text('${p['username']}'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: p['id'] as String))),
          ),
        for (final r in rooms)
          ListTile(
            leading: Avatar(profile: {'username': r['owner_name'], 'avatar_url': r['owner_avatar'], 'avatar_preset': r['owner_preset']}, size: 44),
            title: Text('${r['name']}'),
            subtitle: Text('${r['owner_name']} · ${r['language']}', style: const TextStyle(color: C.mute)),
            trailing: const Icon(Icons.graphic_eq, color: C.gold),
            onTap: () => openRoom(context, (r['id'] as num).toInt()),
          ),
      ]),
    );
  }
}
