import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/account_gates.dart';
import 'screens/auth_screens.dart';
import 'screens/shell.dart';
import 'screens/terms_consent.dart';
import 'services/active_room.dart';
import 'services/api.dart';
import 'services/background.dart';
import 'services/errors.dart';
import 'services/presence.dart';
import 'dart:io' show Platform;

import 'screens/wallet_screen.dart' show PlayBilling;
import 'services/calls.dart';
import 'services/tour.dart';
import 'theme.dart';
import 'widgets/room_bubble.dart';
import 'widgets/global_banners.dart';
import 'widgets/svga_player.dart' show SvgaMovie;

final navKey = GlobalKey<NavigatorState>();

/// Android says memory is low: let go of kept animations and pictures before it closes the app.
class _LowMemory with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() {
    SvgaMovie.clearCache();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // keep decoded pictures under ~80 MB (default 100 MB); old phones were closing the app for memory
  PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
  WidgetsBinding.instance.addObserver(_LowMemory());
  // keep the screen on while the app is open (rooms, talking, games); Android lets it sleep again when the app is closed
  unawaited(WakelockPlus.enable().catchError((_) {}));
  // app sounds mix with other audio and never take it over, so opening Adda during a phone /
  // Messenger / WhatsApp call does not cut that call. Only taking a seat in a room uses the mic.
  unawaited(AudioSession.instance.then((s) => s.configure(const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.ambient,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.mixWithOthers,
        androidAudioAttributes: AndroidAudioAttributes(contentType: AndroidAudioContentType.sonification, usage: AndroidAudioUsage.game),
        androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        androidWillPauseWhenDucked: false,
      ))).catchError((_) {}));
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light));
  if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
    runApp(const _MissingConfig());
    return;
  }
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  ErrorReporter.install();
  // "Remember me" was unticked at the last sign-in: start signed out on a fresh launch
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(rememberKey) == false && db.auth.currentSession != null) {
      await db.auth.signOut(scope: SignOutScope.local);
    }
  } catch (_) {}
  // test builds only: sign in automatically (both values are empty in the real app)
  const autoEmail = String.fromEnvironment('AUTO_LOGIN_EMAIL');
  const autoPass = String.fromEnvironment('AUTO_LOGIN_PASSWORD');
  if (autoEmail.isNotEmpty && db.auth.currentSession == null) {
    try {
      await db.auth.signInWithPassword(email: autoEmail, password: autoPass);
    } catch (e) {
      debugPrint('ADDA auto login failed: $e');
    }
  }
  try {
    await App.i.loadSettings();
  } catch (e, st) {
    ErrorReporter.report(e, st, where: 'loadSettings');
  }
  try {
    await BackgroundAudio.init();
  } catch (e, st) {
    ErrorReporter.report(e, st, where: 'BackgroundAudio.init');
  }
  runApp(const AddaApp());
  Future.delayed(const Duration(seconds: 4), ErrorReporter.reportLastExit);
}

class AddaApp extends StatelessWidget {
  const AddaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Adda',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        navigatorKey: navKey,
        home: const AuthGate(),
        // the minimised-room bubble floats above every screen
        // the minimised-room bubble floats above every screen. Text follows the phone's font size,
        // but within limits so no screen breaks on very large or very small settings.
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: .85, maxScaleFactor: 1.2)),
            child: Stack(fit: StackFit.expand, children: [child ?? const SizedBox(), RoomBubble(navigator: navKey), GlobalBanners(navigator: navKey)]),
          );
        },
      );
}

