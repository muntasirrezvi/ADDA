import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/room_sound.dart';
import '../services/active_room.dart';
import '../services/api.dart';
import 'room_rocket.dart';
import '../widgets/cp_hearts.dart';
import '../services/background.dart';
import '../services/presence.dart';
import '../services/rtc.dart';
import '../services/translate.dart';
import 'plus_screen.dart';
import '../theme.dart';
import '../ui/room_view.dart';
import '../ui/tokens.dart';
import '../widgets/drag_float.dart';
import '../widgets/mic_count.dart';
import '../widgets/common.dart';
import '../widgets/entry_fx.dart';
import '../widgets/gift_fx.dart';
import '../widgets/theme_fx.dart';
import 'create_room.dart';
import 'family_screen.dart' show FamilyTag;
import 'games.dart';
import 'store_screen.dart' show StoreScreen;
import '../widgets/svga_player.dart' show SvgaView;
import 'gift_combo.dart';
import '../widgets/room_music.dart';
import '../widgets/styles.dart';
import '../widgets/room_card.dart';
import 'gift_wall.dart' show GiftWallScreen;
import 'home_screen.dart' show HomeData;
import 'inbox_screen.dart';
import 'carrom.dart' show CarromPanel, carromDock;
import 'party_games.dart';
import 'room_settings.dart';
import 'pk.dart';
import 'profile_screen.dart';
import 'room_people.dart';
import 'social_vip.dart';
import 'wallet_screen.dart';

void openRoom(BuildContext context, int id, {int? grabBag}) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(roomId: id, grabBag: grabBag)));
}

const themeLook = <String, List<Color>>{
  'majlis': [Color(0xFF4A0C1E), Color(0xFF1A0910), Color(0xFF0C0A09)],
  'midnight': [Color(0xFF13234A), Color(0xFF0A0F22), Color(0xFF05070F)],
  'garden': [Color(0xFF1F4A2A), Color(0xFF0D2414), Color(0xFF060F09)],
  'ocean': [Color(0xFF0F4A4F), Color(0xFF082629), Color(0xFF041214)],
  'palace': [Color(0xFF6B4A12), Color(0xFF3A1E3A), Color(0xFF120812)],
  'galaxy': [Color(0xFF3A1E7A), Color(0xFF140A33), Color(0xFF05030F)],
  'sakura': [Color(0xFF7A2E4F), Color(0xFF3A1226), Color(0xFF14060D)],
  'gold': [Color(0xFF8A6A2B), Color(0xFF3A2A12), Color(0xFF120D06)],
  'love': [Color(0xFF8A1A3E), Color(0xFF3A0A1E), Color(0xFF14040A)],
  'aurora': [Color(0xFF0A3A4A), Color(0xFF071C2E), Color(0xFF030A14)],
  'neon': [Color(0xFF2A0A4A), Color(0xFF12052A), Color(0xFF05020F)],
  'diamond': [Color(0xFF2A4A6A), Color(0xFF12223A), Color(0xFF060C16)],
  'castle_night': [Color(0xFF1A0E3A), Color(0xFF3A1446), Color(0xFF0C0618)],
  'sea_palace': [Color(0xFF0A4A5A), Color(0xFF06303A), Color(0xFF031418)],
  'sky_lounge': [Color(0xFF14082E), Color(0xFF3A1236), Color(0xFF0A0510)],
  'moon_lake': [Color(0xFF2A2458), Color(0xFF3A3E7A), Color(0xFF0E1030)],
  'royal_hall': [Color(0xFF3A2410), Color(0xFF5A1A14), Color(0xFF1A0C06)],
  'neon_city': [Color(0xFF14102E), Color(0xFF3A1250), Color(0xFF06081A)],
  'cherry_garden': [Color(0xFF5A2A48), Color(0xFFB0607A), Color(0xFF2A1420)],
  'desert_night': [Color(0xFF0E1A40), Color(0xFF2A3A6A), Color(0xFF3A2A14)],
  'ocean_reef': [Color(0xFF0A3A5A), Color(0xFF0E5A6A), Color(0xFF041A2A)],
  'zodiac': [Color(0xFF14246A), Color(0xFF0A1240), Color(0xFF04061A)],
};

