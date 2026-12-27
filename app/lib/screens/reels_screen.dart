import 'dart:ui' show ImageFilter;
import 'meme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/topics.dart';
import 'post_create.dart';
import 'profile_screen.dart';
import 'reel_create.dart';
import 'reel_menu.dart';

const reelSelect = '*, user:profiles!reels_user_id_fkey(id, username, avatar_url, avatar_preset, role), track:music_tracks(id, title, artist, audio_url)';

class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key, required this.active, this.initial, this.startIndex = 0, this.videosOnly = false, this.followingOnly = false, this.title});
  final bool active;
  /// only video reels (photo and text posts live in Moments → Posts)
  final bool videosOnly;
  /// only reels from people you follow
  final bool followingOnly;
  /// replaces the "Reels" title (Moments puts its Posts / Reels switch here)
  final Widget? title;
  final List<Map<String, dynamic>>? initial;
  final int startIndex;
  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  late final PageController _pc = PageController(initialPage: widget.startIndex);
  final List<Map<String, dynamic>> _reels = [];
  final Set<String> _liked = {};
  Set<String>? _hidden;
  List<String>? _following;
  int _index = 0;
  int _fetched = 0;
  bool _loading = false;
  bool _done = false;
  /// topic filter (null = everything)
  String? _topic;

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex;
    if (widget.initial != null) {
      _reels.addAll(widget.initial!);
      _done = true;
      _loadLikes(_reels);
    } else {
      _more();
    }
    Topics.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _pickTopic(String? t) {
    if (_topic == t) return;
    setState(() {
      _topic = t;
      _index = 0;
    });
    if (_pc.hasClients) _pc.jumpToPage(0);
    _refresh();
  }

  Widget _topicBar() {
    final list = Topics.list;
    if (list.isEmpty || widget.initial != null) return const SizedBox.shrink();
    Widget chip(String? id, String label) {
      final on = _topic == id;
      return GestureDetector(
        onTap: () => _pickTopic(id),
        child: Container(
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: on ? C.gold : Colors.black45,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? C.gold : Colors.white24),
          ),
          child: Text(label, style: TextStyle(color: on ? Colors.black : Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
      );
    }

    return SizedBox(
      height: 32,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        chip(null, 'For you'),
        for (final t in list) chip('${t['id']}', '#${t['name']}${t['hot'] == true ? ' 🔥' : ''}'),
      ]),
    );
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    _loading = true;
    try {
      _hidden ??= Set<String>.from((await db.from('reel_hidden').select('reel_id').eq('user_id', myId!)).map((r) => r['reel_id'] as String));
      final topic = _topic;
      var q = db.from('reels').select(reelSelect).eq('status', 'active');
      if (topic != null) q = q.eq('topic', topic);
      if (widget.videosOnly) q = q.eq('media_type', 'video');
      if (widget.followingOnly) {
        _following ??= (await db.from('user_follows').select('followee_id').eq('follower_id', myId!).limit(300)).map((r) => r['followee_id'] as String).toList();
        q = q.inFilter('user_id', _following!);
      }
      final rows = await q.order('created_at', ascending: false).range(_fetched, _fetched + 14);
      if (topic != _topic) {
        // the filter changed while loading: start again for the new one
        _loading = false;
        _reels.clear();
        _fetched = 0;
        _done = false;
        return _more();
      }
      _fetched += rows.length;
      final list = List<Map<String, dynamic>>.from(rows).where((r) => !_hidden!.contains(r['id'])).toList();
      if (rows.length < 15) _done = true;
      _reels.addAll(list);
      await _loadLikes(list);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    _loading = false;
    if (mounted) setState(() {});
  }

  Future<void> _loadLikes(List<Map<String, dynamic>> list) async {
    if (list.isEmpty) return;
    final r = await db.from('reel_likes').select('reel_id').eq('user_id', myId!).inFilter('reel_id', list.map((e) => e['id']).toList());
    _liked.addAll(r.map((e) => e['reel_id'] as String));
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    _reels.clear();
    _following = null;
    _fetched = 0;
    _done = false;
    await _more();
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        if (_reels.isEmpty)
          _loading
              ? const Center(child: CircularProgressIndicator(color: C.gold))
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(children: [
                    const SizedBox(height: 200),
                    EmptyState(widget.followingOnly && _topic == null ? 'Follow people to see their reels here' : _topic == null ? 'No reels yet. Be the first!' : 'No posts in #${Topics.nameOf(_topic) ?? _topic} yet', icon: Icons.videocam),
                  ]),
                )
        else
          RefreshIndicator(
            color: C.gold,
            onRefresh: _refresh,
            child: PageView.builder(
              controller: _pc,
              scrollDirection: Axis.vertical,
              itemCount: _reels.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                if (i >= _reels.length - 3) _more();
              },
              itemBuilder: (_, i) => ReelPlayer(
                key: ValueKey(_reels[i]['id']),
                reel: _reels[i],
                playing: widget.active && i == _index,
                liked: _liked.contains(_reels[i]['id']),
                onLiked: (v) => setState(() => v ? _liked.add(_reels[i]['id'] as String) : _liked.remove(_reels[i]['id'])),
                onMenu: (res) => setState(() {
                  if (res == ReelMenuResult.deleted || res == ReelMenuResult.hidden) {
                    _hidden?.add(_reels[i]['id'] as String);
                    _reels.removeAt(i);
                    if (_index >= _reels.length && _index > 0) _index = _reels.length - 1;
                  }
                }),
              ),
            ),
          ),
        SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 52,
              child: Stack(alignment: Alignment.center, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 52),
                  child: widget.title ?? Text('Reels', style: serif(24, color: Colors.white)),
                ),
                if (widget.initial != null) const Positioned(left: 4, child: BackButton(color: Colors.white)),
                Positioned(
                  right: 62,
                  child: Tooltip(
                    message: 'Meme maker',
                    child: GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MemeScreen())),
                      child: Container(
                        width: 42,
                        height: 42,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x66000000), border: Border.all(color: const Color(0x33FFFFFF))),
                        child: Image.asset('assets/ui/mm-mask.webp'),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  child: Tooltip(
                    message: 'New reel',
                    child: GestureDetector(
                      onTap: () => widget.videosOnly
                          ? Navigator.push(context, MaterialPageRoute(builder: (_) => const ReelCreateScreen()))
                          : showCreatePost(context, () => const ReelCreateScreen()),
                      child: Container(
                        width: 42,
                        height: 42,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x66000000), border: Border.all(color: const Color(0x33FFFFFF))),
                        child: Image.asset('assets/ui/p-upload.webp'),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            _topicBar(),
          ]),
        ),
      ]),
    );
  }
}

