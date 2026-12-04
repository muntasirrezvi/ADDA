import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/rtc.dart';
import '../theme.dart';
import 'common.dart';

/// Play songs from your phone into the room (Tools → Music), like Yari.
/// The song is mixed into your microphone, so you must be on a seat; everyone in the room hears it.
class RoomMusic {
  RoomMusic._();
  static final i = RoomMusic._();

  final songs = ValueNotifier<List<PlatformFile>>([]);
  final current = ValueNotifier<int?>(null);
  final paused = ValueNotifier<bool>(false);
  final volume = ValueNotifier<double>(.6);
  RtcSession? _rtc;
  RtcEngineEventHandler? _handler;

  void _attach(RtcSession rtc) {
    if (identical(_rtc, rtc) && _handler != null) return;
    _rtc = rtc;
    _handler = RtcEngineEventHandler(
      onAudioMixingStateChanged: (state, reason) {
        // song ended on its own: play the next one
        if (state == AudioMixingStateType.audioMixingStateStopped && reason == AudioMixingReasonType.audioMixingReasonAllLoopsCompleted) next();
      },
    );
    rtc.engine?.registerEventHandler(_handler!);
  }

  Future<String?> play(RtcSession? rtc, int index) async {
    if (rtc?.engine == null) return 'Join the room first';
    if (!rtc!.speaker) return 'Take a seat on the mic to play music';
    final list = songs.value;
    if (index < 0 || index >= list.length || list[index].path == null) return 'Pick a song';
    _attach(rtc);
    try {
      await rtc.engine!.startAudioMixing(filePath: list[index].path!, loopback: false, cycle: 1);
      await rtc.engine!.adjustAudioMixingVolume((volume.value * 100).round());
      await rtc.setMixing(true);
      current.value = index;
      paused.value = false;
      return null;
    } catch (e) {
      return 'This song could not be played';
    }
  }

  Future<void> toggle() async {
    final e = _rtc?.engine;
    if (e == null || current.value == null) return;
    if (paused.value) {
      await e.resumeAudioMixing();
    } else {
      await e.pauseAudioMixing();
    }
    paused.value = !paused.value;
  }

  Future<void> next() async {
    if (songs.value.isEmpty) return;
    await play(_rtc, ((current.value ?? -1) + 1) % songs.value.length);
  }

  Future<void> prev() async {
    if (songs.value.isEmpty) return;
    await play(_rtc, ((current.value ?? 1) - 1 + songs.value.length) % songs.value.length);
  }

  Future<void> setVolume(double v) async {
    volume.value = v;
    await _rtc?.engine?.adjustAudioMixingVolume((v * 100).round());
  }

  Future<void> stop() async {
    try {
      await _rtc?.engine?.stopAudioMixing();
      await _rtc?.setMixing(false);
    } catch (_) {}
    current.value = null;
    paused.value = false;
  }

  /// when leaving the room
  Future<void> reset() async {
    await stop();
    if (_handler != null) _rtc?.engine?.unregisterEventHandler(_handler!);
    _handler = null;
    _rtc = null;
  }
}

Future<void> showRoomMusic(BuildContext context, RtcSession? rtc) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141019),
      builder: (_) => _MusicSheet(rtc: rtc),
    );

class _MusicSheet extends StatefulWidget {
  const _MusicSheet({required this.rtc});
  final RtcSession? rtc;
  @override
  State<_MusicSheet> createState() => _MusicSheetState();
}

class _MusicSheetState extends State<_MusicSheet> {
  final m = RoomMusic.i;

  Future<void> _add() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
      if (r == null) return;
      final have = m.songs.value.map((f) => f.path).toSet();
      m.songs.value = [...m.songs.value, ...r.files.where((f) => f.path != null && !have.contains(f.path))];
    } catch (e) {
      if (mounted) toast(context, 'Could not open your music', bad: true);
    }
  }

  Future<void> _play(int i) async {
    final err = await m.play(widget.rtc, i);
    if (err != null && mounted) toast(context, err, bad: true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .62,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(children: [
              const Icon(Icons.library_music, color: C.gold),
              const SizedBox(width: 8),
              const Text('Music', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const Spacer(),
              TextButton.icon(onPressed: _add, icon: const Icon(Icons.add, color: C.gold), label: const Text('Add songs', style: TextStyle(color: C.gold))),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Songs from your phone play in the room for everyone while you are on the mic.', style: TextStyle(color: C.mute, fontSize: 12)),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ValueListenableBuilder<List<PlatformFile>>(
              valueListenable: m.songs,
              builder: (_, songs, __) => songs.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.music_note, size: 48, color: C.mute),
                        const SizedBox(height: 8),
                        const Text('No songs yet', style: TextStyle(color: C.mute)),
                        const SizedBox(height: 10),
                        GoldButton(label: 'Add songs from phone', icon: Icons.folder_open, onTap: _add),
                      ]),
                    )
                  : ValueListenableBuilder<int?>(
                      valueListenable: m.current,
                      builder: (_, cur, __) => ListView.builder(
                        itemCount: songs.length,
                        itemBuilder: (_, i) => ListTile(
                          leading: Icon(cur == i ? Icons.graphic_eq : Icons.music_note, color: cur == i ? C.gold : C.mute),
                          title: Text(songs[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cur == i ? C.gold : Colors.white, fontWeight: cur == i ? FontWeight.w800 : FontWeight.w500)),
                          trailing: IconButton(
                            icon: const Icon(Icons.close, size: 18, color: C.mute),
                            onPressed: () {
                              if (cur == i) m.stop();
                              m.songs.value = [...songs]..removeAt(i);
                            },
                          ),
                          onTap: () => _play(i),
                        ),
                      ),
                    ),
            ),
          ),
          // player bar
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            color: Colors.black26,
            child: Column(children: [
              Row(children: [
                IconButton(icon: const Icon(Icons.skip_previous), onPressed: m.prev),
                ValueListenableBuilder<bool>(
                  valueListenable: m.paused,
                  builder: (_, p, __) => ValueListenableBuilder<int?>(
                    valueListenable: m.current,
                    builder: (_, cur, __) => IconButton(
                      iconSize: 40,
                      icon: Icon(cur == null || p ? Icons.play_circle_fill : Icons.pause_circle_filled, color: C.gold),
                      onPressed: () => cur == null ? _play(0) : m.toggle(),
                    ),
                  ),
                ),
                IconButton(icon: const Icon(Icons.skip_next), onPressed: m.next),
                IconButton(icon: const Icon(Icons.stop), onPressed: m.stop),
                const Icon(Icons.volume_down, size: 18, color: C.mute),
                Expanded(
                  child: ValueListenableBuilder<double>(
                    valueListenable: m.volume,
                    builder: (_, v, __) => Slider(value: v, activeColor: C.gold, onChanged: m.setVolume),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
