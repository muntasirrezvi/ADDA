import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../services/api.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

/// "Day": a photo, short video or text that goes away after 24 hours.
const dayBgs = [
  [Color(0xFF5B2FD0), Color(0xFFC9408C)],
  [Color(0xFF0B3B6B), Color(0xFF1FB39A)],
  [Color(0xFF7A2A08), Color(0xFFF0A030)],
  [Color(0xFF8A0F3C), Color(0xFFFF6F91)],
  [Color(0xFF0A0A1C), Color(0xFF4A2A8A)],
  [Color(0xFF0C4A2E), Color(0xFF7FC24A)],
];

LinearGradient _bg(int i) => LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: dayBgs[i % dayBgs.length]);

/// gifts that can be sent from a Day (id, name, price)
const _dayGifts = [('rose', 'Rose', 1000), ('love', 'Love', 5000), ('star', 'Star', 10000), ('couple_hearts', 'Couple Hearts', 20000)];

/// Everything posted in the last 24 hours that I am allowed to see.
class Days {
  static final items = ValueNotifier<List<Map<String, dynamic>>>([]);

  static Future<void> load() async {
    try {
      final r = await App.i.rpc('day_feed');
      if (r is List) items.value = [for (final x in r) Map<String, dynamic>.from(x as Map)];
    } catch (_) {/* keep what we have */}
  }

  static List<Map<String, dynamic>> of(String user) => items.value.where((x) => x['user_id'] == user).toList();

  static bool isNew(String user) => of(user).any((x) => x['seen'] != true);

  /// other people with a day: unseen first
  static List<String> people() {
    final ids = <String>[];
    for (final x in items.value) {
      final id = x['user_id'] as String;
      if (id != myId && x['muted'] != true && !ids.contains(id)) ids.add(id);
    }
    ids.sort((a, b) => (isNew(b) ? 1 : 0) - (isNew(a) ? 1 : 0));
    return ids;
  }
}

String _ago(Object? at) {
  final t = DateTime.tryParse('$at');
  if (t == null) return '';
  final m = DateTime.now().difference(t).inMinutes;
  return m < 1 ? 'Just now' : (m < 60 ? '${m}m ago' : '${m ~/ 60}h ago');
}

/// The picture of one day item; [mini] is the small card version.
Widget _art(Map<String, dynamic> x, {bool mini = false}) {
  if (x['kind'] == 'txt') {
    final text = '${x['body']}';
    final size = mini ? 11.0 : (text.length < 25 ? 34.0 : (text.length < 60 ? 28.0 : (text.length < 110 ? 22.0 : 18.0)));
    return Container(
      decoration: BoxDecoration(gradient: _bg((x['bg'] as num?)?.toInt() ?? 0)),
      alignment: Alignment.center,
      padding: EdgeInsets.all(mini ? 8 : 28),
      child: Text(text, textAlign: TextAlign.center, maxLines: mini ? 5 : 10, overflow: TextOverflow.ellipsis, style: jost(size, FontWeight.w800, Colors.white, 1.3)),
    );
  }
  if (x['kind'] == 'vid') {
    return const ColoredBox(color: Color(0xFF150C26), child: Center(child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 30)));
  }
  return CachedNetworkImage(imageUrl: '${x['url']}', fit: mini ? BoxFit.cover : BoxFit.contain, errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF150C26)));
}

Future<void> openDay(BuildContext context, String user) async {
  final people = user == myId ? [myId!] : Days.people();
  if (!people.contains(user) || Days.of(user).isEmpty) return;
  await Navigator.push(
    context,
    PageRouteBuilder(
      opaque: true,
      pageBuilder: (_, __, ___) => DayViewer(people: people, start: people.indexOf(user)),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: child)),
    ),
  );
  await Days.load();
}

