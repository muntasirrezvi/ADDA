// Draws your own Me page with fixed numbers, to compare with the approved design.
import 'dart:io';

import 'package:adda/screens/me_page.dart';
import 'package:adda/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

void main() {
  testWidgets('me', (t) async {
    // ignore: avoid_print
    void step(String s) => print('me-step: $s');
    SharedPreferences.setMockInitialValues({});
    for (final c in ['plugins.flutter.io/path_provider', 'com.llfbandit.app_links/events', 'com.llfbandit.app_links/messages']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => c.contains('path') ? Directory.systemTemp.path : null);
    }
    await t.runAsync(() => Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'preview'));
    step('server ready');
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    await _font('Cinzel', [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    debugDisableShadows = false;
    t.view.physicalSize = const Size(780, 7400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);

    final page = MePage(
      profile: const {'id': 'u1', 'username': 'Rezvi', 'public_id': 100001, 'country': 'Bangladesh', 'role': 'moderator', 'verified': true, 'family_tag': 'ROYAL', 'charm_xp': 5200, 'user_level': 32, 'vip_level': 3, 'vip_until': '2030-01-01', 'plus_until': '2030-01-01'},
      followers: 12400,
      following: 248,
      reels: const [],
      onRefresh: () async {},
      sample: const {
        'level_info': {'level': 32, 'xp': 8240, 'this_at': 6000, 'next_at': 12000},
        'wealth_info': {'level': 18, 'spent': 5200000, 'this_level_at': 3000000, 'next_level_at': 8500000},
        'user_medals': {'medals': [{'id': 'top_gifter', 'stars': 1}, {'id': 'veteran', 'stars': 1}, {'id': 'sweet_couple', 'stars': 1}, {'id': 'mic_star', 'stars': 1}, {'id': 'room_king', 'stars': 1}, {'id': 'task_master', 'stars': 1}]},
        'gift_wall': {'count': 168, 'gifts': []},
        'rel_list': {'cp': {'username': 'Nadia'}, 'friends': [], 'incoming': []},
        'my_visitors': {'total': 1100},
        'user_showcase': {'frame': [{'id': 'frame_golden_wing', 'name': 'Golden Wing'}, {'id': 'frame_rose_ring', 'name': 'Rose Ring'}]},
      },
    );
    // pictures must finish loading before the page asks for them, or the test waits for ever
    // pictures must finish loading before the page asks for them, or the test waits for ever
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final dir in ['assets/ui', 'assets/store']) {
        for (final f in Directory(dir).listSync().whereType<File>()) {
          final n = f.path.split('/').last;
          if (dir == 'assets/ui' && !RegExp(r'^(x-|me-|lv-|pl-badge|bag|diamond|rs-|rw-|fl-diamond|eye|uc-|md-)').hasMatch(n)) continue;
          if (!n.endsWith('.webp') && !n.endsWith('.png')) continue;
          await precacheImage(AssetImage(f.path), ctx, onError: (_, __) {}).timeout(const Duration(seconds: 5), onTimeout: () => step('slow picture ${f.path}'));
        }
      }
    });
    step('pictures loaded');
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: Scaffold(body: page)));
    step('page built');
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    step('page drawn');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/me.png'));
    step('picture saved');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    t.takeException();
    debugDisableShadows = true;
  }, timeout: const Timeout(Duration(minutes: 3)));
}
