import 'dart:async';

import 'package:flutter/material.dart';
import '../ui/motion.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/entry_fx.dart';
import '../widgets/styles.dart';
import 'casino_fx.dart' show Rays, Sparkles;
import 'diamond_tasks.dart';
import 'home_screen.dart' show HomeData;
import 'room_screen.dart' show RoomBackground;
import 'wallet_screen.dart';

/// Store: frames, themes, vehicles, mic skins, chat bubbles, floating effects and unique IDs.
/// Anything can be bought for yourself or sent to someone as a present.
class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key, this.tab = 0, this.focus});
  final int tab;
  /// open this item's buy sheet right away (from "Get same frame" on someone's card)
  final String? focus;
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  Map<String, dynamic>? _d;
  bool _focused = false;

  int get _initialTab {
    final f = widget.focus ?? '';
    if (f.contains('frame')) return 0;
    if (f.startsWith('ent_')) return 1;
    // crowns are gone from the app (they sat badly on frames)
    if (f.startsWith('mic_')) return 4;
    if (f.startsWith('bubble_')) return 3;
    if (f.startsWith('float_')) return 5;
    return widget.tab;
  }

  @override
  void initState() {
    super.initState();
    _load();
    if (HomeData.themes.isEmpty) HomeData.load().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('store_list') as Map);
      if (mounted) setState(() => _d = r);
      final f = widget.focus;
      if (f != null && !_focused && mounted) {
        _focused = true;
        final item = List<Map<String, dynamic>>.from(r['items'] as List? ?? const []).where((i) => i['id'] == f).firstOrNull;
        if (item != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _open(item, '${item['kind']}');
          });
        } else {
          toast(context, 'That item is not for sale any more');
        }
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  List<Map<String, dynamic>> _items(String kind) => List<Map<String, dynamic>>.from(_d?['items'] as List? ?? const []).where((i) => i['kind'] == kind).toList();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 7,
      initialIndex: _initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Store'),
          actions: [
            IconButton(
              tooltip: 'Earn diamonds',
              icon: const Icon(Icons.diamond, color: Color(0xFF8FD3FF)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiamondTasksScreen())).then((_) => _load()),
            ),
            const Padding(padding: EdgeInsets.only(right: 14), child: Center(child: _Coins())),
          ],
        ),
        body: _d == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : NestedScrollView(
                headerSliverBuilder: (context, _) => [
                  if (_first != null) SliverToBoxAdapter(child: _Featured(item: _first!, onTap: () => _open(_first!, 'frame'))),
                  if (_dragon != null) SliverToBoxAdapter(child: _DragonBanner(item: _dragon!, onTap: () => _open(_dragon!, 'frame'))),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _Tabs(TabBar(
                      // the chosen tab is a gold pill
                      indicator: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999)),
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicatorPadding: const EdgeInsets.symmetric(vertical: 8),
                      dividerColor: Colors.transparent,
                      labelColor: U.dark,
                      unselectedLabelColor: C.mute,
                      labelStyle: jost(13, FontWeight.w800),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: const [Tab(text: 'Frame'), Tab(text: 'Vehicle'), Tab(text: 'Theme'), Tab(text: 'Bubble'), Tab(text: 'Mic skin'), Tab(text: 'Floating'), Tab(text: 'Unique ID')],
                    )),
                  ),
                ],
                body: TabBarView(children: [
                  _grid(_items('frame'), 'frame'),
                  _grid(_items('entrance'), 'entrance'),
                  _themes(),
                  _grid(_items('bubble'), 'bubble'),
                  _grid(_items('mic'), 'mic'),
                  _grid(_items('float'), 'float'),
                  const _FancyTab(),
                ]),
              ),
      ),
    );
  }

  /// the approved design's first frame, shown large on top
  Map<String, dynamic>? get _first {
    final f = _items('frame');
    return f.where((i) => i['id'] == 'frame_phoenix_flame').firstOrNull ?? f.where((i) => ((i['sort'] as num?) ?? 0) < 0).firstOrNull ?? f.firstOrNull;
  }

  Map<String, dynamic>? get _dragon => _items('frame').where((i) => i['id'] == 'frame_black_dragon').firstOrNull;

  Widget _grid(List<Map<String, dynamic>> items, String kind) {
    final wearing = _d?[kind] as String?;
    // premium collection: diamond items, plus items Rezvi marks premium that are bought with coins
    bool isPremium(Map i) => i['currency'] == 'diamonds' || i['premium'] == true;
    // the approved design's frames (negative sort) come first; the older ones follow
    final main = kind == 'frame' ? items.where((i) => ((i['sort'] as num?) ?? 0) < 0).toList() : <Map<String, dynamic>>[];
    final rest = items.where((i) => !main.contains(i)).toList();
    final premium = rest.where(isPremium).toList();
    final normal = rest.where((i) => !isPremium(i)).toList();
    return RefreshIndicator(
      color: C.gold,
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, box) {
        final cols = (box.maxWidth / 112).floor().clamp(2, 6);
        SliverGrid grid(List<Map<String, dynamic>> list) => SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: .56),
              delegate: SliverChildBuilderDelegate((_, i) => _ItemCard(item: list[i], wearing: wearing == list[i]['id'], onTap: () => _open(list[i], kind)), childCount: list.length),
            );
        return CustomScrollView(slivers: [
          if (main.isNotEmpty) SliverPadding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 8), sliver: grid(main)),
          if (premium.isNotEmpty) ...[
            SliverToBoxAdapter(child: _PremiumHeader(diamonds: (_d?['diamonds'] as num? ?? 0).toInt(), onEarn: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiamondTasksScreen())).then((_) => _load()))),
            SliverPadding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), sliver: grid(premium)),
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text('More with coins', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)))),
          ],
          SliverPadding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 30), sliver: grid(normal)),
        ]);
      }),
    );
  }

  Future<void> _open(Map<String, dynamic> item, String kind) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _ItemSheet(item: item, kind: kind, wearing: _d?[kind] == item['id'], vip: (_d?['vip'] as num? ?? 0).toInt(), diamonds: (_d?['diamonds'] as num? ?? 0).toInt())),
    );
    if (changed == true) {
      await App.i.reloadMe();
      await _load();
    }
  }

  Widget _themes() {
    final themes = HomeData.themes.where((t) => (t['price'] as num? ?? 0) > 0).toList();
    if (themes.isEmpty) return const Center(child: CircularProgressIndicator(color: C.gold));
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 30),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .62),
      itemCount: themes.length,
      itemBuilder: (_, i) {
        final t = themes[i];
        final owned = t['owned'] == true;
        return GestureDetector(
          onTap: () => _previewTheme(t, owned),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(fit: StackFit.expand, children: [
              RoomBackground(themeId: '${t['id']}', image: t['image_url'] as String?),
              DecoratedBox(decoration: BoxDecoration(border: Border.all(color: owned ? C.emerald : C.gold.withValues(alpha: .6), width: 1.5), borderRadius: BorderRadius.circular(16))),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 18, 10, 10),
                  decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87])),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 4),
                    owned
                        ? const Text('Owned ✓', style: TextStyle(color: C.emerald, fontWeight: FontWeight.w800))
                        : CoinText(compact(t['price'] as num), size: 14),
                    const Text('Forever · all your rooms', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                  ]),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// Full-screen look at a room theme (like Yari) with the Buy button under it.
  Future<void> _previewTheme(Map<String, dynamic> t, bool owned) async {
    final buy = await Navigator.push<bool>(
      context,
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (ctx, _, __) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(fit: StackFit.expand, children: [
            RoomBackground(themeId: '${t['id']}', image: t['image_url'] as String?),
            Positioned(top: MediaQuery.of(ctx).padding.top + 6, left: 6, child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(ctx))),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(20, 30, 20, MediaQuery.of(ctx).padding.bottom + 16),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black87])),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${t['name']} Theme', style: serif(24)),
                  const SizedBox(height: 4),
                  const Text('Forever · use it in all your rooms', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 14),
                  owned
                      ? const Text('You own it — choose it from Change room theme in your room', textAlign: TextAlign.center, style: TextStyle(color: C.emerald, fontWeight: FontWeight.w800))
                      : GoldButton(label: 'Buy for ${compact(t['price'] as num)}', icon: Icons.shopping_bag, onTap: () => Navigator.pop(ctx, true)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    if (buy == true && mounted) await _buyTheme(t);
  }

  Future<void> _buyTheme(Map<String, dynamic> t) async {
    final yes = await confirm(context, 'Buy ${t['name']}?', 'This animated room theme costs ${grouped(t['price'] as num)} coins. You keep it forever for all your rooms.', yes: 'Buy');
    if (!yes || !mounted) return;
    final ok = await attempt(context, () async {
      await App.i.rpc('buy_theme', {'p_theme': t['id']});
      await HomeData.load();
      await App.i.refreshWallet();
    }, ok: 'Theme unlocked — choose it in your room settings');
    if (ok && mounted) setState(() {});
  }
}