/// Camera, gallery or text, then the composer.
Future<void> addDay(BuildContext context) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF170E2A),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/ui/dy-add.webp', width: 62, height: 62),
          const SizedBox(height: 6),
          Text('Add to your day', style: jost(18, FontWeight.w800)),
          Text('It goes away after 24 hours.', style: jost(12, FontWeight.w500, U.mute)),
          const SizedBox(height: 14),
          Row(children: [
            for (final c in [('camera', 'Camera', 'dy-photo'), ('video', 'Video', 'dy-like'), ('gallery', 'Gallery', 'dy-add'), ('text', 'Text', 'dy-text')]) ...[
              Expanded(
                child: Tap(
                  onTap: () => Navigator.pop(ctx, c.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x1AFFFFFF))),
                    child: Column(children: [
                      if (c.$1 == 'video')
                        const SizedBox(width: 46, height: 46, child: Icon(Icons.videocam_rounded, size: 40, color: U.gold))
                      else if (c.$1 == 'gallery')
                        const SizedBox(width: 46, height: 46, child: Icon(Icons.photo_library_rounded, size: 38, color: U.gold))
                      else
                        Image.asset('assets/ui/${c.$3}.webp', width: 46, height: 46),
                      const SizedBox(height: 4),
                      Text(c.$2, style: jost(12, FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
              if (c.$1 != 'text') const SizedBox(width: 8),
            ],
          ]),
        ]),
      ),
    ),
  );
  if (how == null || !context.mounted) return;
  XFile? file;
  var kind = 'txt';
  try {
    final pick = ImagePicker();
    if (how == 'camera') {
      file = await pick.pickImage(source: ImageSource.camera, maxWidth: 1440, maxHeight: 1920, imageQuality: 85);
      kind = 'img';
    } else if (how == 'video') {
      file = await pick.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 30));
      kind = 'vid';
    } else if (how == 'gallery') {
      file = await pick.pickMedia(maxWidth: 1440, maxHeight: 1920, imageQuality: 85);
      final p = file?.path.toLowerCase() ?? '';
      kind = p.endsWith('.mp4') || p.endsWith('.mov') || p.endsWith('.webm') ? 'vid' : 'img';
    }
  } catch (e) {
    if (context.mounted) toast(context, errText(e), bad: true);
    return;
  }
  if ((how != 'text' && file == null) || !context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => DayComposer(kind: kind, path: file?.path)));
  await Days.load();
}

class DayComposer extends StatefulWidget {
  const DayComposer({super.key, required this.kind, this.path});
  final String kind;
  final String? path;
  @override
  State<DayComposer> createState() => _DayComposerState();
}

