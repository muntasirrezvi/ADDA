// The "suspended" and "being upgraded" pages of the approved design.
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/motion.dart';
import '../ui/kit.dart' show panel;
import '../ui/tokens.dart';
import '../widgets/common.dart' show sendAppeal;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class _Notice extends StatelessWidget {
  const _Notice({required this.art, required this.title, required this.text, this.children = const []});
  final String art, title, text;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: AuthBg(
          child: Center(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(20), children: [
              Center(child: Bob(child: Image.asset('assets/ui/$art.webp', width: 150, height: 150))),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: cinzel(24, U.ink, 1.3)),
              const SizedBox(height: 10),
              Text(text, textAlign: TextAlign.center, style: jost(13.5, FontWeight.w500, U.mute)),
              const SizedBox(height: 18),
              ...children,
            ]),
          ),
        ),
      );
}

class BannedScreen extends StatefulWidget {
  const BannedScreen({super.key, required this.until, this.onEnded});
  final DateTime until;
  final VoidCallback? onEnded;
  @override
  State<BannedScreen> createState() => _BannedScreenState();
}

class _BannedScreenState extends State<BannedScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.until.isBefore(DateTime.now())) widget.onEnded?.call();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Widget _box(int v, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: glass(14),
          child: Column(children: [Text(v.toString().padLeft(2, '0'), style: cinzel(22, U.ink, 1.2)), Text(l, style: jost(10, FontWeight.w700, U.mute))]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    var left = widget.until.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final end = widget.until.toLocal();
    // a ban of years is permanent: a countdown would mean nothing
    final forever = left.inDays > 3000;
    return _Notice(art: 'mm-gavel', title: "You can't use Adda right now", text: 'Your account was suspended for breaking the community rules. You can still send an appeal.', children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: panel(20),
        child: Column(children: [
          Row(children: [
            Text('Time left', style: jost(13, FontWeight.w800)),
            const Spacer(),
            Text(forever ? 'Permanent' : 'Ends ${_months[end.month - 1]} ${end.day}, ${TimeOfDay.fromDateTime(end).format(context)}', style: jost(11, FontWeight.w500, U.mute)),
          ]),
          if (!forever) ...[
            const SizedBox(height: 10),
            Row(children: [_box(left.inDays, 'DAYS'), _box(left.inHours % 24, 'HRS'), _box(left.inMinutes % 60, 'MIN'), _box(left.inSeconds % 60, 'SEC')]),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      AuthButton('Send an appeal', onTap: () => sendAppeal(context)),
      TextButton(onPressed: () => App.i.signOut(), child: const Text('Sign out', style: TextStyle(color: C.mute))),
    ]);
  }
}

class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key});
  @override
  Widget build(BuildContext context) => const _Notice(
        art: 'mm-tools',
        title: "We're making Adda better",
        text: 'Adda is taking a short break for an update. Your coins, frames and friends are safe.',
      );
}
