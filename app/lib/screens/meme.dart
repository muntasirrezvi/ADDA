import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';

/// (art, two background colours, premium)
const memeTemplates = [
  ('mask', Color(0xFF3A2410), Color(0xFFE8C47C), false),
  ('tools', Color(0xFF1B2A4A), Color(0xFF3FA9FF), false),
  ('fish', Color(0xFF0E3B2E), Color(0xFF2EE6C5), false),
  ('drumstick', Color(0xFF5A0D2E), Color(0xFFFF8A3D), true),
  ('eye', Color(0xFF2A1066), Color(0xFFB27CFF), true),
  ('gavel', Color(0xFF3A0F2A), Color(0xFFFF4F7B), true),
  ('mystery', Color(0xFF140D1A), Color(0xFF7C4DFF), true),
];

const _freePerDay = 3;

class MemeScreen extends StatefulWidget {
  const MemeScreen({super.key});
  @override
  State<MemeScreen> createState() => _MemeScreenState();
}

class _MemeScreenState extends State<MemeScreen> {
  final _canvas = GlobalKey();
  final _top = TextEditingController(text: 'When the room fills up');
  final _bottom = TextEditingController(text: "and you're still on mute");
  int _t = 0;
  bool _noMark = false, _busy = false;
  int _used = 0;
  bool _vip = false;

  /// what this meme has already been charged for, so Save then Post pays once
  final _paid = <String>{};

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  @override
  void dispose() {
    _top.dispose();
    _bottom.dispose();
    super.dispose();
  }

  String get _dayKey {
    final d = DateTime.now();
    return 'meme_saves_${d.year}-${d.month}-${d.day}';
  }

  Future<void> _loadCount() async {
    try {
      final p = await SharedPreferences.getInstance();
      final used = p.getInt(_dayKey) ?? 0;
      final me = myId == null ? null : await Profiles.fetch(myId!, fresh: true);
      final until = DateTime.tryParse('${me?['vip_until'] ?? ''}');
      if (mounted) {
        setState(() {
          _used = used;
          _vip = until != null && until.isAfter(DateTime.now()) && ((me?['vip_level'] as num?) ?? 0) > 0;
        });
      }
    } catch (_) {/* shown as a new day */}
  }

  Future<Uint8List> _png() async {
    FocusScope.of(context).unfocus();
    await WidgetsBinding.instance.endOfFrame;
    final box = _canvas.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1080 / box.size.width);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  /// charges for the premium template / missing watermark, once per meme
  Future<void> _pay() async {
    final template = memeTemplates[_t];
    final premium = template.$4 && !_paid.contains(template.$1);
    final nowm = _noMark && !_paid.contains('nowm');
    if (!premium && !nowm) return;
    await App.i.rpc('meme_pay', {'p_premium': premium, 'p_nowm': nowm});
    if (premium) _paid.add(template.$1);
    if (nowm) _paid.add('nowm');
  }

  Future<void> _save() async {
    final free = !memeTemplates[_t].$4;
    if (free && !_vip && _used >= _freePerDay) return toast(context, 'Today\'s free saves are used up. VIP members save without limit.', bad: true);
    setState(() => _busy = true);
    await attempt(context, () async {
      if (!await Gal.hasAccess()) await Gal.requestAccess();
      final bytes = await _png();
      await _pay();
      await Gal.putImageBytes(bytes, name: 'adda-meme-${DateTime.now().millisecondsSinceEpoch}');
      if (free && !_vip) {
        _used++;
        (await SharedPreferences.getInstance()).setInt(_dayKey, _used);
      }
    }, ok: 'Saved to your phone');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _post() async {
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final bytes = await _png();
      await _pay();
      final url = await App.i.upload('reels', bytes, 'png');
      await db.from('reels').insert({'user_id': myId, 'media_type': 'image', 'video_url': url, 'cover_url': url, 'caption': ''});
    }, ok: 'Posted to Moments');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget _line(String text) => Text(
        text.toUpperCase(),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Jost',
          fontSize: 25,
          height: 1.1,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          shadows: [
            Shadow(offset: Offset(-1.5, -1.5), color: Colors.black),
            Shadow(offset: Offset(1.5, -1.5), color: Colors.black),
            Shadow(offset: Offset(1.5, 1.5), color: Colors.black),
            Shadow(offset: Offset(-1.5, 1.5), color: Colors.black),
            Shadow(offset: Offset(0, 3), color: Colors.black),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = memeTemplates[_t];
    final left = (_freePerDay - _used).clamp(0, _freePerDay);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meme maker'),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 14), child: Center(child: Text(_vip ? 'Unlimited saves' : '$left of $_freePerDay free saves', style: jost(11, FontWeight.w600, U.mute)))),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: RepaintBoundary(
                  key: _canvas,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [t.$2, t.$3])),
                    child: LayoutBuilder(
                      builder: (_, c) => Stack(children: [
                        Positioned(left: c.maxWidth * .22, right: c.maxWidth * .22, top: c.maxHeight * .18, bottom: c.maxHeight * .18, child: Image.asset('assets/ui/mm-${t.$1}.webp', fit: BoxFit.contain)),
                        Positioned(left: 10, right: 10, top: 12, child: _line(_top.text)),
                        Positioned(left: 10, right: 10, bottom: 14, child: _line(_bottom.text)),
                        if (!_noMark) const Positioned(right: 10, bottom: 6, child: Text('ADDA', style: TextStyle(fontFamily: 'Cinzel', fontSize: 10, fontWeight: FontWeight.w700, color: Color(0x99FFFFFF), letterSpacing: 1))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Templates', style: jost(15, FontWeight.w800)),
          Text(t.$4 ? 'Premium · 499.99K coins per use' : 'Free', style: jost(12, FontWeight.w600, U.mute)),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: memeTemplates.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final m = memeTemplates[i];
              return Tap(
                onTap: () => setState(() => _t = i),
                child: Container(
                  width: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [m.$2, m.$3]),
                    border: Border.all(color: i == _t ? const Color(0xFFFFF4D1) : Colors.transparent, width: 2),
                  ),
                  child: Stack(children: [
                    Center(child: Image.asset('assets/ui/mm-${m.$1}.webp', width: 48, height: 48)),
                    Positioned(
                      left: 5,
                      top: 5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: m.$4 ? U.gg : null, color: m.$4 ? null : const Color(0xFF22C39A)),
                        child: Text(m.$4 ? '499.99K' : 'FREE', style: jost(9, FontWeight.w800, m.$4 ? U.dark : Colors.white, 1.4)),
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _top, maxLength: 40, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Top text', counterText: '')),
        const SizedBox(height: 10),
        TextField(controller: _bottom, maxLength: 40, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Bottom text', counterText: '')),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _noMark,
          onChanged: (on) {
            if (on && !_vip) return toast(context, 'Removing the watermark needs an active VIP', bad: true);
            setState(() => _noMark = on);
          },
          title: const Text('Remove watermark'),
          subtitle: const Text('VIP only · 199.99K coins each time'),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: SizedBox(height: 50, child: OutlinedButton(onPressed: _busy ? null : _save, child: const Text('Save')))),
          const SizedBox(width: 12),
          Expanded(child: SizedBox(height: 50, child: GoldButton(label: 'Post to Moments', busy: _busy, onTap: _post))),
        ]),
      ]),
    );
  }
}