class _DayComposerState extends State<DayComposer> {
  final _text = TextEditingController();
  final _cap = TextEditingController();
  int _colour = 0;
  String _who = 'all';
  bool _busy = false;
  VideoPlayerController? _video;

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'vid') {
      _video = VideoPlayerController.file(File(widget.path!))
        ..initialize().then((_) {
          _video!
            ..setLooping(true)
            ..play();
          if (mounted) setState(() {});
        });
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    _text.dispose();
    _cap.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    if (widget.kind == 'txt' && _text.text.trim().isEmpty) return toast(context, 'Write something first');
    if (widget.kind == 'vid' && (_video?.value.duration.inSeconds ?? 0) > 30) return toast(context, 'A day video can be up to 30 seconds', bad: true);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      var url = '';
      if (widget.kind != 'txt') {
        final bytes = await File(widget.path!).readAsBytes();
        final limit = widget.kind == 'vid' ? 60 : 10;
        if (bytes.length > limit * 1024 * 1024) throw Exception('This file is over $limit MB');
        final low = widget.path!.toLowerCase();
        url = await App.i.upload('reels', bytes, widget.kind == 'img' ? 'jpg' : (low.endsWith('.mov') ? 'mov' : (low.endsWith('.webm') ? 'webm' : 'mp4')));
      }
      await App.i.rpc('day_add', {'p_kind': widget.kind, 'p_url': url, 'p_body': _text.text.trim(), 'p_bg': _colour, 'p_caption': _cap.text.trim(), 'p_audience': _who});
    }, ok: 'Shared to your day');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final txt = widget.kind == 'txt';
    return Scaffold(
      backgroundColor: const Color(0xFF07040D),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
            child: Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
              const SizedBox(width: 4),
              Text('Your day', style: jost(17, FontWeight.w800)),
            ]),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: txt ? _bg(_colour) : null, color: txt ? null : const Color(0xFF120B1F)),
              alignment: Alignment.center,
              child: txt
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        maxLines: null,
                        maxLength: 180,
                        textAlign: TextAlign.center,
                        cursorColor: Colors.white,
                        style: jost(28, FontWeight.w800, Colors.white, 1.3),
                        decoration: InputDecoration(border: InputBorder.none, filled: false, counterText: '', hintText: 'Write something…', hintStyle: jost(26, FontWeight.w700, Colors.white60)),
                      ),
                    )
                  : widget.kind == 'img'
                      ? Image.file(File(widget.path!), fit: BoxFit.contain)
                      : (_video?.value.isInitialized ?? false)
                          ? AspectRatio(aspectRatio: _video!.value.aspectRatio, child: VideoPlayer(_video!))
                          : const CircularProgressIndicator(color: U.gold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(children: [
              if (txt)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < dayBgs.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Tap(
                        onTap: () => setState(() => _colour = i),
                        child: Container(width: 38, height: 38, decoration: BoxDecoration(shape: BoxShape.circle, gradient: _bg(i), border: Border.all(color: i == _colour ? Colors.white : const Color(0x55FFFFFF), width: i == _colour ? 3 : 2))),
                      ),
                    ),
                ])
              else
                TextField(controller: _cap, maxLength: 80, style: jost(14), decoration: const InputDecoration(hintText: 'Add a caption', counterText: '')),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 10,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                for (final w in [('all', 'Everyone', Icons.public), ('friends', 'Friends', Icons.group)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Tap(
                      onTap: () => setState(() => _who = w.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), gradient: _who == w.$1 ? U.gg : null, color: _who == w.$1 ? null : const Color(0x14FFFFFF)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(w.$3, size: 16, color: _who == w.$1 ? U.dark : U.ink),
                          const SizedBox(width: 5),
                          Text(w.$2, style: jost(12, FontWeight.w800, _who == w.$1 ? U.dark : U.ink)),
                        ]),
                      ),
                    ),
                  ),
                  ]),
                Tap(
                  onTap: _busy ? null : _share,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), gradient: U.gbtn),
                    child: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: U.dark))
                        : Text('Share to day', style: jost(13, FontWeight.w800, U.dark)),
                  ),
                ),
                ],
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class DayViewer extends StatefulWidget {
  const DayViewer({super.key, required this.people, required this.start});
  final List<String> people;
  final int start;
  @override
  State<DayViewer> createState() => _DayViewerState();
}

