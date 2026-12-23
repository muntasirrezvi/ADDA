// The floating bottom bar of the approved design.
import 'package:flutter/material.dart';

import 'tokens.dart';

class AddaNav extends StatelessWidget {
  const AddaNav({super.key, required this.index, required this.onTap, this.unread = 0});
  final int index, unread;
  final ValueChanged<int> onTap;

  static const _items = [('home', 'Rooms'), ('play', 'Moments'), ('game', 'Games'), ('msg', 'Inbox'), ('user', 'Me')];

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: U.maxWidth - 28),
                child: Container(
                  height: 70,
                  decoration: BoxDecoration(
                    color: const Color(0xF21A1126),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: const Color(0x1AFFFFFF)),
                    boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(0, 20), blurRadius: 40, spreadRadius: -10)],
                  ),
                  child: LayoutBuilder(builder: (_, box) {
                    final w = box.maxWidth / _items.length;
                    return Stack(children: [
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeOutBack,
                        left: w * index,
                        width: w,
                        top: 7,
                        bottom: 7,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: DecoratedBox(
                            decoration: BoxDecoration(gradient: U.gg, borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: U.gold, offset: Offset(0, 6), blurRadius: 20, spreadRadius: -4)]),
                          ),
                        ),
                      ),
                      Row(children: [for (var i = 0; i < _items.length; i++) Expanded(child: _item(i))]),
                    ]);
                  }),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _item(int i) {
    final on = i == index;
    final color = on ? U.dark : U.mute;
    return Semantics(
      selected: on,
      child: Tap(
        onTap: () => onTap(i),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Stack(clipBehavior: Clip.none, children: [
            Image.asset('assets/ui/i-${_items[i].$1}.webp', width: 22, height: 22, color: color),
            if (i == 3 && unread > 0)
              Positioned(
                right: -9,
                top: -5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: U.ruby, borderRadius: BorderRadius.circular(8)),
                  child: Text(unread > 99 ? '99+' : '$unread', style: jost(9, FontWeight.w800, Colors.white, 1.5)),
                ),
              ),
          ]),
          const SizedBox(height: 3),
          Text(_items[i].$2, maxLines: 1, style: jost(10, FontWeight.w600, color)),
        ]),
      ),
    );
  }
}
