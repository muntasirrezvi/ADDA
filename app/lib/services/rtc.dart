import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';

import 'api.dart';
import 'errors.dart';

/// One voice session (a voice room or a 1-to-1 call), on Agora or LiveKit.
/// Tokens come from the `agora-token` server function, which also says which voice server to use
/// (the admin switch: Settings → Voice server). The uid is the user's public ID on both.
class RtcSession {
  RtcSession({required this.kind, required this.id, this.video = false});

  final String kind; // 'room' or 'call'
  final String id;
  final bool video;

  /// Agora engine (null on LiveKit).
  RtcEngine? engine;
  /// LiveKit room (null on Agora).
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _lkEvents;
  /// 'agora' or 'livekit': the voice server this session is on.
  String provider = 'agora';
  bool get isLiveKit => provider == 'livekit';
  /// True once the voice engine or room exists (video views can be shown).
  bool get hasMedia => engine != null || _room != null;
  String channel = '';
  int uid = 0;
  bool speaker = false;

  /// Public IDs currently talking (0 = me).
  final talking = ValueNotifier<Set<int>>({});
  /// Remote users in the channel (for calls: who has joined).
  final remotes = ValueNotifier<Set<int>>({});
  final connected = ValueNotifier<bool>(false);
  final micOn = ValueNotifier<bool>(true);
  /// people I muted just for myself (their public IDs)
  final mutedForMe = ValueNotifier<Set<int>>({});

  Future<void> muteForMe(int uid, bool mute) async {
    mutedForMe.value = mute ? {...mutedForMe.value, uid} : ({...mutedForMe.value}..remove(uid));
    try {
      if (_room != null) {
        await _lkApplyMutes();
      } else {
        await engine?.muteRemoteAudioStream(uid: uid, mute: mute);
      }
    } catch (_) {}
  }

  bool _allRemoteMuted = false;

  /// Stop (or start again) hearing everyone in the room on this phone only.
  Future<void> muteAllRemote(bool mute) async {
    _allRemoteMuted = mute;
    try {
      if (_room != null) {
        await _lkApplyMutes();
      } else {
        await engine?.muteAllRemoteAudioStreams(mute);
      }
    } catch (_) {}
  }
  final Map<int, DateTime> _lastHeard = {};
  Timer? _prune;

  Future<Map<String, dynamic>> _token({bool refresh = false}) async {
    final r = await App.i.fn('agora-token', {'kind': kind, 'id': id, if (refresh) 'refresh': true, if (video) 'video': true});
    return Map<String, dynamic>.from(r as Map);
  }