/// Shows sign-in or the app, and keeps the profile loaded.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  static bool _toured = false;
  StreamSubscription<AuthState>? _sub;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = db.auth.onAuthStateChange.listen((s) {
      // a fresh token was just made by the server: its "issued at" is the server's clock right now
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.tokenRefreshed) _checkClock(s.session);
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.initialSession || s.event == AuthChangeEvent.signedOut) _boot();
    });
  }

  /// How far the phone's clock is off (seconds, + = phone is ahead), or null when it is fine.
  /// A phone whose time is wrong by more than a few minutes sees every sign-in token as already
  /// expired: the app then asks for a new token again and again (hundreds a minute), the server
  /// blocks it, messages fail with "permission denied" and the user is thrown out to the login.
  int? _clockOff;
  static bool _clockReported = false;

  void _checkClock(Session? s) {
    final t = s?.accessToken;
    if (t == null) return;
    try {
      final p = t.split('.');
      final m = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(p[1])))) as Map;
      final iat = (m['iat'] as num?)?.toInt();
      if (iat == null) return;
      final off = DateTime.now().millisecondsSinceEpoch ~/ 1000 - iat;
      final bad = off.abs() > 300 ? off : null;
      final was = _clockOff;
      if (bad != _clockOff && mounted) setState(() => _clockOff = bad);
      if (was != null && bad == null) unawaited(_boot()); // time fixed: start everything again
      if (bad != null) {
        // stop everything that talks to the server until the time is fixed, so the loop stops
        CallService.i.stop();
        OnlineStatus.stop();
        // tell us once (each report is itself a request, so never in a loop)
        if (!_clockReported) {
          _clockReported = true;
          ErrorReporter.report(Exception('phone clock off by ${bad}s'), null, where: 'clock');
        }
      }
    } catch (_) {}
  }

  Future<void> _boot() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (db.auth.currentSession != null) {
        await App.i.loadMe();
        CallService.i.start(navKey);
        OnlineStatus.start();
        if (Platform.isAndroid && App.i.flag('pay_play_enabled')) PlayBilling.i.start(); // finish purchases interrupted last time
      } else {
        CallService.i.stop();
        OnlineStatus.stop();
      }
    } catch (e) {
      _error = errText(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // online status follows the app being open; the room pauses itself if background voice is not allowed
    if (state == AppLifecycleState.resumed) unawaited(WakelockPlus.enable().catchError((_) {}));
    // maintenance can be switched on or off while the app is in the background
    if (state == AppLifecycleState.resumed) unawaited(_reloadSettings());
    if (state == AppLifecycleState.resumed && db.auth.currentSession != null) {
      unawaited(App.i.renewIfStale());
      OnlineStatus.start();
    } else if (state == AppLifecycleState.paused) {
      OnlineStatus.stop();
    }
    ActiveRoom.onLifecycle(state);
  }

  Future<void> _reloadSettings() async {
    final was = App.i.flag('maintenance');
    await App.i.loadSettings();
    if (mounted && was != App.i.flag('maintenance')) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // maintenance: everyone sees the maintenance screen except staff (admin, superintendent, BD, moderator), who can test the app
    final staff = const {'admin', 'superintendent', 'bd', 'moderator'}.contains(App.i.me.value?['role']);
    if (App.i.flag('maintenance') && !(staff && db.auth.currentSession != null)) {
      return MaintenanceScreen(signedIn: db.auth.currentSession != null, onRetry: _reloadSettings);
    }
    if (_clockOff != null) return _WrongClock(off: _clockOff!, onRetry: () => unawaited(db.auth.refreshSession().then((_) {}, onError: (_) {})));
    if (_loading) return const _Splash();
    if (db.auth.currentSession == null) return const LoginScreen();
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: _boot, child: const Text('Try again', style: TextStyle(color: C.gold))),
            TextButton(onPressed: () => App.i.signOut(), child: const Text('Sign out', style: TextStyle(color: C.mute))),
          ]),
        ),
      );
    }
    final me = App.i.me.value;
    if (me != null && me['banned_until'] != null && DateTime.tryParse(me['banned_until'])?.isAfter(DateTime.now()) == true) {
      return const BannedScreen();
    }
    // signed in with Google / Facebook: choose a username and add a phone number first
    if (me != null && me['setup_needed'] == true) {
      return CompleteProfileScreen(onDone: () => setState(() {}));
    }
    // everyone must accept the current terms and confirm 18+ before using the app
    final needTerms = App.i.number('terms_version', termsVersion).toInt();
    if (me != null && ((me['terms_version'] as num?)?.toInt() ?? 0) < needTerms) {
      return TermsGateScreen(onDone: () => setState(() {}));
    }
    if (tourEnabled && !_toured) {
      _toured = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = navKey.currentState;
        if (nav != null) runTour(nav);
      });
    }
    return const Shell();
  }
}

class _Splash extends StatefulWidget {
  const _Splash();
  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF120A18),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedBuilder(
              animation: _c,
              builder: (_, child) => Transform.scale(scale: 1 + _c.value * .05, child: child),
              child: Image.asset('assets/brand/logo_mark.webp', width: 120, height: 120),
            ),
            const SizedBox(height: 14),
            ShaderMask(shaderCallback: (r) => C.goldGrad.createShader(r), child: Text('Adda', style: serif(46, color: Colors.white))),
            const SizedBox(height: 6),
            const Text('VOICE · PARTY · FRIENDS', style: TextStyle(letterSpacing: 4, fontSize: 11, color: C.mute)),
            const SizedBox(height: 28),
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2, color: C.gold)),
          ]),
        ),
      );
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();
  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Build the app with --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=...\nSee app/README.md.', textAlign: TextAlign.center),
            ),
          ),
        ),
      );
}


/// Shown when the phone's date/time is wrong: the app cannot stay signed in until it is fixed.
class _WrongClock extends StatelessWidget {
  const _WrongClock({required this.off, required this.onRetry});
  final int off;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final mins = (off.abs() / 60).round();
    final how = mins >= 120 ? '${(mins / 60).round()} hours' : '$mins minutes';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.schedule, size: 56, color: C.gold),
              const SizedBox(height: 14),
              Text("Your phone's time is wrong", style: serif(22, color: C.gold), textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text('It is ${off > 0 ? 'ahead' : 'behind'} by about $how. Adda cannot keep you signed in until it is right.\n\nOpen Settings → Date & time and turn on "Automatic date & time" (and automatic time zone), then come back and tap Check again.',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
              const SizedBox(height: 8),
              const Text('ফোনের সময় ভুল আছে। Settings → Date & time → "Automatic" চালু করে আবার চেষ্টা করুন।', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 13)),
              const SizedBox(height: 18),
              FilledButton(onPressed: onRetry, child: const Text('Check again')),
            ]),
          ),
        ),
      ),
    );
  }
}