class _Coins extends StatelessWidget {
  const _Coins();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: App.i.coins,
        builder: (_, c, __) => GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
          child: CoinText(compact(c), size: 15),
        ),
      );
}

/// my profile wearing this item, for previews
Map<String, dynamic> _wearing(String kind, String id) {
  final me = Map<String, dynamic>.from(App.i.me.value ?? const {});
  me['${kind}_id'] = id;
  me['${kind}_until'] = DateTime.now().add(const Duration(days: 365)).toIso8601String();
  if (kind == 'crown') me['frame_id'] = null;
  if (kind == 'frame') me['crown_id'] = null;
  return me;
}

String _left(String? iso) {
  if (iso != null && (DateTime.tryParse(iso)?.difference(DateTime.now()).inDays ?? 0) > 3000) return 'Forever';
  final t = DateTime.tryParse(iso ?? '');
  if (t == null) return '';
  final d = t.difference(DateTime.now());
  if (d.isNegative) return '';
  return d.inDays >= 1 ? '${d.inDays}d left' : '${d.inHours}h left';
}

/// The large card on top of the frames tab.
class _Featured extends StatelessWidget {
  const _Featured({required this.item, required this.onTap});
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 210,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          clipBehavior: Clip.antiAlias,
          decoration: panel(28),
          child: Stack(children: [
            const Positioned.fill(child: Rays(color: C.gold, opacity: .16, count: 14)),
            Column(children: [
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 14), child: Center(child: _preview(item)))),
              Text('${item['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${_moving.contains(item['id']) ? 'Animated frame · ' : ''}${compact(item['price_7'] as num)} ${item['currency'] == 'diamonds' ? 'diamonds' : 'coins'} / 7 days', style: jost(11.5, FontWeight.w500, const Color(0xFFD9CDB5))),
              const SizedBox(height: 14),
            ]),
          ]),
        ),
      );
}

