/// Removes personal data and secrets from text before it goes to crash reporting.
/// Names and addresses are only recognised when labelled (`address: ...`, `"line1": "..."`): one in
/// free text cannot be told from other words, so never put free-text user input into an error message.
String redactPii(String text) {
  var out = text;
  // A crash message needs no more; this also bounds the work the patterns below can do
  if (out.length > _maxLength) {
    out = out.substring(0, _maxLength);
    // Drop the word the cut went through: half a phone number would no longer be recognised
    out = '${out.substring(0, out.lastIndexOf(RegExp(r'[\s,;}]')) + 1)}[truncated]';
  }
  for (final (pattern, replacement) in _rules) {
    out = out.replaceAllMapped(pattern, (m) => replacement(m));
  }
  return out;
}

const _maxLength = 4000;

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
  // "otpCode: 4821", "pin: 4821"
  (
    RegExp(r'''\b(\w*(?:otp|pin|passcode)(?:_?code)?["']?\s*[:=]\s*["']?)\d{4,8}\b''', caseSensitive: false),
    (m) => '${m[1]}[redacted]'
  ),
  // "code: 4821", "code is 4821": OTPs and job PINs are 4 or 6 digits. HTTP statuses (3), Postgres states (5)
  // and error, close and platform exception codes are kept
  (
    RegExp(
        r'''(?<!(?:error|status|exit|response|close)[ _-])(?<!Exception\()'''
        r'''\b(code(?:["']?\s*[:=]\s*["']?|\s+(?:is|was)\s*:?\s*))(?:\d{6}|\d{4})\b''',
        caseSensitive: false),
    (m) => '${m[1]}[redacted]'
  ),
  // "password was hunter2", "PIN is: 4821"; not "password was incorrect" or "pin is null"
  (
    RegExp(
        r'\b((?:password|passcode|pin)\s+(?:is|was)(?:\s*[:=])?\s+)'
        r'(?!(?:incorrect|wrong|invalid|not|too|required|empty|missing|expired|changed|reset|rejected|updated|set|null|undefined|none)\b)'
        r'[^\s,;]+',
        caseSensitive: false),
    (m) => '${m[1]}[redacted]'
  ),
  // Latitude and longitude written as a bare pair. Four decimals or more: layout sizes print with three
  (RegExp(r'(?<![\d.])-?\d{1,2}\.\d{4,}(?:\s*,\s*|\s+)-?\d{1,3}\.\d{4,}(?![\d.])'), (_) => '[location]'),
  // Labelled values. Unquoted ones run to the next `key:` or closing brace, so commas inside an
  // address do not leak the rest of it
  (
    RegExp(
        r'''\b((?:\w*(?:token|password|secret|otp|authorization|address|landmark|street|houseNo|latitude|longitude|lat|lng|pincode|fullName|customerName|workerName|accountNumber|account_number|aadhaar|aadhar|panNumber))|(?:client|recipient|contact|user|first|last|accountHolder|beneficiary)_?name|recipient|addr|flatNo|houseNumber|colony|society|line[12]?|name|city|area|locality|flat|pan|accountNo|ifsc)'''
        r'''(["']?\s*[:=]\s*)'''
        r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\{[^{}]*\}|\[[^\[\]]*\]|(?:(?!,\s*["']?[A-Za-z_]\w*["']?\s*[:=])[^}\n])+)''',
        caseSensitive: false),
    (m) => '${m[1]}${m[2]}[redacted]'
  ),
  // Email addresses and UPI ids
  (RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)*'), (_) => '[email]'),
  // Aadhaar written in groups, PAN, and mobile numbers however they are spaced
  (RegExp(r'(?<!\d)\d{4}[ -]\d{4}[ -]\d{4}(?!\d)'), (_) => '[aadhaar]'),
  (RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b'), (_) => '[pan]'),
  (RegExp(r'(?<!\d)(?:\+?91[\s.-]?)?\(?[6-9](?:[\s.-]?\d){2}\)?(?:[\s.-]?\d){7}(?!\d)'), (_) => '[phone]'),
  (RegExp(r'(?<!\d)\d{10,}(?!\d)'), (_) => '[number]'),
  // Long opaque strings (FCM and refresh tokens)
  (RegExp(r'[A-Za-z0-9_:-]{40,}'), (_) => '[token]'),
];
