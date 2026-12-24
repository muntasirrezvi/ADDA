import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';

/// Mic counts a room can have, and how many seats go in each row so every row is full.
const micCounts = [4, 8, 12, 16];

/// Adda Plus also gets 21 seats (host + 20) when the switch is on.
List<int> get micChoices => [4, 8, 12, if (App.i.isPlus) 16, if (App.i.feature('big_room') && App.i.isPlus) 20];
int micCols(int n) => const {4: 4, 5: 5, 8: 4, 10: 5, 12: 4, 15: 5, 16: 4, 20: 5}[n] ?? 4;

int roomMics(Map<String, dynamic>? r) => ((r?['mics'] ?? r?['seats'] ?? 8) as num).toInt();

/// Cards with a little picture of the seat layout; the chosen one glows gold.
class MicCountPicker extends StatelessWidget {
  const MicCountPicker({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.05,
      children: [for (final n in micChoices) _Card(n: n, on: n == value, onTap: () => onChanged(n))],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.n, required this.on, required this.onTap});
  final int n;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final cols = micCols(n);
    final rows = (n / cols).ceil();
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: on ? const [Color(0xFF5B2FB8), Color(0xFF2A1260)] : const [Color(0xFF241C33), Color(0xFF16111F)],
          ),
          border: Border.all(color: on ? C.gold : Colors.white12, width: on ? 1.6 : 1),
          boxShadow: on ? [BoxShadow(color: C.gold.withValues(alpha: .35), blurRadius: 14)] : const [],
        ),
        child: Column(children: [
          // host seat on top, then the rows
          Container(width: 13, height: 13, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.gold : Colors.white38)),
          const SizedBox(height: 5),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var r = 0; r < rows; r++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var c = 0; c < cols && r * cols + c < n; c++)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 1.8),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Colors.white : Colors.white24),
                      ),
                  ]),
                ),
            ]),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.mic, size: 14, color: on ? C.gold : Colors.white54),
            const SizedBox(width: 3),
            Text('${n + 1} seats', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: on ? Colors.white : Colors.white70)),
          ]),
        ]),
      ),
    );
  }
}

/// Owner's sheet to change the mic count of a live room.
Future<int?> pickMicCount(BuildContext context, int current) {
  var v = current;
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: const Color(0xFF150F1E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mic count', style: serif(22)),
            const Text('People on seats past the new count step down.', style: TextStyle(color: C.mute, fontSize: 12)),
            const SizedBox(height: 12),
            MicCountPicker(value: v, onChanged: (n) => set(() => v = n)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: v == current ? null : () => Navigator.pop(ctx, v), child: const Text('Save')),
            ),
          ]),
        ),
      ),
    ),
  );
}