/// frames whose picture moves
const _moving = {'frame_spring_bunnies', 'frame_sapphire_mosque', 'frame_pink_moon', 'frame_rich', 'frame_top1', 'frame_top2', 'frame_top3', 'frame_phoenix_flame', 'frame_black_dragon', 'frame_galaxy_amethyst', 'frame_neon_pulse'};

class _Tabs extends SliverPersistentHeaderDelegate {
  _Tabs(this.bar);
  final TabBar bar;
  @override
  double get maxExtent => bar.preferredSize.height + 6;
  @override
  double get minExtent => maxExtent;
  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(color: U.bg, alignment: Alignment.center, child: bar);
  @override
  bool shouldRebuild(_Tabs old) => false;
}

/// The "new animated frame" card for Black Dragon.
class _DragonBanner extends StatelessWidget {
  const _DragonBanner({required this.item, required this.onTap});
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 370;
    final stage = narrow ? 108.0 : 132.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xF01A1208), Color(0xF00D0A07)]),
          border: Border.all(color: const Color(0x66E8C47C)),
          boxShadow: const [BoxShadow(color: Color(0x40E8C47C), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -18)],
        ),
        child: Row(children: [
          SizedBox(
            width: stage,
            height: stage,
            child: Stack(alignment: Alignment.center, children: [
              const DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x66E8C47C), Colors.transparent], stops: [0, .7])),
                child: SizedBox.expand(),
              ),
              SizedBox(width: stage * .6, height: stage * .6, child: FittedBox(child: Avatar(profile: _plain(), size: 80, decor: false))),
              Image.asset('assets/store/frame_black_dragon.webp', width: stage, height: stage, fit: BoxFit.contain, gaplessPlayback: true),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NEW · ANIMATED FRAME', style: jost(10, FontWeight.w800, U.gold)),
              const SizedBox(height: 2),
              Text('${item['name']}', style: cinzel(narrow ? 17 : 20, const Color(0xFFF6EEDF))),
              const SizedBox(height: 4),
              Text('The dragon slithers around your photo', style: jost(12, FontWeight.w500, const Color(0xFFD9CDB5))),
              const SizedBox(height: 10),
              GoldPill('${compact(item['price_7'] as num)} coins · 7 days'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: const Color(0x14FFFFFF), border: Border.all(color: const Color(0x33FFFFFF))),
                child: Text('Try on', style: jost(12, FontWeight.w800)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.wearing, required this.onTap});
  final Map<String, dynamic> item;
  final bool wearing;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final left = _left(item['expires_at'] as String?);
    final vip = (item['min_vip'] as num? ?? 0).toInt();
    final premium = item['currency'] == 'diamonds' || item['premium'] == true;
    return GestureDetector(
      onTap: onTap,
      child: Rim(radius: 18, child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: premium ? const [Color(0xFF123A5A), Color(0xFF2A1250), Color(0xFF0A0A1A)] : const [Color(0xFF2A1E3A), Color(0xFF141019)],
          ),
          border: Border.all(color: wearing ? C.gold : premium ? const Color(0xFF8FD3FF) : Colors.white12, width: wearing || premium ? 2 : 1),
          boxShadow: premium ? [BoxShadow(color: const Color(0xFF8FD3FF).withValues(alpha: .25), blurRadius: 12)] : null,
        ),
        child: Column(children: [
          Expanded(
            child: Stack(alignment: Alignment.center, children: [
              const Positioned.fill(child: Sparkles(count: 10)),
              Padding(padding: EdgeInsets.only(top: item['kind'] == 'entrance' ? 26 : 14, left: 6, right: 6), child: _preview(item, small: true)),
              if (premium) const Positioned.fill(child: Rays(color: Color(0xFF8FD3FF), opacity: .18, count: 12)),
              if (vip > 0)
                Positioned(top: 8, left: 8, child: VipBadge({'vip_until': '2999-01-01', 'vip_level': vip})),
              if (premium)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF8FD3FF), Color(0xFFB07CFF)]), borderRadius: BorderRadius.circular(8)),
                    child: const Text('💎 PREMIUM', style: TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900)),
                  ),
                ),
              if (_moving.contains(item['id']) && !premium && vip == 0)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFF4E9A), Color(0xFFB04EFF)]), borderRadius: BorderRadius.circular(8)),
                    child: const Text('ANIMATED', style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900)),
                  ),
                ),
              if (wearing)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(8)),
                    child: const Text('WEARING', style: TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900)),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Column(children: [
              Text('${item['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              if (left.isNotEmpty)
                Text('Owned · $left', style: const TextStyle(color: C.emerald, fontSize: 11.5, fontWeight: FontWeight.w700))
              else
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    CoinText(compact(item['price_7'] as num), size: 13, diamond: item['currency'] == 'diamonds'),
                    const Text(' / 7 days', style: TextStyle(color: C.mute, fontSize: 11)),
                  ]),
                ),
              const SizedBox(height: 7),
              // opens the big preview on my own photo, with the buy button under it
              Container(
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: U.gbtn, borderRadius: BorderRadius.circular(999)),
                child: Text(wearing ? 'Wearing' : 'Try on', style: jost(11.5, FontWeight.w800, U.dark)),
              ),
            ]),
          ),
        ]),
      )),
    );
  }
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.item, required this.kind, required this.wearing, required this.vip, required this.diamonds});
  final Map<String, dynamic> item;
  final String kind;
  final bool wearing;
  final int vip, diamonds;
  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  int _days = 7;
  bool _busy = false;
  bool _gift = false;

  /// price for 7, 14 or 30 days (same rule as the server's _store_price)
  int _price(Map<String, dynamic> it, int d) {
    final w = (it['price_7'] as num).toDouble();
    return nine(switch (d) { 3 => (w * .5).ceil(), 14 => (w * 1.9).ceil(), 15 => (w * 2).ceil(), 30 => (it['price_30'] as num).toInt(), 3650 => (w * 12).round(), _ => w.round() });
  }

  bool _canPay(int price, bool premium) {
    if (premium && widget.diamonds < price) {
      toast(context, 'You need ${compact(price - widget.diamonds)} more diamonds', bad: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DiamondTasksScreen()));
      return false;
    }
    if (!premium && App.i.coins.value < price) {
      toast(context, 'Not enough coins', bad: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      return false;
    }
    return true;
  }

  void _paid(dynamic r) {
    final m = Map<String, dynamic>.from(r as Map);
    App.i.coins.value = (m['coins'] as num).toInt();
    App.i.diamonds.value = (m['diamonds'] as num? ?? App.i.diamonds.value).toInt();
  }

  /// your own words in the chat bubble preview (bubble items)
  final _bubbleText = TextEditingController();

  @override
  void dispose() {
    _bubbleText.dispose();
    super.dispose();
  }

  /// Send this item to someone: pick them from your friends (or search name / ID), add a message, confirm, pay.
  Future<void> _send() async {
    final it = widget.item;
    final premium = it['currency'] == 'diamonds';
    final price = _price(it, _days);
    final who = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1322),
      builder: (_) => const _PeoplePicker(),
    );
    if (who == null || !mounted) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _SendConfirm(item: it, who: who, days: _days, price: price, premium: premium, note: _bubbleText.text.trim()),
    );
    if (note == null || !mounted || !_canPay(price, premium)) return;
    await _run(() async => _paid(await App.i.rpc('store_send', {'p_item': it['id'], 'p_days': _days, 'p_to': who['id'], 'p_note': note})),
        'Sent to ${who['username']} 🎁');
  }

  @override
  void initState() {
    super.initState();
    // vehicles: play the entrance right away, like Yari
    if (widget.kind == 'entrance') WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) previewEntrance(context, '${widget.item['id']}'); });
  }

  Future<void> _run(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    final done = await attempt(context, fn, ok: ok);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) Navigator.pop(context, true);
  }

  static const _kindLabel = {'frame': 'FRAME', 'entrance': 'ENTRANCE', 'crown': 'CROWN', 'bubble': 'CHAT BUBBLE', 'mic': 'MIC SKIN', 'float': 'FLOATING', 'theme': 'ROOM THEME'};

  /// The prototype's "Try it on" page: a big preview, the name, how long, send as a gift, buy.
  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final left = _left(it['expires_at'] as String?);
    final owned = left.isNotEmpty;
    final need = (it['min_vip'] as num? ?? 0).toInt();
    final locked = need > widget.vip;
    final price = _price(it, _days);
    final premium = it['currency'] == 'diamonds';
    // won, never sold: the weekly family prize frames
    final prize = '${it['id']}'.startsWith('frame_top');
    final cost = '${compact(price)}${premium ? ' diamonds' : ''} · ${_days == 3650 ? 'forever' : '$_days days'}';
    return PageShell(
      title: 'Try it on',
      bottom: locked
          ? Text('Needs VIP $need: buy coins to reach it', textAlign: TextAlign.center, style: jost(13, FontWeight.w700, const Color(0xFFFF8A80)))
          : Column(mainAxisSize: MainAxisSize.min, children: [
              if (owned && !_gift)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tap(
                    onTap: _busy
                        ? null
                        : () => _run(() => App.i.rpc('store_equip', {'p_kind': widget.kind, 'p_item': widget.wearing ? null : it['id']}).then((_) {}),
                            widget.wearing ? 'Taken off' : 'You are wearing it now'),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x88E8C47C))),
                      child: Text(widget.wearing ? (widget.kind == 'entrance' ? 'Turn it off' : 'Take it off') : (widget.kind == 'entrance' ? 'Use it' : 'Wear it'), style: jost(14, FontWeight.w700, U.gold)),
                    ),
                  ),
                ),
              if (prize)
                Text('Win it: finish in the week\'s top 3 families', textAlign: TextAlign.center, style: jost(13, FontWeight.w700, U.gold))
              else
                GoldButton(
                label: _gift ? 'Send · $cost' : (owned ? 'Add · $cost' : cost),
                icon: _gift ? Icons.card_giftcard : Icons.shopping_bag,
                busy: _busy,
                onTap: () {
                  if (_gift) {
                    _send();
                    return;
                  }
                  if (!_canPay(price, premium)) return;
                  _run(() async => _paid(await App.i.rpc('store_purchase', {'p_item': it['id'], 'p_days': _days})),
                      widget.kind == 'entrance' ? 'Bought: everyone will see it when you enter a room' : 'Bought: you are wearing it now');
                },
              ),
            ]),
      children: [
        Container(
          height: 300,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: cssGradient(170, const [Color(0xFF1D1230), Color(0xFF0B0810)]),
            border: Border.all(color: const Color(0x1FFFFFFF)),
          ),
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0, -.1), radius: .7, colors: [const Color(0xFFE8C47C).withValues(alpha: .33), const Color(0x00E8C47C)]))),
            ),
            const Positioned.fill(child: Sparkles(count: 20)),
            widget.kind == 'bubble' ? _bubblePreview('${it['id']}', _bubbleText.text) : _preview(it),
          ]),
        ),
        if (widget.kind == 'bubble')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              controller: _bubbleText,
              maxLength: 60,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'Write your own message to see it in this bubble'),
            ),
          ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_kindLabel[widget.kind] ?? widget.kind.toUpperCase(), style: jost(11, FontWeight.w800, U.mute).copyWith(letterSpacing: .9)),
              Text('${it['name']}', style: cinzel(22, premium ? const Color(0xFF8FD3FF) : U.ink)),
              Text(
                widget.kind == 'entrance'
                    ? _entranceAbout['${it['id']}'] ?? 'Everyone in the room sees it when you come in.'
                    : _about[widget.kind] ?? 'Shows in rooms, on your profile and in chat',
                style: jost(12, FontWeight.w400, U.mute),
              ),
              if (premium) Text('Premium: bought with diamonds only', style: jost(12, FontWeight.w700, const Color(0xFFB07CFF))),
              if (owned) Text('You own it · $left', style: jost(12, FontWeight.w800, C.emerald)),
            ]),
          ),
          if (widget.kind == 'entrance' || widget.kind == 'frame') ...[
            const SizedBox(width: 10),
            Tap(
              onTap: () => previewEntrance(context, '${it['id']}'),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x33FFFFFF))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.play_arrow_rounded, size: 18),
                  const SizedBox(width: 4),
                  Text('Entrance', style: jost(13, FontWeight.w700)),
                ]),
              ),
            ),
          ],
        ]),
        if (!prize) ...[
        const PageLabel('Duration'),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const Color(0xD915101A), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x14FFFFFF))),
          child: Row(children: [
            for (final d in const [7, 30, 3650])
              Expanded(
                child: Tap(
                  onTap: () => setState(() => _days = d),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(gradient: _days == d ? U.gbtn : null, borderRadius: BorderRadius.circular(12)),
                    child: Text(d == 3650 ? 'Forever' : '$d days', style: jost(13, FontWeight.w700, _days == d ? U.dark : U.mute)),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Group([
          SettingRow(
            icon: 'giftbox',
            title: 'Send as a gift',
            sub: 'A friend gets it instead of you',
            trailing: GoldSwitch(on: _gift, onChanged: (v) => setState(() => _gift = v)),
            onTap: () => setState(() => _gift = !_gift),
          ),
        ]),
        ],
      ],
    );
  }
}


