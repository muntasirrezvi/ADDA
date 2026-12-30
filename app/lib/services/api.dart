import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Values passed at build time:
///   flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

SupabaseClient get db => Supabase.instance.client;
String? get myId => db.auth.currentUser?.id;

/// Turns any backend error into a short sentence for the user.
String errText(Object e) {
  if (e is PostgrestException) return _clean(e.message);
  if (e is AuthException) return _clean(e.message);
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'Server error (${e.status})';
  }
  if (e is StorageException) return _clean(e.message);
  final s = e.toString();
  return _clean(s.startsWith('Exception: ') ? s.substring(11) : s);
}

String _clean(String s) => s.isEmpty ? 'Something went wrong' : s[0].toUpperCase() + s.substring(1);

/// Global app state: who is signed in, their wallet and app settings.
class App {
  App._();
  static final App i = App._();

  final me = ValueNotifier<Map<String, dynamic>?>(null);
  final coins = ValueNotifier<int>(0);
  final diamonds = ValueNotifier<int>(0);
  final unread = ValueNotifier<int>(0);
  /// inbox messages I have not opened yet (the bell in a room shows both)
  final unreadDm = ValueNotifier<int>(0);
  Map<String, dynamic> settings = {};
  RealtimeChannel? _ch;

  bool flag(String key, {bool fallback = false}) {
    final v = settings[key];
    if (v is bool) return v;
    if (v is String) return v == 'true';
    return fallback;
  }

  /// A switch the Super Admin turns on in the console (Features page).
  bool feature(String key) => flag('feature_$key');

  bool get isPlus => DateTime.tryParse('${me.value?['plus_until'] ?? ''}')?.isAfter(DateTime.now()) ?? false;

  num number(String key, num fallback) {
    final v = settings[key];
    if (v is num) return v;
    return num.tryParse('$v') ?? fallback;
  }

  Future<void> loadSettings() async {
    try {
      final rows = await db.from('app_settings').select('key, value');
      settings = {for (final r in rows) r['key'] as String: r['value']};
    } catch (_) {/* keep defaults */}
  }

  /// Fresh copy of my profile (VIP status changes after a purchase).
  Future<void> reloadMe() async {
    final id = myId;
    if (id == null) return;
    try {
      final p = await db.from('profiles').select().eq('id', id).single();
      me.value = p;
      Profiles.put(p);
    } catch (_) {}
  }

  Future<void> loadMe() async {
    final id = myId;
    if (id == null) return;
    final p = await db.from('profiles').select().eq('id', id).single();
    me.value = p;
    Profiles.put(p);
    await registerDevice();
    unawaited(db.rpc('honor_refresh').then((_) {}, onError: (_) {})); // daily top badges
    await refreshWallet();
    await refreshUnread();
    _listen(id);
  }

  /// Tells the server which phone this is (free rewards go to the first accounts on a phone; also pays the welcome bonus).
  Future<void> registerDevice() async {
    try {
      String? id;
      String? model;
      try {
        final r = await const MethodChannel('adda/exit').invokeMapMethod<String, dynamic>('id');
        id = r?['id'] as String?;
        model = r?['model'] as String?;
      } catch (_) {}
      if (id == null || id.length < 6) {
        final sp = await SharedPreferences.getInstance();
        id = sp.getString('device_key');
        if (id == null) {
          final rnd = Random.secure();
          id = 'k${List.generate(24, (_) => rnd.nextInt(16).toRadixString(16)).join()}';
          await sp.setString('device_key', id);
        }
      }
      final res = await db.rpc('register_device', params: {'p_device': id, 'p_model': model});
      rewardsOk = (res is Map && res['rewards'] == false) ? false : true;
    } catch (_) {}
  }

  /// false when this phone already has too many accounts for free rewards
  bool rewardsOk = true;

  Future<void> refreshWallet() async {
    final id = myId;
    if (id == null) return;
    final w = await db.from('wallets').select('coins, diamonds').eq('user_id', id).single();
    _setCoins((w['coins'] as num).toInt());
    diamonds.value = (w['diamonds'] as num).toInt();
  }

  // while a game is on screen it shows the win first and then sets the balance itself
  void _setCoins(int c) {
    if (_coinHold > 0) {
      _heldCoins = c;
    } else {
      coins.value = c;
    }
  }

