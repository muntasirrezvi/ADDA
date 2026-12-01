import 'package:flutter/material.dart';
import 'package:flutter_3d_controller/flutter_3d_controller.dart';

/// Live 3D gifts (flutter_3d_controller). Models are Quaternius CC0 (quaternius.com).
/// gift id → (model asset, animation to play, name)
const models3d = <String, (String, String, String)>{
  'horse3d': ('assets/3d/horse.glb', 'AnimalArmature|Gallop', 'White Horse'),
  'whale3d': ('assets/3d/whale.glb', 'Armature|Swim', 'Sky Whale'),
  'trex3d': ('assets/3d/trex.glb', 'Armature|TRex_Attack', 'T-Rex'),
  'dolphin3d': ('assets/3d/dolphin.glb', 'Armature|Swim', 'Dolphin'),
};

/// The 3D model of a gift playing its animation and slowly turning (used in the big-gift show).
class Gift3D extends StatefulWidget {
  const Gift3D({super.key, required this.giftId, this.touch = false, this.loops = 3, this.animation});
  final String giftId;
  final bool touch;
  final int loops;
  /// play this animation instead of the gift's default
  final String? animation;
  @override
  State<Gift3D> createState() => Gift3DState();
}

class Gift3DState extends State<Gift3D> {
  final controller = Flutter3DController();
  bool _ready = false;
  bool _failed = false;

  void play(String name, {int loops = 2}) {
    try {
      controller.playAnimation(animationName: name, loopCount: loops);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final m = models3d[widget.giftId];
    if (m == null || _failed) return const Center(child: Text('🎁', style: TextStyle(fontSize: 120)));
    return Stack(alignment: Alignment.center, children: [
      if (!_ready) const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70)),
      AnimatedOpacity(
        opacity: _ready ? 1 : 0,
        duration: const Duration(milliseconds: 350),
        child: Flutter3DViewer(
          controller: controller,
          src: m.$1,
          enableTouch: widget.touch,
          activeGestureInterceptor: widget.touch,
          progressBarColor: Colors.transparent,
          onLoad: (_) {
            if (!mounted) return;
            setState(() => _ready = true);
            try {
              controller.playAnimation(animationName: widget.animation ?? m.$2, loopCount: widget.loops);
              if (!widget.touch) controller.startRotation(rotationSpeed: 25);
            } catch (_) {}
          },
          onError: (_) {
            if (mounted) setState(() => _failed = true);
          },
        ),
      ),
    ]);
  }
}

/// Settings → 3D Lab: try the live 3D models, turn them with a finger and play every animation.
class ThreeDLabScreen extends StatefulWidget {
  const ThreeDLabScreen({super.key});
  @override
  State<ThreeDLabScreen> createState() => _ThreeDLabScreenState();
}

class _ThreeDLabScreenState extends State<ThreeDLabScreen> {
  String _id = models3d.keys.first;
  List<String> _anims = [];
  var _key = GlobalKey<Gift3DState>();

  Future<void> _loadAnims() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    try {
      final a = await _key.currentState?.controller.getAvailableAnimations();
      if (mounted && a != null) setState(() => _anims = List<String>.from(a));
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _loadAnims();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('3D Lab (test)')),
      body: Column(children: [
        SizedBox(
          height: 46,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
            for (final e in models3d.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(e.value.$3),
                  selected: e.key == _id,
                  onSelected: (_) {
                    setState(() {
                      _id = e.key;
                      _anims = [];
                      _key = GlobalKey<Gift3DState>();
                    });
                    _loadAnims();
                  },
                ),
              ),
          ]),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const RadialGradient(colors: [Color(0xFF3A2A7A), Color(0xFF0B0820)]),
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Gift3D(key: _key, giftId: _id, touch: true, loops: 99)),
          ),
        ),
        const Text('Drag to turn · pinch to zoom', style: TextStyle(color: Colors.white54, fontSize: 12)),
        SizedBox(
          height: 110,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in _anims)
                ActionChip(label: Text(a.split('|').last, style: const TextStyle(fontSize: 12)), onPressed: () => _key.currentState?.play(a, loops: 3)),
            ]),
          ),
        ),
      ]),
    );
  }
}