class _PremiumHeader extends StatelessWidget {
  const _PremiumHeader({required this.diamonds, required this.onEarn});
  final int diamonds;
  final VoidCallback onEarn;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 14, 12, 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [Color(0xFF1A4A7A), Color(0xFF3A1A6A)]),
          border: Border.all(color: const Color(0xFF8FD3FF)),
        ),
        child: Row(children: [
          const Icon(Icons.diamond, color: Color(0xFF8FD3FF), size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Premium collection', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              Text('Diamonds or coins · you have ${compact(diamonds)} 💎', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          TextButton(onPressed: onEarn, child: const Text('Earn 💎', style: TextStyle(color: Color(0xFF8FD3FF), fontWeight: FontWeight.w900))),
        ]),
      );
}


const _entranceAbout = {
  'ent_spark': 'A real cheetah sprints across the room as you arrive.',
  'ent_silver': 'You drive into the room in a silver Audi R8. Everyone sees it.',
  'ent_ruby': 'A ruby Audi R8, a winged level badge and a burst of light.',
  'ent_fox': 'A black panther races across the room with you.',
  'ent_black': 'Black supercar. The room goes dark, sparks fly and embers rise.',
  'ent_heli': 'A helicopter flies in and hovers over the room, rotors spinning.',
  'ent_jet': 'An F/A-18 fighter jet sweeps past and climbs away.',
  'ent_yacht': 'Premium: a luxury yacht sails into the room on its own patch of sea.',
  'ent_gold': 'Premium: a solid gold supercar, golden rays, coins raining and the screen shakes.',
  'ent_rocket': 'Premium, VIP 2+: a Falcon 9 rocket lifts off through the room with fireworks.',
  'ent_royal': 'Premium, VIP 3+: the gold supercar with a falling crown, fireworks and a royal fanfare.',
  'ent_red_dragon': 'A fiery red dragon spreads its wings and roars as you enter the room.',
  'ent_sky_eagle': 'A bald eagle soars down from the mountains and screams as you enter the room.',
  'ent_white_swan': 'Two white swans meet under a crescent moon as you come in.',
  'ent_golden_bike': 'You ride into the room on a golden bicycle, wheels spinning.',
  'ent_admin': 'Official admin entrance. Only admins and the super admin have it.',
};

