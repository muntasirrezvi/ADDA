// Ludo, Carrom, Card 29, Rang Cards and Hazari against the computer. These are the screens of the
// approved design themselves (assets/web, made by tools/build_web_games.py): they run on the phone,
// use no coins and never touch the network.
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/api.dart';

class FreeGame extends StatefulWidget {
  const FreeGame({super.key, required this.game});
  final String game; // ludo, carrom, c29, rang, hazari
  @override
  State<FreeGame> createState() => _FreeGameState();
}

class _FreeGameState extends State<FreeGame> {
  late final WebViewController _web;
  bool _ready = false, _left = false;
  final _opened = DateTime.now();

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0D0716))
      ..addJavaScriptChannel('AddaApp', onMessageReceived: (_) => _leave())
      ..setNavigationDelegate(NavigationDelegate(
        // only the pages inside the app may open here
        onNavigationRequest: (r) => r.url.startsWith('http') ? NavigationDecision.prevent : NavigationDecision.navigate,
        onPageFinished: (_) async {
          await _web.runJavaScript("window.addaPlay('${widget.game}')");
          if (mounted) setState(() => _ready = true);
        },
      ))
      ..loadFlutterAsset('assets/web/index.html');
  }

  /// A game played for a minute or more counts for the daily task "Play 1 game".
  @override
  void dispose() {
    if (DateTime.now().difference(_opened) >= const Duration(minutes: 1)) {
      App.i.rpc('task_played').then((_) {}, onError: (_) {});
    }
    super.dispose();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0D0716),
        body: SafeArea(
          child: Stack(children: [
            WebViewWidget(controller: _web),
            if (!_ready) const ColoredBox(color: Color(0xFF0D0716), child: Center(child: CircularProgressIndicator(color: Color(0xFFFFD66B)))),
          ]),
        ),
      );
}