  Timer? _walletTimer;

  /// Fetch the balance shortly (many changes close together become one small request).
  void walletSoon([Duration wait = const Duration(milliseconds: 400)]) {
    _walletTimer?.cancel();
    _walletTimer = Timer(wait, () => refreshWallet().catchError((_) {}));
  }

  Future<void> refreshUnread() async {
    final id = myId;
    if (id == null) return;
    final r = await db.from('notifications').select('id').eq('user_id', id).eq('read', false).count(CountOption.exact);
    unread.value = r.count;
    await refreshUnreadDm();
  }

  Future<void> refreshUnreadDm() async {
    final id = myId;
    if (id == null) return;
    try {
      final r = await db.from('direct_messages').select('id').eq('receiver_id', id).isFilter('read_at', null).count(CountOption.exact);
      unreadDm.value = r.count;
    } catch (_) {}
  }

  int _coinHold = 0;
  int? _heldCoins;

  /// Games call this when they open (true) and close (false).
  void holdCoins(bool on) {
    _coinHold = (_coinHold + (on ? 1 : -1)).clamp(0, 99);
    if (_coinHold == 0 && _heldCoins != null) {
      coins.value = _heldCoins!;
      _heldCoins = null;
    }
  }

  bool _watching = false;

  void _listen(String id) {
    if (!_watching) {
      _watching = true;
      // back in the app after a while: balance may have changed while away
      AppLifecycleListener(onResume: () {
        if (myId != null) walletSoon(const Duration(milliseconds: 200));
      });
    }
    if (_ch != null) db.removeChannel(_ch!);
    _ch = db
        .channel('me:$id')
        // someone else changed my coins (a gift to me, a top-up, a win, an admin): fetch the balance.
        // (The server no longer streams every wallet change; that was ~40% of the database's work.)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'wallet_pings',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: id),
          callback: (_) => walletSoon(),
        )
        // old servers still stream the wallet itself: use it when it comes
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'wallets',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: id),
          callback: (p) {
            final c = (p.newRecord['coins'] as num?)?.toInt();
            if (c != null) _setCoins(c);
            diamonds.value = (p.newRecord['diamonds'] as num?)?.toInt() ?? diamonds.value;
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: id),
          callback: (p) {
            unread.value = unread.value + 1;
            notifications.add(p.newRecord);
          },
        )
        // a new inbox message, or one I have just read
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'direct_messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'receiver_id', value: id),
          callback: (_) => refreshUnreadDm(),
        )
        .subscribe();
  }

  /// New notifications as they arrive (the shell shows a banner).
  final notifications = StreamController<Map<String, dynamic>>.broadcast();

  /// Called before signing out (set by the room service to leave any active room).
  Future<void> Function()? beforeSignOut;

  Future<void> signOut() async {
    try {
      await beforeSignOut?.call();
    } catch (_) {}
    if (_ch != null) await db.removeChannel(_ch!);
    _ch = null;
    me.value = null;
    await db.auth.signOut();
  }

  /// Every server call goes through here.
  /// - Game calls (bets, spins) go in a slow lane: at most 2 at a time per person, so fast tapping can
  ///   never crowd out rooms, seats, voice, gifts or chat (those never wait).
  /// - If the server says "busy" (my previous bet is still being written; nothing was done), try again shortly.
  /// - Calls that change my coins fetch the balance afterwards (one small request for a burst of calls).
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) async {
    final game = _gameLane.hasMatch(fn);
    if (game) await _lane.enter();
    try {
      for (var attempt = 0;; attempt++) {
        try {
          final r = await db.rpc(fn, params: params);
          if (_coinCalls.hasMatch(fn)) walletSoon();
          return r;
        } on PostgrestException catch (e) {
          if (attempt < 5 && e.message.contains('busy, try again')) {
            await Future.delayed(Duration(milliseconds: 200 + 200 * attempt));
            continue;
          }
          // login token ran out (phone slept, app was in the background): get a fresh one once and retry
          if (attempt == 0 && _expired(e) && await _freshToken()) continue;
          rethrow;
        }
      }
    } finally {
      if (game) _lane.leave();
    }
  }

  final _lane = _Lane(2);

  static bool _expired(PostgrestException e) =>
      e.code == 'PGRST301' || e.code == 'PGRST303' || e.code == '401' || e.message.toLowerCase().contains('jwt expired');

  Future<bool>? _refreshing;
  DateTime _lastRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  /// One shared token refresh for every call that failed at the same moment, and never more than one
  /// every 30 seconds (a wrong phone clock must not turn this into an endless refresh loop).
  Future<bool> _freshToken() {
    final running = _refreshing;
    if (running != null) return running;
    if (DateTime.now().difference(_lastRefresh) < const Duration(seconds: 30)) return Future.value(false);
    _lastRefresh = DateTime.now();
    final f = db.auth.refreshSession().then((r) => r.session != null, onError: (_) => false);
    _refreshing = f;
    return f.whenComplete(() => _refreshing = null);
  }

  /// Called when the app comes back to the screen: if the token is about to run out, renew it before
  /// the rooms and games start asking the server for things.
  Future<void> renewIfStale() async {
    final exp = db.auth.currentSession?.expiresAt;
    if (exp == null) return;
    final left = DateTime.fromMillisecondsSinceEpoch(exp * 1000).difference(DateTime.now());
    if (left < const Duration(minutes: 2)) await _freshToken();
  }
  // bets and spins (not the game screens' read-only status calls)
  static final _gameLane = RegExp(
      r'^(wheel_bet_many|wheel_bet|wheel_undo|wheel_withdraw|wheel_spin|bigsix_spin|crash_bet|crash_cashout|fish_shoot|mines_start|mines_pick|mines_cashout|play_game|slot_spin|slot_ace_spin|slot_gems_spin|sicbo_roll|carrom_move|chicken_start|chicken_step|chicken_cashout|treasure_spin)$');
  // calls that change my coins or diamonds
  static final _coinCalls = RegExp(
      r'^(wheel_bet_many|wheel_bet|wheel_undo|wheel_withdraw|wheel_spin|bigsix_spin|crash_bet|crash_cashout|fish_shoot|mines_start|mines_cashout|play_game|slot_spin|slot_ace_spin|slot_gems_spin|sicbo_roll|chicken_start|chicken_step|chicken_cashout|treasure_spin|send_gift|store_purchase|store_send|buy_theme|fancy_buy|daily_checkin|diamond_claim|donate_reel|event_bag_create|family_create|party_move|points_chest_open|recharge_claim|reel_shared|room_box_claim|room_support_claim|luckybag_grab|host_salary_claim|host_withdraw|game_chest_claim|game_jackpot_claim|task_claim|approve_topup|create_room_mics|room_set_mics|room_set_theme|rel_request|rel_answer|start_call|dm_request)$');

  Future<dynamic> fn(String name, Map<String, dynamic> body) async {
    final r = await db.functions.invoke(name, body: body);
    return r.data;
  }

  /// Uploads into `<bucket>/<my id>/<name>` and returns the public URL (or the path for private buckets).
  Future<String> upload(String bucket, Uint8List bytes, String ext, {bool private = false}) async {
    final contentType = switch (ext.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'm4a' => 'audio/m4a',
      'aac' => 'audio/aac',
      _ => 'image/jpeg',
    };
    final path = '$myId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: false));
    return private ? path : db.storage.from(bucket).getPublicUrl(path);
  }
}

