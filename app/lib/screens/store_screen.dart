import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/entry_fx.dart';
import 'casino_fx.dart' show Rays, Sparkles;
import 'diamond_tasks.dart';
import 'home_screen.dart' show HomeData;
import 'room_screen.dart' show RoomBackground;
import 'wallet_screen.dart';

/// Store: avatar frames, crowns and premium room themes, bought with coins.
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
    if (f.startsWith('ent_')) return 2;
    if (f.contains('crown')) return 3;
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
      length: 4,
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
          bottom: const TabBar(
            indicatorColor: C.gold,
            labelColor: C.gold,
            unselectedLabelColor: C.mute,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(text: 'Frame'), Tab(text: 'Theme'), Tab(text: 'Vehicle'), Tab(text: 'Crown')],
          ),
        ),
        body: _d == null
            ? const Center(child: CircularProgressIndicator(color: C.gold))
            : TabBarView(children: [
                _grid(_items('frame'), 'frame'),
                _themes(),
                _grid(_items('entrance'), 'entrance'),
                _grid(_items('crown'), 'crown'),
              ]),
      ),
    );
  }

  Widget _grid(List<Map<String, dynamic>> items, String kind) {
    final wearing = _d?[kind] as String?;
    final premium = items.where((i) => i['currency'] == 'diamonds').toList();
    final normal = items.where((i) => i['currency'] != 'diamonds').toList();
    return RefreshIndicator(
      color: C.gold,
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, box) {
        final cols = (box.maxWidth / 170).floor().clamp(2, 5);
        SliverGrid grid(List<Map<String, dynamic>> list) => SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .72),
              delegate: SliverChildBuilderDelegate((_, i) => _ItemCard(item: list[i], wearing: wearing == list[i]['id'], onTap: () => _open(list[i], kind)), childCount: list.length),
            );
        return CustomScrollView(slivers: [
          if (premium.isNotEmpty) ...[
            SliverToBoxAdapter(child: _PremiumHeader(diamonds: (_d?['diamonds'] as num? ?? 0).toInt(), onEarn: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiamondTasksScreen())).then((_) => _load()))),
            SliverPadding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), sliver: grid(premium)),
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text('With coins', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)))),
          ],
          SliverPadding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 30), sliver: grid(normal)),
        ]);
      }),
    );
  }

  Future<void> _open(Map<String, dynamic> item, String kind) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141019),
      builder: (_) => _ItemSheet(item: item, kind: kind, wearing: _d?[kind] == item['id'], vip: (_d?['vip'] as num? ?? 0).toInt(), diamonds: (_d?['diamonds'] as num? ?? 0).toInt()),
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
  final t = DateTime.tryParse(iso ?? '');
  if (t == null) return '';
  final d = t.difference(DateTime.now());
  if (d.isNegative) return '';
  return d.inDays >= 1 ? '${d.inDays}d left' : '${d.inHours}h left';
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
    final premium = item['currency'] == 'diamonds';
    return GestureDetector(
      onTap: onTap,
      child: Container(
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
              if (item['kind'] == 'entrance')
                Padding(padding: const EdgeInsets.fromLTRB(6, 26, 6, 0), child: _EntranceThumb('${item['id']}'))
              else
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Avatar(profile: _wearing('${item['kind']}', '${item['id']}'), size: 64),
                ),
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
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  CoinText(compact(((item['price_7'] as num) * .5).ceil()), size: 13, diamond: item['currency'] == 'diamonds'),
                  const Text(' / 3 days', style: TextStyle(color: C.mute, fontSize: 11)),
                ]),
            ]),
          ),
        ]),
      ),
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
  int _days = 3;
  bool _busy = false;

  /// price for 3, 7 or 15 days (same rule as the server: 3 days = half a week, 15 days = two weeks)
  int _price(Map<String, dynamic> it, int d) {
    final w = (it['price_7'] as num).toDouble();
    return switch (d) { 3 => (w * .5).ceil(), 15 => (w * 2).ceil(), _ => w.round() };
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

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final left = _left(it['expires_at'] as String?);
    final owned = left.isNotEmpty;
    final need = (it['min_vip'] as num? ?? 0).toInt();
    final locked = need > widget.vip;
    final price = _price(it, _days);
    final premium = it['currency'] == 'diamonds';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 210,
            child: Stack(alignment: Alignment.center, children: [
              const Positioned.fill(child: Rays(opacity: .25, count: 14)),
              const Positioned.fill(child: Sparkles(count: 20)),
              if (widget.kind == 'entrance')
                Padding(padding: const EdgeInsets.only(top: 24), child: _EntranceThumb('${it['id']}', big: true))
              else
                Padding(padding: const EdgeInsets.only(top: 30), child: Avatar(profile: _wearing(widget.kind, '${it['id']}'), size: 118)),
            ]),
          ),
          if (widget.kind == 'entrance')
            Center(
              child: TextButton.icon(
                onPressed: () => previewEntrance(context, '${it['id']}'),
                icon: const Icon(Icons.play_circle_fill, color: C.gold),
                label: const Text('Watch preview', style: TextStyle(color: C.gold, fontWeight: FontWeight.w800)),
              ),
            ),
          Text('${it['name']}', textAlign: TextAlign.center, style: serif(24, color: premium ? const Color(0xFF8FD3FF) : C.gold)),
          if (premium) const Text('💎 Premium — bought with diamonds only', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB07CFF), fontWeight: FontWeight.w800, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            widget.kind == 'entrance'
                ? _entranceAbout['${it['id']}'] ?? 'Everyone in the room sees it when you come in.'
                : widget.kind == 'frame'
                    ? 'A frame around your photo everywhere: rooms, chat, profile and lists.'
                    : 'A crown on your photo everywhere people see you.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.mute, fontSize: 12),
          ),
          if (owned) Padding(padding: const EdgeInsets.only(top: 8), child: Text('You own it · $left', textAlign: TextAlign.center, style: const TextStyle(color: C.emerald, fontWeight: FontWeight.w800))),
          const SizedBox(height: 14),
          Row(children: [
            for (final d in const [3, 7, 15])
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _days = d),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _days == d ? C.gold.withValues(alpha: .18) : C.card,
                      border: Border.all(color: _days == d ? C.gold : C.line, width: 1.5),
                    ),
                    child: Column(children: [
                      Text('$d days', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      CoinText(compact(_price(it, d)), size: 15, diamond: premium),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          if (locked)
            Text('Needs VIP $need — buy coins to reach it', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFF8A80), fontWeight: FontWeight.w700))
          else
            GoldButton(
              label: owned ? 'Add $_days days' : 'Buy for ${compact(price)}${premium ? ' 💎' : ''}',
              icon: Icons.shopping_bag,
              busy: _busy,
              onTap: () {
                if (premium && widget.diamonds < price) {
                  toast(context, 'You need ${compact(price - widget.diamonds)} more diamonds', bad: true);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const DiamondTasksScreen()));
                  return;
                }
                if (!premium && App.i.coins.value < price) {
                  toast(context, 'Not enough coins', bad: true);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
                  return;
                }
                _run(() async {
                  final r = Map<String, dynamic>.from(await App.i.rpc('store_buy', {'p_item': it['id'], 'p_days': _days}) as Map);
                  App.i.coins.value = (r['coins'] as num).toInt();
                  App.i.diamonds.value = (r['diamonds'] as num? ?? App.i.diamonds.value).toInt();
                }, widget.kind == 'entrance' ? 'Bought — everyone will see it when you enter a room' : 'Bought — you are wearing it now');
              },
            ),
          if (owned) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: C.gold, side: const BorderSide(color: C.gold), padding: const EdgeInsets.symmetric(vertical: 12)),
              onPressed: _busy
                  ? null
                  : () => _run(() => App.i.rpc('store_equip', {'p_kind': widget.kind, 'p_item': widget.wearing ? null : it['id']}).then((_) {}),
                      widget.wearing ? 'Taken off' : 'You are wearing it now'),
              child: Text(widget.wearing ? (widget.kind == 'entrance' ? 'Turn it off' : 'Take it off') : (widget.kind == 'entrance' ? 'Use it' : 'Wear it')),
            ),
          ],
        ]),
      ),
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
              Text('Only with diamonds · you have ${compact(diamonds)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
