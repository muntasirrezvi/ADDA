import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/topics.dart';
import 'post_create.dart';
import 'profile_screen.dart';
import 'reels_screen.dart';
import 'social_vip.dart' show ago;

/// The Moments tab: Posts (photo and text posts in an easy feed) and Reels (full-screen videos).
class MomentsScreen extends StatefulWidget {
  const MomentsScreen({super.key, required this.active});
  final bool active;
  @override
  State<MomentsScreen> createState() => _MomentsScreenState();
}

class _MomentsScreenState extends State<MomentsScreen> {
  int _tab = 0; // 0 posts, 1 reels
  final _postsKey = GlobalKey<_PostsFeedState>();

  Widget _switch({bool onDark = false}) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: onDark ? Colors.black45 : Colors.white.withValues(alpha: .06), borderRadius: BorderRadius.circular(22)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, label, icon) in [(0, 'Posts', Icons.dynamic_feed), (1, 'Reels', Icons.play_circle)])
            GestureDetector(
              onTap: () => setState(() => _tab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: _tab == i ? C.gold : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 16, color: _tab == i ? Colors.black : Colors.white70),
                  const SizedBox(width: 5),
                  Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: _tab == i ? Colors.black : Colors.white70)),
                ]),
              ),
            ),
        ]),
      );

  Future<void> _sharePost() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const PostCreateScreen(photo: false)));
    if (ok == true) _postsKey.currentState?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(index: _tab, children: [
      Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 12,
          title: Row(children: [Text('Moments', style: serif(24)), const SizedBox(width: 10), _switch()]),
          actions: [
            IconButton(tooltip: 'Share a post', icon: const Icon(Icons.add_photo_alternate_outlined, color: C.gold), onPressed: _sharePost),
          ],
        ),
        body: _PostsFeed(key: _postsKey, onShare: _sharePost),
      ),
      ReelsScreen(active: widget.active && _tab == 1, videosOnly: true, title: _switch(onDark: true)),
    ]);
  }
}

/// Photo and text posts, newest first, as cards you scroll through.
class _PostsFeed extends StatefulWidget {
  const _PostsFeed({super.key, required this.onShare});
  final VoidCallback onShare;
  @override
  State<_PostsFeed> createState() => _PostsFeedState();
}

class _PostsFeedState extends State<_PostsFeed> {
  final List<Map<String, dynamic>> _posts = [];
  final Set<String> _liked = {};
  bool _loading = false, _done = false;
  String? _topic;

