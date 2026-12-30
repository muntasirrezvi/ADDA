// The card that rises over half the room when someone is tapped (Rezvi's reference): rank pill and round
// buttons on top, the framed photo sitting on the card's edge, name with a male/female sign, followers and ID,
// badges, three level boxes, Follow + Send, and one row of line icons (host/admin tools for those who may).
import 'package:flutter/material.dart';

class CardAction {
  const CardAction(this.icon, this.label, this.onTap, {this.danger = false});
  /// name of a line icon: assets/ui/uc-<icon>.webp
  final String icon, label;
  final VoidCallback onTap;
  final bool danger;
}

typedef CardInfo = ({int followers, bool following, int? rank});

class UserCard extends StatefulWidget {
  const UserCard({
    super.key,
    required this.photo,
    required this.name,
    required this.gender,
    required this.idText,
    required this.badges,
    required this.wealth,
    required this.popular,
    required this.vip,
    this.info,
    this.onFollow,
    this.onSend,
    this.onPhoto,
    this.top = const [],
    this.actions = const [],
    this.extra,
  });

  final Widget photo, name;
  /// 'male', 'female' or anything else (no sign)
  final String gender;
  final String idText, wealth, popular, vip;
  final List<Widget> badges;
  final Future<CardInfo> Function()? info;
  final Future<bool> Function(bool follow)? onFollow;
  final VoidCallback? onSend, onPhoto;
  final List<CardAction> top, actions;
  final Widget? extra;

  @override
  State<UserCard> createState() => _UserCardState();
}

class _UserCardState extends State<UserCard> {
  CardInfo? _info;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.info?.call().then((v) {
      if (mounted) setState(() => _info = v);
    }, onError: (_) {});
  }

  Future<void> _follow() async {
    final i = _info;
    if (i == null || _busy) return;
    _busy = true;
    final want = !i.following;
    final ok = await widget.onFollow!(want);
    _busy = false;
    if (ok && mounted) setState(() => _info = (followers: i.followers + (want ? 1 : -1), following: want, rank: i.rank));
  }

  static const _topColors = {'menu': Color(0xFF8B2FD6), 'at': Color(0xFFE8481E), 'chat': Color(0xFF2AA7E8)};

  Widget _icon(String name, double size, [Color color = Colors.white]) => Image.asset('assets/ui/uc-$name.webp', width: size, height: size, color: color);

  Widget _level(String art, String value, String label, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.withValues(alpha: .34), c.withValues(alpha: .12)]),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.withValues(alpha: .65)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Image.asset(art, width: 26, height: 26),
            const SizedBox(width: 6),
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, height: 1.15))),
                FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.2))),
              ]),
            ),
          ]),
        ),
      );

  Widget _big(String label, IconData icon, List<Color> colors, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 44,
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(22)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 19, color: Colors.white),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final i = _info;
    final g = widget.gender;
    return Stack(children: [
      Container(
        margin: const EdgeInsets.only(top: 46),
        width: double.infinity,
        decoration: const BoxDecoration(color: Color(0xFF17141A), borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: 34,
                child: Row(children: [
                  if (i != null && widget.info != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(16)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Image.asset('assets/ui/x-trophy.webp', width: 16, height: 16),
                        const SizedBox(width: 4),
                        Text(i.rank == null ? '50+' : '${i.rank}', style: const TextStyle(color: Color(0xFFFFE3A0), fontWeight: FontWeight.w800, fontSize: 12)),
                      ]),
                    ),
                  const Spacer(),
                  for (final a in widget.top)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Semantics(
                        button: true,
                        label: a.label,
                        child: GestureDetector(
                          onTap: a.onTap,
                          child: Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: _topColors[a.icon] ?? Colors.white24),
                            child: _icon(a.icon, 19),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: widget.name),
                if (g == 'male' || g == 'female')
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: g == 'male' ? const Color(0xFF2E86FF) : const Color(0xFFFF4F9A)),
                    child: Semantics(label: g == 'male' ? 'Male' : 'Female', child: _icon(g, 14)),
                  ),
              ]),
              const SizedBox(height: 3),
              Text([if (i != null) '${i.followers} Followers', widget.idText].join('  ·  '), style: const TextStyle(color: Color(0xFFA9A2B3), fontSize: 12.5)),
              if (widget.badges.isNotEmpty) ...[
                const SizedBox(height: 7),
                Wrap(spacing: 5, runSpacing: 4, alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: widget.badges),
              ],
              const SizedBox(height: 12),
              Row(children: [
                _level('assets/ui/x-crystal.webp', widget.wealth, 'Wealth', const Color(0xFF9B4DFF)),
                const SizedBox(width: 8),
                _level('assets/ui/fl-heart.webp', widget.popular, 'Popular', const Color(0xFFE0483A)),
                const SizedBox(width: 8),
                _level('assets/ui/x-vipbadge.webp', widget.vip, 'VIP Level', const Color(0xFFB7A83A)),
              ]),
              if (widget.onSend != null) ...[
                const SizedBox(height: 14),
                Row(children: [
                  if (widget.onFollow != null) ...[
                    _big(i?.following == true ? 'Following' : 'Follow', i?.following == true ? Icons.check : Icons.add,
                        i?.following == true ? const [Color(0xFF4A4450), Color(0xFF38333E)] : const [Color(0xFFFF8A4C), Color(0xFFFF6A32)], _follow),
                    const SizedBox(width: 12),
                  ],
                  _big('Send', Icons.card_giftcard, const [Color(0xFFE8421C), Color(0xFFC32608)], widget.onSend!),
                ]),
              ],
              if (widget.extra != null) ...[const SizedBox(height: 8), widget.extra!],
              if (widget.actions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final a in widget.actions)
                    Expanded(
                      child: InkResponse(
                        onTap: a.onTap,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _icon(a.icon, 25, a.danger ? const Color(0xFFFF6B7A) : Colors.white),
                          const SizedBox(height: 5),
                          Text(a.label, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(color: a.danger ? const Color(0xFFFF6B7A) : const Color(0xFFD9D4E0), fontSize: 11.5, height: 1.2)),
                        ]),
                      ),
                    ),
                ]),
              ],
            ]),
          ),
        ),
      ),
      // the photo sits on the card's top edge
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Center(child: GestureDetector(onTap: widget.onPhoto, child: SizedBox(width: 92, height: 92, child: Center(child: widget.photo)))),
      ),
    ]);
  }
}
