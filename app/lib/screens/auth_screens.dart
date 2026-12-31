import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/api.dart';
import '../theme.dart';
import '../ui/auth_kit.dart';
import '../ui/kit.dart';
import '../ui/page_kit.dart' show Seg;
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../services/phone_rules.dart';
import 'legal_screen.dart';
import 'terms_consent.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _phone = false;
  bool _busy = false;
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _remember = true;

  @override
  void initState() {
    super.initState();
    App.i.loadSettings().then((_) {
      if (mounted) setState(() {});
    });
    _loadRemembered();
  }

  Future<void> _loadRemembered() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _remember = p.getBool(rememberKey) ?? true;
      final id = p.getString('remember_id');
      if (_remember && id != null && id.isNotEmpty) {
        _phone = p.getBool('remember_phone') ?? false;
        _id.text = id;
      }
    });
  }

  Future<void> _saveRemembered(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(rememberKey, _remember);
    if (_remember) {
      await p.setString('remember_id', id);
      await p.setBool('remember_phone', _phone);
    } else {
      await p.remove('remember_id');
      await p.remove('remember_phone');
    }
  }

  Future<void> _login() async {
    final id = _id.text.trim();
    if (id.isEmpty || _pw.text.isEmpty) return toast(context, 'Enter your ${_phone ? 'phone number' : 'email'} and password', bad: true);
    setState(() => _busy = true);
    try {
      await _saveRemembered(id);
      if (_phone) {
        final r = await App.i.fn('login-phone', {'phone': id, 'password': _pw.text});
        final refresh = (r as Map)['refresh_token'] as String?;
        if (refresh == null) throw Exception('Wrong phone number or password');
        await db.auth.setSession(refresh);
      } else {
        await db.auth.signInWithPassword(email: id, password: _pw.text);
      }
    } catch (e) {
      // right password, but the email was never confirmed: explain and offer a fresh link
      String? unconfirmed;
      if (e is AuthException && (e.code == 'email_not_confirmed' || e.message.toLowerCase().contains('not confirmed'))) unconfirmed = id;
      if (e is FunctionException && e.details is Map && (e.details as Map)['unconfirmed'] == true) unconfirmed = (e.details as Map)['email']?.toString();
      if (unconfirmed != null) {
        if (mounted) setState(() => _busy = false);
        if (mounted) await confirmEmailDialog(context, unconfirmed);
        return;
      }
      if (mounted) toast(context, e is FunctionException ? 'Wrong phone number or password' : errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _social(OAuthProvider p) async {
    try {
      await db.auth.signInWithOAuth(p, redirectTo: 'adda://login', authScreenLaunchMode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Widget _link(String text, VoidCallback onTap, {double size = 13}) => Tap(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(text, style: jost(size, FontWeight.w700, U.gold))));

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final k = ((h - 540) / 300).clamp(.55, 1.0).toDouble();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBg(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), children: [
          Center(child: MicOrbit(scale: k)),
          const SizedBox(height: 12),
          Center(
            child: ShaderMask(
              shaderCallback: (r) => cssGradient(180, const [Color(0xFFFFF4D1), U.gold, Color(0xFF9C6A24)]).createShader(r),
              child: Text('Adda', style: cinzel(64, Colors.white, 1)),
            ),
          ),
          const SizedBox(height: 4),
          Text('Voice rooms, gifts and friends worldwide', textAlign: TextAlign.center, style: jost(15, FontWeight.w400, U.mute)),
          const SizedBox(height: 20),
          AuthSeg(
            labels: const ['Email', 'Phone'],
            index: _phone ? 1 : 0,
            onChanged: (i) => setState(() {
              _phone = i == 1;
              _id.clear();
            }),
          ),
          const SizedBox(height: 12),
          AuthField(
            controller: _id,
            icon: _phone ? Icons.phone_iphone : Icons.mail_outline,
            hint: _phone ? '+8801712345678' : 'Email address',
            keyboard: _phone ? TextInputType.phone : TextInputType.emailAddress,
            autofill: [_phone ? AutofillHints.telephoneNumber : AutofillHints.email],
          ),
          const SizedBox(height: 12),
          AuthField(controller: _pw, icon: Icons.lock_outline, hint: 'Password', password: true, onSubmitted: (_) => _login()),
          const SizedBox(height: 10),
          Row(children: [
            Tap(
              onTap: () => setState(() => _remember = !_remember),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                TickBox(_remember),
                const SizedBox(width: 8),
                Text('Remember me', style: jost(13, FontWeight.w400, U.mute)),
              ]),
            ),
            const Spacer(),
            _link('Forgot password?', _forgot),
          ]),
          const SizedBox(height: 12),
          AuthButton('Sign in', busy: _busy, onTap: _login),
          for (final s in const [(OAuthProvider.google, 'login_google', 'Continue with Google', Icons.g_mobiledata), (OAuthProvider.facebook, 'login_facebook', 'Continue with Facebook', Icons.facebook)])
            if (App.i.feature(s.$2)) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: U.ink, side: const BorderSide(color: Color(0x33FFFFFF))),
                onPressed: () => _social(s.$1),
                icon: Icon(s.$4, size: 26),
                label: Text(s.$3, style: jost(14, FontWeight.w700)),
              ),
            ],
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('New here? ', style: jost(13, FontWeight.w400, U.mute)),
            _link('Create an account', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupScreen()))),
          ]),
          const SizedBox(height: 14),
          Text('18+ only. By continuing you agree to the Terms and Privacy Policy.', textAlign: TextAlign.center, style: jost(11, FontWeight.w400, U.mute)),
          const LegalLinks(),
        ]),
      ),
    );
  }

  /// Forgot password: by email, or by phone (we find the email on that account and send the link there).
  void _forgot() => Navigator.push(context, MaterialPageRoute(builder: (_) => ForgotScreen(initial: _id.text.trim())));
}

