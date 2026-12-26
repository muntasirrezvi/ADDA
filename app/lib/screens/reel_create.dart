import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../ui/tokens.dart';
import '../ui/page_kit.dart';
import '../ui/auth_kit.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/topics.dart';

/// TikTok-style reel recorder.
/// With a track chosen, the video is recorded without the microphone and the track plays along;
/// viewers hear the track in sync (no server-side video processing needed).
class ReelCreateScreen extends StatefulWidget {
  const ReelCreateScreen({super.key});
  @override
  State<ReelCreateScreen> createState() => _ReelCreateScreenState();
}

class _ReelCreateScreenState extends State<ReelCreateScreen> {
  static const maxSeconds = 30;
  List<CameraDescription> _cams = [];
  CameraController? _cam;
  int _camIndex = 0;
  Map<String, dynamic>? _track;
  final _music = AudioPlayer();
  bool _recording = false;
  double _elapsed = 0;
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  Future<void> _setup() async {
    final p = await [Permission.camera, Permission.microphone].request();
    if (p[Permission.camera] != PermissionStatus.granted) {
      setState(() => _error = 'Allow camera access to record reels');
      return;
    }
    try {
      _cams = await availableCameras();
      _camIndex = _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (_camIndex < 0) _camIndex = 0;
      await _openCamera();
    } catch (e) {
      setState(() => _error = 'Camera unavailable: ${errText(e)}');
    }
  }

  Future<void> _openCamera() async {
    final old = _cam;
    _cam = null;
    if (mounted) setState(() {});
    await old?.dispose();
    if (_cams.isEmpty) return;
    final c = CameraController(_cams[_camIndex], ResolutionPreset.medium, enableAudio: _track == null);
    await c.initialize();
    _cam = c;
    if (mounted) setState(() {});
  }

  Future<void> _pickTrack() async {
    final t = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _TrackPicker(),
    );
    if (!mounted) return;
    if (t != null && t['id'] == '__none') {
      setState(() => _track = null);
      await _music.stop();
    } else if (t != null) {
      setState(() => _track = t);
      await _music.setUrl(t['audio_url'] as String);
    }
    await _openCamera(); // microphone on only when there is no track
  }

  Future<void> _start() async {
    final c = _cam;
    if (c == null || _recording) return;
    try {
      await c.startVideoRecording();
      if (_track != null) {
        await _music.seek(Duration.zero);
        _music.play();
      }
      setState(() {
        _recording = true;
        _elapsed = 0;
      });
      _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
        setState(() => _elapsed += .1);
        if (_elapsed >= maxSeconds) _stop();
      });
    } catch (e) {
      toast(context, errText(e), bad: true);
    }
  }

  /// Pick a video already on the phone and post it as a reel (keeps its own sound).
  Future<void> _upload() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3));
    if (x == null || !mounted) return;
    final size = await File(x.path).length();
    if (size > 50 * 1024 * 1024) {
      if (mounted) toast(context, 'That video is over 50 MB. Please trim it or pick a shorter one.', bad: true);
      return;
    }
    await _music.pause();
    if (!mounted) return;
    final posted = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _ReelPost(path: x.path, track: null)));
    if (posted == true && mounted) Navigator.pop(context);
  }

  Future<void> _stop() async {
    final c = _cam;
    if (c == null || !_recording) return;
    _timer?.cancel();
    setState(() => _recording = false);
    await _music.pause();
    try {
      final file = await c.stopVideoRecording();
      if (_elapsed < 2) {
        if (mounted) toast(context, 'Hold a little longer (at least 2 seconds)');
        return;
      }
      if (!mounted) return;
      final posted = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _ReelPost(path: file.path, track: _track)));
      if (posted == true && mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cam?.dispose();
    _music.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _cam;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        if (_error != null)
          Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
        else if (c == null || !c.value.isInitialized)
          const Center(child: CircularProgressIndicator(color: C.gold))
        else
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(width: c.value.previewSize?.height ?? 720, height: c.value.previewSize?.width ?? 1280, child: CameraPreview(c)),
            ),
          ),
        SafeArea(
          child: Column(children: [
            LinearProgressIndicator(value: _elapsed / maxSeconds, color: C.gold, backgroundColor: Colors.white12, minHeight: 4),
            Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
              const Spacer(),
              GestureDetector(
                onTap: _recording ? null : _pickTrack,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.music_note, size: 18, color: C.gold),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(_track == null ? 'Add music' : '${_track!['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _recording || _cams.length < 2
                    ? null
                    : () {
                        _camIndex = (_camIndex + 1) % _cams.length;
                        _openCamera();
                      },
                icon: const Icon(Icons.cameraswitch, color: Colors.white),
              ),
            ]),
            const Spacer(),
            Text(_recording ? '${_elapsed.toStringAsFixed(1)}s' : 'Tap to record · up to $maxSeconds s, or upload a video', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _SideButton(icon: Icons.photo_library, label: 'Upload', onTap: _recording ? null : _upload),
            GestureDetector(
              onTap: _recording ? _stop : _start,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 84,
                height: 84,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 5)),
                padding: EdgeInsets.all(_recording ? 22 : 6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(color: C.ruby, borderRadius: BorderRadius.circular(_recording ? 8 : 40)),
                ),
              ),
            ),
            _SideButton(icon: Icons.music_note, label: _track == null ? 'Music' : 'Change', onTap: _recording ? null : _pickTrack),
            ]),
            const SizedBox(height: 30),
          ]),
        ),
      ]),
    );
  }
}

