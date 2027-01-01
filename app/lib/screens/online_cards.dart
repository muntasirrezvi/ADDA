// Rang Cards, Card 29 and Hazari with people in the room. The server deals, checks every move and keeps the other hands
// secret; this screen draws the table from the approved design with what the server lets this player see.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'games_kit.dart';

class OnlineCards extends StatefulWidget {
  const OnlineCards({super.key, required this.gameId, this.kind = 'rang'});
  final int gameId;
  final String kind; // rang, c29, hazari
  @override
  State<OnlineCards> createState() => _OnlineCardsState();
}

class _OnlineCardsState extends State<OnlineCards> {
  late final WebViewController _web;
  Timer? _poll;
  Map<String, dynamic>? _row, _view;
  bool _ready = false, _busy = false;
  int _sent = -1;

  bool get _rang => widget.kind == 'rang';
  String get _title => const {'c29': 'Card 29', 'hazari': 'Hazari'}[widget.kind] ?? 'Rang Cards';
  // Rang Cards has its own server functions; Card 29 and Hazari share one set
  String _fn(String what) => '${_rang ? 'rang' : 'card'}_$what';
  String get _js => _rang ? 'window.rcOnline' : 'window.ctOnline';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0D0716))
      ..addJavaScriptChannel('AddaApp', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => r.url.startsWith('http') ? NavigationDecision.prevent : NavigationDecision.navigate,
        onPageFinished: (_) {
          _ready = true;
          _sent = -1;
          _push();
        },
      ))
      ..loadFlutterAsset('assets/web/index.html');
    _tick();
    _poll = Timer.periodic(const Duration(milliseconds: 1000), (_) => _tick());
    // another player's move arrives at once; the timer above only covers a dropped connection
    _ch = db
        .channel('cards:${widget.gameId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'room_games',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: widget.gameId),
          callback: (_) => _tick(),
        )
        .subscribe();
  }

  RealtimeChannel? _ch;
  bool _again = false;

  @override
  void dispose() {
    _poll?.cancel();
    if (_ch != null) db.removeChannel(_ch!);
    super.dispose();
  }

  bool get _mine => List<String>.from(_row?['players'] as List? ?? const []).contains(myId);

  Future<void> _tick() async {
    if (_busy) {
      _again = true; // something changed while we were asking: ask once more
      return;
    }
    _busy = true;
    try {
      if (_view == null || _view!['status'] == 'waiting') {
        final r = await db.from('room_games').select().eq('id', widget.gameId).maybeSingle();
        _row = r == null ? null : Map<String, dynamic>.from(r);
        if (_row != null) await Profiles.load(List<String>.from(_row!['players'] as List? ?? const []));
      }
      if (_mine && _view?['status'] != 'done') {
        _view = Map<String, dynamic>.from(await App.i.rpc(_fn('sync'), {'p_id': widget.gameId}) as Map);
        _push();
      }
    } catch (_) {
      // a missed poll is made up by the next one
    } finally {
      _busy = false;
      if (mounted) setState(() {});
      if (_again && mounted) {
        _again = false;
        unawaited(_tick());
      }
    }
  }

  void _push() {
    final v = _view;
    if (!_ready || v == null || v['hand'] == null) return;
    final seq = (v['seq'] as num).toInt();
    if (seq == _sent) return;
    _sent = seq;
    _web.runJavaScript('$_js(${jsonEncode(v)})');
  }

  Future<void> _onMessage(String m) async {
    if (!mounted) return;
    if (!m.startsWith('{')) {
      Navigator.pop(context);
      return;
    }
    final move = jsonDecode(m) as Map<String, dynamic>;
    if (move['t'] == 'close') {
      Navigator.pop(context);
      return;
    }
    try {
      _view = Map<String, dynamic>.from(await App.i.rpc(_fn('act'), {'p_id': widget.gameId, 'p_move': move}) as Map);
      _push();
    } catch (e) {
      _sent = -1;
      await _web.runJavaScript('$_js(${jsonEncode({'error': errText(e)})})');
      _push();
    }
  }

  Future<void> _do(String fn) async {
    try {
      await App.i.rpc(fn, {'p_id': widget.gameId});
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
      return;
    }
    if (fn == _fn('leave') && mounted) {
      Navigator.pop(context);
      return;
    }
    await _tick();
  }

  Widget _lobby() {
    final row = _row;
    if (row == null) return const Center(child: CircularProgressIndicator(color: C.gold));
    final players = List<String>.from(row['players'] as List? ?? const []);
    final status = row['status'] as String;
    final host = row['host_id'] == myId;
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: art(const {'c29': 'g-gm-c-29', 'hazari': 'g-gm-c-hazari'}[widget.kind] ?? 'ace_A', size: 110)),
            const SizedBox(height: 12),
            Text(status == 'waiting' ? 'Waiting for players · ${players.length}/4' : status == 'playing' ? 'This game has already started' : 'This table is closed', textAlign: TextAlign.center, style: serif(18)),
            const SizedBox(height: 14),
            for (var i = 0; i < 4; i++)
              ListTile(
                leading: i < players.length ? Avatar(profile: Profiles.get(players[i]), size: 40) : const CircleAvatar(child: Icon(Icons.smart_toy_outlined)),
                title: Text(i < players.length ? '${Profiles.get(players[i])?['username'] ?? 'Player'}' : 'Computer (until someone joins)'),
              ),
            const SizedBox(height: 14),
            if (status == 'waiting' && !_mine) PressButton(label: 'JOIN', onTap: () => _do(_fn('join'))),
            if (status == 'waiting' && host) PressButton(label: 'START', onTap: () => _do(_fn('start'))),
            if (status == 'waiting' && _mine) TextButton(onPressed: () => _do(_fn('leave')), child: Text(host ? 'Close table' : 'Leave table')),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playing = _view?['hand'] != null;
    return Stack(children: [
      // the table loads behind the lobby, so it is ready when the game starts
      Scaffold(backgroundColor: const Color(0xFF0D0716), body: SafeArea(child: WebViewWidget(controller: _web))),
      if (!playing) Positioned.fill(child: _lobby()),
    ]);
  }
}
