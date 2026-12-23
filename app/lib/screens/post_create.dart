import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/topics.dart';
import 'meme.dart';

/// Backgrounds for text posts (key is stored in reels.bg).
const postBackgrounds = <String, List<Color>>{
  'sunset': [Color(0xFFFF7A59), Color(0xFFB0124B)],
  'ocean': [Color(0xFF1FA2FF), Color(0xFF12348F)],
  'royal': [Color(0xFF8E2DE2), Color(0xFF2A0B5E)],
  'emerald': [Color(0xFF1DBF8A), Color(0xFF0B4D3B)],
  'gold': [Color(0xFFF5C864), Color(0xFF8A5A12)],
  'night': [Color(0xFF2B2B3A), Color(0xFF0A0A12)],
};

/// The look of a text post: big centred text on a gradient.
class TextPostView extends StatelessWidget {
  const TextPostView({super.key, required this.text, required this.bg, this.small = false});
  final String text;
  final String? bg;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final c = postBackgrounds[bg] ?? postBackgrounds['royal']!;
    final len = text.length;
    final size = small ? 12.0 : (len < 40 ? 34.0 : len < 120 ? 26.0 : 20.0);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(colors: c, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(small ? 8 : 28),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: small ? 5 : 14,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w800, height: 1.25, shadows: const [Shadow(color: Colors.black38, blurRadius: 8)]),
          ),
        ),
      ),
    );
  }
}

/// Lets the person pick what to make: a video reel, a photo or a text post.
Future<void> showCreatePost(BuildContext context, Widget Function() videoScreen) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Create a post', style: serif(22)),
          const SizedBox(height: 12),
          Row(children: [
            for (final (icon, label, go) in [
              (Icons.videocam, 'Video', () => videoScreen()),
              (Icons.photo, 'Photo', () => const PostCreateScreen(photo: true)),
              (Icons.text_fields, 'Text', () => const PostCreateScreen(photo: false)),
              (Icons.theater_comedy, 'Meme', () => const MemeScreen()),
            ])
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => go()));
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                    child: Column(children: [Icon(icon, color: C.gold, size: 30), const SizedBox(height: 6), Text(label, style: const TextStyle(fontWeight: FontWeight.w700))]),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
}

/// Share a post: words on a colour, or a photo with a caption (tap "Add a photo"). Shown in Moments → Posts.
class PostCreateScreen extends StatefulWidget {
  const PostCreateScreen({super.key, required this.photo});
  final bool photo;
  @override
  State<PostCreateScreen> createState() => _PostCreateScreenState();
}

class _PostCreateScreenState extends State<PostCreateScreen> {
  final _text = TextEditingController();
  XFile? _image;
  String _bg = 'royal';
  String? _topic;
  bool _busy = false;
  /// a photo post (picked a picture) or a text post
  late bool _photo = widget.photo;

  @override
  void initState() {
    super.initState();
    if (widget.photo) WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1440, maxHeight: 1920, imageQuality: 85);
    if (!mounted) return;
    if (x == null && _image == null) {
      // no picture chosen: stay (or go back to) a text post
      if (widget.photo && _text.text.isEmpty) {
        Navigator.pop(context);
      } else {
        setState(() => _photo = false);
      }
      return;
    }
    if (x != null) {
      setState(() {
        _image = x;
        _photo = true;
      });
    }
  }

  Future<void> _post() async {
    final text = _text.text.trim();
    if (_photo && _image == null) return toast(context, 'Pick a photo first');
    if (!_photo && text.isEmpty) return toast(context, 'Write something first');
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      String url = '';
      if (_photo) {
        final bytes = await File(_image!.path).readAsBytes();
        if (bytes.length > 10 * 1024 * 1024) throw Exception('This photo is over 10 MB');
        url = await App.i.upload('reels', bytes, 'jpg');
      }
      await db.from('reels').insert({
        'user_id': myId,
        'media_type': _photo ? 'image' : 'text',
        'video_url': url,
        'cover_url': _photo ? url : null,
        'caption': text,
        'bg': _photo ? null : _bg,
        if (_topic != null) 'topic': _topic,
      });
    }, ok: 'Posted');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Share a post'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(child: SizedBox(width: 90, height: 38, child: GoldButton(label: 'Post', busy: _busy, onTap: _post))),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_photo) ...[
          GestureDetector(
            onTap: _busy ? null : _pick,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 4 / 5,
                child: _image == null
                    ? Container(color: C.card, child: const Center(child: Icon(Icons.add_photo_alternate, size: 48, color: C.gold)))
                    : Stack(fit: StackFit.expand, children: [
                        Image.file(File(_image!.path), fit: BoxFit.cover),
                        const Positioned(right: 8, top: 8, child: CircleAvatar(radius: 16, backgroundColor: Colors.black54, child: Icon(Icons.edit, size: 16, color: Colors.white))),
                      ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(controller: _text, maxLength: 300, maxLines: 4, minLines: 2, decoration: const InputDecoration(hintText: 'Write a caption…')),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _image = null;
                        _photo = false;
                      }),
              icon: const Icon(Icons.text_fields, color: C.gold),
              label: const Text('Remove photo — post text only', style: TextStyle(color: C.gold)),
            ),
          ),
          TopicPicker(value: _topic, onChanged: (t) => setState(() => _topic = t)),
        ] else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 4 / 5,
              child: Stack(fit: StackFit.expand, children: [
                DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: postBackgrounds[_bg]!, begin: Alignment.topLeft, end: Alignment.bottomRight))),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: TextField(
                      controller: _text,
                      autofocus: true,
                      maxLength: 300,
                      maxLines: null,
                      textAlign: TextAlign.center,
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(color: Colors.white, fontSize: _text.text.length < 40 ? 30 : 22, fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: 'What\'s on your mind?', hintStyle: TextStyle(color: Colors.white60), counterText: ''),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final e in postBackgrounds.entries)
                GestureDetector(
                  onTap: () => setState(() => _bg = e.key),
                  child: Container(
                    width: 44,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: e.value),
                      border: Border.all(color: _bg == e.key ? Colors.white : Colors.transparent, width: 3),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.add_photo_alternate, color: C.gold),
            label: const Text('Add a photo', style: TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
            style: OutlinedButton.styleFrom(side: const BorderSide(color: C.gold), padding: const EdgeInsets.symmetric(vertical: 12)),
          ),
          const SizedBox(height: 14),
          TopicPicker(value: _topic, onChanged: (t) => setState(() => _topic = t)),
        ],
      ]),
    );
  }
}
