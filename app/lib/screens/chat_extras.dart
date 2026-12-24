import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/theme_fx.dart';

// ---------------------------------------------------------------- chat themes
class ChatTheme {
  const ChatTheme(this.id, this.name, this.bg, this.mine, this.theirs, {this.fx, this.mineText = const Color(0xFF1A1206)});
  final String id, name;
  final List<Color> bg, mine;
  final Color theirs, mineText;
  final String? fx; // animated layer from theme_fx
}

const chatThemes = [
  ChatTheme('classic', 'Classic', [Color(0xFF15111C), Color(0xFF0E0B13)], [Color(0xFFF2D27A), Color(0xFFD9A441)], Color(0xFF221C2C)),
  ChatTheme('royal', 'Royal Gold', [Color(0xFF3A2A12), Color(0xFF120D06)], [Color(0xFFFFE9A8), Color(0xFFE0A52A)], Color(0xFF3A2C18), fx: 'gold'),
  ChatTheme('midnight', 'Midnight', [Color(0xFF0B1A3A), Color(0xFF040812)], [Color(0xFF6AA8FF), Color(0xFF3A6AE0)], Color(0xFF16233F), mineText: Colors.white),
  ChatTheme('sakura', 'Sakura', [Color(0xFF5A2A4A), Color(0xFF1E0E1A)], [Color(0xFFFFB7D5), Color(0xFFE86AA0)], Color(0xFF3A1E30), fx: 'sakura'),
  ChatTheme('love', 'Love', [Color(0xFF6A1430), Color(0xFF14040A)], [Color(0xFFFF7A9A), Color(0xFFE0304E)], Color(0xFF3A0E1E), fx: 'love', mineText: Colors.white),
  ChatTheme('galaxy', 'Galaxy', [Color(0xFF1E0E4A), Color(0xFF05030F)], [Color(0xFFB07CFF), Color(0xFF6A3AE0)], Color(0xFF1E1640), fx: 'galaxy', mineText: Colors.white),
  ChatTheme('aurora', 'Aurora', [Color(0xFF0A3A4A), Color(0xFF030A14)], [Color(0xFF7CF5C5), Color(0xFF2AC8A0)], Color(0xFF12303A), fx: 'aurora'),
  ChatTheme('neon', 'Neon', [Color(0xFF2A0A4A), Color(0xFF05020F)], [Color(0xFFFF6AE0), Color(0xFFB02AE0)], Color(0xFF1E0E36), fx: 'neon', mineText: Colors.white),
];

ChatTheme chatThemeById(String? id) => chatThemes.firstWhere((t) => t.id == id, orElse: () => chatThemes.first);

Future<String?> loadChatTheme(String other) async {
  final p = await SharedPreferences.getInstance();
  return p.getString('chat_theme_$other') ?? p.getString('chat_theme');
}

Future<void> saveChatTheme(String other, String id, {bool all = false}) async {
  final p = await SharedPreferences.getInstance();
  await p.setString('chat_theme_$other', id);
  if (all) await p.setString('chat_theme', id);
}

class ChatBackground extends StatelessWidget {
  const ChatBackground({super.key, required this.theme});
  final ChatTheme theme;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: theme.bg))),
        if (theme.fx != null) Opacity(opacity: .7, child: ThemeFx(themeId: theme.fx!)),
      ]);
}

/// Pick a chat theme; returns (id, forAllChats)
Future<(String, bool)?> pickChatTheme(BuildContext context, String current) {
  var all = false;
  return showModalBottomSheet<(String, bool)>(
    context: context,
    backgroundColor: const Color(0xFF141019),
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Chat theme', textAlign: TextAlign.center, style: serif(20)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .62,
              children: [
                for (final t in chatThemes)
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx, (t.id, all)),
                    child: Column(children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(fit: StackFit.expand, children: [
                            ChatBackground(theme: t),
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                Align(alignment: Alignment.centerLeft, child: Container(width: 34, height: 12, decoration: BoxDecoration(color: t.theirs, borderRadius: BorderRadius.circular(6)))),
                                const SizedBox(height: 4),
                                Align(alignment: Alignment.centerRight, child: Container(width: 40, height: 12, decoration: BoxDecoration(gradient: LinearGradient(colors: t.mine), borderRadius: BorderRadius.circular(6)))),
                              ]),
                            ),
                            DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: t.id == current ? C.gold : Colors.white12, width: t.id == current ? 2 : 1))),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
              ],
            ),
            CheckboxListTile(
              value: all,
              onChanged: (v) => set(() => all = v ?? false),
              activeColor: C.gold,
              contentPadding: EdgeInsets.zero,
              title: const Text('Use for all my chats', style: TextStyle(fontSize: 13)),
            ),
          ]),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- uploads