  @override
  void initState() {
    super.initState();
    _more();
    Topics.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> refresh() async {
    setState(() {
      _posts.clear();
      _done = false;
    });
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      var q = db.from('reels').select(reelSelect).eq('status', 'active').inFilter('media_type', ['image', 'text']);
      final topic = _topic;
      if (topic != null) q = q.eq('topic', topic);
      final rows = (await q.order('created_at', ascending: false).range(_posts.length, _posts.length + 14) as List).cast<Map<String, dynamic>>();
      if (topic != _topic) return;
      if (rows.isNotEmpty && myId != null) {
        final l = await db.from('reel_likes').select('reel_id').eq('user_id', myId!).inFilter('reel_id', rows.map((e) => e['id']).toList());
        _liked.addAll((l as List).map((e) => '${e['reel_id']}'));
      }
      if (!mounted) return;
      setState(() {
        _posts.addAll(rows);
        if (rows.length < 15) _done = true;
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _pickTopic(String? t) {
    if (_topic == t) return;
    _topic = t;
    refresh();
  }

  Future<void> _like(Map<String, dynamic> p) async {
    final id = '${p['id']}';
    final was = _liked.contains(id);
    setState(() {
      was ? _liked.remove(id) : _liked.add(id);
      p['likes'] = ((p['likes'] as num?) ?? 0) + (was ? -1 : 1);
    });
    try {
      await App.i.rpc('toggle_reel_like', {'p_reel': id});
    } catch (e) {
      if (mounted) {
        setState(() {
          was ? _liked.add(id) : _liked.remove(id);
          p['likes'] = ((p['likes'] as num?) ?? 0) + (was ? 1 : -1);
        });
      }
    }
  }

  void _open(int i) => Navigator.push(context, MaterialPageRoute(builder: (_) => ReelsScreen(active: true, initial: _posts, startIndex: i)));

  Widget _topicBar() {
    final list = Topics.list;
    if (list.isEmpty) return const SizedBox.shrink();
    Widget chip(String? id, String label) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(label),
            selected: _topic == id,
            selectedColor: C.gold,
            labelStyle: TextStyle(color: _topic == id ? Colors.black : Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
            onSelected: (_) => _pickTopic(id),
          ),
        );
    return SizedBox(
      height: 44,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), children: [
        chip(null, 'All'),
        for (final t in list) chip('${t['id']}', '#${t['name']}${t['hot'] == true ? ' 🔥' : ''}'),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: C.gold,
      onRefresh: refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 600) _more();
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: _posts.length + 3,
          itemBuilder: (_, i) {
            if (i == 0) return _composer();
            if (i == 1) return _topicBar();
            if (i == _posts.length + 2) {
              if (_loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: C.gold)));
              if (_posts.isEmpty) return const Padding(padding: EdgeInsets.only(top: 60), child: EmptyState('No posts yet — share the first one!', icon: Icons.dynamic_feed));
              return const SizedBox(height: 20);
            }
            final p = _posts[i - 2];
            return _PostCard(post: p, liked: _liked.contains('${p['id']}'), onLike: () => _like(p), onOpen: () => _open(i - 2));
          },
        ),
      ),
    );
  }

  /// "What's on your mind?" box at the top
  Widget _composer() => GestureDetector(
        onTap: widget.onShare,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Row(children: [
            Avatar(profile: App.i.me.value, size: 38, decor: false),
            const SizedBox(width: 10),
            const Expanded(child: Text("What's on your mind? Share a post or a photo", style: TextStyle(color: C.mute))),
            const Icon(Icons.photo_library, color: C.gold),
          ]),
        ),
      );
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post, required this.liked, required this.onLike, required this.onOpen});
  final Map<String, dynamic> post;
  final bool liked;
  final VoidCallback onLike, onOpen;

  @override
  Widget build(BuildContext context) {
    final p = post;
    final user = (p['user'] as Map?)?.cast<String, dynamic>();
    final photo = p['media_type'] == 'image';
    final caption = '${p['caption'] ?? ''}';
    final topic = Topics.nameOf(p['topic'] as String?);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(
          onTap: user?['id'] == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: '${user!['id']}'))),
          leading: Avatar(profile: user, size: 40),
          title: nameWithStaff(user, Text('${user?['username'] ?? ''}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
          subtitle: Text([ago(p['created_at'] as String?), if (topic != null) '#$topic'].where((e) => e.isNotEmpty).join(' · '), style: const TextStyle(color: C.mute, fontSize: 12)),
        ),
        if (photo && caption.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: Text(caption, style: const TextStyle(fontSize: 14.5, height: 1.35))),
        GestureDetector(
          onTap: onOpen,
          onDoubleTap: liked ? null : onLike,
          child: photo
              ? ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 520),
                  child: CachedNetworkImage(imageUrl: '${p['video_url']}', width: double.infinity, fit: BoxFit.cover,
                      placeholder: (_, __) => const AspectRatio(aspectRatio: 1, child: ColoredBox(color: Colors.black26)),
                      errorWidget: (_, __, ___) => const AspectRatio(aspectRatio: 1, child: Icon(Icons.broken_image, color: C.mute))),
                )
              : AspectRatio(aspectRatio: 1.4, child: TextPostView(text: caption, bg: p['bg'] as String?)),
        ),
        Row(children: [
          IconButton(onPressed: onLike, icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? C.ruby : Colors.white)),
          Text(compact((p['likes'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          IconButton(onPressed: onOpen, icon: const Icon(Icons.mode_comment_outlined)),
          Text(compact((p['comments'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          IconButton(onPressed: onOpen, icon: const Icon(Icons.open_in_full, size: 20, color: C.mute)),
        ]),
      ]),
    );
  }
}
