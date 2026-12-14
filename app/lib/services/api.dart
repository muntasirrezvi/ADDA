import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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
  Map<String, dynamic> settings = {};
  RealtimeChannel? _ch;

  bool flag(String key, {bool fallback = false}) {
    final v = settings[key];
    if (v is bool) return v;
    if (v is String) return v == 'true';
    return fallback;
  }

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
    coins.value = (w['coins'] as num).toInt();
    diamonds.value = (w['diamonds'] as num).toInt();
  }

  Future<void> refreshUnread() async {
    final id = myId;
    if (id == null) return;
    final r = await db.from('notifications').select('id').eq('user_id', id).eq('read', false).count(CountOption.exact);
    unread.value = r.count;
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

  void _listen(String id) {
    if (_ch != null) db.removeChannel(_ch!);
    _ch = db
        .channel('me:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'wallets',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: id),
          callback: (p) {
            final c = (p.newRecord['coins'] as num?)?.toInt();
            // while a game is on screen it shows the win first and then sets the balance itself
            if (c != null) {
              if (_coinHold > 0) {
                _heldCoins = c;
              } else {
                coins.value = c;
              }
            }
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

  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) => db.rpc(fn, params: params);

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
  static const cols = 'id, public_id, username, family_tag, avatar_url, avatar_preset, wealth_level, user_level, badges, entrance_id, entrance_until, charm_xp, vip_tier, vip_level, vip_until, verified, bio, cover_url, country, role, frame_id, frame_until, crown_id, crown_until, mic_id, mic_until, bubble_id, bubble_until, float_id, float_until, fancy_id, fancy_until, official';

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

String grouped(num n) {
  final s = n.toInt().abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
