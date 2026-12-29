import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'common.dart';

/// Tap on the room name: who is here now, how many ever joined, members and admins.
Future<void> showRoomCard(
  BuildContext context, {
  required int roomId,
  required String name,
  required VoidCallback? onEdit,
  required VoidCallback onPeople,
  required void Function(String uid) onUser,
}) {
  final data = App.i.rpc('room_card', {'p_room': roomId});
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      void go(VoidCallback f) {
        Navigator.pop(ctx);
        f();
      }

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
          child: FutureBuilder<dynamic>(
            future: data,
            builder: (_, snap) {
              final d = snap.data is Map ? Map<String, dynamic>.from(snap.data as Map) : null;
              final people = [for (final p in (d?['people'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
              final admins = people.where((p) => p['owner'] != true).length;
              Widget box(String label, Object? value, [VoidCallback? onTap]) => Expanded(
                    child: GestureDetector(
                      onTap: onTap,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
                        child: Column(children: [
                          FittedBox(child: Text(value == null ? '…' : '$value', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: C.gold))),
                          const SizedBox(height: 2),
                          FittedBox(child: Text(label, style: const TextStyle(fontSize: 11, color: C.mute))),
                        ]),
                      ),
                    ),
                  );
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                    if (onEdit != null) IconButton(tooltip: 'Edit room', icon: const Icon(Icons.edit, color: C.gold, size: 20), onPressed: () => go(onEdit)),
                  ]),
                  const SizedBox(height: 8),
                  if (snap.hasError)
                    Padding(padding: const EdgeInsets.all(16), child: Text(errText(snap.error!), style: const TextStyle(color: C.mute)))
                  else ...[
                    Row(children: [
                      box('In room now', d?['now'], () => go(onPeople)),
                      box('Total joined', d?['joined']),
                      box('Members', d?['members']),
                      box('Admins', d == null ? null : admins),
                    ]),
                    const SizedBox(height: 10),
                    for (final p in people)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Avatar(profile: p, size: 36),
                        title: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Text(p['owner'] == true ? 'Host' : 'Admin', style: const TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700)),
                        onTap: p['id'] == myId ? null : () => go(() => onUser(p['id'] as String)),
                      ),
                  ],
                ]),
              );
            },
          ),
        ),
      );
    },
  );
}