class _TrackPicker extends StatefulWidget {
  const _TrackPicker();
  @override
  State<_TrackPicker> createState() => _TrackPickerState();
}

/// Music picker like Instagram: "Used on Adda" (songs other reels used) plus a big free catalogue (Audius,
/// open licence, artists always credited) in tabs, and search.
class _TrackPickerState extends State<_TrackPicker> {
  static const _tabs = [
    ('adda', 'On Adda'),
    ('trending', 'Trending'),
    ('pop', 'Pop'),
    ('hiphop', 'Hip-Hop'),
    ('lofi', 'Lo-fi'),
    ('romantic', 'Romantic'),
    ('chill', 'Chill'),
    ('party', 'Party'),
    ('world', 'World'),
  ];
  static final Map<String, List<Map<String, dynamic>>> _cache = {};

  String _tab = 'trending';
  List<Map<String, dynamic>> _tracks = [];
  final _preview = AudioPlayer();
  final _search = TextEditingController();
  Timer? _debounce;
  String? _playing;
  String? _picking;
  bool _loading = true;
  String? _error;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _preview.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final q = _search.text.trim();
    final key = q.isNotEmpty ? 'q:$q' : _tab;
    final my = ++_req;
    final hit = _cache[key];
    setState(() {
      _error = null;
      _loading = hit == null;
      if (hit != null) _tracks = hit;
    });
    if (hit != null) return;
    try {
      List<Map<String, dynamic>> list;
      if (q.isEmpty && _tab == 'adda') {
        final r = await db.from('music_tracks').select().eq('active', true).order('uses', ascending: false).limit(100);
        list = List<Map<String, dynamic>>.from(r);
      } else {
        final r = await db.functions.invoke('music', body: q.isNotEmpty ? {'q': q} : {'tab': _tab});
        list = [for (final t in (r.data is Map ? (r.data['tracks'] as List? ?? const []) : const [])) Map<String, dynamic>.from(t as Map)];
      }
      _cache[key] = list;
      if (mounted && my == _req) {
        setState(() {
          _tracks = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && my == _req) {
        setState(() {
          _loading = false;
          _error = errText(e);
        });
      }
    }
  }

  Future<void> _toggle(Map<String, dynamic> t) async {
    if (_playing == t['id']) {
      await _preview.stop();
      setState(() => _playing = null);
      return;
    }
    setState(() => _playing = t['id'] as String);
    try {
      await _preview.setUrl(t['audio_url'] as String);
      _preview.play();
    } catch (_) {
      if (mounted) toast(context, "This song can't play right now");
    }
  }

  /// Catalogue songs are saved on our side first (so reels can point at them), then handed back.
  Future<void> _use(Map<String, dynamic> t) async {
    final src = t['source_id'];
    if (src == null) {
      Navigator.pop(context, t);
      return;
    }
    setState(() => _picking = t['id'] as String);
    try {
      final r = await db.functions.invoke('music', body: {'use': '$src'});
      final row = r.data is Map ? r.data['track'] : null;
      if (!mounted) return;
      if (row is Map) {
        await _preview.stop();
        if (mounted) Navigator.pop(context, Map<String, dynamic>.from(row));
      }
    } catch (e) {
      if (mounted) toast(context, errText(e));
    } finally {
      if (mounted) setState(() => _picking = null);
    }
  }

  Future<void> _report(Map<String, dynamic> t) async {
    try {
      await db.from('reports').insert({
        'reporter_id': myId,
        'reason': 'music_copyright',
        'details': 'Song ${t['id']}: ${t['title']} · ${t['artist']}',
      });
      if (mounted) toast(context, 'Thanks, our team will check this song');
    } catch (e) {
      if (mounted) toast(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    return SizedBox(
      height: MediaQuery.of(context).size.height * .85,
      child: Column(children: [
        const SizedBox(height: 8),
        Text('Add music', style: serif(20)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 450), _load);
                setState(() {});
              },
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Search songs or artists',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: searching
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _search.clear();
                          _load();
                        })
                    : null,
                filled: true,
                fillColor: Colors.white10,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
              ),
            ),
          ),
        ),
        if (!searching)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final (id, label) in _tabs)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _tab == id,
                      selectedColor: C.gold,
                      labelStyle: TextStyle(color: _tab == id ? const Color(0xFF1A1206) : null, fontWeight: FontWeight.w600),
                      onSelected: (_) {
                        setState(() => _tab = id);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
        TextButton(onPressed: () => Navigator.pop(context, {'id': '__none'}), child: const Text('No music (use my voice)', style: TextStyle(color: C.mute))),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: C.gold))
              : _error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, style: const TextStyle(color: C.mute), textAlign: TextAlign.center),
                        TextButton(onPressed: _load, child: const Text('Try again')),
                      ]),
                    )
                  : _tracks.isEmpty
                      ? EmptyState(searching ? 'No songs found' : 'No songs yet', icon: Icons.music_off)
                      : ListView.builder(
                          itemCount: _tracks.length,
                          itemBuilder: (_, i) {
                            final t = _tracks[i];
                            final cover = t['cover_url'] as String?;
                            final uses = t['uses'] as num?;
                            final secs = (t['duration_s'] as num?)?.toInt() ?? 0;
                            final sub = [
                              '${t['artist']}',
                              if (secs > 0) '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                              if (uses != null && uses > 0) '${compact(uses)} reels',
                            ].join(' · ');
                            return ListTile(
                              onLongPress: () => _report(t),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: cover != null
                                      ? CachedNetworkImage(imageUrl: cover, memCacheWidth: 144, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: C.card, child: const Icon(Icons.music_note, color: C.gold)))
                                      : Container(color: C.card, child: const Icon(Icons.music_note, color: C.gold)),
                                ),
                              ),
                              title: Text('${t['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute, fontSize: 12)),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                IconButton(icon: Icon(_playing == t['id'] ? Icons.pause_circle : Icons.play_circle, color: C.gold), onPressed: () => _toggle(t)),
                                _picking == t['id']
                                    ? const SizedBox(width: 48, child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.gold))))
                                    : TextButton(onPressed: _picking == null ? () => _use(t) : null, child: const Text('Use', style: TextStyle(color: C.gold, fontWeight: FontWeight.w700))),
                              ]),
                            );
                          },
                        ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Text('Free music from independent artists (Audius). Hold a song to report it.', style: TextStyle(color: C.mute, fontSize: 11), textAlign: TextAlign.center),
        ),
      ]),
    );
  }
}

