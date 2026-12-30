// Every screen with real data from a local backend, at the prototype's phone size, so the two can be
// put side by side. Needs API_URL and ANON_KEY (see .github/workflows/ui-preview.yml).
@Tags(['shots'])
library;

import 'package:adda/screens/visitors_screen.dart';
import 'package:adda/screens/people_screen.dart';
import 'dart:async';
import 'package:adda/services/background.dart';
import 'dart:io';

import 'package:adda/screens/agent_desk.dart';
import 'package:adda/screens/auth_screens.dart';
import 'package:adda/screens/avatar_studio.dart';
import 'package:adda/screens/badge_wall.dart';
import 'package:adda/screens/bd_screen.dart';
import 'package:adda/screens/cp_screen.dart';
import 'package:adda/screens/create_room.dart';
import 'package:adda/screens/diamond_tasks.dart';
import 'package:adda/screens/events_screen.dart';
import 'package:adda/screens/family_new.dart';
import 'package:adda/screens/family_screen.dart';
import 'package:adda/screens/gala_screen.dart';
import 'package:adda/screens/games_tab.dart';
import 'package:adda/screens/games.dart';
import 'package:adda/screens/gift_wall.dart';
import 'package:adda/screens/moments_screen.dart';
import 'package:adda/screens/help_screen.dart';
import 'package:adda/screens/history_screen.dart';
import 'package:adda/screens/host_center.dart';
import 'package:adda/screens/host_salary.dart';
import 'package:adda/screens/inbox_screen.dart';
import 'package:adda/screens/leaderboard_screen.dart';
import 'package:adda/screens/legal_screen.dart';
import 'package:adda/screens/level_wealth.dart';
import 'package:adda/screens/meme.dart';
import 'package:adda/screens/mod_panel.dart';
import 'package:adda/screens/plus_screen.dart';
import 'package:adda/screens/post_create.dart';
import 'package:adda/screens/profile_screen.dart';
import 'package:adda/screens/ranking_jackpot.dart';
import 'package:adda/screens/reel_menu.dart';
import 'package:adda/screens/room_screen.dart';
import 'package:adda/screens/room_settings.dart';
import 'package:adda/screens/shell.dart';
import 'package:adda/screens/social_vip.dart';
import 'package:adda/screens/store_screen.dart';
import 'package:adda/screens/support_screen.dart';
import 'package:adda/screens/tasks_screen.dart';
import 'package:adda/screens/wallet_screen.dart';
import 'package:adda/screens/wallet_tools.dart';
import 'package:adda/screens/withdraw_screen.dart';
import 'package:adda/services/api.dart';
import 'package:adda/theme.dart';
import 'package:adda/ui/fit.dart';
import 'package:adda/ui/search.dart';
import 'package:adda/widgets/common.dart' show previewAvatar;
import 'package:adda/widgets/medals.dart';
import 'package:adda/screens/report_screen.dart';
import 'package:adda/ui/backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final url = Platform.environment['API_URL'] ?? '';
  final key = Platform.environment['ANON_KEY'] ?? '';
  if (url.isEmpty) return;

  setUpAll(() async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // talk to the local backend for real
    for (final c in ['plugins.flutter.io/path_provider', 'com.llfbandit.app_links/events', 'com.llfbandit.app_links/messages', 'com.llfbandit.record/messages']) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => c.contains('path') ? Directory.systemTemp.path : null);
    }
    SharedPreferences.setMockInitialValues({'bg_voice_always': true});
    await BackgroundAudio.init();
    await Supabase.initialize(url: url, anonKey: key);
    await db.auth.signInWithPassword(email: 'rezvi@adda.test', password: 'preview123');
    await App.i.loadSettings();
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    for (final f in {
      'Jost': [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf'],
      'Cinzel': [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf'],
      'MaterialIcons': ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'],
    }.entries) {
      final font = FontLoader(f.key);
      for (final path in f.value) {
        if (File(path).existsSync()) font.addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
      }
      await font.load();
    }
    previewAvatar = (src) {
      final n = int.tryParse(RegExp(r'seed=adda(\d+)').firstMatch(src)?.group(1) ?? '') ?? 0;
      return FileImage(File('test/ui_fixtures/av${n % 6}.webp'));
    };
  });

  Future<int> room(String name) async => ((await db.from('rooms').select('id').eq('name', name).single())['id'] as num).toInt();
  Future<String> user(String name) async => (await db.from('profiles').select('id').eq('username', name).single())['id'] as String;

  // name matches the prototype's screen id, so the pictures pair up
  final screens = <(String, Future<Widget> Function())>[
    ('home', () async => const Shell()),
    ('room', () async => RoomScreen(roomId: await room('Midnight Adda'))),
    ('login', () async => const LoginScreen()),
    ('signup', () async => const SignupScreen()),
    ('forgot', () async => const ForgotScreen()),
    ('me', () async => MeScreen()),
    ('profile', () async => ProfileScreen(userId: await user('Nadia'))),
    ('editp', () async => EditProfileScreen()),
    ('settings', () async => SettingsScreen()),
    ('report', () async => ReportScreen(userId: await user('Nadia'))),
    ('appeal', () async => const ReportScreen(appeal: true)),
    ('high3d', () async => highSceneAt(3)),
    ('inbox', () async => InboxScreen()),
    ('chat', () async => ChatScreen(userId: await user('Nadia'))),
    ('notif', () async => NotificationsScreen()),
    ('search', () async => SearchScreen(rooms: const [])),
    ('games', () async => GamesTab(openRooms: () {})),
    ('reels', () async => const MomentsScreen(active: true)),
    ('create', () async => RoomEditor()),
    ('roomset', () async {
      final r = Map<String, dynamic>.from(await db.from('rooms').select('id, name, owner_id, theme, mics, cover_url, locked').eq('id', await room('Midnight Adda')).single());
      Future<void> none() async {}
      return RoomSettingsScreen(a: RoomSettingsActions(
        room: () => r, isOwner: true, isAdmin: true, freeMic: () => true,
        onAdmins: none, onPassword: none, onNotice: none, onPk: none, onStats: none, onInvite: none, onClose: none, onMore: none,
        onTheme: (_) async => false, onSeats: (_) async => false, onFreeMic: (_) async {}, onMuteAll: (_) async => false, onGallery: none,
      ));
    }),
    ('store', () async => StoreScreen()),
    ('sid', () async => const SpecialIdScreen()),
    ('wallet', () async => WalletScreen()),
    ('history', () async => HistoryScreen()),
    ('earn', () async => EarningsScreen()),
    ('plus', () async => PlusScreen()),
    ('vip', () async => PremiumScreen()),
    ('visitors', () async => VisitorsScreen()),
    ('fans', () async => const PeopleScreen()),
    ('invite', () async => ReferralScreen()),
    ('tasks', () async => TasksScreen()),
    ('rank', () async => LeaderboardScreen()),
    ('event', () async => const GalaScreen()),
    ('recharge', () async => RechargeEventScreen()),
    ('family', () async => FamilyScreen()),
    ('famnew', () async => FamilyNewScreen()),
    ('giftwall', () async => GiftWallScreen(userId: await user('Rezvi'))),
    ('cp', () async => CpScreen()),
    ('levels', () async => LevelWealthScreen()),
    ('lvrew', () async => const LevelRewardsScreen()),
    ('medals', () async => MedalsScreen(userId: await user('Rezvi'))),
    ('help', () async => HelpScreen()),
    ('support', () async => SupportScreen()),
    ('terms', () async => const LegalScreen(terms: true)),
    ('meme', () async => MemeScreen()),
    ('upload', () async => PostCreateScreen(photo: false)),
    ('agent', () async => AgentDeskScreen()),
    ('host', () async => HostCenterScreen()),
    ('hostsalary', () async => HostSalaryScreen()),
    ('bd', () async => BdScreen()),
    ('mod', () async => ModPanelScreen()),
    ('diamond', () async => DiamondTasksScreen()),
    ('wheel', () async => WheelScreen()),
    ('rankjackpot', () async => RankingJackpotScreen()),
    ('saved', () async => SavedReelsScreen()),
    ('send', () async => SendScreen()),
    ('exchange', () async => ExchangeScreen()),
    ('topups', () async => TopupHistoryScreen()),
    ('avatar', () async => AvatarStudio()),
    // games, named as in the prototype
    for (final g in const {'rocket': 'crash', 'greedy': 'greedy', 'lucky': 'slots777', 'slots': 'treasure', 'chicken': 'chicken', 'fruit': 'fruit', 'car': 'car8'}.entries)
      (g.key, () async => luckyGames.firstWhere((x) => x.key == g.value).open(10000, null)),
    // Ludo, Carrom, 29, Rang Cards and Hazari run the prototype's own page in a web view (no picture in tests)
  ];

  for (final s in screens) {
    testWidgets(s.$1, (t) async {
      HttpOverrides.global = null;
      debugDisableShadows = false;
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      t.view.padding = const FakeViewPadding();
      addTearDown(t.view.reset);
      final old = FlutterError.onError;
      FlutterError.onError = (d) => stdout.writeln('NOTE ${s.$1}: ${d.exceptionAsString().split('\n').first}');
      await t.runAsync(() async {
        await App.i.loadMe().catchError((Object e) => stdout.writeln('NOTE loadMe: $e'));
        final home = await s.$2();
        // pushed on top of a blank page, so screens show their back button as they do in the app
        final nav = GlobalKey<NavigatorState>();
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          navigatorKey: nav,
          builder: (_, c) => FitScreen(child: c!),
          home: const SizedBox(),
        ));
        final root = s.$1 == 'home' || s.$1 == 'login';
        unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => home)));
        if (root) await t.pump();
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await t.pump(const Duration(milliseconds: 100));
          // the daily check-in opens by itself on Home the first time: close it
          if (s.$1 == 'home' && i == 15 && find.text('Daily check-in').evaluate().isNotEmpty) nav.currentState!.pop();
        }
      });
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/shots/${s.$1}.png'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 60));
      FlutterError.onError = old;
      debugDisableShadows = true;
      t.takeException();
    }, timeout: const Timeout(Duration(seconds: 60)));
  }
}
