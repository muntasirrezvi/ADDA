import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';

/// Every coin and diamond movement: purchases, gifts, games, transfers, rewards.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _Kind {
  const _Kind(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

const _kinds = <String, _Kind>{
  'topup': _Kind('Recharge', Icons.add_card, Color(0xFFE0A93A)),
  'plus_bonus': _Kind('Adda Plus bonus', Icons.workspace_premium, Color(0xFFE0A93A)),
  'agent_buy': _Kind('Bought from agent', Icons.add_card, Color(0xFFE0A93A)),
  'admin_adjust': _Kind('From Adda', Icons.verified, Color(0xFF3DDC84)),
  'refund': _Kind('Refund', Icons.undo, Color(0xFF3DDC84)),
  'party_refund': _Kind('Game refund', Icons.undo, Color(0xFF3DDC84)),
  'donation_sent': _Kind('Reel tip sent', Icons.volunteer_activism, Color(0xFFFF6B8B)),
  'donation_received': _Kind('Reel tip received', Icons.volunteer_activism, Color(0xFF6BE675)),
  'theme': _Kind('Room theme', Icons.palette, Color(0xFF8A7BFF)),
  'payout': _Kind('Payout', Icons.account_balance, Color(0xFFFF8A80)),
  'gift_sent': _Kind('Gift sent', Icons.card_giftcard, Color(0xFFFF6B8B)),
  'gift_received': _Kind('Gift received', Icons.redeem, Color(0xFF6BE675)),
  'game_bet': _Kind('Game bet', Icons.sports_esports, Color(0xFF8A7BFF)),
  'game_win': _Kind('Game win', Icons.emoji_events, Color(0xFFFFD54F)),
  'game_chest': _Kind('Game chest', Icons.inventory_2, Color(0xFFFFB347)),
  'game_refund': _Kind('Game refund', Icons.undo, Color(0xFF7FB0FF)),
  'host_salary': _Kind('Host salary', Icons.mic_external_on, Color(0xFFB07CFF)),
  'treasure': _Kind('Treasure Box', Icons.redeem, Color(0xFFFFC83D)),
  'room_box': _Kind('Room treasure box', Icons.inventory_2, Color(0xFFFFB347)),
  'lucky_gift_win': _Kind('Lucky gift win', Icons.casino, Color(0xFF6BE675)),
  'transfer_in': _Kind('Received', Icons.call_received, Color(0xFF3DDC84)),
  'transfer_out': _Kind('Sent', Icons.call_made, Color(0xFF7FB0FF)),
  'store_transfer': _Kind('Store transfer', Icons.storefront, Color(0xFF3DDC84)),
  'exchange': _Kind('Exchange', Icons.swap_vert, Color(0xFF7FB0FF)),
  'reward': _Kind('Daily reward', Icons.calendar_month, Color(0xFFFFB347)),
  'luckybag_send': _Kind('Lucky bag sent', Icons.shopping_bag, Color(0xFFE0485A)),
  'luckybag_grab': _Kind('Lucky bag', Icons.shopping_bag, Color(0xFF6BE675)),
  'luckybag_return': _Kind('Lucky bag returned', Icons.shopping_bag, Color(0xFF6BE675)),
  'party_stake': _Kind('Game stake', Icons.casino, Color(0xFF8A7BFF)),
  'party_win': _Kind('Game win', Icons.casino, Color(0xFFFFD54F)),
  'admin_grant': _Kind('From Adda', Icons.verified, Color(0xFF3DDC84)),
  'welcome': _Kind('Welcome bonus', Icons.celebration, Color(0xFFFFB347)),
  'reel_donation': _Kind('Reel tip', Icons.volunteer_activism, Color(0xFFFF6B8B)),
};

const _gameNames = {
  'greedy': 'Greedy',
  'carwheel': 'Car Wheel',
  'luxcar': 'Luxury Car',
  'car8': 'Luxury Car',
  'fruit': 'Fruit Party',
  'slots777': 'Lucky 777',
  'crash': 'Rocket',
  'sicbo': 'Dice',
  'bigsix': 'Lucky Wheel',
  'mines': 'Gems',
};

class _HistoryScreenState extends State<HistoryScreen> {
  final _rows = <Map<String, dynamic>>[];
  final _orders = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _more = true;
  int _tab = 0;
  int? _in, _out;

  @override
  void initState() {
    super.initState();
    _load();
    _loadOrders();
    _loadMonth();
  }

  /// coins that came in and went out since the 1st of this month
  Future<void> _loadMonth() async {
    try {
      final now = DateTime.now();
      final since = DateTime(now.year, now.month).toUtc().toIso8601String();
      var inn = 0, out = 0;
      for (var from = 0; from < 10000; from += 1000) {
        final r = await db.from('transactions').select('coins').eq('user_id', myId!).gte('created_at', since).order('id').range(from, from + 999);
        for (final t in r) {
          final c = (t['coins'] as num? ?? 0).toInt();
          if (c > 0) {
            inn += c;
          } else {
            out -= c;
          }
        }
        if (r.length < 1000) break;
      }
      if (mounted) {
        setState(() {
          _in = inn;
          _out = out;
        });
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final from = _rows.length;
      final r = await db.from('transactions').select().eq('user_id', myId!).order('id', ascending: false).range(from, from + 59);
      final list = List<Map<String, dynamic>>.from(r);
      if (!mounted) return;
      setState(() {
        _rows.addAll(list);
        _more = list.length == 60;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
        _loading = false;
      });
        toast(context, errText(e), bad: true);
      }
    }
  }

  Future<void> _loadOrders() async {
    try {
      final r = await db.from('topup_orders').select().eq('user_id', myId!).order('created_at', ascending: false).limit(100);
      if (mounted) setState(() => _orders.addAll(List<Map<String, dynamic>>.from(r)));
    } catch (_) {}
  }

  String _title(Map<String, dynamic> t) {
    final k = '${t['kind']}';
    final base = _kinds[k]?.label ?? k.replaceAll('_', ' ');
    final ref = '${t['ref'] ?? ''}';
    if (k.startsWith('game') && _gameNames[ref] != null) return '$base · ${_gameNames[ref]}';
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final rows = switch (_tab) {
      1 => _rows.where((t) => (t['coins'] as num? ?? 0) != 0).toList(),
      2 => _rows.where((t) => (t['diamonds'] as num? ?? 0) != 0).toList(),
      _ => _rows,
    };
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (_tab != 3 && _more && !_loading && n.metrics.pixels > n.metrics.maxScrollExtent - 300) {
          _more = false;
          _load();
        }
        return false;
      },
      child: PageShell(title: 'History', children: [
        Row(children: [
          _sum('x-coinstack', 'Coins in', _in, '+', const Color(0xFF7FF0CF)),
          const SizedBox(width: 10),
          _sum('x-giftbox', 'Coins out', _out, '−', const Color(0xFFFF8AA5)),
        ]),
        const SizedBox(height: 12),
        Seg(const ['All', 'Coins', 'Diamonds', 'Orders'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        if (_loading)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: U.gold)))
        else if (_tab == 3)
          ..._purchases()
        else
          ..._days(rows),
      ]),
    );
  }

  Widget _sum(String icon, String label, int? v, String sign, Color color) => Expanded(
        child: PCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Image.asset('assets/ui/$icon.webp', width: 38, height: 38),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$label · this month', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(10.5, FontWeight.w500, U.mute)),
                FittedBox(fit: BoxFit.scaleDown, child: Text(v == null ? '…' : '$sign${grouped(v)}', style: jost(16, FontWeight.w800, color))),
              ]),
            ),
          ]),
        ),
      );

  static String _day(DateTime? t) {
    if (t == null) return 'Earlier';
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[t.month - 1]} ${t.day}${t.year == now.year ? '' : ', ${t.year}'}';
  }

  static String _iconFor(String kind) {
    if (kind.startsWith('game') || kind.startsWith('party')) return 'dice';
    if (kind.startsWith('gift') || kind.startsWith('lucky_gift')) return 'x-giftbox';
    if (kind.startsWith('luckybag')) return 'x-luckybag';
    if (kind == 'reward' || kind == 'welcome') return 'x-checkin';
    if (kind.startsWith('treasure') || kind == 'room_box') return 'x-chest';
    return 'x-coinstack';
  }

  List<Widget> _days(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return const [Padding(padding: EdgeInsets.all(30), child: EmptyState('Nothing here yet', icon: Icons.receipt_long))];
    final groups = <String, List<Widget>>{};
    for (final t in rows) {
      final at = DateTime.tryParse('${t['created_at']}')?.toLocal();
      final c = (t['coins'] as num? ?? 0).toInt();
      final d = (t['diamonds'] as num? ?? 0).toInt();
      (groups[_day(at)] ??= []).add(_row(
        d != 0 && c == 0 ? 'gems' : _iconFor('${t['kind']}'),
        _title(t),
        at == null ? '' : _when(at),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [if (c != 0) _amount(c, false), if (d != 0) _amount(d, true)]),
      ));
    }
    return [for (final g in groups.entries) ...[PageLabel(g.key), Group(g.value)]];
  }

  Widget _row(String icon, String title, String sub, Widget end) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          Image.asset('assets/ui/$icon.webp', width: 32, height: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: jost(13, FontWeight.w700)),
              if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w400, U.mute)),
            ]),
          ),
          const SizedBox(width: 8),
          end,
        ]),
      );

  Widget _amount(int v, bool diamond) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('${v > 0 ? '+' : '−'}${grouped(v.abs())}', style: jost(13, FontWeight.w800, v > 0 ? const Color(0xFF7FF0CF) : const Color(0xFFFF8AA5))),
        if (diamond) ...const [SizedBox(width: 4), Icon(Icons.diamond, size: 13, color: Color(0xFF7FDBFF))],
      ]);

  List<Widget> _purchases() {
    if (_orders.isEmpty) return const [Padding(padding: EdgeInsets.all(30), child: EmptyState('No purchases yet', icon: Icons.add_card))];
    return [
      const SizedBox(height: 14),
      Group([
        for (final o in _orders)
          () {
            final status = '${o['status'] ?? ''}';
            final at = DateTime.tryParse('${o['created_at']}')?.toLocal();
            final coins = (o['coins'] as num? ?? 0).toInt();
            final dia = (o['diamonds'] as num? ?? 0).toInt();
            final color = status == 'approved' ? const Color(0xFF7FF0CF) : (status == 'rejected' || status == 'expired' ? const Color(0xFFFF8AA5) : U.gold);
            return _row(
              dia > 0 ? 'gems' : 'x-coinstack',
              dia > 0 ? '${grouped(dia)} diamonds' : '${grouped(coins)} coins',
              '${o['method'] ?? ''}${at != null ? ' · ${_when(at)}' : ''}',
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (o['amount'] != null) Text('${o['currency'] == 'BDT' || o['currency'] == null ? '৳' : '${o['currency']} '}${o['amount']}', style: jost(13, FontWeight.w700)),
                Text(status, style: jost(11, FontWeight.w700, color)),
              ]),
            );
          }(),
      ]),
    ];
  }

  String _when(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.day}/${t.month}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }
}
