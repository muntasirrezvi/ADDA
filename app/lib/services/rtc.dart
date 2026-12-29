import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget, SizedBox;
import 'package:permission_handler/permission_handler.dart';

import 'api.dart';
import 'errors.dart';
import 'rtc_livekit.dart';

/// One voice session (a voice room or a 1-to-1 call), on Agora or LiveKit, whichever the console chose.
/// Tokens come from the `agora-token` server function; the uid is the user's public ID.
/// The Android side of room music on LiveKit (tool/native/MusicMixer.kt).
class RoomMusicNative {
  static const channel = MethodChannel('adda/music');

  static Future<bool> call(String method, [Object? args]) async {
    try {
      return await channel.invokeMethod<bool>(method, args) ?? false;
    } catch (_) {
      return false; // an older APK, or not Android
    }
  }

  static Future<bool> mic(bool on) => call('mic', on);
}

class RtcSession {
  RtcSession({required this.kind, required this.id, this.video = false});

  final String kind; // 'room' or 'call'
  final String id;
  final bool video;

  RtcEngine? engine;
  /// set instead of [engine] while LiveKit is in use
  LiveKitLink? live;
  bool get isLiveKit => live != null;
  bool get ready => engine != null || live != null;
  /// the console's choice when we joined ('agora' or 'livekit')
  String _wanted = 'agora';
  bool _roomSoundOff = false;
  DateTime _lastSwitchCheck = DateTime.now();
  /// called when the voice service is switched while connected (room music stops with it)
  VoidCallback? onSwitch;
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
      await live?.applyMutes(_roomSoundOff, mutedForMe.value);
      await engine?.muteRemoteAudioStream(uid: uid, mute: mute);
    } catch (_) {}
  }
  /// Voice changer (Adda Plus): 0 = my own voice. Kept while the app is open.
  static int voice = 0;
  static const voices = <(String, AudioEffectPreset)>[
    ('My voice', AudioEffectPreset.audioEffectOff),
    ('Uncle', AudioEffectPreset.voiceChangerEffectUncle),
    ('Old man', AudioEffectPreset.voiceChangerEffectOldman),
    ('Boy', AudioEffectPreset.voiceChangerEffectBoy),
    ('Girl', AudioEffectPreset.voiceChangerEffectGirl),
    ('Sister', AudioEffectPreset.voiceChangerEffectSister),
    ('Monster', AudioEffectPreset.voiceChangerEffectHulk),
  ];
  static bool get voiceAllowed => App.i.feature('voice_changer') && App.i.isPlus;

  Future<void> setVoice(int i) async {
    voice = i;
    try {
      await engine?.setAudioEffectPreset(voices[i].$2);
    } catch (_) {}
  }

  final Map<int, DateTime> _lastHeard = {};
  Timer? _prune;

  Future<Map<String, dynamic>> _token({bool refreshing = false}) async {
    final r = await App.i.fn('agora-token', {'kind': kind, 'id': id, 'lk': true, if (refreshing) 'refresh': true});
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
  Future<Map<String, dynamic>> _tokenRetry({bool refreshing = false}) async {
    Object? last;
    for (var i = 0; i < 4 && !_stopped; i++) {
      try {
        return await _token(refreshing: refreshing);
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
    _wanted = t['wanted'] as String? ?? 'agora';
    if (_stopped) return;

    if (t['provider'] == 'livekit') {
      await _startLive(t);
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
    if (kind == 'room' && voice > 0 && voiceAllowed) {
      try {
        await e.setAudioEffectPreset(voices[voice].$2);
      } catch (_) {}
    }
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
    _startWatch();
    _prune = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final now = DateTime.now();
      _lastHeard.removeWhere((_, t) => now.difference(t).inMilliseconds > 700);
      final set = _lastHeard.keys.toSet();
      if (!setEquals(set, talking.value)) talking.value = set;
    });
  }

  void _startWatch() {
    _watch?.cancel();
    _watch = Timer.periodic(const Duration(seconds: 4), (_) {
      final d = _downSince;
      if (!_stopped && d != null && DateTime.now().difference(d).inSeconds >= 12) _rejoin('down ${DateTime.now().difference(d).inSeconds}s');
      _checkSwitch();
    });
  }

  /// Every 30 s: was the voice service changed in the console? Then leave and join on the new one,
  /// so everybody in the room ends up on the same service.
  Future<void> _checkSwitch() async {
    final now = DateTime.now();
    if (_stopped || now.difference(_lastSwitchCheck).inSeconds < 30) return;
    _lastSwitchCheck = now;
    try {
      final row = await db.from('app_settings').select('value').eq('key', 'voice_provider').maybeSingle();
      final want = row?['value'] == 'livekit' ? 'livekit' : 'agora';
      if (_stopped || want == _wanted) return;
      await _moveTo(want);
    } catch (e) {
      _log('switch failed: $e');
    }
  }

  /// Leave the current voice service and join on the chosen one, keeping mic and mute settings.
  Future<void> _moveTo(String want) async {
    _wanted = want;
    onSwitch?.call();
    await _inQueue(_restart);
  }

  /// Leave and start again. If joining fails, the watchdog tries again after 12 s.
  Future<void> _restart() async {
    if (_stopped) return;
    await _close();
    mixing = false;
    try {
      await _start();
    } catch (_) {
      _downSince = DateTime.now();
      _startWatch();
      rethrow;
    }
    if (speaker) await setMic(micOn.value);
    if (mutedForMe.value.isNotEmpty || _roomSoundOff) await setRoomSound(_roomSoundOff);
  }

  Future<void> _startLive(Map<String, dynamic> t) async {
    final link = LiveKitLink(
      video: video,
      talking: talking,
      remotes: remotes,
      onConnected: (on) {
        connected.value = on;
        if (on) {
          _downSince = null;
        } else {
          _downSince ??= DateTime.now();
        }
      },
      onDropped: (why) => _rejoin('livekit $why'),
    );
    try {
      await link.join(t['url'] as String, t['token'] as String, speaker: speaker, micOn: micOn.value);
    } catch (e) {
      await link.close();
      rethrow;
    }
    if (_stopped) {
      await link.close();
      return;
    }
    live = link;
    await link.applyMutes(_roomSoundOff, mutedForMe.value);
    _startWatch();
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

  DateTime? _lastRejoin;
  int _quickRejoins = 0;

  /// Leave and join the channel again with a fresh token (keeps mic and mute settings).
  /// Rejoins that keep failing back off (2 s, 4 s, 8 s … up to 60 s). Without that, the same account
  /// open on two phones kicked itself out of the voice channel and asked for a new token every second.
  Future<void> _rejoin(String why) async {
    if (_rejoining || _stopped) return;
    _rejoining = true;
    final last = _lastRejoin;
    _quickRejoins = last != null && DateTime.now().difference(last) < const Duration(seconds: 90) ? _quickRejoins + 1 : 0;
    if (_quickRejoins > 0) {
      final wait = Duration(seconds: (1 << _quickRejoins.clamp(1, 6)).clamp(2, 60));
      await Future.delayed(wait);
      if (_stopped) {
        _rejoining = false;
        return;
      }
    }
    _lastRejoin = DateTime.now();
    _log('rejoin: $why');
    try {
      await _inQueue(() async {
        if (_stopped) return;
        final e = engine;
        // LiveKit, or an earlier join that failed: start again from the beginning
        if (e == null || live != null) {
          await _restart();
          return;
        }
        final t = await _tokenRetry();
        if (t['provider'] == 'livekit') {
          _wanted = 'livekit';
          onSwitch?.call();
          _prefetched = t;
          await _restart();
          return;
        }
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
    final link = live;
    if (link != null) {
      // the server changes our permission in the running room; we then open or close the microphone
      final t = await _tokenRetry(refreshing: true);
      if (_stopped || live != link) return;
      // the console switched the voice service meanwhile: move over now
      if (t['provider'] != 'livekit') return _moveTo(t['wanted'] as String? ?? 'agora');
      final now = t['role'] == 'speaker';
      if (now != speaker) {
        speaker = now;
        if (!speaker) onSwitch?.call(); // left the seat: the song stops too
        if (!await link.setSpeaker(speaker, micOn: micOn.value)) await _rejoin('seat changed');
      }
      return;
    }
    final e = engine;
    if (e == null) return;
    final t = await _tokenRetry();
    if (_stopped || engine != e) return;
    if (t['provider'] == 'livekit') return _moveTo('livekit');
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
    if (live != null) {
      if (!speaker) return;
      // while a song plays the microphone stays open for it; "mic off" only silences the voice
      if (mixing) await RoomMusicNative.mic(on);
      await live!.setMic(mixing || on);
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

  Future<void> setSpeakerphone(bool on) async => live != null ? live!.setSpeakerphone(on) : engine?.setEnableSpeakerphone(on);
  Future<void> switchCamera() async => live != null ? live!.switchCamera() : engine?.switchCamera();
  Future<void> setCamera(bool on) async => live != null ? live!.setCamera(on) : engine?.muteLocalVideoStream(!on);

  /// Room mute for me only: stop hearing voices and room music.
  Future<void> setRoomSound(bool off) async {
    _roomSoundOff = off;
    try {
      await live?.applyMutes(off, mutedForMe.value);
      if (live != null && mixing) await RoomMusicNative.call('monitor', off ? 0.0 : 1.0);
      await engine?.muteAllRemoteAudioStreams(off);
      // music I play myself is heard on my phone through the mixer, so silence that too (others still hear it)
      await engine?.adjustAudioMixingPlayoutVolume(off ? 0 : 100);
      if (!off) {
        for (final u in mutedForMe.value) {
          await engine?.muteRemoteAudioStream(uid: u, mute: true);
        }
      }
    } catch (_) {}
  }

  /// The camera picture of me, or of the other person in a call.
  Widget videoView({required bool local}) {
    if (live != null) return live!.view(local: local);
    final e = engine;
    if (e == null) return const SizedBox.shrink();
    return local
        ? AgoraVideoView(controller: VideoViewController(rtcEngine: e, canvas: const VideoCanvas(uid: 0)))
        : remotes.value.isEmpty
            ? const SizedBox.shrink()
            : AgoraVideoView(controller: VideoViewController.remote(rtcEngine: e, canvas: VideoCanvas(uid: remotes.value.first), connection: RtcConnection(channelId: channel)));
  }

  Future<void> _close() async {
    _prune?.cancel();
    _watch?.cancel();
    _downSince = null;
    connected.value = false;
    talking.value = {};
    remotes.value = {};
    _lastHeard.clear();
    final link = live;
    live = null;
    await link?.close();
    final e = engine;
    engine = null;
    if (e == null) return;
    try {
      await e.leaveChannel();
      await e.release();
    } catch (_) {}
  }

  Future<void> stop() {
    _stopped = true;
    _prune?.cancel();
    _watch?.cancel();
    return _inQueue(_close);
  }
}
