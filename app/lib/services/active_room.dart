import 'room_sound.dart';
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/gift_fx.dart';
import 'api.dart';
import 'background.dart';
import 'rtc.dart';

class RoomPasswordNeeded implements Exception {}

/// The voice room you are in. It lives outside the room screen, so you can minimise the room,
/// use the rest of the app (or other apps) and keep talking and listening.
class ActiveRoom extends ChangeNotifier {
  ActiveRoom._(this.id);

  static final current = ValueNotifier<ActiveRoom?>(null);
  static final screenOpen = ValueNotifier<bool>(false);

  final int id;
  Map<String, dynamic>? room;
  final List<Map<String, dynamic>> seats = [];
  final List<Map<String, dynamic>> msgs = [];
  List<Map<String, dynamic>> gifts = [];
  String? themeImage;
  bool isAdmin = false;
  bool isRoomManager = false;
  bool following = false;
  String? voiceError;
  RtcSession? rtc;
  final stage = GiftStageController();
  final joins = StreamController<Map<String, dynamic>>.broadcast();
  final closedReason = ValueNotifier<String?>(null);

  // ---- mic queue (Yari style) ----
  /// Pending mic applications (host/admins only).
  List<Map<String, dynamic>> micQueue = [];
  /// My own waiting application id, if any.
  int? myApply;
  /// Invitations to the mic for me: {id, seat, by}.
  final invites = StreamController<Map<String, dynamic>>.broadcast();
  /// Short messages for me ("You were taken off the mic", ...).
  final notices = StreamController<String>.broadcast();

  /// someone sent an emoji to a person in the room: {to, from, e}
  final emojis = StreamController<Map<String, dynamic>>.broadcast();

  /// room admins were changed (reload the admin tags)
  final adminsChanged = ValueNotifier<int>(0);
  /// text of a rocket that just launched in this room (drives the blast-off show)
  final rocketShow = ValueNotifier<String?>(null);
  /// coins each person received in this room today (shown under the seats)
  final seatCoins = ValueNotifier<Map<String, int>>({});
  /// diamonds each seated person has earned from gifts, ever (grows live as gifts arrive)
  final seatEarned = ValueNotifier<Map<String, int>>({});
  double _earnRate = .5;
  final Set<String> _earnAsked = {};
  final Set<String> _earnWant = {};
  Timer? _earnT;

  /// Asks the server for the lifetime earnings of people as they sit down (batched, once each).
  void wantEarned(String uid) {
    if (_earnAsked.contains(uid)) return;
    _earnAsked.add(uid);
    _earnWant.add(uid);
    _earnT ??= Timer(const Duration(milliseconds: 250), () async {
      _earnT = null;
      final ids = _earnWant.toList();
      _earnWant.clear();
      try {
        final r = Map<String, dynamic>.from(await App.i.rpc('seat_earned', {'p_users': ids}) as Map);
        _earnRate = (r['rate'] as num?)?.toDouble() ?? _earnRate;
        final e = Map<String, dynamic>.from((r['earned'] as Map?) ?? const {});
        seatEarned.value = {...seatEarned.value, for (final id in ids) id: (e[id] as num?)?.toInt() ?? 0};
      } catch (_) {
        _earnAsked.removeAll(ids); // try again next time the seat draws
      }
    });
  }

  /// Shows an emoji over [to]'s photo for everyone in the room.
  Future<void> sendEmoji(String to, String e) async {
    final m = {'to': to, 'from': myId, 'e': e};
    emojis.add(m);
    try {
      await _ch?.sendBroadcastMessage(event: 'emoji', payload: m);
    } catch (_) {}
  }
  final Set<int> _seenInvites = {};
  String get micMode => '${room?['mic_mode'] ?? 'free'}';

  RealtimeChannel? _ch;
  Timer? _poll;

  /// Bumps when something changes the room's scores (a gift lands, a PK starts or stops).
  /// Rocket, top list, treasure and PK reload on this instead of asking the server every few seconds.
  final giftPulse = ValueNotifier<int>(0);

  /// Tells everyone in the room that the PK started or stopped, so their PK bar updates at once.
  Future<void> pingPk() async {
    giftPulse.value++;
    try {
      await _ch?.sendBroadcastMessage(event: 'pk', payload: {'at': DateTime.now().toIso8601String()});
    } catch (_) {}
  }
  bool _left = false;
  String _lastGiftKey = '';
  DateTime _lastGiftAt = DateTime(2000);

