import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/page_kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../widgets/mic_count.dart';
import 'home_screen.dart';
import 'room_screen.dart';

const topics = ['Talk', 'Music', 'Friends', 'Gaming', 'Love', 'Poetry', 'Quran', 'Study', 'Party', 'Business'];
const languages = ['English', 'বাংলা', 'العربية', 'हिन्दी', 'اردو', 'Bahasa', 'Tagalog', 'Türkçe', 'Other'];

Future<void> openCreateRoom(BuildContext context) async {
  // one open room per user: reopen it if it exists
  final existing = await db.from('rooms').select('id').eq('owner_id', myId!).eq('status', 'open').maybeSingle();
  if (!context.mounted) return;
  if (existing != null) {
    openRoom(context, (existing['id'] as num).toInt());
    return;
  }
  if (HomeData.feed.isEmpty) {
    try {
      await HomeData.load();
    } catch (_) {}
  }
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const RoomEditor()));
}

/// Create a room, or edit one you own (pass [room]).
class RoomEditor extends StatefulWidget {
  const RoomEditor({super.key, this.room});
  final Map<String, dynamic>? room;
  @override
  State<RoomEditor> createState() => _RoomEditorState();
}

class _RoomEditorState extends State<RoomEditor> {
  late final _name = TextEditingController(text: widget.room?['name'] as String? ?? '${App.i.me.value?['username'] ?? 'My'}\'s room');
  late final _announce = TextEditingController(text: widget.room?['announcement'] as String? ?? '');
  final _pw = TextEditingController();
  late String _topic = widget.room?['topic'] as String? ?? 'Talk';
  late String _lang = widget.room?['language'] as String? ?? 'English';
  late int _seats = roomMics(widget.room);
  late String _template = widget.room?['cover_template'] as String? ?? 'lantern';
  late String? _cover = widget.room?['cover_url'] as String?;
  late String _theme = widget.room?['theme'] as String? ?? 'majlis';
  bool _locked = false;
  bool _freeMic = true;
  bool _busy = false;
  bool _uploading = false;

  bool get _editing => widget.room != null;

  bool get _plusOnly => App.i.feature('private_plus') && !App.i.isPlus;

  void _setLocked(bool v) {
    if (v && _plusOnly) return toast(context, 'Private rooms are for Adda Plus members', bad: true);
    setState(() => _locked = v);
  }