final _signed = <String, String>{};

/// Private chat files are served through short-lived signed links.
Future<String> signedUrl(String bucket, String path) async {
  final key = '$bucket/$path';
  final hit = _signed[key];
  if (hit != null) return hit;
  final url = await db.storage.from(bucket).createSignedUrl(path, 60 * 60 * 6);
  _signed[key] = url;
  return url;
}

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

String _mime(String ext) => const {
      'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'gif': 'image/gif', 'heic': 'image/heic',
      'pdf': 'application/pdf', 'doc': 'application/msword', 'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel', 'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'txt': 'text/plain', 'zip': 'application/zip', 'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'mp4': 'video/mp4', 'apk': 'application/vnd.android.package-archive',
    }[ext] ??
    'application/octet-stream';

String fileSize(num b) => b >= 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : b >= 1024 ? '${(b / 1024).round()} KB' : '$b B';

/// Pick a photo, take one, or pick any file, upload it and return the message fields to insert.
Future<Map<String, dynamic>?> pickAndUploadAttachment(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF141019),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          for (final (id, icon, label, color) in const [
            ('gallery', Icons.photo_library, 'Photo', Color(0xFF6A8CFF)),
            ('camera', Icons.photo_camera, 'Camera', Color(0xFFFF6A8C)),
            ('file', Icons.insert_drive_file, 'File', Color(0xFF2FD3C6)),
          ])
            GestureDetector(
              onTap: () => Navigator.pop(ctx, id),
              child: Column(children: [
                CircleAvatar(radius: 28, backgroundColor: color, child: Icon(icon, color: Colors.white)),
                const SizedBox(height: 6),
                Text(label),
              ]),
            ),
        ]),
      ),
    ),
  );
  if (choice == null) return null;
  String? path;
  String name;
  int size;
  if (choice == 'file') {
    final r = await FilePicker.platform.pickFiles(withData: false);
    final f = r?.files.single;
    if (f == null || f.path == null) return null;
    path = f.path;
    name = f.name;
    size = f.size;
  } else {
    final x = await ImagePicker().pickImage(source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery, imageQuality: 82, maxWidth: 2000);
    if (x == null) return null;
    path = x.path;
    name = x.name;
    size = await x.length();
  }
  if (size > 25 * 1024 * 1024) {
    if (context.mounted) toast(context, 'Files up to 25 MB', bad: true);
    return null;
  }
  final ext = _ext(name);
  final isImage = const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'}.contains(ext);
  final key = '$myId/${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'bin' : ext}';
  await db.storage.from('chat-files').upload(key, File(path!), fileOptions: FileOptions(contentType: _mime(ext), upsert: false));
  return {
    'kind': 'text',
    'body': isImage ? '📷 Photo' : '📎 $name',
    'media_url': key,
    'meta': {'type': isImage ? 'image' : 'file', 'name': name, 'size': size, 'bucket': 'chat-files'},
  };
}

// ---------------------------------------------------------------- voice recording
class VoiceRecorder {
  final _rec = AudioRecorder();
  DateTime? _start;
  String? _path;
  final seconds = ValueNotifier<int>(0);
  Timer? _t;

  bool get recording => _start != null;

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: _path!);
    _start = DateTime.now();
    seconds.value = 0;
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      seconds.value++;
      if (seconds.value >= 120) stop();
    });
    return true;
  }

  /// stop and upload; null when cancelled or too short
  Future<Map<String, dynamic>?> stop({bool cancel = false}) async {
    _t?.cancel();
    final began = _start;
    _start = null;
    final p = await _rec.stop();
    if (cancel || began == null || p == null) return null;
    final ms = DateTime.now().difference(began).inMilliseconds;
    if (ms < 800) return null;
    final key = '$myId/${DateTime.now().millisecondsSinceEpoch}.m4a';
    await db.storage.from('voice').upload(key, File(p), fileOptions: const FileOptions(contentType: 'audio/mp4'));
    return {'kind': 'voice', 'body': '🎤 Voice message', 'media_url': key, 'meta': {'ms': ms, 'bucket': 'voice'}};
  }

  void dispose() {
    _t?.cancel();
    seconds.dispose();
    _rec.dispose();
  }
}

