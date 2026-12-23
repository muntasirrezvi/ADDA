import 'package:flutter/material.dart';

import 'tokens.dart';

/// "Posts · Reels · Following" across the top, the chosen one underlined in gold.
class MomentTabs extends StatelessWidget {
  const MomentTabs({super.key, required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, label) in const [(0, 'Posts'), (1, 'Reels'), (2, 'Following')])
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 11),
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == index ? U.gold : Colors.transparent, width: 3))),
                child: Text(label, style: jost(16, w: i == index ? FontWeight.w800 : FontWeight.w600, c: i == index ? Colors.white : const Color(0xAAFFFFFF))),
              ),
            ),
        ]),
      );
}