  bool get isOwner => room?['owner_id'] == myId;
  Map<String, dynamic>? get mySeat => seats.where((s) => s['user_id'] == myId).firstOrNull;

  /// Joins a room (or returns the one you are already in). Throws [RoomPasswordNeeded] for a locked room.
  static Future<ActiveRoom> enter(int id, {String? password}) async {
    final cur = current.value;
    if (cur != null && cur.id == id && !cur._left) return cur;
    if (cur != null) await cur.leave();
    final r = ActiveRoom._(id);
    try {
      r.room = Map<String, dynamic>.from(await App.i.rpc('join_room', {'p_room': id, 'p_password': password}) as Map);
    } catch (e) {
      if (errText(e).toLowerCase().contains('wrong password')) throw RoomPasswordNeeded();
      rethrow;
    }
    await Future.wait([r.loadSeats(), r._loadMessages(), r._loadGifts(), r.loadExtras()]);
    unawaited(r.loadMic());
    r._subscribe();
    r._poll = Timer.periodic(const Duration(seconds: 30), (_) => r._heartbeat());
    current.value = r;
    App.i.beforeSignOut = () async => current.value?.leave();
    BackgroundAudio.onAction = (a) {
      final cur = current.value;
      if (cur == null) return;
      if (a == 'leave') {
        cur.leave();
      } else if (a == 'mic' && cur.mySeat != null) {
        cur.rtc?.setMic(!(cur.rtc?.micOn.value ?? true));
      }
    };
    unawaited(r._startVoice());
    return r;
  }

  Future<void> _startVoice() async {
    final s = RtcSession(kind: 'room', id: '$id');
    rtc = s;
    try {
      if (isOwner) await Permission.microphone.request();
      await s.start();
      if (roomSoundOff.value) await s.setRoomSound(true);
      s.micOn.addListener(() {
        BackgroundAudio.update(micOn: mySeat != null && s.micOn.value);
        unawaited(_shareMute());
      });
      unawaited(_shareMute());
      await BackgroundAudio.start('${room?['name'] ?? 'Voice room'}', micOn: mySeat != null && s.micOn.value);
      voiceError = null;
    } catch (e) {
      voiceError = errText(e);
    }
    _notify();
  }

  /// Room mute for me only: stop hearing voices, room music and effect sounds (the others hear everything).
  Future<void> setRoomSound(bool off) async {
    roomSoundOff.value = off;
    await rtc?.setRoomSound(off);
  }

  void _notify() {
    if (!_left) notifyListeners();
  }

  /// Tells the server we are still here (keeps the member list accurate) and refreshes the room.
  Future<void> _heartbeat() async {
    try {
      final n = await App.i.rpc('room_ping', {'p_room': id});
      if (room != null && n is num) room!['listeners'] = n;
    } catch (_) {}
    await refreshRoom();
  }

  bool? _micBeforePause;

