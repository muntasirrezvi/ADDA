import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';

/// Moment topics (#AddaMoments, #LoveLine…) with how many posts each had this week; 🔥 = trending.
class Topics {
  static List<Map<String, dynamic>> list = [];
  static DateTime? _at;

  static Future<List<Map<String, dynamic>>> load({bool fresh = false}) async {
    if (!fresh && _at != null && DateTime.now().difference(_at!) < const Duration(minutes: 5) && list.isNotEmpty) return list;
    try {
      final r = await App.i.rpc('post_topics_list');
      list = (r as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _at = DateTime.now();
    } catch (_) {}
    return list;
  }

  static String? nameOf(String? id) => id == null ? null : list.where((t) => t['id'] == id).map((t) => '${t['name']}').firstOrNull;
}

/// Pick one topic for a new post (optional).
class TopicPicker extends StatefulWidget {
  const TopicPicker({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;
  @override
  State<TopicPicker> createState() => _TopicPickerState();
}

class _TopicPickerState extends State<TopicPicker> {
  @override
  void initState() {
    super.initState();
    Topics.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = Topics.list;
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('Add a topic', style: TextStyle(color: C.mute, fontSize: 12.5, fontWeight: FontWeight.w700))),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final t in list)
          ChoiceChip(
            label: Text('#${t['name']}${t['hot'] == true ? ' 🔥' : ''}'),
            selected: widget.value == t['id'],
            selectedColor: C.gold,
            labelStyle: TextStyle(color: widget.value == t['id'] ? Colors.black : Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
            onSelected: (on) => widget.onChanged(on ? '${t['id']}' : null),
          ),
      ]),
    ]);
  }
}