class _EntranceThumb extends StatelessWidget {
  const _EntranceThumb(this.id, {this.big = false});
  final String id;
  final bool big;
  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
        Image.asset(entranceThumb(id), height: big ? 150 : 82, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(Icons.auto_awesome, size: big ? 80 : 44, color: C.gold)),
        if (!big) const Positioned(right: 0, bottom: 0, child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 20)),
      ]);
}

/// Plays an entrance full screen over a sample room, as everyone would see it.
Future<void> previewEntrance(BuildContext context, String id) => Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black54,
        pageBuilder: (ctx, _, __) => Scaffold(
          backgroundColor: const Color(0xFF14091F),
          body: Stack(children: [
            const Positioned.fill(child: Sparkles(count: 16)),
            Positioned.fill(
              top: MediaQuery.of(ctx).padding.top + 54,
              child: EntryShow(row: {'user_id': myId}, entrance: id, onDone: () => Navigator.of(ctx).maybePop()),
            ),
            Positioned(
              top: MediaQuery.of(ctx).padding.top + 6,
              right: 8,
              child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.of(ctx).maybePop()),
            ),
          ]),
        ),
      ),
    );


const _about = {
  'frame': 'A frame around your photo everywhere: rooms, chat, profile and lists.',
  'crown': 'A crown on your photo everywhere people see you.',
  'mic': 'A glowing ring around your seat while you are on the mic. Everyone in the room sees it.',
  'bubble': 'Your messages in room chat show in this bubble style.',
  'float': 'Little effects float around your photo on the mic, on your profile and on your card.',
};

