/// Mobile number rules per country code: the digits after the code, and how people write it.
const phoneRules = <String, (String, String)>{
  '+880': (r'^1[3-9]\d{8}$', '01XXXXXXXXX (11 digits)'),
  '+91': (r'^[6-9]\d{9}$', '10 digits'),
  '+92': (r'^3\d{9}$', '03XXXXXXXXX'),
  '+977': (r'^9[78]\d{8}$', '98XXXXXXXX'),
  '+94': (r'^7\d{8}$', '07XXXXXXXX'),
  '+966': (r'^5\d{8}$', '05XXXXXXXX'),
  '+971': (r'^5\d{8}$', '05XXXXXXXX'),
  '+974': (r'^[3567]\d{7}$', '8 digits'),
  '+965': (r'^[569]\d{7}$', '8 digits'),
  '+968': (r'^[79]\d{7}$', '8 digits'),
  '+973': (r'^[36]\d{7}$', '8 digits'),
  '+20': (r'^1[0125]\d{8}$', '01XXXXXXXXX'),
  '+962': (r'^7[789]\d{7}$', '07XXXXXXXX'),
  '+964': (r'^7\d{9}$', '07XXXXXXXXX'),
  '+90': (r'^5\d{9}$', '05XXXXXXXXX'),
  '+60': (r'^1\d{8,9}$', '01XXXXXXXX'),
  '+65': (r'^[89]\d{7}$', '8 digits'),
  '+62': (r'^8\d{8,11}$', '08XXXXXXXXX'),
  '+63': (r'^9\d{9}$', '09XXXXXXXXX'),
  '+66': (r'^[689]\d{8}$', '0XXXXXXXXX'),
  '+84': (r'^[35789]\d{8}$', '0XXXXXXXXX'),
  '+61': (r'^4\d{8}$', '04XXXXXXXX'),
  '+81': (r'^[789]0\d{8}$', '0X0XXXXXXXX'),
  '+82': (r'^1\d{8,9}$', '01XXXXXXXXX'),
  '+44': (r'^7\d{9}$', '07XXXXXXXXX'),
  '+1': (r'^[2-9]\d{2}[2-9]\d{6}$', '10 digits'),
  '+39': (r'^3\d{8,9}$', '3XXXXXXXXX'),
};

/// Turns what the person typed into +CCNNN… and checks it really is a mobile number of that country.
/// Returns (number, null) when fine, or (null, the reason) when not.
(String?, String?) checkPhone(String typed, String code) {
  var p = typed.trim().replaceAll(RegExp(r'[\s\-()]'), '');
  if (p.startsWith('00')) p = '+${p.substring(2)}';
  if (!p.startsWith('+')) {
    if (code == '+') return (null, 'Type your number with the country code, like +8801712345678');
    p = code + p.replaceFirst(RegExp(r'^0+'), '');
  }
  if (!RegExp(r'^\+\d{8,15}$').hasMatch(p)) return (null, 'Enter a real mobile number');
  // the longest matching country code wins (+880 before +88…)
  final codes = phoneRules.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final c in codes) {
    if (p.startsWith(c)) {
      final rest = p.substring(c.length);
      final (re, how) = phoneRules[c]!;
      return RegExp(re).hasMatch(rest) ? (p, null) : (null, 'That is not a valid mobile number for this country ($how)');
    }
  }
  return (p, null);
}

/// throw-away mailboxes that can't be used to sign up
const disposableDomains = {
  'mailinator.com', 'guerrillamail.com', 'guerrillamail.net', '10minutemail.com', 'temp-mail.org', 'tempmail.com', 'yopmail.com',
  'trashmail.com', 'sharklasers.com', 'getnada.com', 'dispostable.com', 'maildrop.cc', 'fakeinbox.com', 'throwawaymail.com',
  'tempmail.net', 'emailondeck.com', 'mohmal.com', 'mintemail.com', 'moakt.com', 'tempail.com', 'burnermail.io', 'mailnesia.com',
};