  Future<void> _pickCover() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 85);
    if (x == null) return;
    setState(() => _uploading = true);
    await attempt(context, () async {
      final ext = x.name.split('.').last.toLowerCase();
      _cover = await App.i.upload('room-covers', await x.readAsBytes(), ext == 'png' || ext == 'webp' ? ext : 'jpg');
    });
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 24) return toast(context, 'Room name must be 2 to 24 characters', bad: true);
    if (_locked && !_editing && !RegExp(r'^\d{4,8}$').hasMatch(_pw.text)) return toast(context, 'Password must be 4 to 8 digits', bad: true);
    final theme = HomeData.themes.where((t) => t['id'] == _theme).firstOrNull;
    if (theme != null && theme['owned'] != true) return toast(context, 'Buy the ${theme['name']} theme first', bad: true);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      if (_editing) {
        final id = widget.room!['id'];
        final oldCover = widget.room!['cover_url'] as String?;
        await App.i.rpc('room_edit', {
          'p_room': id,
          'p_name': name,
          'p_cover_url': _cover != null && _cover != oldCover ? _cover : null,
          'p_clear_cover': _cover == null && oldCover != null,
          'p_announcement': _announce.text.trim(),
        });
        await db.from('rooms').update({'topic': _topic, 'language': _lang, 'cover_template': _template, 'theme': _theme}).eq('id', id);
      } else {
        final r = await App.i.rpc('create_room_mics', {
          'p_name': name,
          'p_topic': _topic,
          'p_language': _lang,
          'p_mics': _seats,
          'p_cover_url': _cover,
          'p_cover_template': _template,
          'p_theme': _theme,
          'p_password': _locked ? _pw.text : null,
        });
        final id = ((r as Map)['id'] as num).toInt();
        if (!_freeMic) await App.i.rpc('set_mic_mode', {'p_room': id, 'p_mode': 'apply'});
        if (mounted) {
          Navigator.pop(context);
          openRoom(context, id);
        }
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && _editing) Navigator.pop(context, true);
  }

  Future<void> _buyTheme(Map<String, dynamic> t) async {
    final yes = await confirm(context, 'Buy ${t['name']}?', 'This theme costs ${grouped(t['price'] as num)} coins. You keep it forever for all your rooms.', yes: 'Buy');
    if (!yes || !mounted) return;
    await attempt(context, () async {
      await App.i.rpc('buy_theme', {'p_theme': t['id']});
      await HomeData.load();
      await App.i.refreshWallet();
      setState(() => _theme = t['id'] as String);
    }, ok: 'Theme unlocked');
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => Tap(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: on ? U.gbtn : null, color: on ? null : const Color(0x14FFFFFF)),
          child: Text(label, style: jost(12, FontWeight.w800, on ? U.dark : U.mute)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final templates = HomeData.templates.where((t) => (t['price'] as num? ?? 0) == 0).toList();
    final themes = HomeData.themes;
    final previewImg = _cover ?? HomeData.templateImage(_template);
    final go = _editing ? 'Save changes' : 'Go live now';
    return PageShell(
      title: _editing ? 'Edit room' : 'Start a room',
      bottom: Tap(
        onTap: _busy || _uploading ? null : _save,
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(27), gradient: U.gbtn, boxShadow: U.gbtnShadow),
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: U.dark))
              : Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.mic, size: 20, color: U.dark), const SizedBox(width: 8), Text(go, style: jost(15, FontWeight.w800, U.dark))]),
        ),
      ),
      children: [
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (_, v, __) => _Preview(
            name: v.text.isEmpty ? 'My room' : v.text,
            meta: '$_topic · $_lang · ${_seats + 1} seats',
            colors: themeLook[_theme] ?? themeLook['majlis']!,
            cover: CoverArt(imageUrl: previewImg, template: _template, radius: 18, iconSize: 40),
            mics: _seats,
          ),
        ),
        const PageLabel('Room name'),
        ValueListenableBuilder(
          valueListenable: _name,
          builder: (_, v, __) => TextField(
            controller: _name,
            maxLength: 24,
            decoration: InputDecoration(hintText: 'Give your room a name', counterText: '', suffixText: '${v.text.length}/24', suffixStyle: jost(12, FontWeight.w500, U.mute)),
          ),
        ),
        if (_editing) ...[
          const PageLabel('Announcement'),
          TextField(controller: _announce, maxLength: 120, maxLines: 2),
        ],
        const PageLabel('Cover'),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            _pill(_uploading ? 'Uploading…' : (_cover == null ? 'Upload cover' : 'Change photo'), Icons.photo_camera, _uploading ? null : _pickCover),
            if (_cover != null) _pill('Use template', Icons.close, () => setState(() => _cover = null)),
          ]),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 60,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final t in (templates.isEmpty ? coverTemplates.keys.map((k) => <String, dynamic>{'id': k, 'name': k, 'image_url': null}) : templates))
              Tap(
                onTap: () => setState(() {
                  _template = t['id'] as String;
                  _cover = null;
                }),
                child: Semantics(
                  label: '${t['name']}',
                  child: Container(
                    width: 60,
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _template == t['id'] && _cover == null ? U.gold : const Color(0x22FFFFFF), width: 2)),
                    child: CoverArt(imageUrl: t['image_url'] as String?, template: t['id'] as String, radius: 12, iconSize: 26),
                  ),
                ),
              ),
          ]),
        ),
        const PageLabel('Room theme'),
        GridView.count(
          crossAxisCount: 3,
          childAspectRatio: 1.45,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final t in themes)
              Tap(
                onTap: () => t['owned'] == true ? setState(() => _theme = t['id'] as String) : _buyTheme(t),
                child: Container(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _theme == t['id'] ? U.gold : const Color(0x22FFFFFF), width: 2)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(fit: StackFit.expand, children: [
                      RoomBackground(themeId: t['id'] as String, image: t['image_url'] as String?),
                      if (t['owned'] != true)
                        Positioned(
                          right: 5,
                          top: 5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xAA000000), borderRadius: BorderRadius.circular(8)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.lock, size: 10, color: U.gold), const SizedBox(width: 3), Text(compact(t['price'] as num), style: jost(9.5, FontWeight.w800, U.gold))]),
                          ),
                        ),
                      Positioned(left: 8, right: 8, bottom: 5, child: Text('${t['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(10.5, FontWeight.w800).copyWith(shadows: const [Shadow(blurRadius: 6)]))),
                    ]),
                  ),
                ),
              ),
          ],
        ),
        const PageLabel('Topic'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in topics) _chip(t, _topic == t, () => setState(() => _topic = t))]),
        const PageLabel('Language'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final l in languages) _chip(l, (languages.contains(_lang) ? _lang : 'Other') == l, () => setState(() => _lang = l))]),
        if (!_editing) ...[
          const PageLabel('Seats on stage'),
          SeatsBar(mics: _seats, onChanged: (n) => setState(() => _seats = n)),
          const PageLabel('Room settings'),
          Group([
            SettingRow(icon: 'mic', title: 'Free mic', sub: 'Anyone can take an empty seat. Off: people apply, you approve.', trailing: GoldSwitch(on: _freeMic, onChanged: (v) => setState(() => _freeMic = v)), onTap: () => setState(() => _freeMic = !_freeMic)),
            SettingRow(icon: 'lock', title: 'Private room', sub: _plusOnly ? 'For Adda Plus members' : 'People need a password to come in', trailing: GoldSwitch(on: _locked, onChanged: _setLocked), onTap: () => _setLocked(!_locked)),
          ]),
          if (_locked) ...[
            const SizedBox(height: 8),
            TextField(controller: _pw, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: '4 to 8 digit password')),
          ],
        ],
      ],
    );
  }

  Widget _pill(String text, IconData icon, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .65), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.gold.withValues(alpha: .5))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: C.gold), const SizedBox(width: 6), Text(text, style: const TextStyle(fontSize: 12))]),
        ),
      );
}

