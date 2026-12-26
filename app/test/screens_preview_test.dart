// Lays out every screen on a small phone and reports anything that sticks out.
// There is no server in a test, so screens show their loading or empty state.
@Tags(['preview'])
library;

import 'package:adda/screens/visitors_screen.dart';
import 'package:adda/widgets/medals.dart';
import 'dart:async';
import 'dart:io';

import 'package:adda/screens/agent_desk.dart';
import 'package:adda/screens/auth_screens.dart';
import 'package:adda/screens/bd_screen.dart';
import 'package:adda/screens/help_screen.dart';
import 'package:adda/ui/search.dart';
import 'package:adda/screens/create_room.dart';
import 'package:adda/screens/meme.dart';
import 'package:adda/screens/avatar_studio.dart';
import 'package:adda/screens/badge_wall.dart';
import 'package:adda/screens/cp_screen.dart';
import 'package:adda/screens/diamond_tasks.dart';
import 'package:adda/screens/events_screen.dart';
import 'package:adda/screens/family_new.dart';
import 'package:adda/screens/family_screen.dart';
import 'package:adda/screens/gift_wall.dart';
import 'package:adda/screens/history_screen.dart';
import 'package:adda/screens/home_screen.dart';
import 'package:adda/screens/host_center.dart';
import 'package:adda/screens/host_salary.dart';
import 'package:adda/screens/inbox_screen.dart';
import 'package:adda/screens/leaderboard_screen.dart';
import 'package:adda/screens/level_wealth.dart';
import 'package:adda/screens/mod_panel.dart';
import 'package:adda/screens/moments_screen.dart';
import 'package:adda/screens/plus_screen.dart';
import 'package:adda/screens/post_create.dart';
import 'package:adda/screens/profile_screen.dart';
import 'package:adda/screens/ranking_jackpot.dart';
import 'package:adda/screens/reel_menu.dart';
import 'package:adda/screens/social_vip.dart';
import 'package:adda/screens/store_screen.dart';
import 'package:adda/screens/tasks_screen.dart';
import 'package:adda/screens/wallet_screen.dart';
import 'package:adda/screens/wallet_tools.dart';
import 'package:adda/screens/withdraw_screen.dart';
import 'package:adda/theme.dart';
import 'package:adda/ui/fit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    for (final c in ['plugins.flutter.io/path_provider', 'com.llfbandit.app_links/events', 'com.llfbandit.app_links/messages']) {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => c.contains('path') ? Directory.systemTemp.path : null);
    }
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'preview');
    for (final f in {'Jost': [400, 500, 600, 700, 800, 900], 'Cinzel': [600, 700, 800]}.entries) {
      final font = FontLoader(f.key);
      for (final w in f.value) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/${f.key}-$w.ttf').readAsBytesSync())));
      }
      await font.load();
    }
  });

  final screens = <(String, Widget Function())>[
    ('BdScreen', () => BdScreen()),
    ('HelpScreen', () => HelpScreen()),
    ('SearchScreen', () => SearchScreen(rooms: [{'id': 1, 'name': 'Midnight Adda with a very long room name', 'owner_name': 'Nadia', 'language': 'English', 'topic': 'Talk'}])),
    ('RoomEditor', () => RoomEditor()),
    ('MemeScreen', () => MemeScreen()),
    // proves the check itself catches something that sticks out
    ('selfcheck', () => const Scaffold(body: Row(children: [SizedBox(width: 900, height: 10)]))),
    ('AgentDeskScreen', () => AgentDeskScreen()),
    ('LoginScreen', () => LoginScreen()),
    ('SignupScreen', () => SignupScreen()),
    ('ForgotScreen', () => ForgotScreen()),
    ('LevelGuideScreen', () => LevelGuideScreen()),
    ('CpScreen', () => CpScreen()),
    ('DiamondTasksScreen', () => DiamondTasksScreen()),
    ('TasksScreen', () => TasksScreen()),
    ('WheelScreen', () => WheelScreen()),
    ('RechargeEventScreen', () => RechargeEventScreen()),
    ('FamilyScreen', () => FamilyScreen()),
    ('GiftWallScreen', () => GiftWallScreen(userId: 'u1')),
    ('HistoryScreen', () => HistoryScreen()),
    ('HomeScreen', () => HomeScreen()),
    ('HostSalaryScreen', () => HostSalaryScreen()),
    ('InboxScreen', () => InboxScreen()),
    ('ChatScreen', () => ChatScreen(userId: 'u1')),
    ('NotificationsScreen', () => NotificationsScreen()),
    ('LeaderboardScreen', () => LeaderboardScreen()),
    ('LevelWealthScreen', () => LevelWealthScreen()),
    ('HostCenterScreen', () => HostCenterScreen()),
    ('FamilyNewScreen', () => FamilyNewScreen()),
    ('MedalsScreen', () => MedalsScreen(userId: 'me')),
    ('ModPanelScreen', () => ModPanelScreen()),
    ('MomentsScreen', () => MomentsScreen(active: false)),
    ('PlusScreen', () => PlusScreen()),
    ('PostCreateScreen', () => PostCreateScreen(photo: false)),
    ('MeScreen', () => MeScreen()),
    ('ProfileScreen', () => ProfileScreen(userId: 'u1')),
    ('EditProfileScreen', () => EditProfileScreen()),
    ('RankingJackpotScreen', () => RankingJackpotScreen()),
    ('SavedReelsScreen', () => SavedReelsScreen()),
    ('PremiumScreen', () => PremiumScreen()),
    ('VisitorsScreen', () => VisitorsScreen()),
    ('ReferralScreen', () => ReferralScreen()),
    ('StoreScreen', () => StoreScreen()),
    ('WalletScreen', () => WalletScreen()),
    ('TopupHistoryScreen', () => TopupHistoryScreen()),
    ('SendScreen', () => SendScreen()),
    ('ExchangeScreen', () => ExchangeScreen()),
    ('EarningsScreen', () => EarningsScreen()),
    ('AvatarStudio', () => AvatarStudio()),
  ];

  for (final s in screens) {
    testWidgets('fits ${s.$1}', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final out = <String>[];
      final old = FlutterError.onError;
      // only "something sticks out" matters here; missing server and plugins are expected
      FlutterError.onError = (d) {
        final text = d.toString();
        if (!text.contains('overflowed')) return;
        final line = text.split('\n').where((l) => l.contains('overflowed') || l.contains('.dart:')).take(3).join(' | ');
        if (!out.contains(line)) {
          out.add(line);
          stdout.writeln('OVERFLOW ${s.$1}: $line');
        }
      };
      // there is no server here: a screen's failed requests must not fail the layout check
      Future<void>? shown;
      runZonedGuarded(() {
        shown = t.pumpWidget(MaterialApp(theme: buildTheme(), builder: (_, c) => FitScreen(child: c!), home: s.$2()));
      }, (e, _) {});
      await shown;
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      await t.pumpWidget(const SizedBox());
      // closing a live channel starts a late "disconnect" timer; let every such timer run out
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(seconds: 60));
      }
      FlutterError.onError = old;
      t.takeException();
    }, timeout: const Timeout(Duration(seconds: 40)));
  }
}
