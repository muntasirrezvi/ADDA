import 'package:flutter/material.dart';

import '../services/api.dart';
import '../ui/auth_kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';
import 'visitors_screen.dart';

/// The prototype's People page: Following, Fans, Friends (you follow each other) and Visitors.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, this.tab = 0});
  final int tab;
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  static const _tabs = ['Following', 'Fans', 'Friends', 'Visitors'];
  late int _tab = widget.tab.clamp(0, 2);
  List<String> _following = const [], _fans = const [];
  final Set<String> _iFollow = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final a = await db.from('user_follows').select('followee_id').eq('follower_id', myId!).order('created_at', ascending: false).limit(500);
      final b = await db.from('user_follows').select('follower_id').eq('followee_id', myId!).order('created_at', ascending: false).limit(500);
      _following = [for (final r in a) r['followee_id'] as String];
      _fans = [for (final r in b) r['follower_id'] as String];
      _iFollow
        ..clear()
        ..addAll(_following);
      await Profiles.load([..._following, ..._fans]);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _loaded = true);
  }

  List<String> get _list => switch (_tab) {
        0 => _following,
        1 => _fans,
        _ => _fans.where(_iFollow.contains).toList(),
      };

  Future<void> _toggle(String id) async {
    final on = _iFollow.contains(id);
    await attempt(context, () async {
      if (on) {
        await db.from('user_follows').delete().eq('follower_id', myId!).eq('followee_id', id);
        _iFollow.remove(id);
      } else {
        await db.from('user_follows').insert({'follower_id': myId, 'followee_id': id});
        _iFollow.add(id);
      }
    });
    if (mounted) setState(() {});
  }

  Widget _row(String id) {
    final p = Profiles.get(id);
    final on = _iFollow.contains(id);
    return Tap(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Avatar(profile: p, size: 44, decor: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${p?['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(15, FontWeight.w800)),
              Text('Lv ${p?['user_level'] ?? 1} · ID ${p?['fancy_id'] ?? p?['public_id'] ?? ''}', style: jost(11, FontWeight.w400, U.mute)),
            ]),
          ),
          Tap(
            onTap: () => _toggle(id),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: on ? null : U.gbtn,
                color: on ? const Color(0x14FFFFFF) : null,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? const Color(0x22FFFFFF) : const Color(0x00000000)),
              ),
              child: Text(on ? 'Following' : (_fans.contains(id) ? 'Follow back' : 'Follow'), style: jost(12, FontWeight.w800, on ? U.ink : U.dark)),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return PageShell(title: 'People', children: [
      AuthSeg(labels: _tabs, index: _tab, gold: true, onChanged: (i) {
        if (i == 3) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const VisitorsScreen()));
          return;
        }
        setState(() => _tab = i);
      }),
      const SizedBox(height: 12),
      if (!_loaded)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: U.gold)))
      else if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(['You do not follow anyone yet', 'No fans yet', 'No friends yet: friends are people you follow who follow you back'][_tab], textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute)),
        )
      else
        Group([for (final id in list) _row(id)]),
    ]);
  }
}