/// my photo without frame / crown (for previews of mic skins and floating effects)
Map<String, dynamic> _plain() => {...?App.i.me.value, 'frame_id': null, 'crown_id': null};

/// What an item looks like on me (photo with frame/crown/mic/float, a chat bubble, or the vehicle).
Widget _preview(Map<String, dynamic> it, {bool small = false}) {
  final kind = '${it['kind']}';
  final id = '${it['id']}';
  final size = small ? 64.0 : 118.0;
  switch (kind) {
    case 'entrance':
      return _EntranceThumb(id, big: !small);
    case 'mic':
      // without the frame they wear, so the mic skin itself is what you see
      return MicSkin(id: id, size: size * .82, child: Avatar(profile: _plain(), size: size * .82));
    case 'float':
      return FloatFx(id: id, size: size * .82, child: Avatar(profile: _plain(), size: size * .82));
    case 'bubble':
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: StyledBubble(
          id: id,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: bubbleDecoration(id),
            child: Text('${App.i.me.value?['username'] ?? 'You'}: Hello everyone!',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? 11.5 : 15, color: bubbles[id]?.text ?? Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      );
    default:
      return Avatar(profile: _wearing(kind, id), size: size);
  }
}

/// A chat bubble with the user's own words (or a sample line).
Widget _bubblePreview(String id, String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: StyledBubble(
        id: id,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: bubbleDecoration(id),
          child: Text('${App.i.me.value?['username'] ?? 'You'}: ${text.isEmpty ? 'Hello everyone!' : text}',
              maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: bubbles[id]?.text ?? Colors.white, fontWeight: FontWeight.w600)),
        ),
      ),
    );

