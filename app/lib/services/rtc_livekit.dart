import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

/// The LiveKit side of an [RtcSession]. A person's LiveKit identity is their public ID.
class LiveKitLink {
  LiveKitLink({required this.video, required this.talking, required this.remotes, required this.onConnected, required this.onDropped});

  final bool video;
  final ValueNotifier<Set<int>> talking;
  final ValueNotifier<Set<int>> remotes;
  final void Function(bool connected) onConnected;
  final void Function(String why) onDropped;

  final _room = lk.Room(roomOptions: const lk.RoomOptions(adaptiveStream: true, dynacast: true, defaultAudioPublishOptions: lk.AudioPublishOptions(dtx: false)));
  lk.EventsListener<lk.RoomEvent>? _events;
  bool _closed = false;
  bool _allOff = false;
  Set<int> _muted = {};
  bool _front = true;

  int _uid(lk.Participant p) => int.tryParse(p.identity) ?? 0;

  /// A new set every time, so screens rebuild when a camera track arrives too.
  void _people() => remotes.value = {for (final p in _room.remoteParticipants.values) _uid(p)};

  Future<void> join(String url, String token, {required bool speaker, required bool micOn}) async {
    _events = _room.createListener()
      ..on<lk.ActiveSpeakersChangedEvent>((e) {
        talking.value = {for (final p in e.speakers) p == _room.localParticipant ? 0 : _uid(p)};
      })
      ..on<lk.ParticipantConnectedEvent>((_) => _people())
      ..on<lk.ParticipantDisconnectedEvent>((_) => _people())
      ..on<lk.TrackSubscribedEvent>((_) {
        _people();
        unawaited(applyMutes(_allOff, _muted));
      })
      ..on<lk.TrackUnsubscribedEvent>((_) => _people())
      ..on<lk.LocalTrackPublishedEvent>((_) => _people())
      ..on<lk.RoomReconnectingEvent>((_) => onConnected(false))
      ..on<lk.RoomReconnectedEvent>((_) => onConnected(true))
      ..on<lk.RoomDisconnectedEvent>((e) {
        if (_closed) return;
        onConnected(false);
        onDropped('${e.reason}');
      });
    await _room.connect(url, token);
    onConnected(true);
    _people();
    await setSpeakerphone(true);
    // listeners never open the microphone, so another app keeps it
    if (speaker) await _room.localParticipant?.setMicrophoneEnabled(micOn);
    if (video) await _room.localParticipant?.setCameraEnabled(true);
  }

  Future<void> setMic(bool on) async {
    try {
      await _room.localParticipant?.setMicrophoneEnabled(on);
    } catch (_) {}
  }

  /// Took or left a seat. False when the microphone could not be opened (join again then).
  Future<bool> setSpeaker(bool speaker, {required bool micOn}) async {
    final me = _room.localParticipant;
    if (me == null) return false;
    if (!speaker) {
      try {
        await me.unpublishAllTracks();
      } catch (_) {}
      return true;
    }
    // the new permission can take a moment to arrive
    for (var i = 0; i < 5 && !_closed; i++) {
      try {
        await me.setMicrophoneEnabled(micOn);
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    return false;
  }

  Future<void> applyMutes(bool allOff, Set<int> muted) async {
    _allOff = allOff;
    _muted = muted;
    for (final p in _room.remoteParticipants.values) {
      final off = allOff || muted.contains(_uid(p));
      for (final pub in p.audioTrackPublications) {
        try {
          off ? await pub.disable() : await pub.enable();
        } catch (_) {}
      }
    }
  }

  Future<void> setSpeakerphone(bool on) async {
    try {
      // ignore: deprecated_member_use
      await lk.Hardware.instance.setSpeakerphoneOn(on);
    } catch (_) {}
  }

  Future<void> setCamera(bool on) async {
    try {
      await _room.localParticipant?.setCameraEnabled(on);
      _people();
    } catch (_) {}
  }

  Future<void> switchCamera() async {
    final track = _room.localParticipant?.videoTrackPublications.firstOrNull?.track;
    if (track == null) return;
    try {
      _front = !_front;
      await track.setCameraPosition(_front ? lk.CameraPosition.front : lk.CameraPosition.back);
    } catch (_) {}
  }

  Widget view({required bool local}) {
    final Object? track = local
        ? _room.localParticipant?.videoTrackPublications.firstOrNull?.track
        : _room.remoteParticipants.values.expand((p) => p.videoTrackPublications).map((p) => p.track).nonNulls.firstOrNull;
    if (track is! lk.VideoTrack) return const SizedBox.shrink();
    return lk.VideoTrackRenderer(track, key: ValueKey(track.sid), fit: lk.VideoViewFit.cover);
  }

  Future<void> close() async {
    _closed = true;
    try {
      await _events?.dispose();
      await _room.disconnect();
      await _room.dispose();
    } catch (_) {}
  }
}