/// Small cache of public profiles so rooms and chats can show names and avatars.
class Profiles {
  static final Map<String, Map<String, dynamic>> _c = {};
  static const cols = 'id, public_id, username, family_tag, avatar_url, avatar_preset, wealth_level, user_level, badges, entrance_id, entrance_until, charm_xp, vip_tier, vip_level, vip_until, verified, bio, cover_url, country, gender, role, frame_id, frame_until, crown_id, crown_until, mic_id, mic_until, bubble_id, bubble_until, float_id, float_until, fancy_id, fancy_until, official, is_owner, badge';

  static Map<String, dynamic>? get(String? id) => id == null ? null : _c[id];
  static void put(Map<String, dynamic> p) => _c[p['id'] as String] = p;

  static Future<void> load(Iterable<String?> ids) async {
    final need = ids.whereType<String>().where((id) => !_c.containsKey(id)).toSet().toList();
    if (need.isEmpty) return;
    final rows = await db.from('profiles').select(cols).inFilter('id', need);
    for (final r in rows) {
      put(r);
    }
  }

  static Future<Map<String, dynamic>?> fetch(String id, {bool fresh = false}) async {
    if (!fresh && _c.containsKey(id)) return _c[id];
    final r = await db.from('profiles').select(cols).eq('id', id).maybeSingle();
    if (r != null) put(r);
    return r;
  }
}