class _DayViewerState extends State<DayViewer> with SingleTickerProviderStateMixin {
  late final AnimationController _bar = AnimationController(vsync: this, duration: const Duration(seconds: 5))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _step(1);
    });
  final _reply = TextEditingController();
  final _focus = FocusNode();
  late int _u = widget.start;
  int _i = 0;
  VideoPlayerController? _video;
  String _armed = '';
  bool _busy = false;

  List<Map<String, dynamic>> get _list => Days.of(widget.people[_u]);
  Map<String, dynamic> get _cur => _list[_i];
  bool get _mine => widget.people[_u] == myId;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => _focus.hasFocus ? _pause() : _resume());
    _first();
    _show();
  }

  void _first() {
    final n = _list.indexWhere((x) => x['seen'] != true);
    _i = _mine || n < 0 ? 0 : n;
  }

  @override
  void dispose() {
    _video?.dispose();
    _bar.dispose();
    _reply.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _show() async {
    _bar
      ..stop()
      ..value = 0
      ..duration = const Duration(seconds: 5);
    _armed = '';
    final old = _video;
    _video = null;
    old?.dispose();
    final x = _cur;
    if (!_mine) {
      x['seen'] = true;
      App.i.rpc('day_seen', {'p_id': x['id']}).catchError((_) => null);
    }
    if (x['kind'] == 'vid') {
      final v = VideoPlayerController.networkUrl(Uri.parse('${x['url']}'));
      _video = v;
      try {
        await v.initialize();
      } catch (_) {
        if (mounted && _video == v) _bar.forward();
        return;
      }
      if (!mounted || _video != v) return;
      _bar.duration = Duration(milliseconds: v.value.duration.inMilliseconds.clamp(1000, 30000));
      v.play();
      setState(() {});
    }
    _bar.forward();
  }

  void _pause() {
    _bar.stop();
    _video?.pause();
  }

  void _resume() {
    if (!mounted || _focus.hasFocus) return;
    if (!_bar.isCompleted) _bar.forward();
    _video?.play();
  }

  void _step(int k) {
    if (!mounted) return;
    if (k > 0) {
      if (_i < _list.length - 1) {
        _i++;
      } else if (_u < widget.people.length - 1) {
        _u++;
        _first();
      } else {
        Navigator.of(context).maybePop();
        return;
      }
    } else if (_i > 0) {
      _i--;
    } else if (_u > 0) {
      _u--;
      _i = _list.length - 1;
    }
    setState(() {});
    _show();
  }

  void _jump(int k) {
    final n = _u + k;
    if (n < 0) return;
    if (n >= widget.people.length) {
      Navigator.of(context).maybePop();
      return;
    }
    _u = n;
    _first();
    setState(() {});
    _show();
  }

  Future<void> _send(String text) async {
    final to = widget.people[_u];
    final body = '↩ Day: $text';
    final ok = await attempt(context, () async {
      final s = await App.i.rpc('dm_status', {'p_user': to});
      if (s is Map && s['can'] != true) {
        await App.i.rpc('dm_request', {'p_to': to, 'p_body': body});
      } else {
        await db.from('direct_messages').insert({'sender_id': myId, 'receiver_id': to, 'body': body, 'kind': 'text'});
      }
    }, ok: 'Reply sent');
    if (ok) _reply.clear();
    _focus.unfocus();
  }

  Future<void> _like() async {
    final x = _cur;
    final on = x['liked'] != true;
    setState(() => x['liked'] = on);
    await App.i.rpc('day_seen', {'p_id': x['id'], 'p_like': on}).catchError((_) => null);
  }

  /// first tap arms the gift, the second sends it
  Future<void> _gift(String id, String name) async {
    if (_busy) return;
    if (_armed != id) {
      _pause();
      setState(() => _armed = id);
      Future.delayed(const Duration(milliseconds: 3500), () {
        if (mounted && _armed == id) {
          setState(() => _armed = '');
          _resume();
        }
      });
      return;
    }
    _busy = true;
    await attempt(context, () => App.i.rpc('send_gift', {'p_room': null, 'p_receivers': [widget.people[_u]], 'p_gift': id, 'p_qty': 1}), ok: '$name sent');
    _busy = false;
    if (!mounted) return;
    setState(() => _armed = '');
    App.i.walletSoon();
    _resume();
  }

  Future<void> _viewers() async {
    _pause();
    List rows = [];
    try {
      rows = await App.i.rpc('day_viewers', {'p_id': _cur['id']}) as List;
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF170E2A),
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
          Padding(padding: const EdgeInsets.all(8), child: Text('Who saw it', style: jost(17, FontWeight.w800))),
          if (rows.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('No views yet', textAlign: TextAlign.center, style: jost(13, FontWeight.w500, U.mute))),
          for (final r in rows)
            ListTile(
              leading: Avatar(profile: Map<String, dynamic>.from(r as Map), size: 42, decor: false),
              title: Text('${r['username']}', style: jost(14, FontWeight.w700)),
              trailing: r['liked'] == true ? const Icon(Icons.favorite, color: U.ruby) : null,
            ),
        ]),
      ),
    );
    _resume();
  }

  Future<void> _delete() async {
    _pause();
    if (!await confirm(context, 'Delete this day?', 'It will be removed for everyone.', yes: 'Delete', danger: true)) return _resume();
    if (!mounted || !await attempt(context, () => App.i.rpc('day_delete', {'p_id': _cur['id']}))) return;
    await Days.load();
    if (!mounted) return;
    if (_list.isEmpty) {
      Navigator.pop(context);
      return;
    }
    _i = _i.clamp(0, _list.length - 1);
    setState(() {});
    _show();
  }

  Future<void> _more() async {
    _pause();
    final who = widget.people[_u];
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF170E2A),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.volume_off, color: U.gold), title: const Text('Mute this day'), onTap: () => Navigator.pop(ctx, 'mute')),
          ListTile(leading: const Icon(Icons.flag, color: U.ruby), title: const Text('Report'), onTap: () => Navigator.pop(ctx, 'report')),
        ]),
      ),
    );
    if (!mounted) return;
    if (pick == 'mute') {
      if (await attempt(context, () => App.i.rpc('day_mute', {'p_user': who}), ok: 'Muted. Unmute from their circle in Inbox.') && mounted) Navigator.pop(context);
      return;
    }
    if (pick == 'report') {
      final x = _cur;
      await attempt(context, () => db.from('reports').insert({'reporter_id': myId, 'target_user': who, 'reason': 'day', 'details': 'Day ${x['id']} ${x['url']} ${x['body']} ${x['caption']}'}), ok: 'Thanks, our team will review it');
    }
    _resume();
  }

  Widget _round(IconData icon, VoidCallback onTap) => IconButton(onPressed: onTap, icon: Icon(icon, color: Colors.white, shadows: const [Shadow(blurRadius: 6)]));

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty || _i >= _list.length) return const Scaffold(backgroundColor: Color(0xFF07040D));
    final x = _cur;
    final caption = '${x['caption'] ?? ''}';
    final views = (x['views'] as num?)?.toInt() ?? 0;
    return Scaffold(
      backgroundColor: const Color(0xFF07040D),
      resizeToAvoidBottomInset: true,
      body: Stack(children: [
        Positioned.fill(
          child: x['kind'] == 'vid'
              ? Center(
                  child: (_video?.value.isInitialized ?? false) ? AspectRatio(aspectRatio: _video!.value.aspectRatio, child: VideoPlayer(_video!)) : const CircularProgressIndicator(color: U.gold),
                )
              : _art(x),
        ),
        // tap left = back, tap right = next, hold = pause, swipe = next person / close
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              if (_focus.hasFocus) return _focus.unfocus();
              _step(d.localPosition.dx < MediaQuery.sizeOf(context).width * .32 ? -1 : 1);
            },
            onLongPressStart: (_) => _pause(),
            onLongPressEnd: (_) => _resume(),
            onHorizontalDragEnd: (d) => _jump((d.primaryVelocity ?? 0) < 0 ? 1 : -1),
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 200) Navigator.pop(context);
            },
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 130,
          child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xB3000000), Color(0x00000000)])))),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: AnimatedBuilder(
                animation: _bar,
                builder: (_, __) => Row(children: [
                  for (var k = 0; k < _list.length; k++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(minHeight: 3, value: k < _i ? 1 : (k > _i ? 0 : _bar.value), backgroundColor: const Color(0x4DFFFFFF), color: Colors.white),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 2, 0),
              child: Row(children: [
                Expanded(
                  child: Tap(
                    onTap: () async {
                      _pause();
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: widget.people[_u])));
                      _resume();
                    },
                    child: Row(children: [
                      Avatar(profile: {'username': x['username'], 'avatar_url': x['avatar_url']}, size: 38, decor: false),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_mine ? 'Your day' : '${x['username']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(14, FontWeight.w800, Colors.white)),
                          Text('${_ago(x['created_at'])}${x['audience'] == 'friends' ? ' · Friends' : ''}', style: jost(11, FontWeight.w500, Colors.white70)),
                        ]),
                      ),
                    ]),
                  ),
                ),
                if (_mine) _round(Icons.delete_outline, _delete) else _round(Icons.more_vert, _more),
                _round(Icons.close, () => Navigator.pop(context)),
              ]),
            ),
            const Spacer(),
            if (caption.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(16)),
                child: Text(caption, textAlign: TextAlign.center, style: jost(14, FontWeight.w600, Colors.white)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _mine
                  ? Row(children: [
                      _pill(Icons.visibility, views == 1 ? '1 view' : '$views views', _viewers),
                      const Spacer(),
                      _pill(Icons.add, 'Add more', () async {
                        _pause();
                        await addDay(context);
                        if (!mounted) return;
                        setState(() {});
                        _resume();
                      }),
                    ])
                  : Column(children: [
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        _react(Image.asset('assets/ui/dy-like.webp', width: 40, height: 40), x['liked'] == true ? 'Liked' : 'Like', x['liked'] == true, _like),
                        for (final g in _dayGifts)
                          _react(Image.asset('assets/gifts/${g.$1}.webp', width: 40, height: 40), _armed == g.$1 ? 'Send' : compact(g.$3), _armed == g.$1, () => _gift(g.$1, g.$2)),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _reply,
                            focusNode: _focus,
                            style: jost(14, FontWeight.w500, Colors.white),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (t) {
                              if (t.trim().isNotEmpty) _send(t.trim());
                            },
                            decoration: InputDecoration(
                              hintText: 'Reply to ${x['username']}…',
                              filled: true,
                              fillColor: const Color(0xB80B0714),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Color(0x33FFFFFF))),
                              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: U.gold)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tap(
                          onTap: () {
                            if (_reply.text.trim().isNotEmpty) _send(_reply.text.trim());
                          },
                          child: Container(width: 48, height: 48, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: U.gg), child: const Icon(Icons.send_rounded, color: U.dark)),
                        ),
                      ]),
                    ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(color: const Color(0xE01A1026), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x2BFFFFFF))),
          child: Row(children: [Icon(icon, size: 18, color: U.gold), const SizedBox(width: 6), Text(label, style: jost(13, FontWeight.w800, Colors.white))]),
        ),
      );

  Widget _react(Widget art, String label, bool on, VoidCallback onTap) => Expanded(
        child: Tap(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: on ? const Color(0x33E8C47C) : null, border: Border.all(color: on ? U.gold : Colors.transparent)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [art, const SizedBox(height: 3), Text(label, style: jost(11, FontWeight.w800, Colors.white))]),
          ),
        ),
      );
}

