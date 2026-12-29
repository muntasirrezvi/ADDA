import '../services/room_sound.dart';
import 'dart:io';
import 'dart:math';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  /// paths of songs marked with a heart
  final favs = ValueNotifier<Set<String>>({});
  final shuffle = ValueNotifier<bool>(false);
  final _rnd = Random();
  bool _loaded = false;
  RtcSession? _rtc;

  /// the song list and hearts are kept on this phone between rooms
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final paths = sp.getStringList('music_songs') ?? const [];
      final list = <PlatformFile>[];
      for (final p in paths) {
        final f = File(p);
        if (await f.exists()) list.add(PlatformFile(name: p.split(Platform.pathSeparator).last, size: await f.length(), path: p));
      }
      if (songs.value.isEmpty) songs.value = list;
      favs.value = (sp.getStringList('music_favs') ?? const []).toSet();
      shuffle.value = sp.getBool('music_shuffle') ?? false;
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList('music_songs', [for (final f in songs.value) if (f.path != null) f.path!]);
      await sp.setStringList('music_favs', favs.value.toList());
      await sp.setBool('music_shuffle', shuffle.value);
    } catch (_) {}
  }

  void toggleFav(String path) {
    final s = {...favs.value};
    if (!s.remove(path)) s.add(path);
    favs.value = s;
    save();
  }

  /// songs "Play all" goes through (all, or only hearts); null = the whole list
  List<int>? playlist;

  Future<String?> playAll(RtcSession? rtc, List<int> indexes) async {
    if (indexes.isEmpty) return 'No songs to play';
    playlist = indexes;
    final first = shuffle.value ? indexes[_rnd.nextInt(indexes.length)] : indexes.first;
    return play(rtc, first);
  }
  RtcEngineEventHandler? _handler;

  /// true while the song goes through our own Android mixer (LiveKit)
  bool _native = false;

  /// LiveKit: the song is mixed into the microphone by the app's own Android code.
  Future<String?> _playNative(RtcSession rtc, int index) async {
    if (!rtc.speaker) return 'Take a seat on the mic to play music';
    final list = songs.value;
    if (index < 0 || index >= list.length || list[index].path == null) return 'Pick a song';
    _rtc = rtc;
    _native = true;
    RoomMusicNative.channel.setMethodCallHandler((c) async {
      if (c.method == 'ended' && _native) await next();
    });
    await RoomMusicNative.call('volume', volume.value);
    await RoomMusicNative.call('monitor', roomSoundOff.value ? 0.0 : 1.0);
    if (!await RoomMusicNative.call('play', {'path': list[index].path!})) return 'This song could not be played';
    rtc.onSwitch = () {
      stop();
    };
    await rtc.setMixing(true);
    current.value = index;
    paused.value = false;
    return null;
  }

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
    // the voice service is being switched: the song stops with the old one
    rtc.onSwitch = () {
      current.value = null;
      paused.value = false;
      _handler = null;
    };
  }

  Future<String?> play(RtcSession? rtc, int index) async {
    if (rtc?.isLiveKit ?? false) return _playNative(rtc!, index);
    if (rtc?.engine == null) return 'Join the room first';
    if (!rtc!.speaker) return 'Take a seat on the mic to play music';
    final list = songs.value;
    if (index < 0 || index >= list.length || list[index].path == null) return 'Pick a song';
    _attach(rtc);
    try {
      await rtc.engine!.startAudioMixing(filePath: list[index].path!, loopback: false, cycle: 1);
      await rtc.engine!.adjustAudioMixingVolume((volume.value * 100).round());
      if (roomSoundOff.value) await rtc.engine!.adjustAudioMixingPlayoutVolume(0);
      await rtc.setMixing(true);
      current.value = index;
      paused.value = false;
      return null;
    } catch (e) {
      return 'This song could not be played';
    }
  }

  Future<void> toggle() async {
    if (_native) {
      if (current.value == null) return;
      await RoomMusicNative.call('pause', !paused.value);
      paused.value = !paused.value;
      return;
    }
    final e = _rtc?.engine;
    if (e == null || current.value == null) return;
    if (paused.value) {
      await e.resumeAudioMixing();
    } else {
      await e.pauseAudioMixing();
    }
    paused.value = !paused.value;
  }

  List<int> get _order {
    final n = songs.value.length;
    final pl = playlist?.where((i) => i < n).toList();
    return (pl == null || pl.isEmpty) ? List.generate(n, (i) => i) : pl;
  }

  Future<void> next() async {
    final o = _order;
    if (o.isEmpty) return;
    if (shuffle.value && o.length > 1) {
      int pick;
      do {
        pick = o[_rnd.nextInt(o.length)];
      } while (pick == current.value);
      await play(_rtc, pick);
      return;
    }
    final at = o.indexOf(current.value ?? -1);
    await play(_rtc, o[(at + 1) % o.length]);
  }

  Future<void> prev() async {
    final o = _order;
    if (o.isEmpty) return;
    final at = o.indexOf(current.value ?? -1);
    await play(_rtc, o[at <= 0 ? o.length - 1 : at - 1]);
  }

  Future<void> setVolume(double v) async {
    volume.value = v;
    if (_native) await RoomMusicNative.call('volume', v);
    await _rtc?.engine?.adjustAudioMixingVolume((v * 100).round());
    if (roomSoundOff.value) await _rtc?.engine?.adjustAudioMixingPlayoutVolume(0);
  }

  Future<void> stop() async {
    try {
      await _rtc?.engine?.stopAudioMixing();
      await _rtc?.setMixing(false); // first close the mic again if it was off, then drop the song
    } catch (_) {}
    if (_native) {
      _native = false;
      await RoomMusicNative.call('stop');
    }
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
  final _q = TextEditingController();
  bool _favsOnly = false;

  @override
  void initState() {
    super.initState();
    m.load().then((_) {
      if (mounted) setState(() {});
    });
    _q.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// indexes of the songs shown (search + hearts filter)
  List<int> _shown(List<PlatformFile> songs, Set<String> favs) {
    final q = _q.text.trim().toLowerCase();
    return [
      for (var i = 0; i < songs.length; i++)
        if ((q.isEmpty || songs[i].name.toLowerCase().contains(q)) && (!_favsOnly || favs.contains(songs[i].path))) i,
    ];
  }

  Future<void> _playAll(List<int> shown) async {
    final err = await m.playAll(widget.rtc, shown);
    if (err != null && mounted) toast(context, err, bad: true);
  }

  Future<void> _add() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
      if (r == null) return;
      final have = m.songs.value.map((f) => f.path).toSet();
      m.songs.value = [...m.songs.value, ...r.files.where((f) => f.path != null && !have.contains(f.path))];
      m.save();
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
        height: MediaQuery.of(context).size.height * .72,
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
              builder: (_, songs, __) => ValueListenableBuilder<Set<String>>(
                valueListenable: m.favs,
                builder: (_, favs, __) => songs.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.music_note, size: 48, color: C.mute),
                        const SizedBox(height: 8),
                        const Text('No songs yet', style: TextStyle(color: C.mute)),
                        const SizedBox(height: 10),
                        GoldButton(label: 'Add songs from phone', icon: Icons.folder_open, onTap: _add),
                      ]),
                    )
                  : Column(children: [
                      // search · hearts · shuffle · play all
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                        child: TextField(
                          controller: _q,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Search your songs',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: _q.clear),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: .06),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: !_favsOnly,
                            selectedColor: C.gold,
                            labelStyle: TextStyle(color: !_favsOnly ? Colors.black : Colors.white, fontWeight: FontWeight.w700),
                            onSelected: (_) => setState(() => _favsOnly = false),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: Text('♥ Favourites ${favs.where((p) => songs.any((s) => s.path == p)).length}'),
                            selected: _favsOnly,
                            selectedColor: C.gold,
                            labelStyle: TextStyle(color: _favsOnly ? Colors.black : Colors.white, fontWeight: FontWeight.w700),
                            onSelected: (_) => setState(() => _favsOnly = true),
                          ),
                          const Spacer(),
                          ValueListenableBuilder<bool>(
                            valueListenable: m.shuffle,
                            builder: (_, sh, __) => IconButton(
                              tooltip: sh ? 'Shuffle on' : 'Shuffle off',
                              icon: Icon(Icons.shuffle, color: sh ? C.gold : C.mute),
                              onPressed: () {
                                m.shuffle.value = !sh;
                                m.save();
                              },
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _playAll(_shown(songs, favs)),
                            icon: const Icon(Icons.play_arrow, color: C.gold),
                            label: const Text('Play all', style: TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
                          ),
                        ]),
                      ),
                      Expanded(
                        child: ValueListenableBuilder<int?>(
                          valueListenable: m.current,
                          builder: (_, cur, __) {
                            final shown = _shown(songs, favs);
                            if (shown.isEmpty) {
                              return Center(child: Text(_favsOnly ? 'Tap ♡ on a song to add it here' : 'No song matches', style: const TextStyle(color: C.mute)));
                            }
                            return ListView.builder(
                              itemCount: shown.length,
                              itemBuilder: (_, k) {
                                final i = shown[k];
                                final path = songs[i].path ?? '';
                                final fav = favs.contains(path);
                                return ListTile(
                                  leading: Icon(cur == i ? Icons.graphic_eq : Icons.music_note, color: cur == i ? C.gold : C.mute),
                                  title: Text(songs[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cur == i ? C.gold : Colors.white, fontWeight: cur == i ? FontWeight.w800 : FontWeight.w500)),
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    IconButton(
                                      icon: Icon(fav ? Icons.favorite : Icons.favorite_border, size: 20, color: fav ? const Color(0xFFFF5C8A) : C.mute),
                                      onPressed: path.isEmpty ? null : () => m.toggleFav(path),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close, size: 18, color: C.mute),
                                      onPressed: () {
                                        if (cur == i) {
                                          m.stop();
                                        } else if (cur != null && cur > i) {
                                          m.current.value = cur - 1; // keep pointing at the same song
                                        }
                                        m.playlist = null;
                                        m.songs.value = [...songs]..removeAt(i);
                                        m.save();
                                      },
                                    ),
                                  ]),
                                  onTap: () {
                                    m.playlist = null;
                                    _play(i);
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ]),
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