/// Your people (CP, close friends, friends, following, followers) one by one, with a search by name or ID.
class _PeoplePicker extends StatefulWidget {
  const _PeoplePicker();
  @override
  State<_PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends State<_PeoplePicker> {
  final _q = TextEditingController();
  List<Map<String, dynamic>>? _people;
  Map<String, dynamic>? _byId; // someone found by ID who isn't in the list
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    try {
      final r = await App.i.rpc('my_people', {'p_q': q.isEmpty ? null : q});
      final list = (r as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      Map<String, dynamic>? found;
      final id = int.tryParse(q);
      if (id != null && list.isEmpty) {
        final f = await App.i.rpc('find_user', {'p_public': id});
        if (f is Map && f['id'] != myId) found = Map<String, dynamic>.from(f);
      }
      if (mounted && q == _q.text.trim()) {
        setState(() {
          _people = list;
          _byId = found;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _people = const []);
    }
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Widget _row(Map<String, dynamic> p, String tag) => ListTile(
        onTap: () => Navigator.pop(context, p),
        leading: Avatar(profile: p, size: 44),
        title: Text('${p['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Row(children: [IdLabel(p), const SizedBox(width: 6), Text('· $tag', style: const TextStyle(color: C.mute, fontSize: 12))]),
        trailing: const Icon(Icons.card_giftcard, color: Color(0xFFFF8AC8)),
      );

  @override
  Widget build(BuildContext context) {
    final list = _people;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .7,
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 6), child: Text('Send to', style: serif(20))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _q,
                onChanged: _changed,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search a friend by name or ID',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: .06),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: list == null
                  ? const Center(child: CircularProgressIndicator(color: C.gold))
                  : list.isEmpty && _byId == null
                      ? EmptyState(_q.text.trim().isEmpty ? 'Follow people or make friends to send them presents — or type their ID above' : 'No one found', icon: Icons.people)
                      : ListView(children: [
                          if (_byId != null) _row(_byId!, 'Found by ID'),
                          for (final p in list) _row(p, '${p['tag'] ?? ''}'),
                        ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Last step before sending: who, how long, price, and an optional message.
class _SendConfirm extends StatefulWidget {
  const _SendConfirm({required this.item, required this.who, required this.days, required this.price, required this.premium, this.note = ''});
  final Map<String, dynamic> item, who;
  final int days, price;
  final bool premium;
  final String note;
  @override
  State<_SendConfirm> createState() => _SendConfirmState();
}

class _SendConfirmState extends State<_SendConfirm> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.who;
    return AlertDialog(
      backgroundColor: const Color(0xFF1C1424),
      title: Text('Send ${widget.item['name']}?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Avatar(profile: w, size: 44),
          title: Text('${w['username'] ?? '…'}', maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: IdLabel(w),
        ),
        Text('${widget.days} days for ${grouped(widget.price)} ${widget.premium ? 'diamonds' : 'coins'}. They put it on from the Store if they already wear something like it.',
            style: const TextStyle(color: C.mute, fontSize: 12.5)),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          maxLength: 120,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(hintText: 'Add a message (optional)', isDense: true),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(onPressed: () => Navigator.pop(context, _note.text.trim()), icon: const Icon(Icons.send, size: 18), label: const Text('Send')),
      ],
    );
  }
}

/// Special ID: numbers that are sold only once, then stay with the buyer.
class _FancyTab extends StatefulWidget {
  const _FancyTab();
  @override
  State<_FancyTab> createState() => _FancyTabState();
}

class _FancyTabState extends State<_FancyTab> {
  Map<String, dynamic>? _d;
  String _grp = 'lucky';
  final _q = TextEditingController();

  static const _groups = [('lucky', 'Lucky'), ('short', 'Short'), ('pattern', 'Pattern')];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('fancy_list') as Map);
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  List<Map<String, dynamic>> get _all => (_d?['ids'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  void _check() {
    final q = _q.text.trim();
    if (!RegExp(r'^\d{2,8}$').hasMatch(q)) return toast(context, 'Type 2 to 8 digits');
    final f = _all.where((e) => '${e['id']}' == q).firstOrNull;
    if (f != null && f['mine'] == true) return toast(context, '$q is already yours');
    if (f != null && f['taken'] == true) return toast(context, '$q is taken. Try another one', bad: true);
    toast(context, f == null ? '$q is free. Price on request: ask an agent' : '$q is free. Price ${compact(f['price_30'] as num)} coins');
  }

  Future<void> _buy(Map<String, dynamic> f) async {
    final price = (f['price_30'] as num).toInt();
    final yes = await confirm(
      context,
      'Get ID ${f['id']}?',
      'Use ${grouped(price)} coins. The ID stays yours and shows on your profile. Your normal ID ${_d?['public_id'] ?? ''} still works.',
      yes: 'Get it',
    );
    if (!yes || !mounted) return;
    if (App.i.coins.value < price) {
      toast(context, 'Not enough coins', bad: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      return;
    }
    final ok = await attempt(context, () async {
      final r = Map<String, dynamic>.from(await App.i.rpc('fancy_buy', {'p_id': f['id']}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      await App.i.reloadMe();
    }, ok: 'ID ${f['id']} is yours');
    if (ok) await _load();
  }

  Widget _tile(Map<String, dynamic> f) {
    final mine = f['mine'] == true;
    final taken = !mine && f['taken'] == true;
    return Tap(
      onTap: mine ? null : taken ? () => toast(context, 'Already sold. Each special ID is sold only once') : () => _buy(f),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          gradient: cssGradient(150, taken ? const [Color(0xFF2A2630), Color(0xFF15121A)] : const [Color(0xFF5A3E14), Color(0xFF21160A)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: mine ? const Color(0xFF22C39A) : (taken ? const Color(0x22FFFFFF) : const Color(0x66E8C47C)), width: mine ? 1.6 : 1),
        ),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${'${f['grp']}'.toUpperCase()} ID', style: jost(10, FontWeight.w800, taken ? U.mute : const Color(0xFFE9DFCC)).copyWith(letterSpacing: .8)),
            FittedBox(fit: BoxFit.scaleDown, child: Text('${f['id']}', style: cinzel(24, taken ? const Color(0xFF8A8494) : const Color(0xFFFFE3A0), 1.1))),
            const SizedBox(height: 4),
            Row(children: [
              Opacity(opacity: taken ? .5 : 1, child: Image.asset('assets/ui/x-coin.webp', width: 16, height: 16)),
              const SizedBox(width: 4),
              Text(compact(f['price_30'] as num), style: jost(12, FontWeight.w800, taken ? U.mute : U.gold)),
            ]),
          ]),
          if (mine || taken)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: mine ? const Color(0x3322C39A) : const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(6)),
                child: Text(mine ? 'YOURS' : 'SOLD', style: jost(9, FontWeight.w800, mine ? const Color(0xFF7FF0CF) : U.mute)),
              ),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator(color: C.gold));
    final list = _all.where((f) => f['grp'] == _grp).toList();
    return RefreshIndicator(
      color: C.gold,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 30), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: cssGradient(135, const [Color(0xE62A1A08), Color(0xE60D0A07)]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0x55E8C47C)),
          ),
          child: Row(children: [
            Image.asset('assets/ui/x-vipcard.webp', width: 92, height: 92),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('YOUR ID', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
                FittedBox(fit: BoxFit.scaleDown, child: Text('${d['mine'] ?? d['public_id'] ?? ''}', style: cinzel(28, U.ink, 1.2))),
                Text('Every special ID is sold only once', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _q,
          keyboardType: TextInputType.number,
          maxLength: 8,
          onSubmitted: (_) => _check(),
          decoration: InputDecoration(
            hintText: 'Find an ID you want',
            counterText: '',
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIconConstraints: const BoxConstraints(maxWidth: 90, maxHeight: 48),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(6),
              child: Tap(
                onTap: _check,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF3FE0A6), Color(0xFF16A37A)]), borderRadius: BorderRadius.circular(12)),
                  child: Text('Check', style: jost(13, FontWeight.w800, const Color(0xFF04261A))),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const Color(0xD915101A), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x14FFFFFF))),
          child: Row(children: [
            for (final g in _groups)
              Expanded(
                child: Tap(
                  onTap: () => setState(() => _grp = g.$1),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(gradient: _grp == g.$1 ? U.gbtn : null, borderRadius: BorderRadius.circular(12)),
                    child: Text(g.$2, style: jost(13, FontWeight.w700, _grp == g.$1 ? U.dark : U.mute)),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty) const Padding(padding: EdgeInsets.all(30), child: EmptyState('No IDs here right now', icon: Icons.badge)),
        GridView.extent(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          maxCrossAxisExtent: 200,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.6,
          children: [for (final f in list) _tile(f)],
        ),
      ]),
    );
  }
}


/// The prototype's Special ID page on its own (the same list as the Store's Unique ID tab).
class SpecialIdScreen extends StatelessWidget {
  const SpecialIdScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: AuthBg(
          child: Column(children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 0), child: AuthHeader('Special ID')),
            const Expanded(child: _FancyTab()),
          ]),
        ),
      );
}
