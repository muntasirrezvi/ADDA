import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode;

import '../services/api.dart';
import '../theme.dart';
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
  bool _hide = true;
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _remember = true;

  @override
  void initState() {
    super.initState();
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
      // opened from the maintenance screen ("Staff sign in"): go back once signed in
      if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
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

  /// Google / Facebook: opens the sign-in page in the browser, which comes back to the app.
  Future<void> _social(OAuthProvider p) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final p0 = await SharedPreferences.getInstance();
      await p0.setBool(rememberKey, true);
      await db.auth.signInWithOAuth(p, redirectTo: oauthRedirect, authScreenLaunchMode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Forgot password: by email, or by phone (we find the email on that account and send the link there).
  Future<void> _forgot() async {
    final v = (await askText(context, 'Forgot password', hint: 'Your email or phone number', initial: _id.text.trim()))?.trim();
    if (v == null || v.isEmpty || !mounted) return;
    final isEmail = v.contains('@');
    try {
      final r = await App.i.fn('account-help', {'action': 'forgot', if (isEmail) 'email': v else 'phone': v});
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Check your email', style: serif(20)),
          content: Text('We sent a reset link to ${(r as Map)['to'] ?? 'your email'}.\n\nOpen it, choose a new password, then come back and sign in with your email or phone.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: C.gold)))],
        ),
      );
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(-.6, -.8), radius: 1.2, colors: [Color(0xFF2A1F13), C.bg])),
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 48, 24, 24), children: [
            Row(children: [
              Image.asset('assets/brand/logo_icon.webp', width: 64, height: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ShaderMask(shaderCallback: (r) => C.goldGrad.createShader(r), child: Text('Adda', style: serif(48, color: Colors.white))),
                  const Text('Voice rooms, gifts and friends worldwide', style: TextStyle(color: C.mute)),
                ]),
              ),
            ]),
            const SizedBox(height: 36),
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: false, label: Text('Email'), icon: Icon(Icons.mail_outline)), ButtonSegment(value: true, label: Text('Phone'), icon: Icon(Icons.phone_iphone))],
              selected: {_phone},
              onSelectionChanged: (s) => setState(() {
                _phone = s.first;
                _id.clear();
              }),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF3A2E17) : C.card),
                foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.gold : C.mute),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _id,
              keyboardType: _phone ? TextInputType.phone : TextInputType.emailAddress,
              autofillHints: [_phone ? AutofillHints.telephoneNumber : AutofillHints.email],
              decoration: InputDecoration(labelText: _phone ? 'Phone number (with country code)' : 'Email', hintText: _phone ? '+8801712345678' : 'you@example.com', prefixIcon: Icon(_phone ? Icons.phone : Icons.alternate_email)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pw,
              obscureText: _hide,
              onSubmitted: (_) => _login(),
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
              ),
            ),
            Row(children: [
              SizedBox(
                width: 28,
                height: 28,
                child: Checkbox(value: _remember, activeColor: C.gold, checkColor: Colors.black, onChanged: (v) => setState(() => _remember = v ?? true)),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _remember = !_remember),
                  child: const Text('Remember me', style: TextStyle(color: C.text)),
                ),
              ),
              TextButton(onPressed: _forgot, child: const Text('Forgot password?', style: TextStyle(color: C.mute))),
            ]),
            const SizedBox(height: 8),
            GoldButton(label: 'Sign in', busy: _busy, onTap: _login),
            if (App.i.flag('login_google_enabled') || App.i.flag('login_facebook_enabled')) ...[
              const SizedBox(height: 18),
              const Row(children: [
                Expanded(child: Divider(color: C.line)),
                Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('or continue with', style: TextStyle(color: C.mute, fontSize: 12))),
                Expanded(child: Divider(color: C.line)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                if (App.i.flag('login_google_enabled'))
                  Expanded(child: _SocialButton(label: 'Google', mark: 'G', color: const Color(0xFFEA4335), onTap: _busy ? null : () => _social(OAuthProvider.google))),
                if (App.i.flag('login_google_enabled') && App.i.flag('login_facebook_enabled')) const SizedBox(width: 12),
                if (App.i.flag('login_facebook_enabled'))
                  Expanded(child: _SocialButton(label: 'Facebook', mark: 'f', color: const Color(0xFF1877F2), onTap: _busy ? null : () => _social(OAuthProvider.facebook))),
              ]),
            ],
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('New here? ', style: TextStyle(color: C.mute)),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupScreen())),
                child: const Text('Create an account', style: TextStyle(color: C.gold, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 28),
            const LegalLinks(),
          ]),
        ),
      ),
    );
  }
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
    if (!_agree) return toast(context, 'Please accept the Terms of Service to continue', bad: true);
    if (!_adult) return toast(context, 'You must be 18 or older to join Adda', bad: true);
    setState(() => _busy = true);
    try {
      final r = await db.auth.signUp(email: email, password: _pw.text, emailRedirectTo: confirmLanding, data: {'username': name, 'phone': phone, 'country': _country.$2, 'terms_v': '$termsVersion', 'adult': 'true', if (_ref.text.trim().isNotEmpty) 'ref': _ref.text.trim()});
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(controller: _name, maxLength: 20, decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person_outline))),
        const SizedBox(height: 6),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email))),
        const SizedBox(height: 12),
        DropdownButtonFormField<(String, String, String)>(
          value: _country,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Country', prefixIcon: Icon(Icons.public)),
          items: [for (final c in countries) DropdownMenuItem(value: c, child: Text('${c.$2}  ${c.$3}'))],
          onChanged: (v) => setState(() => _country = v ?? _country),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: 'Phone number', prefixText: '${_country.$3} ', helperText: phoneRules[_country.$3] == null ? 'Full number with country code' : 'Mobile number: ${phoneRules[_country.$3]!.$2}', prefixIcon: const Icon(Icons.phone)),
        ),
        const SizedBox(height: 12),
        TextField(controller: _pw, obscureText: true, decoration: const InputDecoration(labelText: 'Password (8+ characters)', prefixIcon: Icon(Icons.lock_outline))),
        const SizedBox(height: 12),
        TextField(
          controller: _ref,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Referral code (optional)', hintText: 'ID of the friend who invited you', prefixIcon: Icon(Icons.card_giftcard)),
        ),
        const SizedBox(height: 8),
        const SizedBox(height: 4),
        Text('Rules of Adda', style: serif(18)),
        const SizedBox(height: 8),
        const TermsRules(),
        const SizedBox(height: 4),
        ConsentBoxes(agree: _agree, adult: _adult, onAgree: (v) => setState(() => _agree = v), onAdult: (v) => setState(() => _adult = v)),
        const SizedBox(height: 12),
        GoldButton(label: 'Create account', busy: _busy, onTap: _agree && _adult ? _signup : null),
        const SizedBox(height: 12),
        const Text('You will sign in with your email or phone number and this password.', textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 12)),
      ]),
    );
  }
}

/// Where Google / Facebook sign-in comes back to (also add it in Supabase → Authentication → URL Configuration → Redirect URLs).
const oauthRedirect = 'app.adda.voice://login-callback';

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.mark, required this.color, this.onTap});
  final String label;
  final String mark;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .55 : 1,
        child: Material(
          color: C.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  child: Text(mark, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, height: 1)),
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
      );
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