/// Home: "Add day" card, then everyone's day as cards.
class DayCards extends StatefulWidget {
  const DayCards({super.key});
  @override
  State<DayCards> createState() => _DayCardsState();
}

class _DayCardsState extends State<DayCards> {
  @override
  void initState() {
    super.initState();
    Days.load();
  }

  Widget _card({required Widget child, required String name, required VoidCallback onTap, Widget? corner, Widget? badge}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tap(
          onTap: onTap,
          child: Container(
            width: 88,
            height: 132,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x2BFFFFFF), width: 1.5),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B1F6B), Color(0xFF150C26)]),
            ),
            child: Stack(fit: StackFit.expand, children: [
              child,
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC000000)]))),
              if (badge != null) Positioned(left: 6, top: 6, child: badge),
              if (corner != null) Positioned(right: 4, top: 4, child: corner),
              Positioned(left: 7, right: 7, bottom: 7, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: jost(11, FontWeight.w800, Colors.white))),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Days.items,
        builder: (context, _, __) {
          final mine = myId == null ? const <Map<String, dynamic>>[] : Days.of(myId!);
          return SizedBox(
            height: 132,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
              _card(
                name: mine.isEmpty ? 'Add day' : 'Your day',
                onTap: () => mine.isEmpty ? addDay(context) : openDay(context, myId!),
                child: mine.isEmpty ? Center(child: Image.asset('assets/ui/dy-add.webp', width: 58)) : _art(mine.last, mini: true),
                corner: mine.isEmpty ? null : Tap(onTap: () => addDay(context), child: Image.asset('assets/ui/dy-add.webp', width: 30)),
              ),
              for (final p in Days.people())
                _card(
                  name: '${Days.of(p).last['username']}',
                  onTap: () => openDay(context, p),
                  child: _art(Days.of(p).last, mini: true),
                  badge: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Days.isNew(p) ? const Color(0xFFFFD166) : const Color(0x66FFFFFF), width: 2)),
                    child: Avatar(profile: {'username': Days.of(p).last['username'], 'avatar_url': Days.of(p).last['avatar_url']}, size: 28, decor: false),
                  ),
                ),
            ]),
          );
        },
      );
}