class _ReelPost extends StatefulWidget {
  const _ReelPost({required this.path, required this.track});
  final String path;
  final Map<String, dynamic>? track;
  @override
  State<_ReelPost> createState() => _ReelPostState();
}

class _ReelPostState extends State<_ReelPost> {
  late final VideoPlayerController _v = VideoPlayerController.file(File(widget.path));
  final _a = AudioPlayer();
  final _caption = TextEditingController();
  bool _donations = true;
  String? _topic;
  int _who = 0;
  static const _tags = ['#adda', '#music', '#bangla', '#funny', '#party'];

  /// a tag is part of the caption: tap to add it, tap again to take it out
  void _tag(String t) {
    final words = _caption.text.split(' ').where((w) => w.isNotEmpty).toList();
    words.contains(t) ? words.remove(t) : words.add(t);
    final next = words.join(' ');
    if (next.length > 150) return;
    setState(() => _caption.text = next);
  }
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await _v.initialize();
    await _v.setLooping(true);
    if (widget.track != null) {
      await _v.setVolume(0);
      await _a.setUrl(widget.track!['audio_url'] as String);
      await _a.setLoopMode(LoopMode.one);
      _a.play();
    }
    _v.play();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _v.dispose();
    _a.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final bytes = await File(widget.path).readAsBytes();
      if (bytes.length > 50 * 1024 * 1024) throw Exception('This video is over 50 MB');
      final low = widget.path.toLowerCase();
      final ext = low.endsWith('.mov') ? 'mov' : low.endsWith('.webm') ? 'webm' : 'mp4';
      final url = await App.i.upload('reels', bytes, ext);
      await db.from('reels').insert({
        'user_id': myId,
        'video_url': url,
        'caption': _caption.text.trim(),
        'track_id': widget.track?['id'],
        'allow_donations': _donations,
        if (_topic != null) 'topic': _topic,
        // sent only when limited, so posting keeps working on an older database
        if (_who > 0) 'audience': const ['all', 'fans', 'me'][_who],
      });
    }, ok: 'Reel posted');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return PageShell(
      title: 'New reel',
      bottom: AuthButton(_busy ? 'Uploading…' : 'Post reel', busy: _busy, onTap: _post),
      children: [
        const SizedBox(height: 12),
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 300,
              child: _v.value.isInitialized ? AspectRatio(aspectRatio: _v.value.aspectRatio, child: VideoPlayer(_v)) : const SizedBox(width: 180, child: Center(child: CircularProgressIndicator(color: C.gold))),
            ),
          ),
        ),
        const PageLabel('Caption'),
        TextField(controller: _caption, maxLength: 150, maxLines: 2, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Say something about your reel')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _tags)
            Tap(
              onTap: () => _tag(t),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  gradient: _caption.text.split(' ').contains(t) ? U.gbtn : null,
                  color: _caption.text.split(' ').contains(t) ? null : const Color(0x14FFFFFF),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(t, style: jost(12, FontWeight.w700, _caption.text.split(' ').contains(t) ? U.dark : U.ink)),
              ),
            ),
        ]),
        if (widget.track != null) ...[
          const PageLabel('Music'),
          Group([SettingRow(icon: 'headset', title: '${widget.track!['title']}', sub: '${widget.track!['artist']}', trailing: const SizedBox.shrink())]),
        ],
        const SizedBox(height: 12),
        TopicPicker(value: _topic, onChanged: (t) => setState(() => _topic = t)),
        const SizedBox(height: 12),
        Group([
          SettingRow(
            icon: 'giftbox',
            title: 'Allow coin gifts',
            sub: 'Fans can send coins on this reel',
            trailing: GoldSwitch(on: _donations, onChanged: (v) => setState(() => _donations = v)),
          ),
          Column(children: [
            const SettingRow(icon: 'eye', prefix: 'mm', title: 'Who can watch', trailing: SizedBox.shrink()),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: AuthSeg(gold: true, labels: const ['Everyone', 'Fans', 'Only me'], index: _who, onChanged: (i) => setState(() => _who = i)),
            ),
          ]),
        ]),
      ],
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .4 : 1,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24)),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
          ]),
        ),
      );
}