  /// The phone has one voice engine. Starting and stopping sessions go one after another, so leaving a
  /// call or room can never switch off the engine that the next room or call just started.
  static Future<void> _queue = Future.value();
  static Future<T> _inQueue<T>(Future<T> Function() job) {
    final done = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        done.complete(await job());
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  bool _stopped = false;
  Timer? _watch;
  DateTime? _downSince;
  bool _rejoining = false;
  Map<String, dynamic>? _prefetched;

  /// Get the token early (e.g. while a call is ringing) so joining after "Accept" is instant.
  Future<void> prefetch() async {
    try {
      _prefetched ??= await _token();
    } catch (_) {}
  }

  /// Token with a few quick retries (a weak network or a busy server should not mean no voice).
  Future<Map<String, dynamic>> _tokenRetry({bool refresh = false}) async {
    Object? last;
    for (var i = 0; i < 4 && !_stopped; i++) {
      try {
        return await _token(refresh: refresh);
      } catch (e) {
        last = e;
        // no point retrying when the server said no (ended call, banned, not in the room)
        final m = '$e'.toLowerCase();
        if (m.contains('ended') || m.contains('restricted') || m.contains('join the room') || m.contains('not available') || m.contains('not found')) rethrow;
        await Future.delayed(Duration(milliseconds: 600 * (i + 1)));
      }
    }
    throw last ?? Exception('Voice is not available right now');
  }

  void _log(String what) => ErrorReporter.report(Exception('voice $kind: $what'), null, where: 'rtc');

  Future<void> start() => _inQueue(_start);

  Future<void> _start() async {
    if (_stopped) return;
    // rooms: listeners need no microphone; the room asks again before taking a seat
    if (kind == 'call') {
      final res = await [Permission.microphone, if (video) Permission.camera].request();
      if (res[Permission.microphone] != PermissionStatus.granted) throw Exception('Allow microphone access to make calls');
    }
    final t = _prefetched ?? await _tokenRetry();
    _prefetched = null;
    channel = t['channel'] as String;
    uid = (t['uid'] as num).toInt();
    speaker = t['role'] == 'speaker';
    provider = t['provider'] == 'livekit' ? 'livekit' : 'agora';
    if (_stopped) return;
    if (isLiveKit) {
      await _lkStart(t);
      return;
    }

    final e = createAgoraRtcEngine();
    await e.initialize(RtcEngineContext(appId: t['appId'] as String, channelProfile: ChannelProfileType.channelProfileLiveBroadcasting));
    e.registerEventHandler(RtcEngineEventHandler(
      onJoinChannelSuccess: (connection, elapsed) => connected.value = true,
      onUserJoined: (connection, remoteUid, elapsed) => remotes.value = {...remotes.value, remoteUid},
      onUserOffline: (connection, remoteUid, reason) => remotes.value = {...remotes.value}..remove(remoteUid),
      onAudioVolumeIndication: (connection, speakers, speakerNumber, totalVolume) {
        // keep someone marked as talking for a moment after their last sound, so the animation is smooth
        final now = DateTime.now();
        for (final s in speakers) {
          final local = (s.uid ?? 0) == 0;
          if ((s.volume ?? 0) > 8 || (local && (s.vad ?? 0) == 1 && (s.volume ?? 0) > 3)) _lastHeard[s.uid ?? 0] = now;
        }
        _lastHeard.removeWhere((_, t) => now.difference(t).inMilliseconds > 700);
        final set = _lastHeard.keys.toSet();
        if (!setEquals(set, talking.value)) talking.value = set;
      },
      onTokenPrivilegeWillExpire: (connection, token) => _renew(),
      // the token ran out (renewing failed earlier): join again with a fresh one
      onRequestToken: (connection) => _rejoin('token expired'),
      onConnectionStateChanged: (connection, state, reason) {
        connected.value = state == ConnectionStateType.connectionStateConnected;
        if (connected.value) {
          _downSince = null;
        } else {
          _downSince ??= DateTime.now();
        }
        // these never fix themselves: rejoin now
        if (state == ConnectionStateType.connectionStateFailed ||
            reason == ConnectionChangedReasonType.connectionChangedTokenExpired ||
            reason == ConnectionChangedReasonType.connectionChangedInvalidToken ||
            reason == ConnectionChangedReasonType.connectionChangedRejectedByServer) {
          _rejoin('connection ${state.name} ${reason.name}');
        }
      },
      // the microphone stopped (another app or a phone call took it): open it again
      onLocalAudioStateChanged: (connection, state, reason) {
        if (state == LocalAudioStreamState.localAudioStreamStateFailed && speaker && !_stopped) {
          _log('mic failed ${reason.name}');
          Future.delayed(const Duration(seconds: 1), () async {
            if (_stopped || engine == null) return;
            try {
              await engine!.enableLocalAudio(false);
              await engine!.enableLocalAudio(true);
            } catch (_) {}
          });
        }
      },
      onError: (err, msg) {
        if (err != ErrorCodeType.errOk) _log('error ${err.name} $msg');
      },
    ));
    await e.enableAudio();
    await e.setAudioProfile(profile: AudioProfileType.audioProfileMusicStandard, scenario: AudioScenarioType.audioScenarioChatroom);
    await e.enableAudioVolumeIndication(interval: 250, smooth: 3, reportVad: true);
    if (video) {
      await e.enableVideo();
      await e.startPreview();
    }
    await e.setDefaultAudioRouteToSpeakerphone(true);
    // listeners: the microphone stays fully closed (not just muted), so a phone or Messenger call
    // running at the same time keeps its mic. It opens only when they take a seat.
    await e.enableLocalAudio(speaker);
    await e.joinChannel(
      token: t['token'] as String,
      channelId: channel,
      uid: uid,
      options: ChannelMediaOptions(
        clientRoleType: speaker ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        publishMicrophoneTrack: speaker,
        publishCameraTrack: video,
        autoSubscribeAudio: true,
        autoSubscribeVideo: video,
      ),
    );
    engine = e;
    if (_stopped) {
      // left while we were joining: close it again
      engine = null;
      try {
        await e.leaveChannel();
        await e.release();
      } catch (_) {}
      return;
    }
    // watchdog: if the voice connection stays down for 12 s (network change, server hiccup), join again
    _watch = Timer.periodic(const Duration(seconds: 4), (_) {
      final d = _downSince;
      if (!_stopped && d != null && DateTime.now().difference(d).inSeconds >= 12) _rejoin('down ${DateTime.now().difference(d).inSeconds}s');
    });
    _prune = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final now = DateTime.now();
      _lastHeard.removeWhere((_, t) => now.difference(t).inMilliseconds > 700);
      final set = _lastHeard.keys.toSet();
      if (!setEquals(set, talking.value)) talking.value = set;
    });
    // rooms: when an admin flips the voice server switch, move with everyone else in the room
    watchProviderWhileAgora();
  }

  /// Renew before the token runs out; keep trying (every 15 s) until it works.
  Future<void> _renew() async {
    for (var i = 0; i < 20 && !_stopped && engine != null; i++) {
      try {
        await refresh();
        return;
      } catch (e) {
        if (i == 0) _log('renew failed: $e');
        await Future.delayed(const Duration(seconds: 15));
      }
    }
  }

  /// Leave and join the channel again with a fresh token (keeps mic and mute settings).
  Future<void> _rejoin(String why) async {
    if (_rejoining || _stopped) return;
    _rejoining = true;
    _log('rejoin: $why');
    try {
      await _inQueue(() async {
        if (isLiveKit) {
          if (_stopped) return;
          final t = await _tokenRetry();
          speaker = t['role'] == 'speaker';
          await _lkConnect(t);
          _downSince = DateTime.now(); // give the new join 12 s before the watchdog tries again
          return;
        }
        final e = engine;
        if (e == null || _stopped) return;
        final t = await _tokenRetry();
        speaker = t['role'] == 'speaker';
        try {
          await e.leaveChannel();
        } catch (_) {}
        await e.enableLocalAudio(speaker);
        await e.joinChannel(
          token: t['token'] as String,
          channelId: channel,
          uid: uid,
          options: ChannelMediaOptions(
            clientRoleType: speaker ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
            channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
            publishMicrophoneTrack: speaker && (micOn.value || mixing),
            publishCameraTrack: video,
            autoSubscribeAudio: true,
            autoSubscribeVideo: video,
          ),
        );
        _downSince = DateTime.now(); // give the new join 12 s before the watchdog tries again
        if (speaker) await setMic(micOn.value);
        if (mutedForMe.value.isNotEmpty) {
          for (final u in mutedForMe.value) {
            await e.muteRemoteAudioStream(uid: u, mute: true);
          }
        }
      });
    } catch (e) {
      _log('rejoin failed: $e');
    } finally {
      _rejoining = false;
    }
  }

  /// Ask for a fresh token (after taking or leaving a seat, or before expiry) and switch role.
  Future<void> refresh() async {
    if (isLiveKit) {
      if (_room != null) await _lkRefresh();
      return;
    }
    final e = engine;
    if (e == null) return;
    final t = await _tokenRetry();
    if (_stopped || engine != e) return;
    final nowSpeaker = t['role'] == 'speaker';
    await e.renewToken(t['token'] as String);
    if (nowSpeaker != speaker) {
      speaker = nowSpeaker;
      await e.enableLocalAudio(speaker);
      await e.updateChannelMediaOptions(ChannelMediaOptions(
        clientRoleType: speaker ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
        publishMicrophoneTrack: speaker && micOn.value,
      ));
    }
  }

  /// True while a song from the phone is mixed in (Tools → Music).
  bool mixing = false;

  Future<void> setMic(bool on) async {
    micOn.value = on;
    if (isLiveKit) {
      if (speaker) await _lkPublishMic(on);
      return;
    }
    final e = engine;
    if (e == null) return;
    if (mixing) {
      // keep the stream open so the room still hears the song; only the voice is silenced
      await e.adjustRecordingSignalVolume(on ? 100 : 0);
      await e.muteLocalAudioStream(false);
    } else {
      await e.adjustRecordingSignalVolume(100);
      await e.muteLocalAudioStream(!on);
    }
  }

  /// Music started or stopped: apply the mic state again.
  Future<void> setMixing(bool on) async {
    mixing = on;
    await setMic(micOn.value);
  }

  Future<void> setSpeakerphone(bool on) async {
    if (_room != null) return lk.Hardware.instance.setSpeakerphoneOn(on);
    await engine?.setEnableSpeakerphone(on);
  }

  bool _frontCamera = true;
  Future<void> switchCamera() async {
    if (_room != null) {
      final pubs = _room?.localParticipant?.videoTrackPublications ?? const [];
      final t = pubs.isEmpty ? null : pubs.first.track;
      if (t == null) return;
      _frontCamera = !_frontCamera;
      await t.setCameraPosition(_frontCamera ? lk.CameraPosition.front : lk.CameraPosition.back);
      return;
    }
    await engine?.switchCamera();
  }

  Future<void> setCamera(bool on) async {
    if (_room != null) {
      await _room?.localParticipant?.setCameraEnabled(on);
      return;
    }
    await engine?.muteLocalVideoStream(!on);
  }

  Future<void> stop() {
    _stopped = true;
    _prune?.cancel();
    _watch?.cancel();
    _providerCheck?.cancel();
    return _inQueue(() async {
      await _lkClose();
      final e = engine;
      engine = null;
      connected.value = false;
      if (e == null) return;
      try {
        await e.leaveChannel();
        await e.release();
      } catch (_) {}
    });
  }

  // ------------------------------------------------------------------------------------------------
  // Video views for calls (both voice servers). who = 0 is my own camera.

  Widget? videoView(int who) {
    final e = engine;
    if (e != null) {
      return who == 0
          ? AgoraVideoView(controller: VideoViewController(rtcEngine: e, canvas: const VideoCanvas(uid: 0)))
          : AgoraVideoView(controller: VideoViewController.remote(rtcEngine: e, canvas: VideoCanvas(uid: who), connection: RtcConnection(channelId: channel)));
    }
    final room = _room;
    if (room == null) return null;
    lk.VideoTrack? track;
    if (who == 0) {
      for (final v in room.localParticipant?.videoTrackPublications ?? const <lk.LocalTrackPublication<lk.LocalVideoTrack>>[]) {
        track ??= v.track;
      }
    } else {
      for (final v in room.remoteParticipants['$who']?.videoTrackPublications ?? const <lk.RemoteTrackPublication<lk.RemoteVideoTrack>>[]) {
        if (v.subscribed) track ??= v.track;
      }
    }
    if (track == null) return const SizedBox.shrink();
    return lk.VideoTrackRenderer(track, fit: lk.VideoViewFit.cover);
  }

  // ------------------------------------------------------------------------------------------------
  // LiveKit. Same behaviour as Agora: listeners never open the microphone, seat holders publish it,
  // the uid (public ID) is the LiveKit identity, and the talking set / remotes work the same way.

  int? _lkUid(lk.Participant p) => p is lk.LocalParticipant ? 0 : int.tryParse(p.identity);

  Future<void> _lkStart(Map<String, dynamic> t) async {
    await _lkConnect(t);
    if (_stopped) {
      await _lkClose();
      return;
    }
    // watchdog: if the voice connection stays down for 12 s (network change, server hiccup), join again
    _watch = Timer.periodic(const Duration(seconds: 4), (_) {
      final d = _downSince;
      if (!_stopped && d != null && DateTime.now().difference(d).inSeconds >= 12) _rejoin('down ${DateTime.now().difference(d).inSeconds}s');
    });
    // talking glow: LiveKit tells us who is speaking; keep them marked a moment after their last sound
    _prune = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final now = DateTime.now();
      for (final p in _room?.activeSpeakers ?? const <lk.Participant>[]) {
        final u = _lkUid(p);
        if (u != null) _lastHeard[u] = now;
      }
      _lastHeard.removeWhere((_, t) => now.difference(t).inMilliseconds > 700);
      final set = _lastHeard.keys.toSet();
      if (!setEquals(set, talking.value)) talking.value = set;
    });
    // rooms: when an admin flips the voice server switch, move with everyone else in the room
    if (kind == 'room') _lkWatchProvider();
  }

  Timer? _providerCheck;
  void _lkWatchProvider() {
    _providerCheck?.cancel();
    _providerCheck = Timer.periodic(const Duration(seconds: 60), (_) async {
      if (_stopped) return;
      try {
        final p = await App.i.rpc('voice_provider', {'p_kind': kind, 'p_id': id});
        if (p is String && p != provider && !_stopped) {
          _log('switching to $p');
          _providerCheck?.cancel();
          await _inQueue(() async {
            await _lkClose();
            _watch?.cancel();
            _prune?.cancel();
          });
          await _restartAfterSwitch();
        }
      } catch (_) {}
    });
  }

  /// Join the new voice server and keep my mic and mute settings as they were.
  Future<void> _restartAfterSwitch() async {
    for (var i = 0; i < 5 && !_stopped; i++) {
      try {
        await start();
        if (_stopped) return;
        if (speaker) await setMic(micOn.value);
        if (_allRemoteMuted) await muteAllRemote(true);
        for (final u in mutedForMe.value) {
          await muteForMe(u, true);
        }
        return;
      } catch (e) {
        _log('switch failed: $e');
        await Future.delayed(Duration(seconds: 3 * (i + 1)));
      }
    }
  }

  /// Agora rooms also follow the switch (so a room never has people on two voice servers).
  void watchProviderWhileAgora() {
    if (kind != 'room' || isLiveKit) return;
    _providerCheck?.cancel();
    _providerCheck = Timer.periodic(const Duration(seconds: 60), (_) async {
      if (_stopped || isLiveKit) return;
      try {
        final p = await App.i.rpc('voice_provider', {'p_kind': kind, 'p_id': id});
        if (p == 'livekit' && !_stopped && !isLiveKit) {
          _log('switching to livekit');
          _providerCheck?.cancel();
          _watch?.cancel();
          _prune?.cancel();
          await _inQueue(() async {
            final e = engine;
            engine = null;
            connected.value = false;
            if (e == null) return;
            try {
              await e.leaveChannel();
              await e.release();
            } catch (_) {}
          });
          await _restartAfterSwitch();
        }
      } catch (_) {}
    });
  }

  Future<void> _lkConnect(Map<String, dynamic> t) async {
    await _lkClose();
    final room = lk.Room(
      roomOptions: lk.RoomOptions(
        adaptiveStream: video,
        dynacast: video,
        defaultAudioPublishOptions: const lk.AudioPublishOptions(dtx: true),
      ),
    );
    final ev = room.createListener();
    ev
      ..on<lk.RoomReconnectingEvent>((_) {
        connected.value = false;
        _downSince ??= DateTime.now();
      })
      ..on<lk.RoomReconnectedEvent>((_) {
        connected.value = true;
        _downSince = null;
      })
      ..on<lk.RoomDisconnectedEvent>((e) {
        connected.value = false;
        if (_stopped || e.reason == lk.DisconnectReason.clientInitiated) return;
        _downSince ??= DateTime.now();
        _rejoin('disconnected ${e.reason?.name}');
      })
      ..on<lk.ParticipantConnectedEvent>((e) {
        final u = _lkUid(e.participant);
        if (u != null) remotes.value = {...remotes.value, u};
      })
      ..on<lk.ParticipantDisconnectedEvent>((e) {
        final u = _lkUid(e.participant);
        if (u != null) remotes.value = {...remotes.value}..remove(u);
      })
      ..on<lk.TrackSubscribedEvent>((e) async {
        await _lkApplyMutes();
        remotes.value = {...remotes.value}; // new set: video views rebuild with the new track
      })
      ..on<lk.TrackUnsubscribedEvent>((_) => remotes.value = {...remotes.value})
      ..on<lk.LocalTrackPublishedEvent>((_) => remotes.value = {...remotes.value});
    _room = room;
    _lkEvents = ev;
    try {
      await room.connect(t['url'] as String, t['token'] as String);
    } catch (e) {
      if (_room == room) await _lkClose();
      rethrow;
    }
    if (_stopped || _room != room) return;
    connected.value = true;
    _downSince = null;
    remotes.value = {
      for (final p in room.remoteParticipants.values)
        if (_lkUid(p) != null) _lkUid(p)!,
    };
    try {
      await lk.Hardware.instance.setSpeakerphoneOn(true);
    } catch (_) {}
    // listeners: the microphone stays fully closed, so a phone call running at the same time keeps its mic
    if (speaker) await _lkPublishMic(micOn.value);
    if (video) {
      try {
        await room.localParticipant?.setCameraEnabled(true);
      } catch (e) {
        _log('camera failed: $e');
      }
    }
    await _lkApplyMutes();
  }

  /// Publish (or mute) my microphone. Right after taking a seat the server may need a moment to allow it.
  Future<void> _lkPublishMic(bool on) async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    for (var i = 0; i < 6; i++) {
      try {
        await lp.setMicrophoneEnabled(on);
        return;
      } catch (e) {
        if (!on || _stopped) return;
        if (i == 5) {
          _log('mic publish failed: $e');
          _rejoin('mic not allowed'); // a fresh join carries the new permission in the token
          return;
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  Future<void> _lkRefresh() async {
    final t = await _tokenRetry(refresh: true);
    if (_stopped || _room == null) return;
    final nowSpeaker = t['role'] == 'speaker';
    if (nowSpeaker == speaker) return;
    speaker = nowSpeaker;
    if (speaker) {
      await _lkPublishMic(micOn.value);
    } else {
      try {
        await _room?.localParticipant?.unpublishAllTracks();
      } catch (_) {}
    }
  }

  /// "Mute for me" and "room sound off" on LiveKit: switch the other people's audio off on this phone only.
  Future<void> _lkApplyMutes() async {
    final room = _room;
    if (room == null) return;
    for (final p in room.remoteParticipants.values) {
      final u = _lkUid(p);
      final off = _allRemoteMuted || (u != null && mutedForMe.value.contains(u));
      for (final pub in p.audioTrackPublications) {
        final tr = pub.track;
        if (tr == null) continue;
        try {
          if (off) {
            await tr.disable();
          } else {
            await tr.enable();
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _lkClose() async {
    final room = _room;
    final ev = _lkEvents;
    _room = null;
    _lkEvents = null;
    if (room == null) return;
    connected.value = false;
    try {
      await ev?.dispose();
      await room.disconnect();
      await room.dispose();
    } catch (_) {}
  }
}