/// Inbox: "Your day", then friends with a day or online now, as circles.
class DayCircles extends StatefulWidget {
  const DayCircles({super.key, required this.online, required this.onChat});
  final List<String> online;
  final ValueChanged<String> onChat;
  @override
  State<DayCircles> createState() => _DayCirclesState();
}

class _DayCirclesState extends State<DayCircles> {
  @override
  void initState() {
    super.initState();
    Days.load();
  }

  Widget _circle({required Map<String, dynamic>? profile, required String name, required VoidCallback onTap, bool fresh = false, bool has = false, bool online = false, bool muted = false, VoidCallback? onAdd}) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Opacity(
          opacity: muted ? .45 : 1,
          child: Tap(
            onTap: onTap,
            child: SizedBox(
              width: 66,
              child: Column(children: [
                Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 64,
                    height: 64,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: fresh ? const SweepGradient(colors: [Color(0xFFFFD98A), Color(0xFFFF4F9B), Color(0xFF8A4DFF), Color(0xFFFFD98A)]) : null,
                      color: fresh ? null : (has ? const Color(0x38FFFFFF) : Colors.transparent),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1A1026)),
                      child: Avatar(profile: profile, size: 54, decor: false),
                    ),
                  ),
                  if (online) Positioned(right: 1, bottom: 1, child: Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF2FD46B), border: Border.all(color: const Color(0xFF1A1026), width: 3)))),
                  if (onAdd != null) Positioned(right: -4, bottom: -4, child: Tap(onTap: onAdd, child: Image.asset('assets/ui/dy-add.webp', width: 30))),
                ]),
                const SizedBox(height: 5),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );

  Future<void> _unmute(String user) async {
    if (await attempt(context, () => App.i.rpc('day_mute', {'p_user': user, 'p_on': false}), ok: 'Unmuted')) await Days.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Days.items,
        builder: (context, items, __) {
          final mine = myId == null ? const <Map<String, dynamic>>[] : Days.of(myId!);
          final muted = <String>{for (final x in items) if (x['muted'] == true) x['user_id'] as String};
          final withDay = Days.people();
          final people = <String>[...withDay, ...widget.online.where((u) => !withDay.contains(u) && !muted.contains(u) && u != myId), ...muted];
          return SizedBox(
            height: 90,
            child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
              _circle(
                profile: Profiles.get(myId),
                name: 'Your day',
                fresh: mine.isNotEmpty,
                onTap: () => mine.isEmpty ? addDay(context) : openDay(context, myId!),
                onAdd: () => addDay(context),
              ),
              for (final p in people)
                _circle(
                  profile: Profiles.get(p) ?? {'username': Days.of(p).lastOrNull?['username'], 'avatar_url': Days.of(p).lastOrNull?['avatar_url']},
                  name: '${Profiles.get(p)?['username'] ?? Days.of(p).lastOrNull?['username'] ?? ''}',
                  has: withDay.contains(p),
                  fresh: withDay.contains(p) && Days.isNew(p),
                  online: widget.online.contains(p),
                  muted: muted.contains(p),
                  onTap: () => muted.contains(p) ? _unmute(p) : (withDay.contains(p) ? openDay(context, p) : widget.onChat(p)),
                ),
            ]),
          );
        },
      );
}
