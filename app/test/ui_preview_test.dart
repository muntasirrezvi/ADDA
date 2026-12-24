// Renders the redesigned Home (the real widgets, fixed sample data) at the prototype's phone size.
//   flutter test --update-goldens test/ui_preview_test.dart
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/day.dart';
import 'package:adda/screens/me_page.dart';
import 'package:adda/theme.dart';
import 'package:adda/ui/home_view.dart';
import 'package:adda/widgets/common.dart' show GoldButton, EmptyState;
import 'package:adda/ui/nav.dart';
import 'package:adda/ui/room_view.dart';
import 'package:adda/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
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

Face _face(int i) => (size) => ClipOval(child: Image(image: FileImage(File('test/ui_fixtures/av${i % 6}.webp')), width: size, height: size, fit: BoxFit.cover));

void main() {
  testWidgets('home', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    await _font('Cinzel', [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);

    // tests draw shadows as solid blocks unless told not to
    debugDisableShadows = false;
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final n in ['bg', 'mic', 'gems', 'star', 'trophy', 'check', 'checkin', 'shieldfam', 'bag', 'diamond', 'rk-podium', 'rk-f1', 'rk-f2', 'rk-f3', 'i-home', 'i-play', 'i-game', 'i-msg', 'i-user', 'i-search', 'i-bell', 'i-plus']) {
        await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
      }
      for (var i = 0; i < 6; i++) {
        await precacheImage(FileImage(File('test/ui_fixtures/av$i.webp')), ctx);
      }
    });

    RoomTile room(int id, String name, String owner, String lang, String n, String tag, int f, {bool locked = false}) =>
        RoomTile(id: id, name: name, owner: owner, language: lang, count: n, tag: tag, locked: locked, face: _face(f), others: [_face(f + 1), _face(f + 2), _face(f + 3)]);

    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Jost', useMaterial3: true),
        home: Scaffold(
          extendBody: true,
          body: Stack(children: [
            Positioned.fill(
              child: HomeView(
                coins: '4M',
                unread: true,
                slides: const [
                  Slide(tag: 'RECHARGE EVENT', title: 'Recharge today, open free chests', button: 'Recharge now', colors: [Color(0xFF3A2208), Color(0xFF9B6B1F), Color(0xFFFFD98A)], shadow: U.gold, art: 'assets/ui/gems.webp'),
                  Slide(tag: 'NEW · PK BATTLE', title: 'Team up and win double gifts', button: 'Start a PK', colors: [Color(0xFF3A0F2A), Color(0xFFC2185B), Color(0xFFFF8A5C)], shadow: U.ruby, art: 'assets/ui/star.webp'),
                  Slide(tag: 'WEEKEND GALA · LIVE NOW', title: 'Top gifters win the Royal Carriage', button: 'Join the party', colors: [Color(0xFF2B1640), Color(0xFF5B2C86), Color(0xFFC48A3A)], shadow: Color(0xFF7C4DFF), art: 'assets/ui/mic.webp'),
                ],
                quick: const [
                  Quick('assets/ui/trophy.webp', 'Ranking', null),
                  Quick('assets/ui/check.webp', 'Tasks', null),
                  Quick('assets/ui/checkin.webp', 'Check-in', null),
                  Quick('assets/ui/shieldfam.webp', 'Family', null),
                  Quick('assets/ui/bag.webp', 'Store', null),
                ],
                stars: [Star('Nadia', '2.1M', _face(0)), Star('Aria', '1.4M', _face(2)), Star('Omar', '1.2M', _face(1))],
                live: [LiveFace('Nadia', _face(0), null), LiveFace('Omar', _face(1), null), LiveFace('Aria', _face(2), null), LiveFace('Sameer', _face(3), null)],
                tabs: const ['Popular', 'New', 'Following', 'Bangla', 'Arabic', 'Music'],
                tab: 0,
                onTab: (_) {},
                emptyText: '',
                rooms: [
                  room(0, 'Midnight Adda', 'Nadia', 'Bangla', '1.2K', 'Music', 0),
                  room(1, 'Dubai Majlis', 'Omar', 'Arabic', '860', 'Chat', 1),
                  room(2, 'Lofi & Chill', 'Aria', 'English', '412', 'Music', 2),
                  room(3, 'Shayari Raat', 'Sameer', 'Hindi', '298', 'Poetry', 3, locked: true),
                  room(4, 'K-Pop Party', 'Layla', 'English', '1.9K', 'Party', 4),
                  room(5, 'Study With Me', 'Kenji', 'English', '640', 'Study', 5),
                ],
              ),
            ),
            Positioned(right: 18, bottom: 104, child: GoLiveButton(onTap: () {})),
          ]),
          bottomNavigationBar: AddaNav(index: 0, onTap: (_) {}),
        ),
      ));
    });

    Future<void> shot(String name) async {
      await t.pump(const Duration(milliseconds: 100));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
    }

    await shot('home_top');
    final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(780);
    await t.pump(const Duration(milliseconds: 100));
    await shot('home_rooms');

    // a small phone must not overflow
    t.view.physicalSize = const Size(960, 1920);
    scroll.position.jumpTo(0);
    await t.pump(const Duration(milliseconds: 100));
    await shot('home_small');
    await t.pumpWidget(const SizedBox());
    debugDisableShadows = true;
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('room', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    await _font('Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    debugDisableShadows = false;
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final n in ['room-bg', 'wing', 'eye', 'chest', 'luckybag', 'dice', 'i-plus', 'i-down', 'i-power', 'i-mic', 'i-micoff', 'i-game', 'i-smile', 'i-heart', 'i-more', 'i-gift', 'i-lock', 'i-sound']) {
        await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
      }
      for (var i = 0; i < 6; i++) {
        await precacheImage(FileImage(File('test/ui_fixtures/av$i.webp')), ctx);
      }
    });

    Widget seat(int n, String? name, String count, {double size = 46, bool mic = true, bool host = false, bool locked = false}) => SeatTile(
          hostPill: host,
          photo: SizedBox(
            width: size + 18,
            height: size + 18,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              if (name == null) EmptySeat(size: size + 6, locked: locked) else SeatRing(size: size + 6, colors: host ? hostRing : seatRing(n), host: host, child: _face(n)(size)),
              if (name != null) Positioned(right: 3, bottom: 3, child: MicBadge(on: mic)),
            ]),
          ),
          name: Text(name ?? 'No.$n', style: jost(host ? 12 : 11, name == null ? FontWeight.w700 : FontWeight.w800, name == null ? U.mute : U.ink, 1.3)),
          count: name == null ? null : Text('🔥 $count', style: jost(9, FontWeight.w800, const Color(0xFFFFD166), 1.25)),
        );

    Widget chip(String text, List<Color> c, Color fg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(gradient: LinearGradient(colors: c), borderRadius: BorderRadius.circular(5)),
          child: Text(text, style: jost(8, FontWeight.w800, fg, 1.5)),
        );
    Widget say(int i, String name, int level, String body) => ChatBubble(face: _face(i)(28), name: name, body: body, badges: [chip('Lv $level', const [Color(0xFF7FD3FF), Color(0xFF3D5AD6)], Colors.white)]);
    Widget side(String label, String pic, List<Color> c, Color glow, {double size = 42, double w = 30}) =>
        SideButton(label: label, colors: c, glow: glow, size: size, child: Image.asset('assets/ui/$pic.webp', width: w, height: w));

    final cells = [
      seat(1, 'Omar', '12.4K'), seat(2, 'Aria', '8.1K', mic: false), seat(3, 'Sameer', '6.6K'), seat(4, 'Layla', '3.2K', mic: false),
      seat(5, 'Kenji', '1.9K', mic: false), seat(6, 'Tania', '980'), seat(7, null, ''), seat(8, null, '', locked: true),
    ];

    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Jost', fontFamilyFallback: const ['Emoji'], useMaterial3: true),
        home: Scaffold(
          body: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/ui/room-bg.webp', fit: BoxFit.cover),
            RoomView(
              header: RoomHeader(
                name: 'Midnight Adda',
                id: '102938',
                listeners: '1.2K',
                onFollow: () {},
                top: TopGifters(faces: [_face(1)(26), _face(3)(26), _face(2)(26)], label: 'Top'),
                onMinimise: () {},
                onLeave: () {},
              ),
              banners: const [NoticeBar('Weekend Gala tonight 10 PM · Be kind, no spam'), SizedBox(height: 8)],
              stage: Stack(children: [
                Positioned(left: 8, top: 0, child: side('Sound', 'i-sound', const [Color(0xFF8E7CC8), Color(0xFF34205A)], const Color(0xFF7C4DFF), size: 38, w: 18)),
                SizedBox(
                  width: double.infinity,
                  child: Column(children: [
                    HostWings(child: seat(0, 'Nadia', '48.2K', size: 72, host: true)),
                    for (var r = 0; r < 2; r++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: SizedBox(
                          height: 91,
                          child: OverflowBox(
                            maxHeight: double.infinity,
                            alignment: Alignment.topCenter,
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var c = 0; c < 4; c++) Expanded(child: cells[r * 4 + c])]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ]),
              chat: ListView(padding: const EdgeInsets.fromLTRB(12, 14, 68, 6), reverse: true, children: [
                say(3, 'Sameer', 27, 'Your voice is so good 👏'),
                say(1, 'Omar', 33, 'Who is joining PK tonight?'),
                say(5, 'Tania', 9, 'Salam from Dubai'),
              ]),
              bar: RoomBar(mic: const RoundGlassButton(icon: 'i-mic'), onSay: () {}, onGames: () {}, onEmoji: () {}, onLike: () {}, onMore: () {}, onGift: () {}),
              right: [
                side('Treasure', 'chest', const [Color(0xFFFFE3A0), Color(0xFFA8792F)], U.gold),
                side('Lucky bag', 'luckybag', const [Color(0xFFFF8A8A), Color(0xFFB0154A)], U.ruby),
                side('Games', 'dice', const [Color(0xFFC6B8FF), Color(0xFF5B3A8C)], const Color(0xFF7C4DFF), w: 28),
              ],
            ),
          ]),
        ),
      ));
    });

    Future<void> shot(String name) async {
      await t.pump(const Duration(milliseconds: 100));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
    }

    await shot('room');
    // a small phone must not overflow
    t.view.physicalSize = const Size(960, 1920);
    await shot('room_small');
    await t.pumpWidget(const SizedBox());
    debugDisableShadows = true;
  }, timeout: const Timeout(Duration(minutes: 3)));

  // the shared look every other screen gets from the theme
  testWidgets('theme', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    debugDisableShadows = false;
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(title: const Text('Wallet'), bottom: const TabBar(tabs: [Tab(text: 'Coins'), Tab(text: 'Diamonds'), Tab(text: 'History')])),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Card(child: Column(children: [ListTile(leading: Icon(Icons.wallet), title: Text('Balance'), subtitle: Text('12,500 coins'), trailing: Icon(Icons.chevron_right))])),
            const SizedBox(height: 12),
            const TextField(decoration: InputDecoration(labelText: 'Amount')),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [ChoiceChip(label: const Text('bKash'), selected: true, onSelected: (_) {}), ChoiceChip(label: const Text('Nagad'), selected: false, onSelected: (_) {})]),
            SwitchListTile(value: true, onChanged: (_) {}, title: const Text('Notifications')),
            GoldButton(label: 'Buy coins', onTap: () {}),
            const SizedBox(height: 10),
            FilledButton(onPressed: () {}, child: const Text('Continue')),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
            const EmptyState('No history yet'),
          ]),
        ),
      ),
    ));
    await t.pump(const Duration(seconds: 1));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/theme.png'));
    debugDisableShadows = true;
  });

  // Day: home cards, someone's day, and writing a text day
  testWidgets('day', (t) async {
    await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    await _font('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    debugDisableShadows = false;
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    // phone plugins do not exist in a test
    for (final c in ['plugins.flutter.io/path_provider', 'com.llfbandit.app_links/events', 'com.llfbandit.app_links/messages']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => c.contains('path') ? Directory.systemTemp.path : null);
    }
    await t.runAsync(() => Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'preview'));

    Map<String, dynamic> item(int id, String user, String name, String text, int bg, {bool seen = false}) =>
        {'id': id, 'user_id': user, 'username': name, 'kind': 'txt', 'body': text, 'bg': bg, 'caption': '', 'audience': 'all', 'seen': seen, 'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String()};
    Days.items.value = [item(1, 'u1', 'Nadia', 'Weekend adda tonight at 9', 0), item(2, 'u2', 'Arif', 'New family room is open', 1, seen: true), item(3, 'u3', 'Mim', 'Good morning', 3)];

    Future<void> shot(Widget home, String name) async {
      await t.runAsync(() async {
        await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: home));
        final ctx = t.element(find.byType(Scaffold).first);
        for (final n in ['dy-add', 'dy-like', 'dy-photo', 'dy-text']) {
          await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
        }
        for (final n in ['rose', 'coffee', 'kiss', 'teddy']) {
          await precacheImage(AssetImage('assets/gifts/$n.webp'), ctx);
        }
      });
      await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
    }

    await shot(const Scaffold(body: Center(child: DayCards())), 'day_cards');
    await shot(const DayViewer(people: ['u1', 'u3'], start: 0), 'day_view');
    await t.pumpWidget(const SizedBox());
    await shot(const DayComposer(kind: 'txt'), 'day_write');
    await t.pumpWidget(const SizedBox());
    debugDisableShadows = true;
  });

  testWidgets('me', (t) async {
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
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() async {
      final ctx = t.element(find.byType(SizedBox).first);
      for (final dir in ['assets/ui', 'assets/store']) {
        for (final f in Directory(dir).listSync().whereType<File>()) {
          final n = f.path.split('/').last;
          if (dir == 'assets/ui' && !RegExp(r'^(x-|me-|lv-|pl-badge|bag|diamond)').hasMatch(n)) continue;
          if (!n.endsWith('.webp') && !n.endsWith('.png')) continue;
          await precacheImage(AssetImage(f.path), ctx, onError: (_, __) {});
        }
      }
    });
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: Scaffold(body: page)));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/me.png'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    t.takeException();
    debugDisableShadows = true;
  });
}
