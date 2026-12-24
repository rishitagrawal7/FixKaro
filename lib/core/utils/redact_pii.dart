/// Removes personal data and secrets from text before it goes to crash reporting.
/// Addresses are only recognised when labelled (`address: ...`, `"line1": "..."`), so never
/// put free-text user input into an error message.
String redactPii(String text) {
  var out = text;
  for (final (pattern, replacement) in _rules) {
    out = out.replaceAllMapped(pattern, (m) => replacement(m));
  }
  return out;
}

final List<(RegExp, String Function(Match))> _rules = [
  // Query strings carry signed-URL signatures, tokens and search text
  (RegExp(r'\?[^\s"<>]*='
      r'[^\s"<>]*'), (_) => '?[redacted]'),
  (RegExp(r'\bBearer\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false), (_) => 'Bearer [token]'),
  (RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+'), (_) => '[token]'),
  (RegExp(r'\bLatLng\([^)]*\)'), (_) => 'LatLng([redacted])'),
  // "OTP is 4821"
  (
    RegExp(r'\b(otp|one[- ]time (?:password|code))((?:\s+(?:is|was|code))*[\s:=-]+)\d{4,8}\b', caseSensitive: false),
    (m) => '${m[1]}${m[2]}[redacted]'
  ),
  // Labelled values. Unquoted ones run to the next `key:` or closing brace, so commas inside an
  // address do not leak the rest of it
  (
    RegExp(
        r'''\b((?:\w*(?:token|password|secret|otp|authorization|address|landmark|street|houseNo|latitude|longitude|lat|lng|pincode|fullName|customerName|workerName|accountNumber|account_number|aadhaar|aadhar|panNumber))|line[12]?|name|city|area|locality|flat|pan|accountNo|ifsc)'''
        r'''(["']?\s*[:=]\s*)'''
        r'''("[^"]*"|'[^']*'|\{[^{}]*\}|\[[^\[\]]*\]|(?:(?!,\s*["']?[A-Za-z_]\w*["']?\s*[:=])[^}\n])+)''',
        caseSensitive: false),
    (m) => '${m[1]}${m[2]}[redacted]'
  ),
  // Email addresses and UPI ids
  (RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)*'), (_) => '[email]'),
  // Aadhaar written in groups, PAN, and mobile numbers however they are spaced
  (RegExp(r'(?<!\d)\d{4}[ -]\d{4}[ -]\d{4}(?!\d)'), (_) => '[aadhaar]'),
  (RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b'), (_) => '[pan]'),
  (RegExp(r'(?<!\d)(?:\+?91[\s-]?)?[6-9](?:[\s-]?\d){9}(?!\d)'), (_) => '[phone]'),
  (RegExp(r'(?<!\d)\d{10,}(?!\d)'), (_) => '[number]'),
  // Long opaque strings (FCM and refresh tokens)
  (RegExp(r'[A-Za-z0-9_:-]{40,}'), (_) => '[token]'),
];