const countries = [
  ('BD', 'Bangladesh', '+880'), ('IN', 'India', '+91'), ('PK', 'Pakistan', '+92'), ('NP', 'Nepal', '+977'), ('LK', 'Sri Lanka', '+94'),
  ('SA', 'Saudi Arabia', '+966'), ('AE', 'UAE', '+971'), ('QA', 'Qatar', '+974'), ('KW', 'Kuwait', '+965'), ('OM', 'Oman', '+968'),
  ('BH', 'Bahrain', '+973'), ('EG', 'Egypt', '+20'), ('JO', 'Jordan', '+962'), ('IQ', 'Iraq', '+964'), ('TR', 'Türkiye', '+90'),
  ('MY', 'Malaysia', '+60'), ('SG', 'Singapore', '+65'), ('ID', 'Indonesia', '+62'), ('PH', 'Philippines', '+63'), ('TH', 'Thailand', '+66'),
  ('VN', 'Vietnam', '+84'), ('AU', 'Australia', '+61'), ('JP', 'Japan', '+81'), ('KR', 'South Korea', '+82'), ('GB', 'United Kingdom', '+44'),
  ('US', 'United States', '+1'), ('CA', 'Canada', '+1'), ('IT', 'Italy', '+39'), ('OTHER', 'Other', '+'),
];

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  final _ref = TextEditingController();
  var _country = countries.first;
  String? _gender;
  bool _busy = false;
  bool _agree = false;
  bool _adult = false;

  Future<void> _signup() async {
    final name = _name.text.trim();
    final email = _email.text.trim();
    var phone = _phone.text.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (name.length < 3 || name.length > 20) return toast(context, 'Username must be 3 to 20 characters', bad: true);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) return toast(context, 'Enter a valid email', bad: true);
    if (phone.length < 6) return toast(context, 'Enter your phone number', bad: true);
    final (okPhone, why) = checkPhone(phone, _country.$3);
    if (okPhone == null) return toast(context, why!, bad: true);
    phone = okPhone;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[a-zA-Z]{2,}$').hasMatch(email)) return toast(context, 'Enter a real email address', bad: true);
    if (disposableDomains.contains(email.split('@').last.toLowerCase())) return toast(context, 'Throw-away emails are not allowed. Use your real email.', bad: true);
    if (_pw.text.length < 8) return toast(context, 'Password must be at least 8 characters', bad: true);
    if (_gender == null) return toast(context, 'Choose Male or Female', bad: true);
    if (!_agree) return toast(context, 'Please accept the Terms of Service to continue', bad: true);
    if (!_adult) return toast(context, 'You must be 18 or older to join Adda', bad: true);
    setState(() => _busy = true);
    try {
      final r = await db.auth.signUp(email: email, password: _pw.text, emailRedirectTo: confirmLanding, data: {'username': name, 'phone': phone, 'country': _country.$2, 'gender': _gender, 'terms_v': '$termsVersion', 'adult': 'true', if (_ref.text.trim().isNotEmpty) 'ref': _ref.text.trim()});
      if (!mounted) return;
      if (r.session == null) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Check your email', style: serif(20)),
            content: Text('We sent a link to $email. Open it to activate your account, then sign in with your email or phone and password.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
          ),
        );
        if (mounted) Navigator.pop(context);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      final msg = errText(e);
      if (mounted) {
        toast(context, msg.contains('profile_private_phone_key') || msg.toLowerCase().contains('duplicate') ? 'This phone number already has an account' : msg.toLowerCase().contains('database error') ? 'Use a real mobile number for your country and a real email' : msg, bad: true);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 16, 2, 8), child: Text(t, style: jost(12, FontWeight.w700, const Color(0xFFE9DFCC))));

  Widget _check(bool on, ValueChanged<bool> set, Widget label) => Tap(
        onTap: () => setState(() => set(!on)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [TickBox(on), const SizedBox(width: 10), Expanded(child: label)]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBg(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
          const AuthHeader('Create account'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: cssGradient(135, const [Color(0xE63A2410), Color(0xE6140D1A)]),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: const Color(0x22FFFFFF)),
              boxShadow: const [BoxShadow(color: Color(0x66E8C47C), blurRadius: 30, offset: Offset(0, 16), spreadRadius: -18)],
            ),
            child: Row(children: [
              Image.asset('assets/ui/a-gift.webp', width: 76, height: 76),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('WELCOME GIFT', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
                  Text('Free coins', style: cinzel(20, U.ink, 1.3)),
                  Text('Added when you join', style: jost(11, FontWeight.w400, const Color(0xFFD9CDB5))),
                ]),
              ),
            ]),
          ),
          _label('Name'),
          AuthField(controller: _name, hint: 'Your name', maxLength: 20, height: 52),
          _label('Gender'),
          Seg(const ['Male', 'Female'], index: const ['male', 'female'].indexOf(_gender ?? ''), onChanged: (i) => setState(() => _gender = const ['male', 'female'][i])),
          Padding(padding: const EdgeInsets.fromLTRB(2, 6, 2, 0), child: Text('You can change it only once later.', style: jost(11, FontWeight.w400, U.mute))),
          _label('Email'),
          AuthField(controller: _email, hint: 'you@mail.com', keyboard: TextInputType.emailAddress, height: 52),
          _label('Country'),
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: glass(16),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<(String, String, String)>(
                value: _country,
                isExpanded: true,
                dropdownColor: const Color(0xFF1B0F30),
                style: jost(16),
                items: [for (final c in countries) DropdownMenuItem(value: c, child: Text('${c.$2}  ${c.$3}'))],
                onChanged: (v) => setState(() => _country = v ?? _country),
              ),
            ),
          ),
          _label('Phone number'),
          AuthField(controller: _phone, hint: phoneRules[_country.$3]?.$2 ?? 'Full number with country code', keyboard: TextInputType.phone, height: 52, prefix: Text(_country.$3, style: jost(16, FontWeight.w700, U.gold))),
          _label('Password'),
          AuthField(controller: _pw, hint: 'At least 8 characters', password: true, height: 52),
          _label('Referral code (optional)'),
          AuthField(controller: _ref, hint: 'ID of the friend who invited you', keyboard: TextInputType.number, height: 52),
          _label('Rules of Adda'),
          const TermsRules(),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: panel(24),
            child: Column(children: [
              _check(
                _agree,
                (v) => _agree = v,
                Text.rich(TextSpan(style: jost(13, FontWeight.w400, const Color(0xFFE9DFCC)), children: [
                  const TextSpan(text: 'I agree to the Adda '),
                  TextSpan(text: 'Terms', style: jost(13, FontWeight.w700, U.gold)),
                  const TextSpan(text: ' and '),
                  TextSpan(text: 'Privacy Policy', style: jost(13, FontWeight.w700, U.gold)),
                ])),
              ),
              _check(
                _adult,
                (v) => _adult = v,
                Row(children: [
                  Image.asset('assets/ui/a-shield18.webp', width: 26, height: 26),
                  const SizedBox(width: 8),
                  Flexible(child: Text('I am 18 years or older', style: jost(13, FontWeight.w400, const Color(0xFFE9DFCC)))),
                ]),
              ),
            ]),
          ),
          const LegalLinks(),
          const SizedBox(height: 8),
          AuthButton('Create account', busy: _busy, onTap: _agree && _adult ? _signup : null),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Have an account? ', style: jost(13, FontWeight.w400, U.mute)),
            Tap(onTap: () => Navigator.pop(context), child: Text('Sign in', style: jost(13, FontWeight.w700, U.gold))),
          ]),
        ]),
      ),
    );
  }
}

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key, this.initial = ''});
  final String initial;
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  late final _id = TextEditingController(text: widget.initial);
  final _code = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _busy = false;
  String? _sentTo;

  Map<String, dynamic> get _who {
    final v = _id.text.trim();
    return {if (v.contains('@')) 'email': v else 'phone': v};
  }

  Future<void> _reset() async {
    if (_code.text.trim().length < 6) return toast(context, 'Enter the code from the email', bad: true);
    if (_pw.text.length < 8) return toast(context, 'The new password must be at least 8 characters', bad: true);
    if (_pw.text != _pw2.text) return toast(context, 'The two passwords are not the same', bad: true);
    setState(() => _busy = true);
    try {
      await App.i.fn('account-help', {'action': 'reset_code', ..._who, 'code': _code.text.trim(), 'password': _pw.text});
      if (!mounted) return;
      toast(context, 'Password changed. Sign in with the new one.');
      Navigator.pop(context);
      return;
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    final v = _id.text.trim();
    if (v.isEmpty) return toast(context, 'Enter your email or phone number', bad: true);
    setState(() => _busy = true);
    try {
      final r = await App.i.fn('account-help', {'action': 'forgot', ..._who});
      if (mounted) setState(() => _sentTo = '${(r as Map)['to'] ?? 'your email'}');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBg(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
          const AuthHeader('Reset password'),
          Row(children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: Container(height: 5, decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), gradient: i == 0 || sent ? U.gg : null, color: i == 0 || sent ? null : const Color(0x18FFFFFF)))),
            ],
          ]),
          const SizedBox(height: 14),
          AuthArt(sent ? 'assets/ui/a-shield.webp' : 'assets/ui/a-lock.webp', color: sent ? const Color(0xFF2EE6C5) : U.gold),
          const SizedBox(height: 10),
          Text(sent ? 'Check your email' : 'Forgot your password?', textAlign: TextAlign.center, style: cinzel(24, U.ink, 1.2)),
          const SizedBox(height: 6),
          Text(
            sent ? 'We sent a code to $_sentTo. Type it here with your new password.' : 'Enter the email or phone number you used to sign up.',
            textAlign: TextAlign.center,
            style: jost(13, FontWeight.w400, U.mute, 1.5),
          ),
          const SizedBox(height: 18),
          if (!sent) AuthField(controller: _id, hint: '01XXXXXXXXX or you@mail.com', height: 52, onSubmitted: (_) => _send()),
          const SizedBox(height: 16),
          if (sent) ...[
            AuthField(controller: _code, hint: 'Code from the email', height: 52, keyboard: TextInputType.number, maxLength: 10),
            const SizedBox(height: 10),
            AuthField(controller: _pw, hint: 'New password (8+ characters)', height: 52, password: true),
            const SizedBox(height: 10),
            AuthField(controller: _pw2, hint: 'New password again', height: 52, password: true, onSubmitted: (_) => _reset()),
            const SizedBox(height: 16),
          ],
          AuthButton(sent ? 'Set new password' : 'Send code', busy: _busy, onTap: sent ? _reset : _send),
          if (sent)
            TextButton(onPressed: _busy ? null : _send, child: Text('Send the code again', style: jost(13, FontWeight.w600, U.gold))),
        ]),
      ),
    );
  }
}