class RoomBackground extends StatelessWidget {
  const RoomBackground({super.key, required this.themeId, this.image});
  final String themeId;
  final String? image;
  @override
  Widget build(BuildContext context) {
    final g = Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: themeLook[themeId] ?? themeLook['majlis']!)),
    );
    final pic = themeId == 'majlis'
        ? Image.asset('assets/ui/room-bg.webp', fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => g)
        : pictureThemes.contains(themeId)
        ? Stack(fit: StackFit.expand, children: [
            Image.asset('assets/themes/$themeId.webp', fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => g),
            // darker at the top so the seats and names stay easy to read
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .45, .75, 1], colors: [Color(0xCC05030F), Color(0x2205030F), Color(0x0005030F), Color(0x8805030F)]))),
          ])
        : g;
    final base = (image == null || image!.isEmpty) ? pic : CachedNetworkImage(imageUrl: image!, memCacheWidth: 900, fit: BoxFit.cover, placeholder: (_, __) => pic, errorWidget: (_, __, ___) => pic);
    if (!animatedThemes.contains(themeId)) return base;
    return ValueListenableBuilder<bool>(
      valueListenable: RoomEffects.theme,
      builder: (_, on, __) => on ? Stack(fit: StackFit.expand, children: [base, ThemeFx(themeId: themeId)]) : base,
    );
  }
}

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.roomId, this.grabBag});
  final int roomId;
  /// arrived from a Lucky Bag event: grab it as soon as we are in
  final int? grabBag;
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  static final _noTalk = ValueNotifier<Set<int>>(<int>{});
  ActiveRoom? _r;
  String? _error;
  final _scroll = ScrollController();
  final _input = TextEditingController();
  StreamSubscription<Map<String, dynamic>>? _joinSub;
  StreamSubscription<Map<String, dynamic>>? _inviteSub;
  StreamSubscription<String>? _noticeSub;
  bool _inviteOpen = false;
  final List<Map<String, dynamic>> _entries = [];
  int _lastLen = 0;
  Map<String, dynamic>? _roles;
  final Map<int, GlobalKey> _seatKeys = {};
  StreamSubscription<Map<String, dynamic>>? _emojiSub;
  /// emoji showing over someone's photo right now: user id -> (emoji, unique key)
  final Map<String, (String, int)> _seatEmoji = {};
  int _emojiN = 0;

  static const _emojiList = ['😂', '😍', '🔥', '👏', '🎉', '❤️', '😮', '😢', '🙏', '💯', '🌹', '👋', '😘', '🥰', '😎', '🤣', '😡', '👑', '💋', '🤗', '😴', '🥳', '💔', '🤝'];

  /// the moving emojis (assets/svga/emoji). Sent as 'a:<name>'.
  static const _moving = ['like', 'cool', 'handsome', 'yeah', 'snicker', 'shy', 'flower', 'celebrate', 'smokes', 'dissatisfied'];

  void _onEmoji(Map<String, dynamic> m) {
    final to = m['to'] as String?;
    if (!mounted || to == null) return;
    final n = ++_emojiN;
    setState(() => _seatEmoji[to] = ('${m['e']}', n));
    Future.delayed(const Duration(milliseconds: 3200), () {
      if (mounted && _seatEmoji[to]?.$2 == n) setState(() => _seatEmoji.remove(to));
    });
  }

  void _emojiAdmins() => _loadRoles();

  /// Screen position of the seat someone is sitting on (for gifts flying to them).
  Offset? _seatCenter(String uid) {
    final s = _seats.where((x) => x['user_id'] == uid).firstOrNull;
    if (s == null) return null;
    final box = _seatKeys[(s['seat'] as num).toInt()]?.currentContext?.findRenderObject() as RenderBox?;
    // the seat may not be laid out yet (room just opened, layout in progress)
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  int get _id => widget.roomId;
  late final PkLive _pk = PkLive(widget.roomId)..start();
  late final GiftCombo _combo = GiftCombo(widget.roomId);
  bool _typing = false;
  /// who I can mention: everyone in the room right now
  List<Map<String, dynamic>> _here = [];
  static const _quickTexts = ['Hi everyone 👋', 'Welcome 🌹', 'কেমন আছেন? 😊', 'আসসালামু আলাইকুম', 'ধন্যবাদ ❤️', 'দারুণ! 👏', 'গান হোক 🎵', 'মাইকে আসেন 🎙️', 'একটু পরে আসছি', 'Good night 🌙'];
  final _inputFocus = FocusNode();
  Map<String, dynamic>? get _room => _r?.room;
  List<Map<String, dynamic>> get _seats => _r?.seats ?? const [];
  List<Map<String, dynamic>> get _msgs => _r?.msgs ?? const [];
  List<Map<String, dynamic>> get _gifts => _r?.gifts ?? const [];
  String? get _themeImage => _r?.themeImage;
  bool get _isAdmin => _r?.isAdmin ?? false;
  bool get _following => _r?.following ?? false;
  RtcSession? get _rtc => _r?.rtc;
  bool get _isOwner => _room?['owner_id'] == myId;
  bool get _canEdit => _r?.isRoomManager ?? false;
  Map<String, dynamic>? get _mySeat => _seats.where((s) => s['user_id'] == myId).firstOrNull;

  @override
  void initState() {
    super.initState();
    ActiveRoom.screenOpen.value = true;
    RoomEffects.load();
    _open();
  }

  Future<void> _open({String? password}) async {
    try {
      final r = await ActiveRoom.enter(_id, password: password);
      _attach(r);
      // once per app session: may the room keep running when the app is in the background?
      if (mounted && await BackgroundAudio.askForSession(context)) {
        await BackgroundAudio.start('${r.room?['name'] ?? 'Voice room'}', micOn: r.mySeat != null && (r.rtc?.micOn.value ?? false));
      }
    } on RoomPasswordNeeded {
      if (!mounted) return;
      final pw = await askText(context, 'Private room', hint: 'Room password', number: true, obscure: true);
      if (pw != null && pw.isNotEmpty) return _open(password: pw);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  void _attach(ActiveRoom r) {
    if (!mounted) return;
    _r = r;
    _pk.attach(r.giftPulse);
    r.addListener(_changed);
    r.closedReason.addListener(_closed);
    _joinSub = r.joins.stream.listen(_showEntry);
    final own = r.ownEntry;
    if (own != null) {
      r.ownEntry = null;
      _showEntry(own);
    }
    _inviteSub = r.invites.stream.listen(_showInvite);
    _emojiSub = r.emojis.stream.listen(_onEmoji);
    r.adminsChanged.addListener(_emojiAdmins);
    _noticeSub = r.notices.stream.listen((m) {
      if (mounted && ActiveRoom.screenOpen.value) toast(context, m);
    });
    unawaited(r.loadMic());
    r.stage.seatPos = _seatCenter;
    _loadRoles();
    setState(() {});
    if (widget.grabBag != null) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) grabBagById(context, widget.grabBag!);
      });
    }
    _toBottom();
    if (r.voiceError != null) toast(context, 'Voice is unavailable: ${r.voiceError}', bad: true);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_msgs.length != _lastLen) {
      _lastLen = _msgs.length;
      _toBottom();
    }
  }

  void _closed() {
    final why = _r?.closedReason.value;
    if (why == null || !mounted) return;
    toast(context, why);
    Navigator.of(context).maybePop();
  }

  // entrances play one after another
  final _shownEntries = <Object>{};
  void _showEntry(Map<String, dynamic> row) {
    final uid = row['user_id'] as String?;
    // Effects off hides other people's entrances; your own entrance always plays
    if (!mounted || _entries.length > 8 || (!RoomEffects.mounts.value && uid != myId)) return;
    final key = row['id'] ?? row.hashCode;
    if (!_shownEntries.add(key)) return; // already played (live feed and history can both bring my own join)
    // fresh profile: the cached one may be from before they bought or switched their entrance
    (uid == null ? Future<void>.value() : Profiles.fetch(uid, fresh: true).then((_) {}, onError: (_) {})).then((_) {
      if (mounted) setState(() => _entries.add(row));
    });
  }

  Future<void> _loadRoles() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('room_roles', {'p_room': _id}) as Map);
      if (mounted) setState(() => _roles = r);
    } catch (_) {}
  }

  bool _isRoomAdmin(String uid) => ((_roles?['admins'] as List?) ?? const []).any((a) => (a as Map)['id'] == uid);

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.minScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  /// Minimise: keep talking and listening while you use the rest of the app.
  void _minimise() => Navigator.of(context).maybePop();

  /// Room helper tools (behind the 3-dot): Music, Theme, Clean Chat (host and room admins), Effect, My Items.
  List<RoomTool> _tools() => [
        RoomTool('Music', Icons.library_music, const Color(0xFFE0485A), () => showRoomMusic(context, _rtc)),
        if (_canEdit) RoomTool('Theme', Icons.wallpaper, const Color(0xFF3F8CFF), _themeSheet),
        if (_canEdit)
          RoomTool('Clean Chat', Icons.cleaning_services, const Color(0xFF2A9D7F), () async {
            final yes = await confirm(context, 'Clear room messages?', 'Everyone in the room will see an empty chat.', yes: 'Clear');
            if (!yes || !mounted) return;
            await attempt(context, () => App.i.rpc('room_clear_chat', {'p_room': _id}), ok: 'Room messages cleared');
          }),
        if (App.i.feature('voice_changer')) RoomTool('Voice', Icons.record_voice_over, const Color(0xFFE0489A), _voiceSheet),
        RoomTool('Effect', Icons.auto_awesome, const Color(0xFF7A4AD0), _effectsSheet, off: !RoomEffects.allOn),
        RoomTool('My Items', Icons.checkroom, const Color(0xFFB07CFF), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreScreen()))),
      ];

  /// Adda Plus voice changer: the others hear the new voice.
  void _voiceSheet() {
    if (!App.i.isPlus) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusScreen()));
      return;
    }
    if (_rtc?.isLiveKit ?? false) {
      toast(context, 'Voice changer is not available on the current voice server');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF150F1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (var i = 0; i < RtcSession.voices.length; i++)
                ChoiceChip(
                  label: Text(RtcSession.voices[i].$1),
                  selected: RtcSession.voice == i,
                  onSelected: (_) async {
                    await _rtc?.setVoice(i);
                    set(() {});
                  },
                ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Gift / vehicle / theme effects, each on or off on this phone.
  void _effectsSheet() {
    Widget row(String title, String sub, IconData icon, ValueNotifier<bool> v) => ValueListenableBuilder<bool>(
          valueListenable: v,
          builder: (_, on, __) => SwitchListTile(
            value: on,
            activeColor: C.gold,
            secondary: Icon(icon, color: C.gold),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(sub, style: const TextStyle(color: C.mute, fontSize: 12)),
            onChanged: (x) async {
              await RoomEffects.set(v, x);
              if (mounted) setState(() {});
            },
          ),
        );
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 2), child: Text('Room effects', style: serif(20))),
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text('Only on this phone. Turn things off if the room feels slow.', style: TextStyle(color: C.mute, fontSize: 12))),
          row('Gift effects', 'Gift animations and sounds', Icons.card_giftcard, RoomEffects.gifts),
          row('Mount effects', 'Other people\'s vehicle entrances (yours always plays)', Icons.directions_car, RoomEffects.mounts),
          row('Theme effects', 'Moving room backgrounds', Icons.wallpaper, RoomEffects.theme),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _leave() async {
    await RoomMusic.i.reset();
    await _r?.leave();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    ActiveRoom.screenOpen.value = false;
    if (carromDock.value?.roomId == _id) carromDock.value = null;
    _r?.removeListener(_changed);
    _r?.closedReason.removeListener(_closed);
    _joinSub?.cancel();
    _inviteSub?.cancel();
    _noticeSub?.cancel();
    _emojiSub?.cancel();
    _r?.adminsChanged.removeListener(_emojiAdmins);
    _scroll.dispose();
    _input.dispose();
    _inputFocus.dispose();
    _pk.dispose();
    _combo.dispose();
    super.dispose();
  }

  // ---------- actions ----------
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    await attempt(context, () => db.from('room_messages').insert({'room_id': _id, 'user_id': myId, 'body': text}));
  }

  Future<void> _takeSeat(int seat) async {
    final p = await Permission.microphone.request();
    if (!p.isGranted) {
      if (mounted) toast(context, 'Allow microphone access to speak', bad: true);
      return;
    }
    if (!mounted) return;
    try {
      await _r!.mySeatChange(() => App.i.rpc('take_seat', {'p_room': _id, 'p_seat': seat}));
      await _rtc?.refresh();
      await _rtc?.setMic(true);
    } catch (e) {
      if (!mounted) return;
      if (errText(e).contains('mic requests')) {
        await _r?.refreshRoom();
        _applySheet();
      } else {
        toast(context, errText(e), bad: true);
      }
    }
  }

  Future<void> _leaveSeat() async {
    await attempt(context, () async {
      await _r!.mySeatChange(() => App.i.rpc('leave_seat', {'p_room': _id}), leaving: true);
      await _rtc?.refresh();
    });
  }

  // ---------- mic queue (apply / approve / invite) ----------
  bool get _applyMode => _r?.micMode == 'apply';
  bool get _applied => _r?.myApply != null;

  Future<void> _apply() async {
    if (await attempt(context, () => App.i.rpc('mic_apply', {'p_room': _id}), ok: 'Mic request sent. The host will let you in.')) {
      await _r?.loadMic();
    }
  }

  Future<void> _cancelApply() async {
    if (await attempt(context, () => App.i.rpc('mic_cancel', {'p_room': _id}), ok: 'Request cancelled')) {
      _r?.myApply = null;
      if (mounted) setState(() {});
    }
  }

  void _applySheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.front_hand, color: C.gold, size: 40),
            const SizedBox(height: 8),
            Text(_applied ? 'Waiting for the host' : 'Apply for the mic', style: serif(20)),
            const SizedBox(height: 6),
            Text(
              _applied ? 'Your request is in the queue. You go on the mic automatically when the host or a room admin accepts.' : 'This room uses mic requests. Send a request and the host or a room admin will put you on a seat.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: C.mute),
            ),
            const SizedBox(height: 16),
            _applied
                ? OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _cancelApply();
                    },
                    icon: const Icon(Icons.close, color: C.ruby),
                    label: const Text('Cancel my request', style: TextStyle(color: C.text)),
                  )
                : GoldButton(label: 'Apply for mic', icon: Icons.front_hand, onTap: () {
                    Navigator.pop(ctx);
                    _apply();
                  }),
          ]),
        ),
      ),
    );
  }

  Future<void> _setMicMode(String mode) async {
    if (await attempt(context, () => App.i.rpc('set_mic_mode', {'p_room': _id, 'p_mode': mode}),
        ok: mode == 'apply' ? 'Listeners now apply for the mic' : 'Anyone can take a free seat')) {
      await _r?.refreshRoom();
      if (mounted) setState(() {});
    }
  }

  Future<void> _invite(String uid, {int? seat}) async {
    final name = Profiles.get(uid)?['username'] ?? 'They';
    await attempt(context, () => App.i.rpc('mic_invite', {'p_room': _id, 'p_user': uid, 'p_seat': seat}), ok: 'Invitation sent to $name');
  }

  void _pickToInvite({int? seat}) {
    showRoomPeople(context, roomId: _id, onTapUser: (uid) {
      if (uid == myId) return;
      if (_seats.any((s) => s['user_id'] == uid)) {
        toast(context, 'They are already on the mic');
        return;
      }
      _invite(uid, seat: seat);
    });
  }

  Future<void> _showInvite(Map<String, dynamic> inv) async {
    if (!mounted || _inviteOpen || _mySeat != null) return;
    _inviteOpen = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.mic, color: C.gold, size: 40),
        title: Text('Join the mic?', style: serif(20), textAlign: TextAlign.center),
        content: Text('${inv['by'] ?? 'The host'} invited you to speak${inv['seat'] != null ? ' on mic No.${inv['seat']}' : ''}.', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now', style: TextStyle(color: C.mute))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: Colors.black), onPressed: () => Navigator.pop(ctx, true), child: const Text('Join mic')),
        ],
      ),
    );
    _inviteOpen = false;
    if (!mounted || ok == null) return;
    if (ok) {
      final p = await Permission.microphone.request();
      if (!p.isGranted) {
        if (mounted) toast(context, 'Allow microphone access to speak', bad: true);
        return;
      }
    }
    if (!mounted) return;
    await attempt(context, () async {
      await _r!.mySeatChange(() => App.i.rpc('mic_invite_answer', {'p_req': inv['id'], 'p_accept': ok}));
      if (ok) {
        await _rtc?.refresh();
        await _rtc?.setMic(true);
      }
    });
  }

  void _queueSheet() {
    _r?.loadMic();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .55,
        maxChildSize: .9,
        builder: (_, scroll) => ListenableBuilder(
          listenable: _r!,
          builder: (_, __) {
            final q = _r?.micQueue ?? const [];
            final free = _seats.where((s) => (s['seat'] as num) > 0 && s['seat'] != 99 && s['user_id'] == null && s['locked'] != true).length;
            return Column(children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Row(children: [
                  Expanded(child: Text('Mic requests (${q.length})', style: serif(20))),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _pickToInvite();
                    },
                    icon: const Icon(Icons.person_add_alt_1, color: C.gold, size: 18),
                    label: const Text('Invite', style: TextStyle(color: C.gold)),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Text('$free free seat${free == 1 ? '' : 's'}', style: const TextStyle(color: C.mute, fontSize: 12)),
                  const Spacer(),
                  const Text('Apply mode', style: TextStyle(color: C.mute, fontSize: 12)),
                  Switch(value: _applyMode, activeColor: C.gold, onChanged: (v) => _setMicMode(v ? 'apply' : 'free')),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: q.isEmpty
                    ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No one is waiting. Listeners who tap "Apply for mic" show up here.', textAlign: TextAlign.center, style: TextStyle(color: C.mute))))
                    : ListView.builder(
                        controller: scroll,
                        itemCount: q.length,
                        itemBuilder: (_, i) {
                          final r = q[i];
                          return ListTile(
                            leading: Avatar(profile: r, size: 40),
                            title: Row(children: [
                              if (isStaff(Map<String, dynamic>.from(r))) Padding(padding: const EdgeInsets.only(right: 5), child: StaffBadge(Map<String, dynamic>.from(r))),
                              Flexible(child: Text('${r['username']}', overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 6),
                              LevelBadge(levelOf(r)),
                            ]),
                            subtitle: Text('No.${i + 1} in line · ID ${r['public_id']}', style: const TextStyle(color: C.mute, fontSize: 12)),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(
                                tooltip: 'Decline',
                                icon: const Icon(Icons.close, color: C.ruby),
                                onPressed: () async {
                                  await attempt(context, () => App.i.rpc('mic_answer', {'p_req': r['id'], 'p_accept': false}));
                                  await _r?.loadMic();
                                },
                              ),
                              IconButton(
                                tooltip: 'Accept',
                                icon: const Icon(Icons.check_circle, color: C.emerald),
                                onPressed: () async {
                                  await attempt(context, () => App.i.rpc('mic_answer', {'p_req': r['id'], 'p_accept': true}), ok: '${r['username']} is on the mic');
                                  await _r?.loadMic();
                                },
                              ),
                            ]),
                          );
                        },
                      ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _seatAction(int seat, String action) =>
      attempt(context, () => App.i.rpc('host_seat_action', {'p_room': _id, 'p_seat': seat, 'p_action': action}));

  void _tapSeat(Map<String, dynamic> s) {
    final uid = s['user_id'] as String?;
    final seat = (s['seat'] as num).toInt();
    if (uid == null) {
      if (s['locked'] == true) {
        if (_isAdmin) _seatAction(seat, 'unlock');
        return;
      }
      if (_isAdmin) {
        _sheet([
          // the owner (and room admins) can sit anywhere; the host chair simply stays empty meanwhile
          ('Take this seat', Icons.event_seat, () => _takeSeat(seat)),
          ('Invite someone to No.$seat', Icons.person_add_alt_1, () => _pickToInvite(seat: seat)),
          ('Lock seat', Icons.lock, () => _seatAction(seat, 'lock')),
        ]);
      } else if (_applyMode && _mySeat == null) {
        _applySheet();
      } else {
        _takeSeat(seat);
      }
      return;
    }
    if (uid == myId) {
      final muted = !(_rtc?.micOn.value ?? true);
      final forced = s['muted'] == true;
      _sheet([
        if (forced) ('Muted by a room admin', Icons.mic_off, () => toast(context, 'A room admin muted you. Ask them to unmute you.'))
        else (muted ? 'Turn mic on' : 'Mute my mic', muted ? Icons.mic : Icons.mic_off, () => _rtc?.setMic(muted)),
        if (seat != 0 || _isOwner) ('Leave seat', Icons.logout, _leaveSeat),
      ]);
      return;
    }
    _userSheet(uid, seat);
  }

  void _sheet(List<(String, IconData, VoidCallback)> items) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .75),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(top: 6), children: [
          for (final it in items)
            ListTile(
              leading: Icon(it.$2, color: C.gold),
              title: Text(it.$1),
              onTap: () {
                Navigator.pop(ctx);
                it.$3();
              },
            ),
        ]),
        ),
      ),
    );
  }

  void _userSheet(String uid, int? seat) {
    final p = Profiles.get(uid);
    final sn = seat ?? -1;
    final seatRow = seat == null ? null : _seats.where((s) => s['seat'] == seat).firstOrNull;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .85),
          child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            styledAvatar(p, 72, Avatar(profile: p, size: 72, ring: C.gold)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (isStaff(p)) Padding(padding: const EdgeInsets.only(right: 6), child: StaffBadge(p, height: 20)),
              Flexible(child: Text('${p?['username'] ?? ''}', overflow: TextOverflow.ellipsis, style: serif(20))),
              if (uid == _room?['owner_id']) const Padding(padding: EdgeInsets.only(left: 6), child: RoleBadge('owner', height: 30))
              else if (_isRoomAdmin(uid)) const Padding(padding: EdgeInsets.only(left: 6), child: RoleBadge('admin', height: 30)),
              if (p?['role'] == 'host') const Padding(padding: EdgeInsets.only(left: 6), child: RoleBadge('host', height: 30)),
              const SizedBox(width: 6),
              LevelBadge(levelOf(p)),
            ]),
            if (isPremium(p) || honorBadges(p).isNotEmpty || p?['family_tag'] != null || p?['role'] == 'agent')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.center, children: [
                  if (isPremium(p)) VipBadge(p),
                  if (p?['family_tag'] != null) FamilyTag('${p!['family_tag']}'),
                  if (p?['role'] == 'agent') const SizedBox(width: 76, height: 27, child: SvgaView(source: 'assets/svga/agent_plate.svga', loops: 0, sound: false, fit: BoxFit.contain)),
                  ...honorBadges(p, max: 5),
                ]),
              ),
            IdLabel(p),
            const SizedBox(height: 4),
            PresenceText(uid),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(userId: uid)));
                },
                icon: const Icon(Icons.person, color: C.gold),
                label: const Text('Profile', style: TextStyle(color: C.text)),
              )),
              const SizedBox(width: 10),
              Expanded(child: GoldButton(label: 'Send gift', icon: Icons.card_giftcard, onTap: () {
                Navigator.pop(ctx);
                _openGifts(preselect: uid);
              })),
            ]),
            const SizedBox(height: 10),
            Center(
              child: _tool(Icons.redeem, 'Gifts received', () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => GiftWallScreen(userId: uid)));
              }),
            ),
            if (uid != myId) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                _tool(Icons.alternate_email, 'Mention', () {
                  Navigator.pop(ctx);
                  final at = '@${p?['username'] ?? ''} ';
                  _input.text = _input.text.contains(at) ? _input.text : '$at${_input.text}';
                  _input.selection = TextSelection.collapsed(offset: _input.text.length);
                  _startTyping(); // opens the typing bar (it focuses itself)
                  _inputFocus.requestFocus();
                }),
                if (seat != null && _rtc != null && p?['public_id'] != null)
                  Builder(builder: (_) {
                    final pid = (p!['public_id'] as num).toInt();
                    final muted = _rtc!.mutedForMe.value.contains(pid);
                    return _tool(muted ? Icons.volume_up : Icons.volume_off, muted ? 'Unmute for me' : 'Mute for me', () {
                      Navigator.pop(ctx);
                      _rtc?.muteForMe(pid, !muted);
                      toast(context, muted ? 'You can hear ${p['username']} again' : 'Muted ${p['username']} just for you');
                    });
                  }),
                if (activeDecor(p, 'frame') != null)
                  _tool(Icons.filter_frames, 'Get same frame', () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(focus: activeDecor(p, 'frame'))));
                  }),
                if (activeEntrance(p) != null)
                  _tool(Icons.directions_car, 'Get same entrance', () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(focus: activeEntrance(p))));
                  }),
              ]),
            ],
            if (seat != null && uid != myId) ...[
              const SizedBox(height: 12),
              const Align(alignment: Alignment.centerLeft, child: Text('Send an emoji to their photo', style: TextStyle(color: C.mute, fontSize: 12, fontWeight: FontWeight.w700))),
              const SizedBox(height: 4),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final e in _emojiList)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        Navigator.pop(ctx);
                        _r?.sendEmoji(uid, e);
                      },
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Center(child: Text(e, style: const TextStyle(fontSize: 28)))),
                    ),
                ]),
              ),
            ],
            if (_isAdmin && uid != _room?['owner_id']) ...[
              const SizedBox(height: 12),
              const Align(alignment: Alignment.centerLeft, child: Text('Room admin tools', style: TextStyle(color: C.mute, fontSize: 12, fontWeight: FontWeight.w700))),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (seat == null)
                  _tool(Icons.mic_external_on, 'Invite to mic', () { Navigator.pop(ctx); _invite(uid); }),
                if (seat != null && seat != 0 && seatRow?['muted'] != true)
                  _tool(Icons.mic_off, 'Mute', () { Navigator.pop(ctx); _seatAction(sn, 'mute'); }),
                if (seat != null && seat != 0 && seatRow?['muted'] == true)
                  _tool(Icons.mic, 'Unmute', () { Navigator.pop(ctx); _seatAction(sn, 'unmute'); }),
                if (seat != null && seat != 0)
                  _tool(Icons.event_seat, 'Take off mic', () { Navigator.pop(ctx); _seatAction(sn, 'remove'); }),
                if (_isOwner && !_isRoomAdmin(uid))
                  _tool(Icons.shield, 'Make room admin', () async {
                    Navigator.pop(ctx);
                    if (await attempt(context, () => App.i.rpc('set_room_admin', {'p_room': _id, 'p_user': uid, 'p_admin': true}), ok: '${p?['username'] ?? 'They'} is now a room admin')) _loadRoles();
                  }),
                if (_isOwner && _isRoomAdmin(uid))
                  _tool(Icons.remove_moderator, 'Remove admin', () async {
                    Navigator.pop(ctx);
                    if (await attempt(context, () => App.i.rpc('set_room_admin', {'p_room': _id, 'p_user': uid, 'p_admin': false}), ok: 'No longer a room admin')) _loadRoles();
                  }),
                _tool(Icons.block, 'Block from room', () async {
                  Navigator.pop(ctx);
                  if (await confirm(context, 'Block ${p?['username']}?', 'They are removed and cannot come back until unblocked.', yes: 'Block', danger: true)) {
                    if (mounted && await attempt(context, () => App.i.rpc('kick_from_room', {'p_room': _id, 'p_user': uid}), ok: 'Blocked from the room')) _loadRoles();
                  }
                }, danger: true),
              ]),
            ],
          ]),
        ),
        ),
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback onTap, {bool danger = false}) => Material(
        color: danger ? C.ruby.withValues(alpha: .15) : Colors.white10,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: danger ? C.ruby : C.gold),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: danger ? C.ruby : C.text, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
        ),
      );

  /// Room admins and blocked people, for the owner and room admins.
  Future<void> _adminsPanel() async {
    await _loadRoles();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final admins = ((_roles?['admins'] as List?) ?? const []).cast<Map>();
          final blocked = ((_roles?['blocked'] as List?) ?? const []).cast<Map>();
          Widget person(Map p, Widget action) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(profile: Map<String, dynamic>.from(p), size: 38),
                title: Text('${p['username'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('ID ${p['public_id'] ?? ''}', style: const TextStyle(color: C.mute, fontSize: 12)),
                trailing: action,
              );
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .75),
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
                Text('Room admins (${admins.length}/${_roles?['max'] ?? 10})', style: serif(20)),
                Text('The host can pick up to ${_roles?['max'] ?? 10} room admins. They manage the room with the host: rename it, change its picture, mute people, take them off the mic, lock seats and block people. Only the host can add or remove admins.',
                    style: TextStyle(color: C.mute, fontSize: 12)),
                const SizedBox(height: 6),
                if (_isOwner)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _tool(Icons.person_add_alt_1, 'Add room admin', () async {
                      await _pickAdmin();
                      await _loadRoles();
                      if (ctx.mounted) set(() {});
                    }),
                  ),
                if (admins.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('No room admins yet. Use Add room admin, or tap someone in the room.', style: TextStyle(color: C.mute))),
                for (final a in admins)
                  person(a, _isOwner
                      ? TextButton(
                          onPressed: () async {
                            if (await attempt(context, () => App.i.rpc('set_room_admin', {'p_room': _id, 'p_user': a['id'], 'p_admin': false}), ok: 'Removed as admin')) {
                              await _loadRoles();
                              set(() {});
                            }
                          },
                          child: const Text('Remove', style: TextStyle(color: C.ruby)),
                        )
                      : const Icon(Icons.shield, color: C.gold)),
                const SizedBox(height: 14),
                Text('Blocked', style: serif(20)),
                if (blocked.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Nobody is blocked.', style: TextStyle(color: C.mute))),
                for (final b in blocked)
                  person(b, TextButton(
                    onPressed: () async {
                      if (await attempt(context, () => App.i.rpc('room_unblock', {'p_room': _id, 'p_user': b['id']}), ok: 'Unblocked')) {
                        await _loadRoles();
                        set(() {});
                      }
                    },
                    child: const Text('Unblock', style: TextStyle(color: C.gold)),
                  )),
              ]),
            ),
          );
        },
      ),
    );
  }

  /// Host: choose a new room admin from the people in the room.
  Future<void> _pickAdmin() async {
    await _loadHere();
    if (!mounted) return;
    final list = _here.where((p) => p['id'] != myId && p['id'] != _room?['owner_id'] && !_isRoomAdmin(p['id'] as String)).toList();
    if (list.isEmpty) return toast(context, 'Nobody else is in the room to add');
    final uid = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
            for (final p in list)
              ListTile(
                leading: Avatar(profile: p, size: 38),
                title: Text('${p['username']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('ID ${p['public_id']}', style: const TextStyle(color: C.mute, fontSize: 12)),
                trailing: const Icon(Icons.add_moderator, color: C.gold),
                onTap: () => Navigator.pop(ctx, p['id'] as String),
              ),
          ]),
        ),
      ),
    );
    if (uid == null || !mounted) return;
    await attempt(context, () => App.i.rpc('set_room_admin', {'p_room': _id, 'p_user': uid, 'p_admin': true}), ok: 'Room admin added');
  }

  Future<void> _openGifts({String? preselect}) async {
    // everyone who can receive: people on mic first, then the host, then everyone else listening in the room
    final people = <String>[];
    void add(String? id) {
      if (id != null && id != myId && !people.contains(id)) people.add(id);
    }

    add(preselect);
    for (final s in _seats) {
      add(s['user_id'] as String?);
    }
    add(_room?['owner_id'] as String?);
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('room_people', {'p_room': _id}) as Map);
      for (final e in (r['active'] as List? ?? const [])) {
        add((e as Map)['id'] as String?);
      }
    } catch (_) {}
    await Profiles.load(people);
    if (!mounted) return;
    if (people.isEmpty) {
      toast(context, 'Nobody else is in the room yet');
      return;
    }
    if (_gifts.isEmpty) await _r?.reloadGifts();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GiftSheet(roomId: _id, gifts: _gifts, people: people, preselect: preselect ?? people.first, onSent: (g, to, qty) {
        _combo.begin(g, to, qty);
        Future.delayed(const Duration(seconds: 1), _pk.refresh);
      }),
    );
  }

  /// Owner and room admins: change the room picture, name, notice and group names without leaving the room.
  /// Host only: pick one of the room themes and it changes for everyone in the room at once.
  Future<void> _themeSheet() async {
    if (HomeData.themes.isEmpty) await HomeData.load();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.card,
      builder: (sheet) => StatefulBuilder(builder: (sheet, set) {
        final themes = HomeData.themes;
        final cur = '${_room?['theme'] ?? 'majlis'}';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Room theme', style: serif(20)),
              const SizedBox(height: 4),
              const Text('Everyone in the room sees the new theme right away.', style: TextStyle(color: C.mute, fontSize: 12)),
              const SizedBox(height: 12),
              SizedBox(
                height: 118,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  // a photo from the gallery (host and room admins)
                  if (_canEdit)
                    GestureDetector(
                      onTap: () async {
                        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, imageQuality: 85);
                        if (x == null || !mounted) return;
                        final ok = await attempt(context, () async {
                          final ext = x.name.split('.').last.toLowerCase();
                          final url = await App.i.upload('room-covers', await x.readAsBytes(), ext == 'png' || ext == 'webp' ? ext : 'jpg');
                          await App.i.rpc('room_set_bg', {'p_room': _id, 'p_url': url});
                          _r?.room?['bg_url'] = url;
                        }, ok: 'Your photo is the background now');
                        if (ok) {
                          if (mounted) setState(() {});
                          set(() {});
                          unawaited(_r?.refreshRoom());
                        }
                      },
                      onLongPress: _room?['bg_url'] == null
                          ? null
                          : () async {
                              final ok = await attempt(context, () async {
                                await App.i.rpc('room_set_bg', {'p_room': _id, 'p_url': null});
                                _r?.room?['bg_url'] = null;
                              }, ok: 'Photo removed, theme is back');
                              if (ok) {
                                if (mounted) setState(() {});
                                set(() {});
                              }
                            },
                      child: Container(
                        width: 96,
                        margin: const EdgeInsets.only(right: 10),
                        child: Column(children: [
                          Container(
                            height: 84,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _room?['bg_url'] != null ? C.gold : C.line, width: 2),
                              gradient: const LinearGradient(colors: [Color(0xFF3A2A6A), Color(0xFF1A1030)]),
                            ),
                            child: _room?['bg_url'] != null
                                ? ClipRRect(borderRadius: BorderRadius.circular(10), child: CachedNetworkImage(imageUrl: '${_room!['bg_url']}', fit: BoxFit.cover, memCacheWidth: 200))
                                : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_photo_alternate, color: C.gold, size: 28), SizedBox(height: 2), Text('Gallery', style: TextStyle(fontSize: 10, color: C.gold))]),
                          ),
                          const SizedBox(height: 4),
                          Text(_room?['bg_url'] != null ? 'My photo · hold to remove' : 'My photo', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.gold)),
                        ]),
                      ),
                    ),
                  for (final t in themes)
                    GestureDetector(
                      onTap: () async {
                        final id = t['id'] as String;
                        if (id == cur && _room?['bg_url'] == null) return;
                        if (t['owned'] != true) {
                          final yes = await confirm(sheet, 'Buy ${t['name']}?', 'This theme costs ${grouped(t['price'] as num)} coins. You keep it forever for all your rooms.', yes: 'Buy');
                          if (!yes || !mounted) return;
                          final bought = await attempt(context, () async {
                            await App.i.rpc('buy_theme', {'p_theme': id});
                            await HomeData.load();
                            await App.i.refreshWallet();
                          });
                          if (!bought) return;
                        }
                        if (!mounted) return;
                        final ok = await attempt(context, () async {
                          final res = Map<String, dynamic>.from(await App.i.rpc('room_set_theme', {'p_room': _id, 'p_theme': id}) as Map);
                          _r?.room?['bg_url'] = null;
                          _r?.room?['theme'] = res['theme'];
                          _r?.themeImage = res['image_url'] as String?;
                        }, ok: 'Theme changed for everyone');
                        if (ok) {
                          if (mounted) setState(() {});
                          set(() {});
                          unawaited(_r?.refreshRoom());
                        }
                      },
                      child: Container(
                        width: 96,
                        margin: const EdgeInsets.only(right: 10),
                        child: Column(children: [
                          Container(
                            height: 84,
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: cur == t['id'] ? C.gold : C.line, width: 2)),
                            child: Stack(fit: StackFit.expand, children: [
                              ClipRRect(borderRadius: BorderRadius.circular(10), child: RoomBackground(themeId: t['id'] as String, image: t['image_url'] as String?)),
                              if (t['owned'] != true) const Center(child: Icon(Icons.lock, size: 20, color: C.gold)),
                              if (cur == t['id']) const Positioned(right: 4, top: 4, child: Icon(Icons.check_circle, size: 18, color: C.gold)),
                            ]),
                          ),
                          const SizedBox(height: 4),
                          Text(t['owned'] == true ? '${t['name']}' : compact(t['price'] as num), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: t['owned'] == true ? C.text : C.gold)),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> _deleteRoom() async {
    final name = '${_room?['name'] ?? ''}';
    if (!await confirm(context, 'Delete "$name"?', 'The room is removed for good: everyone is sent out, it disappears from the homepage and cannot be reopened. You can create a new room afterwards.', yes: 'Delete', danger: true)) return;
    if (!mounted) return;
    final ok = await attempt(context, () => App.i.rpc('delete_room', {'p_room': _id}), ok: 'Room deleted');
    if (ok) await _leave();
  }

  Future<void> _quickEdit() async {
    final r = _room ?? const {};
    final name = TextEditingController(text: '${r['name'] ?? ''}');
    final notice = TextEditingController(text: '${r['announcement'] ?? ''}');
    final welcome = TextEditingController(text: '${r['welcome'] ?? ''}');
    final ga = TextEditingController(text: '${r['group_a'] ?? 'Red'}');
    final gb = TextEditingController(text: '${r['group_b'] ?? 'Blue'}');
    String? newCover;
    var uploading = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 12),
              const Text('Edit room', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(width: 84, height: 84, child: CoverArt(imageUrl: newCover ?? r['cover_url'] as String?, template: '${r['cover_template']}', radius: 14, iconSize: 30)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: uploading
                        ? null
                        : () async {
                            final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 85);
                            if (x == null) return;
                            set(() => uploading = true);
                            await attempt(context, () async {
                              final ext = x.name.split('.').last.toLowerCase();
                              newCover = await App.i.upload('room-covers', await x.readAsBytes(), ext == 'png' || ext == 'webp' ? ext : 'jpg');
                            });
                            set(() => uploading = false);
                          },
                    icon: const Icon(Icons.photo_camera),
                    label: Text(uploading ? 'Uploading…' : 'Change picture'),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              TextField(controller: name, maxLength: 30, decoration: const InputDecoration(labelText: 'Room name')),
              TextField(controller: notice, maxLength: 300, maxLines: 2, decoration: const InputDecoration(labelText: 'Room notice')),
              TextField(controller: welcome, maxLength: 150, decoration: const InputDecoration(labelText: 'Welcome message', hintText: 'Hello, nice to meet you! Enjoy your time here 🎉')),
              const SizedBox(height: 6),
              const Text('Group names (used when the room is split in 2 groups)', style: TextStyle(color: C.mute, fontSize: 12)),
              Row(children: [
                Expanded(child: TextField(controller: ga, maxLength: 12, decoration: const InputDecoration(labelText: 'Group 1'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: gb, maxLength: 12, decoration: const InputDecoration(labelText: 'Group 2'))),
              ]),
              const SizedBox(height: 10),
              GoldButton(
                label: 'Save',
                icon: Icons.check,
                onTap: uploading
                    ? null
                    : () async {
                        final n = name.text.trim();
                        final nothing = newCover == null && n == '${r['name']}' && notice.text.trim() == '${r['announcement'] ?? ''}' &&
                            ga.text.trim() == '${r['group_a'] ?? ''}' && gb.text.trim() == '${r['group_b'] ?? ''}';
                        final welcomeChanged = welcome.text.trim() != '${r['welcome'] ?? ''}';
                        if (nothing && !welcomeChanged) return Navigator.pop(ctx, false);
                        if (welcomeChanged && !await attempt(ctx, () => App.i.rpc('room_set_welcome', {'p_room': _id, 'p_text': welcome.text.trim()}))) return;
                        if (nothing) {
                          if (ctx.mounted) Navigator.pop(ctx, true);
                          return;
                        }
                        final ok = await attempt(ctx, () => App.i.rpc('room_edit', {
                              'p_room': _id,
                              'p_name': n == '${r['name']}' ? null : n,
                              'p_cover_url': newCover,
                              'p_announcement': notice.text.trim() == '${r['announcement'] ?? ''}' ? null : notice.text.trim(),
                              'p_group_a': ga.text.trim() == '${r['group_a'] ?? ''}' ? null : ga.text.trim(),
                              'p_group_b': gb.text.trim() == '${r['group_b'] ?? ''}' ? null : gb.text.trim(),
                            }));
                        if (ok && ctx.mounted) Navigator.pop(ctx, true);
                      },
              ),
            ]),
          ),
        ),
      ),
    );
    if (saved == true) {
      await _r?.refreshRoom();
      if (mounted) {
        setState(() {});
        toast(context, 'Room updated');
      }
    }
  }

  /// The prototype's Room settings page for the host and room admins; everyone else gets the short menu.
  /// The 3-dot at the top: the helper tools, then room settings (host and admins) or more options.
  void _more() => unawaited(showRoomTools(context, [
        ..._tools(),
        if (_isOwner || _isAdmin) RoomTool('Settings', Icons.settings, const Color(0xFF5A6A8A), _roomSettings),
        RoomTool('More', Icons.more_horiz, const Color(0xFF6A5A4A), _menu),
      ]));

  void _roomSettings() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => RoomSettingsScreen(a: RoomSettingsActions(
      room: () => _room,
      isOwner: _isOwner,
      isAdmin: _isAdmin,
      freeMic: () => !_applyMode,
      onAdmins: _adminsPanel,
      onNotice: _quickEdit,
      onPk: () => startPartyGame(context, roomId: _id, kind: 'pk', room: _r),
      onStats: () async => showRoomTop(context, _id),
      onInvite: () async {
        await SharePlus.instance.share(ShareParams(text: 'Join me in ${_room?['name'] ?? 'my room'} on Adda · Room ID $_id'));
      },
      onPassword: _password,
      onTheme: (t) => _applyTheme(context, t),
      onGallery: _themeSheet,
      onSeats: (n) async {
        if ((n == 16 || n == 20) && !App.i.isPlus) {
          toast(context, '17 and 21 seats are for Adda Plus', bad: true);
          return false;
        }
        if (n == 20 && !App.i.feature('big_room')) {
          toast(context, '21 seats are coming soon', bad: true);
          return false;
        }
        final ok = await attempt(context, () => App.i.rpc('room_set_mics', {'p_room': _id, 'p_mics': n}), ok: 'Stage now has ${n + 1} seats');
        if (ok) {
          await _r?.refreshRoom();
          if (mounted) setState(() {});
        }
        return ok;
      },
      onFreeMic: (free) => _setMicMode(free ? 'free' : 'apply'),
      onMuteAll: (m) => attempt(context, () => App.i.rpc('room_mute_all', {'p_room': _id, 'p_muted': m}), ok: m ? 'Everyone is muted' : 'Everyone can talk again'),
      onClose: () async {
        if (!await confirm(context, 'Close the room?', 'Everyone will be sent out.', yes: 'Close', danger: true)) return;
        if (!mounted) return;
        final ok = await attempt(context, () => App.i.rpc('close_room', {'p_room': _id}));
        if (ok && mounted) {
          Navigator.pop(context);
          await _leave();
        }
      },
      onMore: () async => _menu(),
    ))));
  }

  /// Turn the room password on (4 to 8 digits) or off.
  Future<void> _password() async {
    if (_room?['locked'] == true) {
      if (!await confirm(context, 'Remove the password?', 'Anyone will be able to join again.', yes: 'Remove')) return;
      if (!mounted) return;
      if (await attempt(context, () => App.i.rpc('set_room_password', {'p_room': _id, 'p_password': null}), ok: 'Password removed')) await _r?.refreshRoom();
      return;
    }
    final pw = await askText(context, 'Room password', hint: '4 to 8 digits', number: true);
    if (pw == null || pw.isEmpty || !mounted) return;
    if (await attempt(context, () => App.i.rpc('set_room_password', {'p_room': _id, 'p_password': pw}), ok: 'Only people with the password can join now')) await _r?.refreshRoom();
  }

  /// Buy (if needed) and put on a room theme for everyone. Returns true when it changed.
  Future<bool> _applyTheme(BuildContext ctx, Map<String, dynamic> t) async {
    final id = t['id'] as String;
    if (t['owned'] != true) {
      final yes = await confirm(ctx, 'Buy ${t['name']}?', 'This theme costs ${grouped(t['price'] as num)} coins. You keep it forever for all your rooms.', yes: 'Buy');
      if (!yes || !mounted) return false;
      final bought = await attempt(context, () async {
        await App.i.rpc('buy_theme', {'p_theme': id});
        await HomeData.load();
        await App.i.refreshWallet();
      });
      if (!bought) return false;
    }
    if (!mounted) return false;
    final ok = await attempt(context, () async {
      final res = Map<String, dynamic>.from(await App.i.rpc('room_set_theme', {'p_room': _id, 'p_theme': id}) as Map);
      _r?.room?['bg_url'] = null; // the server takes the room photo off, so the theme shows
      _r?.room?['theme'] = res['theme'];
      _r?.themeImage = res['image_url'] as String?;
    }, ok: 'Theme changed for everyone');
    if (ok) {
      if (mounted) setState(() {});
      unawaited(_r?.refreshRoom());
    }
    return ok;
  }

  void _menu() {
    _sheet([
      ('Copy room ID $_id', Icons.copy, () {
        Clipboard.setData(ClipboardData(text: '$_id'));
        toast(context, 'Room ID copied');
      }),
      if (_isOwner || _isAdmin || const {'admin', 'superintendent', 'bd', 'moderator'}.contains(App.i.me.value?['role'])) ('Change room theme', Icons.wallpaper, _themeSheet),
      (_following ? 'Unfollow room' : 'Follow room', _following ? Icons.favorite : Icons.favorite_border, () => attempt(context, () async {
            if (_following) {
              await db.from('room_follows').delete().eq('room_id', _id).eq('user_id', myId!);
            } else {
              await db.from('room_follows').insert({'room_id': _id, 'user_id': myId});
            }
            _r!.following = !_r!.following;
            setState(() {});
          })),
      ('Start a Lucky Bag event 🧧', Icons.celebration, () => showEventBagSetup(context, _id)),
      ('Room ranking', Icons.emoji_events, () => showRoomTop(context, _id)),
      ('Room Support (weekly rewards) 🏆', Icons.workspace_premium, () => showRoomSupport(context, _id)),
      ('Room Rocket 🚀', Icons.rocket_launch, () => showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (_) => RocketSheet(roomId: _id))),
      if (_isAdmin) ('Start a PK ⚔️ (team or 1 vs 1)', Icons.bolt, () => startPartyGame(context, roomId: _id, kind: 'pk', room: _r)),
      if (_isAdmin)
        (_room?['group_mode'] == true ? 'Join the two groups back' : 'Split the room into 2 groups', Icons.groups_2, () async {
          final on = _room?['group_mode'] != true;
          String? a, b;
          if (on) {
            a = await askText(context, 'Name of group 1', hint: 'e.g. Red, Lions', initial: '${_room?['group_a'] ?? 'Red'}');
            if (a == null || !mounted) return;
            b = await askText(context, 'Name of group 2', hint: 'e.g. Blue, Tigers', initial: '${_room?['group_b'] ?? 'Blue'}');
            if (b == null || !mounted) return;
          }
          if (await attempt(context, () => App.i.rpc('set_room_groups', {'p_room': _id, 'p_on': on, 'p_a': a, 'p_b': b}), ok: on ? 'Room split into two groups' : 'Groups joined back')) {
            await _r?.refreshRoom();
            if (mounted) setState(() {});
          }
        }),
      if (_canEdit)
        ('Edit room name, picture & group names', Icons.edit_note, _quickEdit),
      if (_isOwner)
        ('Mic count (${roomMics(_room)} mics)', Icons.grid_view_rounded, () async {
          final n = await pickMicCount(context, roomMics(_room));
          if (n == null || !mounted) return;
          if (await attempt(context, () => App.i.rpc('room_set_mics', {'p_room': _id, 'p_mics': n}), ok: 'Room now has $n mics')) {
            await _r?.refreshRoom();
            if (mounted) setState(() {});
          }
        }),
      if (_isOwner)
        ('Room theme, topic & language', Icons.palette, () async {
          final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => RoomEditor(room: _room)));
          if (changed == true) {
            await _r?.refreshRoom();
            await _r?.loadExtras();
            if (mounted) setState(() {});
          }
        }),
      if (_isAdmin)
        (_applyMode ? 'Mic mode: Apply  →  switch to Free' : 'Mic mode: Free  →  switch to Apply', Icons.front_hand, () => _setMicMode(_applyMode ? 'free' : 'apply')),
      if (_isAdmin)
        ('Mic requests (${_r?.micQueue.length ?? 0})', Icons.queue_music, _queueSheet),
      if (_isAdmin)
        ('Mute everyone on the mic', Icons.mic_off, () => attempt(context, () => App.i.rpc('room_mute_all', {'p_room': _id, 'p_muted': true}), ok: 'Everyone is muted')),
      if (_isAdmin)
        ('Unmute everyone', Icons.mic, () => attempt(context, () => App.i.rpc('room_mute_all', {'p_room': _id, 'p_muted': false}), ok: 'Everyone can talk again')),
      if (_isAdmin)
        ('Room admins & blocked people', Icons.admin_panel_settings, _adminsPanel),
      if (_isAdmin)
        ('Schedule an event', Icons.event, () async {
          final title = await askText(context, 'Event title', hint: 'e.g. Friday night music');
          if (title == null || title.length < 2 || !mounted) return;
          final day = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
          if (day == null || !mounted) return;
          final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 21, minute: 0));
          if (time == null || !mounted) return;
          final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
          await attempt(context, () => db.from('room_events').insert({'room_id': _id, 'title': title, 'starts_at': at.toUtc().toIso8601String(), 'created_by': myId}), ok: 'Event scheduled');
        }),
      if (vipLevelOf(App.i.me.value) >= 3)
        ('VIP broadcast to every room', Icons.campaign, _broadcast),
      if (!_isOwner)
        ('Report room', Icons.flag, () async {
          final why = await askText(context, 'Report this room', hint: 'What is wrong?');
          if (why == null || why.isEmpty || !mounted) return;
          await attempt(context, () => db.from('reports').insert({'reporter_id': myId, 'target_room': _id, 'reason': 'room', 'details': why}), ok: 'Thanks, our team will review it');
        }),
      if (_isOwner)
        ('Close room', Icons.power_settings_new, () async {
          if (!await confirm(context, 'Close the room?', 'Everyone will be sent out.', yes: 'Close', danger: true)) return;
          if (!mounted) return;
          final ok = await attempt(context, () => App.i.rpc('close_room', {'p_room': _id}));
          if (ok) await _leave();
        }),
      if (_isOwner || const {'admin', 'superintendent', 'bd', 'moderator'}.contains(App.i.me.value?['role']))
        ('Delete room', Icons.delete_forever, _deleteRoom),
    ]);
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(_error!, icon: Icons.meeting_room_outlined));
    }
    final r = _room;
    if (r == null) return const Scaffold(body: Center(child: CircularProgressIndicator(color: C.gold)));
    final seatsCount = roomMics(r);
    final host = _seats.where((s) => s['seat'] == 0).firstOrNull;
    // the Super Mic is an extra seat next to the host (like Yari); the app calls it seat 99
    final superMic = _seats.where((s) => s['seat'] == 99).firstOrNull;
    final others = _seats.where((s) => (s['seat'] as num) > 0 && (s['seat'] as num) <= seatsCount).toList()
      ..sort((a, b) => (a['seat'] as num).compareTo(b['seat'] as num));

    return Scaffold(
      // the keyboard does not squeeze the room; the typing bar floats just above the keyboard instead
      resizeToAvoidBottomInset: false,
      body: Stack(fit: StackFit.expand, children: [
        RoomBackground(themeId: '${r['theme']}', image: (r['bg_url'] as String?) ?? _themeImage),
        if ('${r['theme']}' != 'majlis') Container(color: Colors.black.withValues(alpha: .25)),
        SafeArea(
          child: RoomView(
            header: _header(r),
            banners: [
              RoomBagBanner(roomId: _id),
              PkBar(pk: _pk, onBoost: (uid) => _openGifts(preselect: uid), onStop: _isAdmin ? () => attempt(context, () => App.i.rpc('pk_stop', {'p_room': _id}).then((_) => _r?.pingPk()), ok: 'PK stopped') : null),
              if ('${r['announcement'] ?? ''}'.isNotEmpty) NoticeBar('${r['announcement']}'.replaceAll('\n', ' · ')),
              const SizedBox(height: 8),
            ],
            chat: _chat(),
            bar: _typing ? const SizedBox(height: 56) : _bottomBar(),
            right: _typing
                ? const []
                : [
                    SideButton(label: 'Lucky bag', colors: const [Color(0xFFFF8A8A), Color(0xFFB0154A)], glow: U.ruby, onTap: () => startPartyGame(context, roomId: _id, kind: 'luckybag', room: _r), child: Image.asset('assets/ui/luckybag.webp', width: 30, height: 30)),
                    SideButton(label: 'Games', colors: const [Color(0xFFC6B8FF), Color(0xFF5B3A8C)], glow: const Color(0xFF7C4DFF), onTap: () => openGames(context, roomId: _id), child: Image.asset('assets/ui/dice.webp', width: 28, height: 28)),
                  ],
            stage: CpHearts(
              seated: {for (final s in [if (host != null) host, if (superMic != null) superMic, ...others]) if (s['user_id'] != null) (s['seat'] as num).toInt(): s['user_id'] as String},
              seatKeys: _seatKeys,
              ring: '${r['theme']}' == 'zodiac' && r['group_mode'] != true && others.length <= 12 ? others.length : 0,
              child: Stack(children: [
              Positioned(left: 8, top: 0, child: _leftButtons()),
              SizedBox(width: double.infinity, child: Column(children: [
            if (host != null)
              Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: _tall ? 170 : 146, child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: _seatView(host, big: true))),
                if (superMic != null) _seatView(superMic, big: true),
              ]),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Stack(children: [
                Positioned.fill(child: PkSeatTint(pk: _pk)),
                LayoutBuilder(builder: (context, box) {
                // Zodiac theme: up to 12 seats around a turning star-sign wheel
                if ('${r['theme']}' == 'zodiac' && r['group_mode'] != true && others.isNotEmpty && others.length <= 12) {
                  final size = math.min(box.maxWidth, 420.0);
                  final n = others.length;
                  const cell = 72.0;
                  final rad = size / 2 - cell / 2;
                  final avatar = n > 10 ? 40.0 : 46.0;
                  return Center(
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(clipBehavior: Clip.none, children: [
                        const Positioned.fill(child: Padding(padding: EdgeInsets.all(18), child: ZodiacWheel())),
                        for (var i = 0; i < n; i++)
                          Positioned(
                            left: size / 2 + rad * math.cos(-math.pi / 2 + 2 * math.pi * i / n) - cell / 2,
                            top: size / 2 + rad * math.sin(-math.pi / 2 + 2 * math.pi * i / n) - cell / 2 - 6,
                            width: cell,
                            child: _seatView(others[i], avatar: avatar),
                          ),
                      ]),
                    ),
                  );
                }
                if (r['group_mode'] == true && others.length >= 2) {
                  final half = (others.length / 2).ceil();
                  final cell = (box.maxWidth - 10) / 4;
                  final avatar = (cell - 26).clamp(34.0, 54.0);
                  Widget panel(String name, Color c, List<Map<String, dynamic>> seats) => Expanded(
                        child: Container(
                          padding: const EdgeInsets.only(top: 4, bottom: 2),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.withValues(alpha: .28), c.withValues(alpha: .06)]),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.withValues(alpha: .6)),
                          ),
                          child: Column(children: [
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: c, letterSpacing: .5)),
                            Wrap(alignment: WrapAlignment.center, children: [
                              for (final s in seats) SizedBox(width: cell, child: Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: _seatView(s, avatar: avatar))),
                            ]),
                          ]),
                        ),
                      );
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    panel('${r['group_a'] ?? 'Red'}', const Color(0xFFFF5A6E), others.sublist(0, half)),
                    const SizedBox(width: 10),
                    panel('${r['group_b'] ?? 'Blue'}', const Color(0xFF4CA8FF), others.sublist(half)),
                  ]);
                }
                // seats numbered No.1, No.2 … in a fixed grid: every row is full (5 or 4 across) and every
                // cell has the same height, so seats never jump around when someone sits, talks or gets gifts
                final cols = micCols(seatsCount);
                final cell = box.maxWidth / cols;
                final avatar = (cell - (cols == 5 ? 26 : 36)).clamp(34.0, 46.0);
                final rows = <List<Map<String, dynamic>>>[for (var i = 0; i < others.length; i += cols) others.sublist(i, math.min(i + cols, others.length))];
                return Column(children: [
                  for (final row in rows)
                    SizedBox(
                      height: avatar + 45,
                      child: OverflowBox(
                        maxHeight: double.infinity,
                        alignment: Alignment.topCenter,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final s in row) SizedBox(width: cell, child: Padding(padding: const EdgeInsets.only(top: 4), child: _seatView(s, avatar: avatar))),
                        ]),
                      ),
                    ),
                ]);
              }),
              ]),
            ),
              ])),
            ])),
          ),
        ),
        if (_entries.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: MediaQuery.of(context).padding.top + 54,
            bottom: 0,
            child: EntryShow(key: ValueKey(_entries.first['id'] ?? _entries.first.hashCode), row: _entries.first, onDone: () {
              if (mounted) setState(() => _entries.removeAt(0));
            }),
          ),
        // rocket: a button you can drag anywhere so it never covers a seat
        if (_r != null)
          Positioned.fill(
            child: DragFloat(
              id: 'rocket',
              size: const Size(64, 84),
              start: (s) => Offset(s.width - 68, MediaQuery.of(context).padding.top + 94),
              child: RoomRocketButton(roomId: _id, refresh: _r!.giftPulse),
            ),
          ),
        if (_r != null) Positioned.fill(child: PartyLayer(key: ValueKey('party${_r!.id}'), room: _r!)),
        if (_r != null) Positioned.fill(child: GiftStage(controller: _r!.stage)),
        if (_r != null)
          Positioned.fill(
            child: ValueListenableBuilder<String?>(
              valueListenable: _r!.rocketShow,
              builder: (_, text, __) => text == null
                  ? const SizedBox.shrink()
                  : RocketLaunchShow(key: ValueKey(text), text: text, roomId: _id, onDone: () => _r?.rocketShow.value = null),
            ),
          ),
        Positioned.fill(child: ComboLayer(combo: _combo, bottom: MediaQuery.of(context).padding.bottom + 66, top: MediaQuery.of(context).padding.top + 56)),
        // Carrom: the board over the lower half, the room stays visible above it
        if (_r != null && !_typing) Positioned.fill(child: CarromPanel(roomId: _id)),
        // typing: the bar sits right on top of the keyboard so you always see what you type
        if (_typing)
          Positioned(
            left: 0,
            right: 0,
            bottom: math.max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.paddingOf(context).bottom),
            child: _bottomBar(),
          ),
      ]),
    );
  }

  Widget _header(Map<String, dynamic> r) => RoomHeader(
        name: '${r['name']}',
        id: '$_id',
        listeners: compact(r['listeners'] as num? ?? 0),
        canEdit: _canEdit,
        onName: _roomCard,
        onPeople: _people,
        onFollow: _following || _isOwner ? null : _toggleFollow,
        top: RoomTopBar(roomId: _id, refresh: _r!.giftPulse),
        onMore: _more,
        onExit: _exitSheet,
      );

  void _roomCard() => showRoomCard(context,
      roomId: _id,
      name: '${_room?['name'] ?? ''}',
      onEdit: _canEdit ? _quickEdit : null,
      onPeople: _people,
      onUser: (uid) => _userSheet(uid, _seats.where((s) => s['user_id'] == uid).firstOrNull?['seat'] as int?));

  /// The power button: leave the room, or keep it running while using the rest of the app.
  void _exitSheet() => _sheet([
        ('Leave room', Icons.power_settings_new, _leave),
        ('Minimise room', Icons.keyboard_arrow_down, _minimise),
      ]);

  Future<void> _toggleSound() async {
    final off = !roomSoundOff.value;
    await _r?.setRoomSound(off);
    if (!mounted) return;
    toast(context, off ? 'Room muted for you. Others still hear everything. Tap again to listen.' : 'Room sound is back on');
  }

  Future<void> _loadHere() async {
    try {
      final r = Map<String, dynamic>.from(await App.i.rpc('room_people', {'p_room': _id}) as Map);
      final list = [for (final e in (r['active'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
      if (mounted) setState(() => _here = list);
    } catch (_) {}
  }

  void _startTyping() {
    setState(() => _typing = true);
    unawaited(_loadHere());
  }

  void _people() => showRoomPeople(context, roomId: _id, onTapUser: (uid) => _userSheet(uid, _seats.where((s) => s['user_id'] == uid).firstOrNull?['seat'] as int?));

  void _toggleFollow() => attempt(context, () async {
        if (_following) {
          await db.from('room_follows').delete().eq('room_id', _id).eq('user_id', myId!);
        } else {
          await db.from('room_follows').insert({'room_id': _id, 'user_id': myId});
        }
        _r!.following = !_r!.following;
        if (mounted) setState(() {});
      });

  /// Every alert and new inbox message, with a red light while something is unseen.
  Widget _bell() => ListenableBuilder(
        listenable: Listenable.merge([App.i.unread, App.i.unreadDm]),
        builder: (_, __) => Stack(clipBehavior: Clip.none, children: [
          SideButton(
            label: 'Alerts',
            colors: const [Color(0xFF8E7CC8), Color(0xFF34205A)],
            glow: const Color(0xFF7C4DFF),
            size: 38,
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              await App.i.refreshUnread();
            },
            child: Image.asset('assets/ui/i-bell.webp', width: 20, height: 20),
          ),
          if (App.i.unread.value > 0 || App.i.unreadDm.value > 0)
            Positioned(
              top: 0,
              right: 2,
              child: IgnorePointer(
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFFF3B4E), border: Border.all(color: Colors.white, width: 1.5), boxShadow: const [BoxShadow(color: Color(0xAAFF3B4E), blurRadius: 8)]),
                ),
              ),
            ),
        ]),
      );

  /// Sound on/off (only for me), alerts and, for admins, the mic request queue.
  Widget _leftButtons() => Column(mainAxisSize: MainAxisSize.min, children: [
        _bell(),
        if (_isAdmin && (_applyMode || (_r?.micQueue.isNotEmpty ?? false))) ...[
          const SizedBox(height: 8),
          SideButton(
            label: 'Requests',
            colors: const [Color(0xFFFFE3A0), Color(0xFF8F6A1E)],
            glow: U.gold,
            size: 38,
            badge: (_r?.micQueue.length ?? 0) > 0 ? '${_r!.micQueue.length}' : null,
            onTap: _queueSheet,
            child: roomIcon('i-hand', 18),
          ),
        ],
      ]);

  bool get _tall => MediaQuery.sizeOf(context).height > 780;

  Widget _seatView(Map<String, dynamic> s, {bool big = false, double? avatar}) {
    final uid = s['user_id'] as String?;
    final p = Profiles.get(uid);
    final seat = (s['seat'] as num).toInt();
    // [size] is the photo; the metallic ring is 6 px wider, a bought frame 14 px wider
    final size = avatar ?? (big && _tall ? 90.0 : 72.0);
    final frame = uid == null ? null : activeDecor(p, 'frame');
    final framed = frame != null;
    final photo = uid == null
        ? size + 6
        : framed
            ? (size + 24) / frameScaleFor(frame, svga: svgaFrames[frame] != null && size >= 40)
            : size;
    return SeatTile(
      onTap: () => _tapSeat(s),
      hostPill: uid != null && uid == _room?['owner_id'] && big,
      photo: ValueListenableBuilder<Set<int>>(
        key: _seatKeys.putIfAbsent(seat, () => GlobalKey()),
        valueListenable: _rtc?.talking ?? _noTalk,
        builder: (_, talking, __) {
          final pid = (p?['public_id'] as num?)?.toInt();
          final speaking = uid != null && s['muted'] != true && (uid == myId || s['self_muted'] != true) && ((uid == myId && talking.contains(0)) || (pid != null && talking.contains(pid)));
          return SpeakingSeat(
            speaking: speaking,
            size: size,
            host: seat == 0,
            framed: framed,
            ring: uid == null ? null : seat == 0 ? hostRing : seatRing(seat),
            outer: uid == null ? null : framed ? size + 24 : size + 6,
            // only a muted mic gets a sign, and everyone sees the same one
            mic: uid == null
                ? null
                : uid == myId && _rtc != null
                    ? ValueListenableBuilder<bool>(valueListenable: _rtc!.micOn, builder: (_, on, __) => on && s['muted'] != true ? const SizedBox.shrink() : const MicBadge(on: false))
                    : s['muted'] == true || s['self_muted'] == true
                        ? const MicBadge(on: false)
                        : null,
            child: uid == null
                ? EmptySeat(size: photo, locked: s['locked'] == true)
                : Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                    styledAvatar(p, photo, Avatar(profile: p, size: photo), onMic: true),
                    if (_seatEmoji[uid] != null)
                      EmojiOnPhoto(key: ValueKey(_seatEmoji[uid]!.$2), emoji: _seatEmoji[uid]!.$1, size: photo),
                    if (_isRoomAdmin(uid) && uid != _room?['owner_id'])
                      Positioned(left: -4, bottom: -3, child: _AdminTag(small: size < 50)),
                  ]),
          );
        },
      ),
      name: SizedBox(
        width: size + 26,
        child: nameWithStaff(
          uid == null ? null : p,
          Text(
            uid == null ? (seat == 0 ? 'Host' : seat == 99 ? 'Super Mic' : 'No.$seat') : '${p?['username'] ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: jost(big ? 12 : 11, uid == null ? FontWeight.w700 : FontWeight.w800, uid == null ? U.mute : U.ink, 1.3),
          ),
          badge: 10,
          align: MainAxisAlignment.center,
          iconOnly: true,
        ),
      ),
      count: uid == null || _r == null
          ? null
          : ConstrainedBox(constraints: BoxConstraints(maxWidth: size + 30), child: FittedBox(fit: BoxFit.scaleDown, child: SeatEarnPill(room: _r!, uid: uid))),
    );
  }

  Widget _chat() {
    return ShaderMask(
      shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.white], stops: [0, .12]).createShader(r),
      blendMode: BlendMode.dstIn,
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        // lines keep their state (badges, combo pop) when a new one arrives underneath
        findChildIndexCallback: (key) {
          final i = _msgs.indexWhere((m) => ValueKey('msg${m['id']}') == key);
          return i < 0 ? null : _msgs.length - 1 - i;
        },
        padding: const EdgeInsets.fromLTRB(12, 14, 68, 6),
        itemCount: _msgs.length,
        itemBuilder: (_, i) {
          final m = _msgs[_msgs.length - 1 - i];
          return KeyedSubtree(key: ValueKey('msg${m['id']}'), child: _chatLine(m));
        },
      ),
    );
  }

  Widget _chatLine(Map<String, dynamic> m) {
          final p = Profiles.get(m['user_id'] as String?);
          if (m['kind'] == 'system' && m['body'] == 'joined the room') return _joinBubble(m, p);
          if (m['kind'] == 'welcome') return _welcomeBubble(m, p);
          if (m['kind'] == 'system' && '${m['body']}'.startsWith('sent 🎁 ')) return _giftBubble(m, p);
          if (m['kind'] == 'system') {
            final joined = m['body'] == 'joined the room';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text.rich(TextSpan(children: [
                if (joined) TextSpan(text: '${p?['username'] ?? 'Someone'} ', style: const TextStyle(color: Color(0xFF7CF5B5), fontWeight: FontWeight.w800, fontSize: 12)),
                TextSpan(text: '${m['body']}', style: TextStyle(color: joined ? const Color(0xFF7CF5B5) : C.gold, fontSize: 12)),
              ])),
            );
          }
          if (m['kind'] == 'broadcast') return _broadcastLine(m, p);
          final vip = vipLevelOf(p);
          final style = activeDecor(p, 'bubble') ?? (vip >= 1 ? 'bubble_vip' : null);
          final bought = bubbles[style];
          final Widget line = ChatBubble(
            onTap: m['user_id'] == myId ? null : () => _userSheet(m['user_id'] as String, null),
            spaced: style != null,
            face: Avatar(profile: p, size: 28, decor: false),
            decoration: bubbleDecoration(style),
            textColor: bought?.text,
            badges: [_mainRole(m['user_id'] as String?, p)],
            name: '${p?['username'] ?? '…'}',
            goldName: vip >= 7,
            body: bought == null || bought.icon.isEmpty ? '${m['body'] ?? ''}' : '${m['body'] ?? ''} ${bought.icon}',
          );
          if (m['user_id'] == myId || !App.i.feature('translate')) return line;
          return GestureDetector(onLongPress: () => showTranslation(context, '${m['body'] ?? ''}'), child: line);
  }

  /// A VIP broadcast: the same line shows in every live room.
  Widget _broadcastLine(Map<String, dynamic> m, Map<String, dynamic>? p) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 7),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xE64A1D86), Color(0xE67A4E1B)]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x99FFE3A0)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Image.asset('assets/ui/x-megaphone.webp', width: 26, height: 26),
            const SizedBox(width: 7),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${p?['username'] ?? 'VIP'} · VIP broadcast', maxLines: 1, overflow: TextOverflow.ellipsis, style: jost(11, FontWeight.w800, const Color(0xFFFFE3A0))),
                Text('${m['body'] ?? ''}', style: jost(13, FontWeight.w500, U.ink, 1.35)),
              ]),
            ),
          ]),
        ),
      );

  Future<void> _broadcast() async {
    final text = await askText(context, 'Broadcast to every live room', hint: 'Up to 80 letters, 3 times a day');
    if (text == null || text.trim().length < 2 || !mounted) return;
    await attempt(context, () async {
      final r = await App.i.rpc('vip_broadcast', {'p_body': text.trim()});
      if (mounted && r is Map) toast(context, 'Sent to ${r['rooms']} rooms · ${r['left']} left today');
    });
  }

  /// Gift message: "sent 🎁 <Gift> xN to <name>" shown like a chat message with the gift art.
  Widget _giftBubble(Map<String, dynamic> m, Map<String, dynamic>? p) {
    final body = '${m['body']}'.substring('sent 🎁 '.length);
    final match = RegExp(r'^(.*) x(\d+) to (.*)$').firstMatch(body);
    final name = match?.group(1) ?? body;
    final qty = match?.group(2) ?? '1';
    final to = match?.group(3) ?? '';
    final gift = _gifts.where((g) => g['name'] == name).firstOrNull;
    final uid = m['user_id'] as String?;
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: uid == null || uid == myId ? null : () => _userSheet(uid, null),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [const Color(0xFF8B2F86).withValues(alpha: .8), const Color(0xFF3A1460).withValues(alpha: .55), Colors.black.withValues(alpha: .3)]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFF8BE0).withValues(alpha: .45)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Avatar(profile: p, size: 26),
            const SizedBox(width: 6),
            _mainRole(uid, p),
            const SizedBox(width: 6),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${p?['username'] ?? 'Someone'} ', style: const TextStyle(fontWeight: FontWeight.w800, color: C.gold)),
                  const TextSpan(text: 'sent '),
                  TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                  if (to.isNotEmpty) ...[
                    const TextSpan(text: ' to '),
                    TextSpan(text: to, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFFFC6F0))),
                  ],
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 6),
            if (gift != null) GiftIcon(gift: gift, size: 30) else const Text('🎁', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 3),
            TweenAnimationBuilder<double>(
              key: ValueKey('${m['id']}$qty'),
              tween: Tween(begin: m['combo'] != null ? 1.7 : 1, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(qty == '777' ? 'x777 COMBO' : m['combo'] != null ? 'x$qty Combo' : 'x$qty',
                  style: TextStyle(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, fontSize: qty == '777' ? 17 : 15, color: qty == '777' ? const Color(0xFFFF6BD5) : const Color(0xFFFFE27A))),
            ),
          ]),
        ),
      ),
    );
  }

  /// The host's greeting to me when I join (gold frame, like a pinned card).
  Widget _welcomeBubble(Map<String, dynamic> m, Map<String, dynamic>? p) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [const Color(0xFF3A1E5C).withValues(alpha: .9), const Color(0xFF6B2C7A).withValues(alpha: .8)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.gold, width: 1.4),
          boxShadow: [BoxShadow(color: C.gold.withValues(alpha: .25), blurRadius: 10)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(profile: p, size: 26),
          const SizedBox(width: 8),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${p?['username'] ?? 'Host'} · Host', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFFE3A0))),
              const SizedBox(height: 2),
              Text('${m['body']}', style: const TextStyle(fontSize: 12.5)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _joinBubble(Map<String, dynamic> m, Map<String, dynamic>? p) {
    final uid = m['user_id'] as String?;
    final vip = isPremium(p);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: vip
              ? [const Color(0xFF8A5A12).withValues(alpha: .85), Colors.black.withValues(alpha: .35)]
              : [const Color(0xFF1E6B52).withValues(alpha: .75), Colors.black.withValues(alpha: .3)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: (vip ? C.gold : const Color(0xFF7CF5B5)).withValues(alpha: .5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(onTap: uid == null || uid == myId ? null : () => _userSheet(uid, null), child: Avatar(profile: p, size: 24)),
          const SizedBox(width: 6),
          _mainRole(uid, p),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${p?['username'] ?? 'Someone'} ', style: TextStyle(fontWeight: FontWeight.w800, color: vip ? const Color(0xFFFFE3A0) : const Color(0xFF7CF5B5))),
                const TextSpan(text: 'joined the room 👋'),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (uid != null && uid != myId) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                _input.text = 'Welcome @${p?['username'] ?? ''} 🌹';
                _send();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(12)),
                child: const Text('Welcome', style: TextStyle(fontSize: 10.5, color: Colors.black, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _bottomBar() {
    final onSeat = _mySeat != null;
    if (_typing) {
      return TextFieldTapRegion(child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        color: Colors.black.withValues(alpha: .55),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _suggestions(),
          const SizedBox(height: 6),
          Row(children: [
          Expanded(
            child: SizedBox(
              height: 42,
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                autofocus: true,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  _send();
                  setState(() => _typing = false);
                },
                onTapOutside: (_) {
                  if (_input.text.trim().isEmpty) setState(() => _typing = false);
                },
                maxLength: 200,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Say hi…',
                  filled: true,
                  fillColor: Colors.white10,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: C.gold)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: const BoxDecoration(gradient: C.goldGrad, shape: BoxShape.circle),
            child: IconButton(
              onPressed: () {
                _send();
                setState(() => _typing = false);
              },
              icon: const Icon(Icons.send, color: Color(0xFF1A1206), size: 20),
            ),
          ),
        ]),
        ]),
      ));
    }
    Widget mic;
    if (onSeat && _rtc != null) {
      mic = ValueListenableBuilder<bool>(
        valueListenable: _rtc!.micOn,
        builder: (_, on, __) => RoundGlassButton(
          icon: on ? 'i-mic' : 'i-micoff',
          label: 'Mic',
          fill: on ? C.emerald : null,
          onTap: () {
            if (!on && _mySeat?['muted'] == true) {
              toast(context, 'A room admin muted you. Ask them to unmute you.');
              return;
            }
            _rtc!.setMic(!on);
          },
        ),
      );
    } else if (_applyMode && !_isAdmin) {
      mic = RoundGlassButton(icon: 'i-hand', label: 'Apply for the mic', fill: _applied ? const Color(0xFF8F6A1E) : null, onTap: _applySheet);
    } else {
      mic = RoundGlassButton(
        icon: 'i-mic',
        label: 'Take a seat',
        onTap: () {
          final free = _seats.where((s) => (s['seat'] as num) > 0 && s['seat'] != 99 && s['user_id'] == null && s['locked'] != true).firstOrNull;
          if (free == null) {
            toast(context, 'All seats are taken');
          } else {
            _takeSeat((free['seat'] as num).toInt());
          }
        },
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: roomSoundOff,
      builder: (_, off, __) => RoomBar(
        mic: mic,
        onSay: _startTyping,
        onEmoji: _quickEmoji,
        soundOff: off,
        onSound: _toggleSound,
        onGift: () => _openGifts(),
      ),
    );
  }

  /// Above the typing field: people to mention while "@…" is being typed, quick texts otherwise.
  Widget _suggestions() => ValueListenableBuilder<TextEditingValue>(
        valueListenable: _input,
        builder: (_, v, __) {
          final at = RegExp(r'@([^@]*)$').firstMatch(v.text);
          final q = at?.group(1)?.toLowerCase() ?? '';
          final people = at == null ? const <Map<String, dynamic>>[] : _here.where((p) => p['id'] != myId && '${p['username']}'.toLowerCase().contains(q)).take(20).toList();
          Widget chip(Widget child, VoidCallback onTap) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Material(
                  color: Colors.white.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Center(child: child))),
                ),
              );
          void put(String text) => _input.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
          return SizedBox(
            height: 32,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              if (people.isEmpty) ...[
                chip(const Text('@', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: C.gold)), () {
                  put(v.text.isEmpty || v.text.endsWith(' ') ? '${v.text}@' : '${v.text} @');
                  unawaited(_loadHere());
                }),
                for (final t in _quickTexts)
                  chip(Text(t, style: const TextStyle(fontSize: 12.5)), () {
                    _input.text = t;
                    _send();
                    setState(() => _typing = false);
                  }),
              ] else
                for (final p in people)
                  chip(Row(mainAxisSize: MainAxisSize.min, children: [
                    Avatar(profile: p, size: 22, decor: false),
                    const SizedBox(width: 6),
                    Text('${p['username']}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ]), () => put('${v.text.substring(0, at!.start)}@${p['username']} ')),
            ]),
          );
        },
      );

  /// One badge only beside a name in chat: the person's main role (or their best title).
  Widget _mainRole(String? uid, Map<String, dynamic>? p) {
    if (isStaff(p)) return StaffBadge(p, height: 18);
    if (uid != null && uid == _room?['owner_id']) return const RoleBadge('owner', height: 20, tap: false);
    if (uid != null && _isRoomAdmin(uid)) return const RoleBadge('admin', height: 20, tap: false);
    final best = honorBadges(p, max: 1);
    if (best.isNotEmpty) return best.first;
    if (isPremium(p)) return VipBadge(p);
    return LevelBadge(levelOf(p));
  }

  /// VIP-only emojis (locked for everyone else), like Yari
  static const _vipEmojis = ['🦁', '🐉', '🦄', '💎', '👸', '🤴', '🏆', '🚀', '🍾', '💰', '🎆', '🌟'];

  /// one-tap emoji reactions sent as chat messages; a second tab has VIP emojis
  void _quickEmoji() {
    final vip = isPremium(App.i.me.value ?? const {});
    void use(BuildContext ctx, String e) {
      Navigator.pop(ctx);
      if (_mySeat != null) {
        _r?.sendEmoji(myId!, e); // shows over my own photo on the mic
      } else {
        _input.text = e;
        _send();
      }
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141019),
      builder: (ctx) => DefaultTabController(
        length: 3,
        child: SafeArea(
          child: SizedBox(
            height: 330,
            child: Column(children: [
              const TabBar(indicatorColor: C.gold, labelColor: C.gold, unselectedLabelColor: C.mute, tabs: [Tab(text: '✨ Animated'), Tab(text: '😊 Emoji'), Tab(text: '👑 VIP')]),
              Expanded(
                child: TabBarView(children: [
                  GridView.count(
                    padding: const EdgeInsets.all(14),
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final n in _moving)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.pop(ctx);
                            // it plays over your photo, so you need a seat
                            if (_mySeat == null) return toast(context, 'Take a seat on the mic to use animated emojis');
                            _r?.sendEmoji(myId!, 'a:$n');
                          },
                          child: Image.asset('assets/svga/emoji/$n.webp'),
                        ),
                    ],
                  ),
                  GridView.count(
                    padding: const EdgeInsets.all(14),
                    crossAxisCount: 6,
                    children: [
                      for (final e in _emojiList)
                        InkWell(borderRadius: BorderRadius.circular(12), onTap: () => use(ctx, e), child: Center(child: Text(e, style: const TextStyle(fontSize: 30)))),
                    ],
                  ),
                  GridView.count(
                    padding: const EdgeInsets.all(14),
                    crossAxisCount: 6,
                    children: [
                      for (final e in _vipEmojis)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: vip
                              ? () => use(ctx, e)
                              : () {
                                  Navigator.pop(ctx);
                                  toast(context, 'VIP emojis are for VIP members — buy coins to become VIP');
                                },
                          child: Stack(alignment: Alignment.center, children: [
                            Opacity(opacity: vip ? 1 : .35, child: Text(e, style: const TextStyle(fontSize: 30))),
                            if (!vip) const Positioned(right: 4, top: 4, child: Icon(Icons.lock, size: 14, color: C.gold)),
                          ]),
                        ),
                    ],
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class GiftSheet extends StatefulWidget {
  const GiftSheet({super.key, required this.roomId, required this.gifts, required this.people, required this.preselect, this.onSent});
  final int? roomId;
  final void Function(Map<String, dynamic> gift, List<String> to, int qty)? onSent;
  final List<Map<String, dynamic>> gifts;
  final List<String> people;
  final String preselect;
  @override
  State<GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<GiftSheet> {
  late final Set<String> _to = {widget.preselect};
  String _tier = 'gift';
  Map<String, dynamic>? _gift;
  int _qty = 1;
  bool _busy = false;

  static const tiers = [('gift', 'Gifts'), ('lucky', 'Lucky'), ('friend', 'Friend'), ('cp', 'CP'), ('vip', 'VIP'), ('plus', 'Plus')];
  static const _hint = {
    'lucky': 'Send a lucky gift and win up to ×500 of what you spent 🍀',
    'friend': 'Only for your close friends — add friends from their profile',
    'cp': 'Only for your CP partner — ask someone to be your CP from their profile',
    'vip': 'Only for active VIP members — buy coins to get VIP premium',
    'plus': 'Only for Adda Plus members',
  };

  List<Map<String, dynamic>> _of(String cat) =>
      widget.gifts.where((g) => '${g['category'] ?? 'gift'}' == cat).toList()..sort((a, b) {
        // the prototype's gifts come first, in its order; the rest by price
        final x = (a['sort'] as num? ?? 999).toInt(), y = (b['sort'] as num? ?? 999).toInt();
        if (x <= 20 || y <= 20) return x.compareTo(y);
        return (a['price'] as num).compareTo(b['price'] as num);
      });
  static const _panel = Color(0xFF141019);

  @override
  void initState() {
    super.initState();
    // a gift is chosen from the start, so Send always works
    _gift = _of(_tier).firstOrNull ?? widget.gifts.firstOrNull;
    if (_gift != null) _tier = '${_gift!['category'] ?? 'gift'}';
    _loadTitles();
  }

  /// Gift naming: who sent the most of each gift this week (they "name" it).
  Map<String, dynamic> _titles = {};
  Future<void> _loadTitles() async {
    try {
      final r = await App.i.rpc('gift_titles');
      if (mounted && r is Map) setState(() => _titles = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  bool get _all => widget.people.every(_to.contains);

  Widget _namingBar(Map<String, dynamic> g) {
    final t = _titles[g['id']];
    final who = t is Map ? Map<String, dynamic>.from(t) : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0x33FFC83D), Color(0x00FFC83D)])),
      child: Row(children: [
        const Text('👑', style: TextStyle(fontSize: 13)),
        const SizedBox(width: 6),
        if (who != null) ...[Avatar(profile: who, size: 20), const SizedBox(width: 6)],
        Expanded(
          child: Text(
            who != null
                ? '${who['username'] ?? 'Someone'} named ${g['name']} this week · ${compact(who['total'] as num? ?? 0)} coins'
                : 'Send the most ${g['name']} this week to put your name on it',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFE27A), fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }

  Future<void> _send() async {
    final g = _gift;
    if (g == null || _to.isEmpty) return;
    final total = (g['price'] as num).toInt() * _qty * _to.length;
    if (total > App.i.coins.value) {
      toast(context, 'Not enough coins', bad: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      return;
    }
    setState(() => _busy = true);
    try {
      // the server allows up to 17 people per gift
      final to = _to.take(17).toList();
      final r = Map<String, dynamic>.from(await App.i.rpc('send_gift', {'p_room': widget.roomId, 'p_receivers': to, 'p_gift': g['id'], 'p_qty': _qty}) as Map);
      App.i.coins.value = (r['coins'] as num).toInt();
      widget.onSent?.call(g, to, _qty);
      if (r['level_up'] == true && mounted) toast(context, 'Level up! You are now level ${r['level']}');
      final mult = (r['lucky_mult'] as num?)?.toInt() ?? 0;
      if (to.length > 1 && mounted) toast(context, 'Sent to ${to.length} people ×$_qty 🎁');
      if (mult > 0 && mounted) {
        // lucky win: keep the panel open so they can keep sending
        unawaited(showLuckyWin(context, mult, (r['lucky_win'] as num).toInt()));
      } else if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final list = _of(_tier);
    final exclusive = _gift?['tier'] == 'exclusive';
    final vipLocked = _tier == 'vip' && vipLevelOf(App.i.me.value) < 1;
    final mq = MediaQuery.of(context);
    return MediaQuery(
      // the panel keeps its layout even with very large system fonts
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.15)),
      child: Container(
        decoration: const BoxDecoration(color: _panel, borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: math.min(mq.size.height * .62, 520),
            child: Column(children: [
              // who receives
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                child: Row(children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final id in widget.people)
                          GestureDetector(
                            onTap: () => setState(() => _to.contains(id) ? (_to.length > 1 ? _to.remove(id) : null) : _to.add(id)),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Stack(clipBehavior: Clip.none, children: [
                                Opacity(opacity: _to.contains(id) ? 1 : .55, child: Avatar(profile: Profiles.get(id), size: 42, ring: _to.contains(id) ? C.gold : null)),
                                if (_to.contains(id))
                                  const Positioned(right: -2, bottom: -2, child: CircleAvatar(radius: 8, backgroundColor: C.gold, child: Icon(Icons.check, size: 11, color: Colors.black))),
                              ]),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => setState(() {
                      if (_all) {
                        _to
                          ..clear()
                          ..add(widget.people.first);
                      } else {
                        _to.addAll(widget.people);
                      }
                    }),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: _all ? C.gold : Colors.white12),
                      child: Text('All', style: TextStyle(color: _all ? Colors.black : Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                    ),
                  ),
                ]),
              ),
              // tabs
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 6), children: [
                  for (final t in tiers)
                    GestureDetector(
                      onTap: () => setState(() {
                        _tier = t.$1;
                        _gift = _of(t.$1).firstOrNull ?? _gift;
                        if (_gift?['tier'] == 'exclusive') _qty = 1;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(t.$2, style: TextStyle(color: _tier == t.$1 ? Colors.white : Colors.white54, fontWeight: _tier == t.$1 ? FontWeight.w800 : FontWeight.w500, fontSize: 14)),
                          const SizedBox(height: 3),
                          AnimatedContainer(duration: const Duration(milliseconds: 200), width: _tier == t.$1 ? 18 : 0, height: 3, decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(2))),
                        ]),
                      ),
                    ),
                ]),
              ),
              const Divider(height: 1, color: Colors.white10),
              if (_tier == 'lucky') _JackpotBar(),
              if (_hint[_tier] != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: (vipLocked ? C.ruby : C.gold).withValues(alpha: .1),
                  child: Text(_hint[_tier]!, style: TextStyle(fontSize: 11.5, color: vipLocked ? const Color(0xFFFF8A9A) : C.gold)),
                ),
              if (_gift != null) _namingBar(_gift!),
              // gifts
              Expanded(
                child: list.isEmpty
                    ? const EmptyState('No gifts here right now', icon: Icons.card_giftcard)
                    : LayoutBuilder(builder: (context, box) {
                        final cols = (box.maxWidth / 88).floor().clamp(3, 6);
                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisExtent: 104, mainAxisSpacing: 6, crossAxisSpacing: 6),
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final g = list[i];
                            final sel = _gift?['id'] == g['id'];
                            return GestureDetector(
                              onTap: () => setState(() {
                                _gift = g;
                                if (g['tier'] == 'exclusive') _qty = 1;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                                decoration: BoxDecoration(
                                  color: sel ? const Color(0xFF2A2033) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: sel ? C.gold : Colors.transparent, width: 1.5),
                                ),
                                child: Column(children: [
                                  Expanded(
                                    child: Stack(alignment: Alignment.center, children: [
                                      AnimatedScale(scale: sel ? 1.12 : 1, duration: const Duration(milliseconds: 160), child: GiftIcon(gift: g, size: 52)),
                                      if ((g['min_vip'] as num? ?? 0) > 0)
                                        Positioned(top: 0, right: 0, child: VipBadge({'vip_until': '2999-01-01', 'vip_level': g['min_vip']})),
                                      if (g['category'] == 'lucky') const Positioned(top: 0, right: 2, child: Text('🍀', style: TextStyle(fontSize: 12))),
                                      if (_titles[g['id']] is Map)
                                        Positioned(
                                          top: 0,
                                          left: 0,
                                          child: Container(
                                            padding: const EdgeInsets.all(1.5),
                                            decoration: const BoxDecoration(shape: BoxShape.circle, color: C.gold),
                                            child: Avatar(profile: Map<String, dynamic>.from(_titles[g['id']] as Map), size: 18),
                                          ),
                                        ),
                                    ]),
                                  ),
                                  Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white)),
                                  FittedBox(child: CoinText(compact(g['price'] as num), size: 10)),
                                ]),
                              ),
                            );
                          },
                        );
                      }),
              ),
              // balance · quantity · send
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white10))),
                child: Row(children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
                      child: Row(children: [
                        Flexible(child: ValueListenableBuilder<int>(valueListenable: App.i.coins, builder: (_, c, __) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: CoinText(compact(c))))),
                        const SizedBox(width: 6),
                        const Text('Recharge ›', style: TextStyle(color: C.gold, fontWeight: FontWeight.w700, fontSize: 12)),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // quantity + send joined like one button
                  Container(
                    height: 38,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(19), border: Border.all(color: C.gold)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      PopupMenuButton<int>(
                        enabled: !exclusive,
                        initialValue: _qty,
                        onSelected: (q) => setState(() => _qty = q),
                        color: const Color(0xFF231B2B),
                        itemBuilder: (_) => [for (final q in const [777, 99, 10, 1]) PopupMenuItem(value: q, child: Text('×$q', style: const TextStyle(fontWeight: FontWeight.w800)))],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('×$_qty', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            Icon(Icons.keyboard_arrow_up, size: 18, color: exclusive ? Colors.white24 : Colors.white70),
                          ]),
                        ),
                      ),
                      GestureDetector(
                        onTap: _busy || _gift == null ? null : _send,
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(gradient: C.goldGrad, borderRadius: BorderRadius.circular(19)),
                          child: _busy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                              : const Text('Send', style: TextStyle(color: Color(0xFF1A1206), fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
              if (_gift != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Total ${grouped((_gift!['price'] as num) * _qty * math.min(_to.length, 17))} coins · ${_to.length} ${_to.length == 1 ? 'person' : 'people'}',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Worldwide lucky-gift jackpot shown on the Lucky tab.
class _JackpotBar extends StatefulWidget {
  @override
  State<_JackpotBar> createState() => _JackpotBarState();
}

class _JackpotBarState extends State<_JackpotBar> {
  Map? _j;

  @override
  void initState() {
    super.initState();
    App.i.rpc('lucky_jackpot_info').then((v) {
      if (mounted && v is Map) setState(() => _j = v);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final j = _j;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF8A1238), Color(0xFFD8A21F)]),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        const Text('🎰', style: TextStyle(fontSize: 24)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('JACKPOT  ${j == null ? '…' : compact((j['pool'] as num?) ?? 0)} coins', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Colors.white)),
            Text(
              j?['last_winner'] != null ? 'Last hit: ${j!['last_winner']} won ${compact((j['last_amount'] as num?) ?? 0)}' : 'Every lucky gift can hit it!',
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Seat avatar with a live "talking" animation: sound waves spread out around the whole photo.
class SpeakingSeat extends StatefulWidget {
  const SpeakingSeat({super.key, required this.speaking, required this.size, required this.child, this.host = false, this.framed = false, this.outer, this.ring, this.mic});
  final List<Color>? ring;
  final Widget? mic;
  /// how wide the seat's picture is (the frame's edge, or the photo with its ring): the talking echo starts there
  final double? outer;
  /// the person wears a frame: the frame is the ring, so the seat's own ring is hidden (no gap between them)
  final bool framed;
  final bool speaking;
  final double size;
  final Widget child;
  final bool host;
  @override
  State<SpeakingSeat> createState() => _SpeakingSeatState();
}

class _SpeakingSeatState extends State<SpeakingSeat> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void initState() {
    super.initState();
    if (widget.speaking) _a.repeat();
  }

  @override
  void didUpdateWidget(covariant SpeakingSeat old) {
    super.didUpdateWidget(old);
    if (widget.speaking && !_a.isAnimating) _a.repeat();
    if (!widget.speaking && _a.isAnimating) {
      _a.stop();
      _a.value = 0;
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final box = widget.size + 18;
    return SizedBox(
      width: box,
      height: box,
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, __) => Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          // talking: sound waves spread out from the whole photo (no mic icon).
          // Always one child here, so the photo below keeps its place in the list and is never rebuilt
          // from scratch when someone starts or stops talking (that rebuilt frames/photos many times a second).
          IgnorePointer(
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          if (widget.speaking)
            for (final k in const [0.0, 0.33, 0.66])
              Builder(builder: (_) {
                final t = (_a.value + k) % 1.0;
                final o = widget.outer ?? widget.size + 8;
                final d = o + t * o * .42;
                return IgnorePointer(
                  child: Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        const Color(0xFFFFD36B).withValues(alpha: 0),
                        const Color(0xFFFFD36B).withValues(alpha: (1 - t) * .28),
                        const Color(0xFFFF7AC8).withValues(alpha: (1 - t) * .45),
                      ], stops: const [.55, .85, 1]),
                      border: Border.all(color: const Color(0xFFFFE9A8).withValues(alpha: (1 - t) * .7), width: 1.6),
                    ),
                  ),
                );
              }),
            ]),
          ),
          // the photo and frame stay still while talking (Rezvi: no shaking); only the echo rings move.
          // A bought frame is the seat's edge, so it never gets the ring as well.
          KeyedSubtree(
            key: const ValueKey('photo'),
            child: widget.framed || widget.ring == null
                ? widget.child
                : SeatRing(size: widget.size + 6, colors: widget.ring!, host: widget.host, child: widget.child),
          ),
          if (widget.mic != null) Positioned(right: (box - widget.size - 6) / 2 - 3, bottom: (box - widget.size - 6) / 2 - 3, child: widget.mic!),
        ]),
      ),
    );
  }
}