  /// Called by the app when it goes to the background or comes back.
  static Future<void> onLifecycle(AppLifecycleState state) async {
    final r = current.value;
    if (r == null || r._left) return;
    final s = r.rtc;
    if (state == AppLifecycleState.detached) {
      await r.leave();
      return;
    }
    if (BackgroundAudio.allowed || s == null) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (r._micBeforePause != null) return;
      r._micBeforePause = s.micOn.value;
      await s.setMic(false);
      await s.engine?.muteAllRemoteAudioStreams(true);
    } else if (state == AppLifecycleState.resumed && r._micBeforePause != null) {
      await s.engine?.muteAllRemoteAudioStreams(roomSoundOff.value);
      await s.setMic(r._micBeforePause!);
      r._micBeforePause = null;
    }
  }

  Future<void> refreshRoom() async {
    final r = await db
        .from('rooms')
        .select('id, owner_id, name, topic, language, announcement, welcome, cover_url, cover_template, theme, seats, locked, status, listeners, score_today, mic_mode, group_mode, group_a, group_b, chat_cleared_at, super_mic_id, super_mic_muted, super_mic_self_muted, mics, bg_url')
        .eq('id', id)
        .maybeSingle();
    if (_left) return;
    if (r == null || r['status'] != 'open') {
      closedReason.value = 'This room has closed';
      await leave();
      return;
    }
    room = r;
    await _syncSuperMic();
    _notify();
  }

  /// The Super Mic lives on the room row; the app shows it as seat 99 next to the host.
  Future<void> _syncSuperMic() async {
    final uid = room?['super_mic_id'] as String?;
    final row = {'room_id': id, 'seat': 99, 'user_id': uid, 'muted': room?['super_mic_muted'] == true, 'self_muted': room?['super_mic_self_muted'] == true, 'locked': false};
    final i = seats.indexWhere((s) => s['seat'] == 99);
    final wasMine = i >= 0 && seats[i]['user_id'] == myId && myId != null;
    final wasMuted = i >= 0 && seats[i]['muted'] == true;
    await Profiles.load([uid]);
    if (i >= 0) {
      seats[i] = row;
    } else {
      seats.add(row);
    }
    final mineNow = uid != null && uid == myId;
    if (wasMine != mineNow || (mineNow && wasMuted != (row['muted'] == true))) {
      await rtc?.refresh();
      if (mineNow && row['muted'] != true) await rtc?.setMic(true);
    }
    unawaited(_shareMute());
  }

  /// When I am on the mic, everyone sees whether I muted myself.
  Future<void> _shareMute() async {
    final s = rtc;
    final mine = seats.where((x) => x['user_id'] != null && x['user_id'] == myId).firstOrNull;
    if (_left || s == null || mine == null) return;
    final off = !s.micOn.value;
    if ((mine['self_muted'] == true) == off) return;
    mine['self_muted'] = off;
    try {
      await App.i.rpc('set_self_mute', {'p_room': id, 'p_muted': off});
    } catch (_) {
      mine['self_muted'] = !off; // try again at the next change
    }
  }

  Future<void> loadSeats() async {
    final rows = await db.from('room_seats').select().eq('room_id', id).order('seat');
    seats
      ..clear()
      ..addAll(List<Map<String, dynamic>>.from(rows));
    await Profiles.load(seats.map((s) => s['user_id'] as String?));
    await _syncSuperMic();
    final m = await db.from('room_members').select('role').eq('room_id', id).eq('user_id', myId!).maybeSingle();
    final role = App.i.me.value?['role'];
    isAdmin = isOwner || m?['role'] == 'admin' || const {'admin', 'superintendent', 'bd', 'moderator'}.contains(role);
    // the host or one of this room's own admins (they can rename the room and change its picture)
    isRoomManager = isOwner || m?['role'] == 'admin';
  }

  Future<void> _loadMessages() async {
    final rows = await db.from('room_messages').select().eq('room_id', id).order('id', ascending: false).limit(50);
    // messages from before the host cleared the chat are not shown
    final cleared = DateTime.tryParse('${room?['chat_cleared_at'] ?? ''}');
    msgs
      ..clear()
      ..addAll(List<Map<String, dynamic>>.from(rows).reversed.where((m) {
        final at = DateTime.tryParse('${m['created_at']}');
        return cleared == null || at == null || !at.isBefore(cleared);
      }));
    await Profiles.load(msgs.map((m) => m['user_id'] as String?));
    // my own "joined the room" is written before the live feed starts, so pick it up here for my entrance
    final mine = msgs.lastWhere((m) => m['user_id'] == myId && m['kind'] == 'system' && m['body'] == 'joined the room', orElse: () => const {});
    final at = DateTime.tryParse('${mine['created_at']}');
    if (at != null && DateTime.now().difference(at).inSeconds.abs() < 90) ownEntry = mine;
  }

  /// my join message, shown as my entrance once the room screen is ready
  Map<String, dynamic>? ownEntry;

  Future<void> reloadGifts() async {
    try {
      await _loadGifts();
    } catch (_) {}
  }

  Future<void> _loadGifts() async {
    final rows = await db.from('gifts').select().eq('active', true).order('sort');
    final now = DateTime.now();
    gifts = List<Map<String, dynamic>>.from(rows).where((g) {
      final s = DateTime.tryParse('${g['starts_at']}');
      final e = DateTime.tryParse('${g['ends_at']}');
      return (s == null || s.isBefore(now)) && (e == null || e.isAfter(now));
    }).toList();
  }

  /// The picture of the room's theme (admins can upload one); null = the built-in art.
  Future<void> loadThemeImage() async {
    try {
      final t = await db.from('room_themes').select('image_url').eq('id', '${room?['theme'] ?? ''}').maybeSingle();
      themeImage = t?['image_url'] as String?;
      _notify();
    } catch (_) {}
  }

  Future<void> loadExtras() async {
    await loadThemeImage();
    final f = await db.from('room_follows').select('room_id').eq('room_id', id).eq('user_id', myId!).maybeSingle();
    following = f != null;
    unawaited(loadSeatCoins());
  }

  Future<void> loadSeatCoins() async {
    try {
      final m = Map<String, dynamic>.from(await App.i.rpc('room_seat_coins', {'p_room': id}) as Map);
      seatCoins.value = m.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {}
  }

  /// Loads the waiting list (admins), my own application and any invitation waiting for me.
  Future<void> loadMic() async {
    try {
      if (isAdmin) {
        micQueue = List<Map<String, dynamic>>.from(await App.i.rpc('mic_queue', {'p_room': id}) as List);
      }
      final mine = await db.from('mic_requests').select('id').eq('room_id', id).eq('user_id', myId!).eq('kind', 'apply').eq('status', 'pending').maybeSingle();
      myApply = (mine?['id'] as num?)?.toInt();
      final inv = await App.i.rpc('mic_my_invite', {'p_room': id});
      if (inv is Map && inv['id'] != null && invites.hasListener && _seenInvites.add((inv['id'] as num).toInt())) invites.add(Map<String, dynamic>.from(inv));
    } catch (_) {}
    _notify();
  }

  Future<void> _onMicRequest(Map<String, dynamic> row) async {
    if (_left || row.isEmpty) return;
    final mine = row['user_id'] == myId;
    final rid = (row['id'] as num?)?.toInt();
    if (mine && row['kind'] == 'invite' && row['status'] == 'pending' && rid != null && _seenInvites.add(rid)) {
      final by = Profiles.get(row['by_user'] as String?)?['username'];
      if (by == null) await Profiles.load([row['by_user'] as String?]);
      invites.add({'id': rid, 'seat': row['seat'], 'by': Profiles.get(row['by_user'] as String?)?['username'] ?? 'The host'});
    }
    if (mine && row['kind'] == 'apply') {
      if (row['status'] == 'pending') {
        myApply = rid;
      } else {
        if (myApply == rid && row['status'] == 'declined') notices.add('The host declined your mic request');
        myApply = null;
      }
    }
    if (isAdmin && row['kind'] == 'apply') {
      try {
        micQueue = List<Map<String, dynamic>>.from(await App.i.rpc('mic_queue', {'p_room': id}) as List);
      } catch (_) {}
    }
    _notify();
  }

  /// I was put on a seat by the host (approved request / accepted invite): switch my mic on like Yari does.
  Future<void> _wentOnMic() async {
    try {
      final p = await Permission.microphone.request();
      await rtc?.refresh();
      if (p.isGranted) await rtc?.setMic(true);
    } catch (_) {}
  }

  void _subscribe() {
    PostgresChangeFilter byRoom() => PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'room_id', value: id);
    _ch = db
        .channel('room:$id')
        .onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'room_seats', filter: byRoom(), callback: (p) => _onSeat(p.newRecord))
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'room_messages', filter: byRoom(), callback: (p) => _onMessage(p.newRecord))
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'gift_events', filter: byRoom(), callback: (p) => _onGift(p.newRecord))
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'mic_requests', filter: byRoom(), callback: (p) => _onMicRequest(p.newRecord))
        .onBroadcast(event: 'pk', callback: (_) => giftPulse.value++)
        .onBroadcast(event: 'emoji', callback: (p) {
          final m = Map<String, dynamic>.from(p['payload'] is Map ? p['payload'] as Map : p);
          final e = '${m['e'] ?? ''}';
          if (m['to'] is String && e.isNotEmpty && e.length <= 16) emojis.add(m);
        })
        .subscribe();
  }

  Future<void> _onSeat(Map<String, dynamic> row) async {
    final old = seats.where((s) => s['seat'] == row['seat']).firstOrNull;
    final wasMine = old?['user_id'] == myId && myId != null;
    final hadSeat = mySeat != null;
    await Profiles.load([row['user_id'] as String?]);
    if (_left) return;
    final i = seats.indexWhere((s) => s['seat'] == row['seat']);
    if (i >= 0) {
      seats[i] = row;
    } else {
      seats.add(row);
    }
    final mineNow = row['user_id'] == myId;
    if (wasMine && !mineNow) {
      await rtc?.refresh();
      // moved by me to another seat is fine; otherwise an admin took me off
      if (mySeat == null && !_leavingSeat && !_takingSeat) notices.add('You were taken off the mic');
    } else if (mineNow && row['muted'] == true) {
      await rtc?.setMic(false);
      await rtc?.refresh();
      if (old?['muted'] != true && wasMine) notices.add('A room admin muted your mic');
    } else if (mineNow && wasMine && old?['muted'] == true && row['muted'] != true) {
      notices.add('You can talk again');
    } else if (mineNow && !hadSeat && !_takingSeat) {
      myApply = null;
      notices.add('You are on mic No.${row['seat']} 🎙️');
      await _wentOnMic();
    }
    if (mineNow) unawaited(_shareMute());
    _notify();
  }

  bool _takingSeat = false;
  bool _leavingSeat = false;
  bool _welcomed = false;

  /// Wraps my own seat changes so they are not mistaken for admin actions.
  Future<T> mySeatChange<T>(Future<T> Function() fn, {bool leaving = false}) async {
    if (leaving) {
      _leavingSeat = true;
    } else {
      _takingSeat = true;
    }
    try {
      return await fn();
    } finally {
      Future.delayed(const Duration(seconds: 3), () {
        _takingSeat = false;
        _leavingSeat = false;
      });
    }
  }

  Future<void> _onMessage(Map<String, dynamic> raw) async {
    final row = Map<String, dynamic>.from(raw);
    await Profiles.load([row['user_id'] as String?]);
    if (_left) return;
    _mergeGiftCombo(row);
    _mergeBoxes(row);
    if (row['kind'] == 'system' && row['body'] == 'cleared the room messages') msgs.clear();
    msgs.add(row);
    if (msgs.length > 200) msgs.removeRange(0, msgs.length - 200);
    if (row['kind'] == 'system') {
      final body = '${row['body']}';
      if (body == 'joined the room') joins.add(row); // you also see your own entrance
      // my own entrance: the host greets me (only on my screen)
      if (body == 'joined the room' && row['user_id'] == myId && !_welcomed && room?['owner_id'] != myId) {
        _welcomed = true;
        final text = '${room?['welcome'] ?? ''}'.trim();
        await Profiles.load([room?['owner_id'] as String?]);
        msgs.add({
          'id': 'welcome-$id',
          'kind': 'welcome',
          'user_id': room?['owner_id'],
          'body': text.isEmpty ? 'Hello, nice to meet you! Enjoy your time here 🎉' : text,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      if (body.contains('mic to apply mode') || body.startsWith('opened the mic')) unawaited(refreshRoom());
      if (body.contains('two groups')) unawaited(refreshRoom());
      if (body.contains('Super Mic')) unawaited(refreshRoom());
      if (body.startsWith('changed the room theme')) unawaited(refreshRoom().then((_) => loadThemeImage()));
      if (body.contains('room admin')) adminsChanged.value++;
      if (body.startsWith('🚀 launched the Lv')) rocketShow.value = '${Profiles.get(row['user_id'] as String?)?['username'] ?? 'Someone'} $body';
      if (body.contains('closed the room') && !isOwner) {
        closedReason.value = 'The host closed the room';
        await leave();
        return;
      }
    }
    _notify();
  }

  static final _boxRe = RegExp(r'^opened room box (\d+) and won (\d+) coins');

  /// Room box openings come in bursts — fold them into one chat line instead of a wall of spam.
  void _mergeBoxes(Map<String, dynamic> row) {
    final m = row['kind'] == 'system' ? _boxRe.firstMatch('${row['body']}') : null;
    if (m == null) return;
    final at = DateTime.now().millisecondsSinceEpoch;
    row['_at'] = at;
    row['_boxUsers'] = <String>{'${row['user_id']}'};
    row['_boxCoins'] = int.parse(m.group(2)!);
    row['_boxCount'] = 1;
    for (var i = msgs.length - 1; i >= 0 && i >= msgs.length - 10; i--) {
      final o = msgs[i];
      if (o['_boxCount'] == null) continue;
      if (at - ((o['_at'] as int?) ?? 0) > 90000) return;
      final users = {...(o['_boxUsers'] as Set<String>), '${row['user_id']}'};
      final coins = (o['_boxCoins'] as int) + (row['_boxCoins'] as int);
      final n = (o['_boxCount'] as int) + 1;
      row['_boxUsers'] = users;
      row['_boxCoins'] = coins;
      row['_boxCount'] = n;
      row['body'] = users.length > 1
          ? 'and ${users.length - 1} more opened $n room boxes · won ${compact(coins)} coins 🎁'
          : 'opened $n room boxes and won ${compact(coins)} coins 🎁';
      msgs.removeAt(i);
      return;
    }
  }

  static final _giftRe = RegExp(r'^sent 🎁 (.*) x(\d+) to (.*)$');

  /// Combo: the same gift sent again and again by the same person shows as one chat line with a growing count.
  void _mergeGiftCombo(Map<String, dynamic> row) {
    final m = row['kind'] == 'system' ? _giftRe.firstMatch('${row['body']}') : null;
    if (m == null) return;
    final at = DateTime.now().millisecondsSinceEpoch;
    row['_at'] = at;
    for (var i = msgs.length - 1; i >= 0 && i >= msgs.length - 8; i--) {
      final o = msgs[i];
      if (o['user_id'] != row['user_id'] || o['kind'] != 'system') continue;
      final om = _giftRe.firstMatch('${o['body']}');
      if (om == null || om.group(1) != m.group(1)) continue;
      // one gift sent to many people at once: one line "to A, B +3"
      if (om.group(3) != m.group(3)) {
        if (om.group(2) != m.group(2) || at - ((o['_at'] as int?) ?? 0) > 3000) continue;
        final before = o['_tos'] as List<String>? ?? [om.group(3)!];
        if (before.contains(m.group(3))) continue;
        final names = [...before, m.group(3)!];
        row['_tos'] = names;
        row['_firstTo'] = o['_firstTo'] ?? om.group(3);
        final to = names.length <= 2 ? names.join(', ') : '${names[0]}, ${names[1]} +${names.length - 2}';
        row['body'] = 'sent 🎁 ${m.group(1)} x${m.group(2)} to $to';
        msgs.removeAt(i);
        return;
      }
      if (at - ((o['_at'] as int?) ?? 0) > 12000) return;
      final total = int.parse(om.group(2)!) + int.parse(m.group(2)!);
      row['body'] = 'sent 🎁 ${m.group(1)} x$total to ${m.group(3)}';
      row['combo'] = ((o['combo'] as int?) ?? 1) + 1;
      msgs.removeAt(i);
      return;
    }
  }

  Future<void> _onGift(Map<String, dynamic> row) async {
    giftPulse.value++;
    final rid = row['receiver_id'] as String?;
    if (rid != null) seatCoins.value = {...seatCoins.value, rid: (seatCoins.value[rid] ?? 0) + ((row['total'] as num?)?.toInt() ?? 0)};
    if (rid != null && seatEarned.value.containsKey(rid)) {
      seatEarned.value = {...seatEarned.value, rid: seatEarned.value[rid]! + (((row['total'] as num?) ?? 0) * _earnRate).floor()};
    }
    final g = gifts.where((x) => x['id'] == row['gift_id']).firstOrNull;
    if (g == null) return;
    await Profiles.load([row['sender_id'] as String?, row['receiver_id'] as String?]);
    final key = '${row['sender_id']}|${row['gift_id']}|${row['qty']}';
    if (key == _lastGiftKey && DateTime.now().difference(_lastGiftAt).inMilliseconds < 2500) return;
    _lastGiftKey = key;
    _lastGiftAt = DateTime.now();
    if (!screenOpen.value) return; // minimised: skip the animation
    stage.play(GiftShow(
      gift: g,
      from: '${Profiles.get(row['sender_id'] as String?)?['username'] ?? 'Someone'}',
      to: '${Profiles.get(row['receiver_id'] as String?)?['username'] ?? 'someone'}',
      fromId: row['sender_id'] as String?,
      toId: row['receiver_id'] as String?,
      qty: (row['qty'] as num).toInt(),
    ));
  }

  /// Leave the room completely: stop voice, free your seat.
  Future<void> leave() async {
    if (_left) return;
    _left = true;
    _poll?.cancel();
    roomSoundOff.value = false;
    BackgroundAudio.onAction = null;
    if (_ch != null) await db.removeChannel(_ch!);
    await rtc?.stop();
    await BackgroundAudio.stop();
    try {
      await App.i.rpc('leave_room', {'p_room': id});
    } catch (_) {}
    if (current.value == this) current.value = null;
  }
}