class ReelPlayer extends StatefulWidget {
  const ReelPlayer({super.key, required this.reel, required this.playing, required this.liked, required this.onLiked, this.onMenu});
  final Map<String, dynamic> reel;
  final ValueChanged<ReelMenuResult>? onMenu;
  final bool playing;
  final bool liked;
  final void Function(bool) onLiked;
  @override
  State<ReelPlayer> createState() => _ReelPlayerState();
}

class _ReelPlayerState extends State<ReelPlayer> {
  VideoPlayerController? _v;
  AudioPlayer? _a;
  bool _ready = false;
  bool _paused = false;
  bool _counted = false;
  late int _likes = (widget.reel['likes'] as num?)?.toInt() ?? 0;
  late int _comments = (widget.reel['comments'] as num?)?.toInt() ?? 0;

  Map<String, dynamic>? get _track => widget.reel['track'] as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _init();
  }

  /// photo and text posts have no video
  bool get _still => widget.reel['media_type'] == 'image' || widget.reel['media_type'] == 'text';

  Future<void> _init() async {
    if (_still) {
      if (!_counted) {
        _counted = true;
        App.i.rpc('view_reel', {'p_reel': widget.reel['id']}).catchError((_) => null);
      }
      return;
    }
    if (_v != null) return;
    final v = VideoPlayerController.networkUrl(Uri.parse(widget.reel['video_url'] as String));
    _v = v;
    try {
      await v.initialize();
      await v.setLooping(true);
      final t = _track;
      if (t != null && t['audio_url'] != null) {
        await v.setVolume(0);
        final a = AudioPlayer();
        _a = a;
        await a.setUrl(t['audio_url'] as String);
        await a.setLoopMode(LoopMode.one);
      }
      if (!mounted) return;
      setState(() => _ready = true);
      _sync();
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  void _sync() {
    final v = _v;
    if (v == null || !_ready) return;
    if (widget.playing && !_paused) {
      v.play();
      _a?.play();
      if (!_counted) {
        _counted = true;
        App.i.rpc('view_reel', {'p_reel': widget.reel['id']}).catchError((_) => null);
      }
    } else {
      v.pause();
      _a?.pause();
    }
  }

  @override
  void didUpdateWidget(covariant ReelPlayer old) {
    super.didUpdateWidget(old);
    if (widget.playing && (_v == null || _still)) _init();
    if (old.playing != widget.playing) {
      if (widget.playing) {
        _v?.seekTo(Duration.zero);
        _a?.seek(Duration.zero);
      }
      _sync();
    }
  }

  @override
  void dispose() {
    _v?.dispose();
    _a?.dispose();
    super.dispose();
  }

  Future<void> _like() async {
    final was = widget.liked;
    widget.onLiked(!was);
    setState(() => _likes += was ? -1 : 1);
    try {
      await App.i.rpc('toggle_reel_like', {'p_reel': widget.reel['id']});
    } catch (e) {
      widget.onLiked(was);
      setState(() => _likes += was ? 1 : -1);
    }
  }

  Future<void> _donate() async {
    final user = widget.reel['user'] as Map?;
    if (user?['id'] == myId) return toast(context, 'You cannot donate to your own reel');
    final amount = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Support ${user?['username'] ?? 'this creator'}', style: serif(20)),
            const SizedBox(height: 4),
            ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => Text('You have ${grouped(c)} coins', style: const TextStyle(color: C.mute))),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              for (final v in const [20000, 100000, 200000, 1000000, 2000000, 10000000])
                ActionChip(avatar: const Icon(Icons.monetization_on, color: C.gold, size: 18), label: Text(compact(v)), onPressed: () => Navigator.pop(ctx, v)),
            ]),
          ]),
        ),
      ),
    );
    if (amount == null || !mounted) return;
    await attempt(context, () async {
      final r = await App.i.rpc('donate_reel', {'p_reel': widget.reel['id'], 'p_coins': amount});
      App.i.coins.value = ((r as Map)['coins'] as num).toInt();
    }, ok: 'Thank you! ${compact(amount)} coins sent');
  }

  void _openComments() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _Comments(reel: widget.reel, onAdded: () => setState(() => _comments++)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reel;
    final user = Map<String, dynamic>.from(r['user'] as Map? ?? {});
    final v = _v;
    return GestureDetector(
      onTap: () {
        setState(() => _paused = !_paused);
        _sync();
      },
      onDoubleTap: widget.liked ? null : _like,
      child: Stack(fit: StackFit.expand, children: [
        Container(color: Colors.black),
        if (r['media_type'] == 'text')
          TextPostView(text: '${r['caption'] ?? ''}', bg: r['bg'] as String?)
        else if (r['media_type'] == 'image')
          Stack(fit: StackFit.expand, children: [
            // the photo blurred behind it fills the screen; the photo itself is shown whole
            ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: CachedNetworkImage(imageUrl: '${r['video_url']}', fit: BoxFit.cover)),
            CachedNetworkImage(imageUrl: '${r['video_url']}', fit: BoxFit.contain, placeholder: (_, __) => const Center(child: CircularProgressIndicator(color: C.gold))),
          ])
        else if (_ready && v != null)
          FittedBox(fit: BoxFit.cover, child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)))
        else
          const Center(child: CircularProgressIndicator(color: C.gold)),
        if (_paused && !_still) const Center(child: Icon(Icons.play_arrow, size: 80, color: Colors.white70)),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black38, Colors.transparent, Colors.transparent, Colors.black87], stops: [0, .2, .6, 1]))),
        Positioned(
          right: 8,
          bottom: 110,
          child: Column(children: [
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: user['id'] as String))),
              child: Avatar(profile: user, size: 46, ring: Colors.white),
            ),
            const SizedBox(height: 18),
            _side(widget.liked ? Icons.favorite : Icons.favorite_border, r['hide_likes'] == true && r['user_id'] != myId ? 'Like' : compact(_likes), _like, color: widget.liked ? C.ruby : Colors.white),
            if (r['comments_off'] == true && r['user_id'] != myId)
              _side(Icons.comments_disabled_outlined, 'Off', () => toast(context, 'Comments are turned off for this reel'))
            else
              _side(Icons.mode_comment_outlined, compact(_comments), _openComments),
            if (r['allow_donations'] == true) _side(Icons.monetization_on, 'Gift', _donate, color: C.gold),
            _side(Icons.share, 'Share', () async {
              final text = 'Watch this on Adda: ${reelLink(r)}';
              try {
                await SharePlus.instance.share(ShareParams(text: text));
              } catch (_) {
                await Clipboard.setData(ClipboardData(text: text));
                if (mounted) toast(context, 'Link copied');
              }
              // sharing a reel earns a few diamonds (once per reel, a few a day)
              try {
                final res = Map<String, dynamic>.from(await App.i.rpc('reel_shared', {'p_reel': r['id']}) as Map);
                final got = (res['earned'] as num? ?? 0).toInt();
                if (got > 0) {
                  App.i.diamonds.value = (res['diamonds'] as num? ?? App.i.diamonds.value).toInt();
                  if (mounted) toast(context, '+${grouped(got)} diamonds 💎 for sharing');
                }
              } catch (_) {}
            }),
            _side(Icons.more_horiz, '', () async {
              final res = await showReelMenu(context, r);
              if (res == null || !mounted) return;
              setState(() {});
              widget.onMenu?.call(res);
            }),
            if (_track != null) const _Disc(),
          ]),
        ),
        Positioned(
          left: 14,
          right: 80,
          bottom: 24,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('@${user['username'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (Topics.nameOf(r['topic'] as String?) != null)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: C.gold.withValues(alpha: .85), borderRadius: BorderRadius.circular(10)),
                child: Text('#${Topics.nameOf(r['topic'] as String?)}', style: const TextStyle(color: Colors.black, fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
            if ('${r['caption'] ?? ''}'.isNotEmpty && r['media_type'] != 'text') ...[
              const SizedBox(height: 4),
              Text('${r['caption']}', maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
            if (r['edited_at'] != null) const Text('Edited', style: TextStyle(fontSize: 11, color: Colors.white54)),
            if (_track != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x2EFFFFFF))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/ui/p-music.webp', width: 18, height: 18),
                  const SizedBox(width: 6),
                  Flexible(child: Text('${_track!['title']} · ${_track!['artist']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11))),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _side(IconData icon, String label, VoidCallback onTap, {Color color = Colors.white}) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Icon(icon, size: 32, color: color, shadows: const [Shadow(blurRadius: 8)]),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, shadows: [Shadow(blurRadius: 6)])),
          ]),
        ),
      );
}

/// The little record that turns while the reel's music plays.
class _Disc extends StatefulWidget {
  const _Disc();
  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF111111), width: 8),
            gradient: const SweepGradient(colors: [Color(0xFF222222), Color(0xFF555555), Color(0xFF222222), Color(0xFF555555), Color(0xFF222222)]),
          ),
        ),
      );
}