/// Room admin: a small shield icon at the bottom of their photo (no text).
class _AdminTag extends StatelessWidget {
  const _AdminTag({this.small = false});
  final bool small;
  @override
  Widget build(BuildContext context) => AdminIcon(size: small ? 13 : 16);
}

/// An emoji someone sent: it pops up over the whole photo, wiggles and floats, then fades away.
class EmojiOnPhoto extends StatefulWidget {
  const EmojiOnPhoto({super.key, required this.emoji, required this.size});
  final String emoji;
  final double size;
  @override
  State<EmojiOnPhoto> createState() => _EmojiOnPhotoState();
}

class _EmojiOnPhotoState extends State<EmojiOnPhoto> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.emoji.startsWith('a:')) {
      // a moving emoji plays once over the photo, with its own motion
      return IgnorePointer(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: SvgaView(source: 'assets/svga/emoji/${widget.emoji.substring(2)}.svga', fit: BoxFit.contain),
        ),
      );
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          final pop = t < .15 ? Curves.elasticOut.transform((t / .15).clamp(0.0, 1.0)) : 1.0;
          final fade = t > .85 ? (1 - (t - .85) / .15) : 1.0;
          final wiggle = math.sin(t * math.pi * 10) * .18 * (1 - t);
          final bob = math.sin(t * math.pi * 6) * widget.size * .06;
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: .35 * fade)),
              alignment: Alignment.center,
              child: Transform.translate(
                offset: Offset(0, bob),
                child: Transform.rotate(
                  angle: wiggle,
                  child: Transform.scale(
                    scale: pop * (1 + .08 * math.sin(t * math.pi * 8)),
                    child: Text(widget.emoji, style: TextStyle(fontSize: widget.size * .78, height: 1)),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Live counter under a mic seat: 🎁 coins of gifts received in this room today, and 💎 everything this
/// person has earned from gifts. Both count up on the spot when a gift lands.
class SeatEarnPill extends StatelessWidget {
  const SeatEarnPill({super.key, required this.room, required this.uid});
  final ActiveRoom room;
  final String uid;

  @override
  Widget build(BuildContext context) {
    room.wantEarned(uid);
    return ValueListenableBuilder<Map<String, int>>(
      valueListenable: room.seatCoins,
      builder: (_, coins, __) => ValueListenableBuilder<Map<String, int>>(
        valueListenable: room.seatEarned,
        builder: (_, earned, __) {
          final g = coins[uid] ?? 0;
          final e = earned[uid];
          return Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('🔥', style: TextStyle(fontSize: 9, height: 1.2)),
            const SizedBox(width: 2),
            _Count(g, color: const Color(0xFFFFD166)),
            if (e != null) ...[
              const SizedBox(width: 4),
              const Text('💎', style: TextStyle(fontSize: 8, height: 1.2)),
              const SizedBox(width: 2),
              _Count(e, color: const Color(0xFF9EE7FF)),
            ],
          ]);
        },
      ),
    );
  }
}

/// A number that rolls up to its new value (so a gift landing is seen counting).
class _Count extends StatelessWidget {
  const _Count(this.value, {required this.color});
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value.toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(compact(v.round()), style: jost(9, FontWeight.w800, color, 1.25)),
      );
}