/// 1,250,000 → "1.25M", 4,000,000,000 → "4B": for showing balances; exact numbers are used when spending.
String compact(num n) {
  final v = n.abs();
  // a price like 4.99M, 17.49M or 79.99K is shown in full
  final i = v.toInt();
  final u = i >= 1000000000000 ? 0 : (i >= 1000000000 ? 1000000000 : (i >= 1000000 ? 1000000 : (i >= 1000 ? 1000 : 0)));
  if (u > 0 && i % (u ~/ 100) == 0 && (i ~/ (u ~/ 100)) % 10 == 9) {
    final d = (i % u) ~/ (u ~/ 100);
    return '${n < 0 ? '-' : ''}${i ~/ u}.${d.toString().padLeft(2, '0')}${u == 1000000000 ? 'B' : (u == 1000000 ? 'M' : 'K')}';
  }
  String f(double x, String s) {
    // floor (never show more than someone has), up to 2 decimals for small values
    final d = x >= 100 ? 0 : (x >= 10 ? 1 : 2);
    final m = pow(10, d);
    var t = ((x * m).floor() / m).toStringAsFixed(d);
    if (t.contains('.')) t = t.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    return '$t$s';
  }
  final sign = n < 0 ? '-' : '';
  if (v >= 1e15) return sign + f(v / 1e15, 'Q');
  if (v >= 1e12) return sign + f(v / 1e12, 'T');
  if (v >= 1e9) return sign + f(v / 1e9, 'B');
  if (v >= 1e6) return sign + f(v / 1e6, 'M');
  if (v >= 1e3) return sign + f(v / 1e3, 'K');
  return '$n';
}

/// Is this price shown exactly, with 9 as its last digit (99, 79K, 4.9M)? Same rule as the server's _ends_nine.
bool _endsNine(int v) {
  if (v <= 0) return false;
  final u = v >= 1000000000 ? 1000000000 : (v >= 1000000 ? 1000000 : (v >= 1000 ? 1000 : 1));
  final x = v / u;
  var d = u == 1 || x >= 100 ? 0 : (x >= 10 ? 1 : 2);
  final p = d == 2 ? 100 : (d == 1 ? 10 : 1);
  if ((v * p) % u != 0) return false;
  var m = (v * p) ~/ u;
  while (d > 0 && m % 10 == 0) {
    m ~/= 10;
    d--;
  }
  return m % 10 == 9;
}

/// A round price minus .01 of its unit (5M → 4.99M, 80K → 79.99K); whole coins up to 1,000 end in 9.
/// Same rule as the server's _nine.
int nine(int n) {
  if (n < 10) return n;
  final u = n > 1000000000 ? 1000000000 : (n > 1000000 ? 1000000 : (n > 1000 ? 1000 : 1));
  if (u > 1) {
    final h = u ~/ 100;
    final m = n ~/ h;
    if (n % h == 0 && m % 10 == 9) return n;
    if (n % h == 0 && m % 10 == 0) return n - h;
    return (m % 10 == 0 ? m - 1 : m ~/ 10 * 10 + 9) * h;
  }
  if (_endsNine(n)) return n;
  var best = -1;
  for (var step = 100; step >= 1; step ~/= 10) {
    final v = ((n ~/ step + 1) ~/ 10) * 10 * step - step;
    if (v > 0 && v <= n && _endsNine(v)) {
      if (v >= n * 0.95) return v;
      if (v > best) best = v;
    }
  }
  return best > 0 ? best : n;
}

String grouped(num n) {
  final s = n.toInt().abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}


/// A simple waiting line: at most [max] calls run at once, the rest wait their turn.
class _Lane {
  _Lane(this.max);
  final int max;
  int _running = 0;
  final _waiting = <Completer<void>>[];

  Future<void> enter() async {
    if (_running < max) {
      _running++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future; // the slot is handed over by leave()
  }

  void leave() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _running--;
    }
  }
}
