// Pictures of the signed-out screens at the prototype's phone size.
@Tags(['preview'])
library;

import 'dart:io';

import 'package:adda/screens/auth_screens.dart';
import 'package:adda/screens/chicken_road.dart';
import 'package:adda/screens/games_tab.dart';
import 'package:adda/screens/treasure_slots.dart';
import 'package:adda/screens/lucky77.dart';
import 'package:adda/screens/super_gems.dart';
import 'package:adda/screens/live_round.dart';
import 'package:adda/screens/car_wheel8.dart';
import 'package:adda/screens/fruit_party.dart';
import 'package:adda/screens/crash_live.dart';
import 'package:adda/screens/greedy_live.dart';
import 'package:adda/screens/intro_screen.dart';
import 'package:adda/screens/plus_screen.dart';
import 'package:adda/ui/checkin_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

void main() {
  liveRpcForTests = (fn) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (fn == 'crash_state') {
      return {'phase': 'bet', 'round': 2202, 'now_ms': now, 'fly_ms': now + 5000, 'k': .11, 'coins': 4000000, 'count': 238, 'history': [3.55, 2.93, 1.21, 2.23, 1.30, 12.23, 1.05], 'players': [], 'me': null};
    }
    if (fn == 'crash_podium') return {'top': []};
    return {'phase': 'bet', 'round': 2224, 'now_ms': now, 'bet_until_ms': now + 15000, 'ends_ms': now + 25000, 'coins': 4000000,
      'history': ['watermelon', 'seven', 'mango', 'mango'], 'all_bets': {'seven': 650000, 'watermelon': 800000, 'mango': 350000}, 'my_bets': {}};
  };
  for (final (name, screen) in <(String, Widget)>[('login', const LoginScreen()), ('signup', const SignupScreen()), ('forgot', const ForgotScreen()), ('checkin', const CheckinView(days: [CheckinDay(1, 500, 'claimed'), CheckinDay(2, 750, 'claimed'), CheckinDay(3, 1000, 'claimed'), CheckinDay(4, 1250, 'today'), CheckinDay(5, 1500, 'upcoming'), CheckinDay(6, 1750, 'upcoming'), CheckinDay(7, 2000, 'upcoming')], claimed: false, busy: false, waitText: '')), ('intro', IntroSlides(onDone: () {})), ('plus', const PlusScreen()), ('lucky77', const Lucky77()), ('gems', const SuperGems(preview: '')), ('gems_win', const SuperGems(preview: 'win')), ('gems_big', const SuperGems(preview: 'big')), ('lucky77_big', const Lucky77(previewBig: true)), ('fruit', const FruitParty(minBet: 1000)), ('rocket', const CrashLive()), ('car', const CarWheel8(minBet: 1000)), ('greedy', GreedyLive(preview: {
      'phase': 'bet', 'round': DateTime.now().millisecondsSinceEpoch ~/ 35000, 'now_ms': DateTime.now().millisecondsSinceEpoch,
      'bet_until_ms': DateTime.now().millisecondsSinceEpoch + 20000, 'ends_ms': DateTime.now().millisecondsSinceEpoch + 30000, 'players': 128,
      'all_bets': {'apple': 750000, 'chicken': 250000}, 'my_bets': <String, dynamic>{},
      'history': ['apple', 'fish', 'lemon', 'strawberry', 'mango', 'burger'], 'chests': {'bet': 0, 'win': 0, 'levels': [5000000, 50000000, 250000000], 'opened': []},
    })), ('treasure', TreasureSlots(wallet: ValueNotifier(4000000), rpc: (f, [a]) async => {'free': 0, 'line': 0})), ('games', GamesLobby(coins: 4000000, pool: 20750000, left: 15669, onPlay: (_) {}, onFriends: () {}, onComputer: (_) {}, onWallet: () {}, onJackpot: () {})), ('chicken', ChickenRoad(wallet: ValueNotifier(4000000), rpc: (f, [a]) async => {'game': null, 'history': [{'mult': 1.27}, {'mult': 0}]}))]) {
    testWidgets(name, (t) async {
      SharedPreferences.setMockInitialValues({});
      await _font('Jost', [for (final w in [400, 500, 600, 700, 800, 900]) 'assets/fonts/Jost-$w.ttf']);
      await _font('Cinzel', [for (final w in [600, 700, 800]) 'assets/fonts/Cinzel-$w.ttf']);
      final root = Platform.environment['FLUTTER_ROOT'] ?? '';
      await _font('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
      debugDisableShadows = false;
      t.view.physicalSize = const Size(1170, 2532);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await t.runAsync(() async {
        final ctx = t.element(find.byType(SizedBox).first);
        for (final n in ['greedy_apple', 'greedy_lemon', 'greedy_strawberry', 'greedy_mango', 'greedy_fish', 'greedy_burger', 'greedy_pizza', 'greedy_chicken', 'group_fruit', 'group_pizza']) {
          await precacheImage(AssetImage('assets/games/$n.webp'), ctx);
        }
        for (final n in ['seven', 'bell', 'diamond', 'melon', 'grape', 'mango', 'cherry', 'coin', 'trophy', 'chest1', 'chest2', 'chest3', 'chest4', 'chest5']) {
          await precacheImage(AssetImage('assets/games/l77_$n.webp'), ctx);
        }
        for (final n in ['bg', 'spin', 'm1', 'm2', 'm3', 'm4', 'coins', 'lion', 'ruby', 'sapphire', 'emerald', 'a', 'k', 'q', 'j']) {
          await precacheImage(AssetImage('assets/games/sg_$n.webp'), ctx);
        }
        for (final n in ['bg', 'a-mic', 'a-lock', 'a-gift', 'a-shield18', 'a-av0', 'a-av1', 'a-av2', 'a-av3', 'a-av4', 'a-av5', 'x-check', 'x-checkin', 'x-coin', 'x-coinstack', 'x-luckybag', 'x-chest', 'a-hero1', 'pl-badge', 'pl-chat', 'pl-audio', 'pl-video', 'pl-trans', 'pl-seen', 'pl-ghost', 'x-jcrown', 'g-logo77', 'g-bg-lucky', 'g-bg-rocket', 'g-bg-car', 'g-car-board', 'g-car-black', 'g-car-blue', 'g-car-green', 'g-car-orange', 'g-car-purple', 'g-car-red', 'g-car-white', 'g-car-yellow', 'g-fr-frame', 'g-fr-apple', 'g-fr-kiwi', 'g-fr-lemon', 'g-fr-cherry', 'g-fr-grape', 'g-fr-melon', 'g-fr-orange', 'g-rk-earth', 'g-rk-rocket', 'g-rk-moon', 'g-rk-can0', 'g-rk-can1', 'g-rk-can2', 'g-rk-can3', 'g-ui-auto', 'g-ui-cash', 'g-bg-greedy', 'g-greedyframe', 'g-gcloche', 'g-logogreedy', 'g-chgreen', 'g-chblue', 'g-chnavy', 'g-chpurple', 'g-chred', 'g-chblack', 'g-ui-trophy', 'g-ui-hist', 'g-ui-coins', 'g-wheel77', 'g-l77', 'g-lmelon', 'g-lgrape', 'g-bg-slots', 'g-slotframe', 'g-logoslots', 'g-schest', 'g-swild', 'g-scompass', 'g-spistol', 'g-sswords', 'g-smap', 'x-coin', 'g-t-rocket', 'g-gcloche', 'g-ck-idle', 'g-l77', 'g-fr-straw', 'g-schest', 'g-ck-grass', 'g-ck-lane', 'g-ck-lock', 'g-ui-coins', 'g-ui-snd', 'g-ui-trophy', 'g-ui-rules', 'g-ui-minus', 'g-ui-plus', 'g-ui-play']) {
          await precacheImage(AssetImage('assets/ui/$n.webp'), ctx);
        }
      });
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Jost', useMaterial3: true), home: screen));
      await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/$name.png'));
      if (name == 'lucky77') {
        await t.tap(find.byIcon(Icons.info_outline));
        await t.pump(const Duration(milliseconds: 300));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/lucky77_pay.png'));
      }
      if (name == 'gems') {
        await t.tap(find.byIcon(Icons.question_mark));
        await t.pump(const Duration(milliseconds: 300));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('preview_ui/gems_pay.png'));
      }
      await t.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });
  }
}