/// The prototype's room preview: the theme's colours, the cover in a square, name, details and the seats.
class _Preview extends StatelessWidget {
  const _Preview({required this.name, required this.meta, required this.colors, required this.cover, required this.mics});
  final String name, meta;
  final List<Color> colors;
  final Widget cover;
  final int mics;
  @override
  Widget build(BuildContext context) => Container(
        height: 190,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors.length >= 2 ? colors : [colors.first, colors.first]),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Stack(children: [
          Positioned(left: 0, top: 0, width: 64, height: 64, child: cover),
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(8)),
              child: Text('PREVIEW', style: jost(10, FontWeight.w800)),
            ),
          ),
          Positioned(
            left: 0,
            right: 96,
            bottom: 0,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(20, FontWeight.w800).copyWith(shadows: const [Shadow(blurRadius: 8)])),
              const SizedBox(height: 4),
              Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w600).copyWith(shadows: const [Shadow(blurRadius: 6)])),
            ]),
          ),
          // host seat in gold, then the mic seats, four in a row
          Positioned(
            right: 0,
            bottom: 2,
            child: SizedBox(
              width: 84,
              child: Wrap(alignment: WrapAlignment.end, spacing: 5, runSpacing: 5, children: [
                for (var i = 0; i <= mics && i < 16; i++)
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == 0 ? const Color(0xFFE8C47C) : const Color(0x33FFFFFF),
                      border: Border.all(color: const Color(0x88FFFFFF)),
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      );
}