/// Key for the "Remember me" choice. When it is false the app signs out on the next cold start.
const rememberKey = 'remember_me';

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton(onPressed: () => LegalScreen.open(context), child: const Text('Privacy Policy', style: TextStyle(color: C.mute, fontSize: 12))),
        const Text('·', style: TextStyle(color: C.mute)),
        TextButton(onPressed: () => LegalScreen.open(context, terms: true), child: const Text('Terms of Service', style: TextStyle(color: C.mute, fontSize: 12))),
      ]);
}


/// Where the link in the confirmation email lands (a small "you're verified" page).
const confirmLanding = 'https://muntasirrezvi.github.io/ADDA/verified.html';

/// "Confirm your email first" with a button to send the link again.
Future<void> confirmEmailDialog(BuildContext context, String email) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      var sending = false;
      return StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Confirm your email', style: serif(20)),
          content: Text('Your account is not active yet. Open the link we sent to $email, then sign in again.\n\nNo email? Check spam, or send a new link.'),
          actions: [
            TextButton(
              onPressed: sending
                  ? null
                  : () async {
                      set(() => sending = true);
                      try {
                        await db.auth.resend(type: OtpType.signup, email: email, emailRedirectTo: confirmLanding);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) toast(context, 'New link sent to $email');
                      } catch (e) {
                        set(() => sending = false);
                        if (context.mounted) toast(context, errText(e), bad: true);
                      }
                    },
              child: const Text('Send new link'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold))),
          ],
        ),
      );
    },
  );
}