// ---------------------------------------------------------------- bubbles
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({super.key, required this.msg, required this.color});
  final Map<String, dynamic> msg;
  final Color color;
  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  AudioPlayer? _p;
  bool _loading = false;

  int get _ms => ((widget.msg['meta'] as Map?)?['ms'] as num? ?? 0).toInt();

  Future<void> _toggle() async {
    if (_p != null && _p!.playing) {
      await _p!.pause();
      setState(() {});
      return;
    }
    if (_p == null) {
      setState(() {
        _loading = true;
      });
      try {
        final url = await signedUrl('voice', '${widget.msg['media_url']}');
        _p = AudioPlayer();
        await _p!.setUrl(url);
        _p!.playerStateStream.listen((s) {
          if (s.processingState == ProcessingState.completed) {
            _p!.seek(Duration.zero);
            _p!.pause();
          }
          if (mounted) setState(() {});
        });
      } catch (e) {
        if (mounted) toast(context, 'Could not play this voice message', bad: true);
        _p = null;
      }
      if (mounted) setState(() {
        _loading = false;
      });
    }
    await _p?.play();
  }

  @override
  void dispose() {
    _p?.dispose();
    super.dispose();
  }

  String _fmt(int ms) => '${ms ~/ 60000}:${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final playing = _p?.playing ?? false;
    return SizedBox(
      width: 200,
      child: Row(children: [
        GestureDetector(
          onTap: _loading ? null : _toggle,
          child: CircleAvatar(
            radius: 18,
            backgroundColor: widget.color.withValues(alpha: .2),
            child: _loading
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: widget.color))
                : Icon(playing ? Icons.pause : Icons.play_arrow, color: widget.color),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: StreamBuilder<Duration>(
            stream: _p?.positionStream ?? const Stream.empty(),
            builder: (_, snap) {
              final pos = snap.data?.inMilliseconds ?? 0;
              final total = _ms > 0 ? _ms : 1;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                // simple waveform bars that fill as it plays
                SizedBox(
                  height: 22,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    for (var i = 0; i < 26; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: .8),
                          height: 4 + 16 * (0.3 + 0.7 * ((i * 37 + (widget.msg['id'] as num? ?? 1).toInt()) % 11) / 10),
                          decoration: BoxDecoration(
                            color: (i / 26) <= pos / total ? widget.color : widget.color.withValues(alpha: .35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ]),
                ),
                Text(_fmt(pos > 0 ? pos : _ms), style: TextStyle(fontSize: 10.5, color: widget.color.withValues(alpha: .8))),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

class AttachmentBubble extends StatelessWidget {
  const AttachmentBubble({super.key, required this.msg, required this.color});
  final Map<String, dynamic> msg;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final meta = Map<String, dynamic>.from(msg['meta'] as Map? ?? const {});
    final path = '${msg['media_url']}';
    final bucket = '${meta['bucket'] ?? 'chat-files'}';
    if (meta['type'] == 'image') {
      return FutureBuilder<String>(
        future: signedUrl(bucket, path),
        builder: (_, snap) => GestureDetector(
          onTap: snap.data == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => _PhotoView(url: snap.data!))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 210,
              height: 230,
              child: snap.data == null
                  ? Container(color: Colors.black26, child: const Center(child: CircularProgressIndicator(strokeWidth: 2, color: C.gold)))
                  : Image.network(snap.data!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image))),
            ),
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () async {
        try {
          final url = await signedUrl(bucket, path);
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        } catch (e) {
          if (context.mounted) toast(context, 'Could not open the file', bad: true);
        }
      },
      child: SizedBox(
        width: 220,
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.insert_drive_file, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${meta['name'] ?? 'File'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
              Text('${fileSize((meta['size'] as num? ?? 0))} · tap to open', style: TextStyle(color: color.withValues(alpha: .7), fontSize: 11)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: Center(child: InteractiveViewer(maxScale: 5, child: Image.network(url))),
      );
}