class _Comments extends StatefulWidget {
  const _Comments({required this.reel, required this.onAdded});
  final Map<String, dynamic> reel;
  final VoidCallback onAdded;
  @override
  State<_Comments> createState() => _CommentsState();
}

class _CommentsState extends State<_Comments> {
  List<Map<String, dynamic>> _rows = [];
  final _c = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await db.from('reel_comments').select().eq('reel_id', widget.reel['id']).order('id', ascending: false).limit(100);
    _rows = List<Map<String, dynamic>>.from(r);
    await Profiles.load(_rows.map((e) => e['user_id'] as String?));
    if (mounted) setState(() {
        _loading = false;
      });
  }

  Future<void> _send() async {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    _c.clear();
    await attempt(context, () async {
      final row = await db.from('reel_comments').insert({'reel_id': widget.reel['id'], 'user_id': myId, 'body': t}).select().single();
      setState(() => _rows.insert(0, row));
      widget.onAdded();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .6,
        child: Column(children: [
          Text('Comments', style: serif(19)),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: C.gold))
                : _rows.isEmpty
                    ? const EmptyState('Be the first to comment', icon: Icons.mode_comment_outlined)
                    : ListView.builder(
                        itemCount: _rows.length,
                        itemBuilder: (_, i) {
                          final m = _rows[i];
                          final p = Profiles.get(m['user_id'] as String?);
                          return ListTile(
                            leading: Avatar(profile: p, size: 36),
                            title: Text('${p?['username'] ?? ''}', style: const TextStyle(fontSize: 13, color: C.mute)),
                            subtitle: Text('${m['body']}', style: const TextStyle(color: C.text)),
                          );
                        },
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: TextField(
                controller: _c,
                maxLength: 200,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(counterText: '', hintText: 'Add a comment', suffixIcon: IconButton(icon: const Icon(Icons.send, color: C.gold), onPressed: _send)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
