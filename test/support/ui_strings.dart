import 'dart:io';
import 'dart:math' as math;

/// Folders whose screens customers and professionals see. Admin is English-only.
const uiFolders = [
  'lib/features/booking',
  'lib/features/cart',
  'lib/features/customer',
  'lib/features/customer_web',
  'lib/features/home',
  'lib/features/profile',
  'lib/features/worker',
  'lib/core/widgets',
  'lib/features/auth',
];

/// Where a string literal is shown to people: widget text, labels, hints, titles, messages.
/// The label passed first to a row, tile or item builder, e.g. `_buildInfoRow(context, Icons.phone, 'Phone', ...)`,
/// or the hint passed to an input helper, e.g. `_inputDecoration('e.g. 474001')`.
final _helperArgument = RegExp(
  r'''(?:_build\w*(?:Row|Tile|Item|Card|Chip|Header)|_(?:item|row|stat|info|label)\w*|_\w*(?:Decoration|Hint|Field))\(\s*(?:context,\s*)?(?:(?:const\s+)?Icons\.\w+,\s*)?(['"])((?:(?!\1).)*[A-Za-z](?:(?!\1).)*)\1''',
);

final _shown = RegExp(
  r'''(?:\b(?:Text|SelectableText|Tooltip|SnackBar|Tab)\(\s*(?:content:\s*(?:const\s+)?Text\(\s*)?|\b(?:labelText|hintText|helperText|errorText|tooltip|title|subtitle|message|semanticLabel|label|text)\s*:\s*(?:const\s+)?(?:Text\(\s*)?)(['"])((?:(?!\1).)*[A-Za-z](?:(?!\1).)*)\1''',
);

/// A string shown to people, where it is in the code.
class UiString {
  UiString(this.file, this.line, this.text);
  final String file;
  final int line;
  final String text;
  @override
  String toString() => '$file:$line  "$text"';
}

/// Every user-facing string literal written directly in the UI code.
List<UiString> findHardcodedUiStrings() {
  final found = <UiString>[];
  for (final folder in uiFolders) {
    final dir = Directory(folder);
    if (!dir.existsSync()) continue;
    for (final file in dir.listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.contains('/data/') || path.contains('/domain/')) continue;
      // Whole file, so a string on the line after `Text(` is found too
      final source = file.readAsStringSync();
      found.addAll(_findEnglishLiterals(path, source));
      for (final m in [..._shown.allMatches(source), ..._helperArgument.allMatches(source)]) {
        final lineStart = source.lastIndexOf('\n', m.start) + 1;
        final lineEnd = source.indexOf('\n', m.start);
        final lineText = source.substring(lineStart, lineEnd < 0 ? source.length : lineEnd);
        if (lineText.trimLeft().startsWith('//') || lineText.contains('debugPrint(')) continue;
        final text = m.group(2)!;
        if (_dataLiterals[path.split('/').last]?.contains(text) ?? false) continue;
        // Only data in it (a date, a rating): nothing to translate
        if (!RegExp('[A-Za-z]').hasMatch(text.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), ''))) continue;
        // Brand names and bare symbols are the same in every language
        if (RegExp(r'^(FixKaro|UPI|OTP|GST|PIN|SOS|ID|OK|₹?[\d\s.,:%+/-]*|\$\{[^}]*\}|[A-Z]{1,3})$').hasMatch(text.trim())) continue;
        found.add(UiString(path, '\n'.allMatches(source.substring(0, m.start)).length + 1, text));
      }
    }
  }
  // The same string can be matched by more than one rule
  final seen = <String>{};
  return found.where((f) => seen.add(f.toString())).toList();
}

/// Customer, worker and web folders: every English sentence or badge word written in
/// the code must go through tr().
const _sentenceFolders = [
  'lib/features/booking/',
  'lib/features/cart/',
  'lib/features/customer/',
  'lib/features/customer_web/',
  'lib/features/home/',
  'lib/features/profile/',
  'lib/features/support/',
  'lib/core/widgets/',
  'lib/features/worker/',
  'lib/features/auth/',
];

/// English literals that are data, not text on screen: values sent to the server, stored or compared,
/// and text that never reaches the screen. The screen shows each of these translated (a label map or
/// `tr()` next to it). Keyed by file name, so that moving a line does not break it.
const _dataLiterals = <String, Set<String>>{
  // Payment and booking values stored with the booking
  'active_booking_tracking_screen.dart': {
    'Customer cancelled pending payment',
    'Settled in Cash',
    'Cash on Delivery',
    // Name in a notification event; the notification text itself is translated
    'Your worker',
  },
  'bookings_list_view.dart': {'Customer requested cancellation', 'PROCESSING'},
  'booking_summary_screen.dart': {'Payment Failed', 'Paid Online', 'Pending', 'Customer changed the booking before paying'},
  'review_order_screen.dart': {'Payment Failed', 'Paid Online', 'Pending'},
  'customer_web_booking_view.dart': {
    'Paid Online',
    'Pending',
    'Home',
    'Standard Service',
    'Express Service',
    'Customer changed the booking before paying',
  },
  'customer_web_payment_view.dart': {'Paid Online'},
  'customer_web_tracking_view.dart': {'Settled in Cash', 'Cash on Delivery'},
  'select_schedule_screen.dart': {'Custom Slot (\u0000 \u0000, \u0000)', 'Flexible (Anytime that day)'},
  'checkout_screen.dart': {'Custom Slot (\u0000)'},
  // Server codes and the English names sent with a report, claim or review tag
  'booking_tracking_sheet.dart': {
    'DAMAGE',
    'BILLING',
    'OTHER',
    'CONFIRMED',
    'Service Quality Issue',
    'Work Not Fully Completed',
    'Property Damage',
    'Billing/Pricing Issue',
    'Professional Conduct',
    'Other Complaint',
    'Complaint',
  },
  'extra_work_quotes_card.dart': {'PENDING', 'APPROVE', 'REJECT'},
  'reschedule_booking_modal.dart': {'COMPLETED', 'CANCELLED'},
  'rating_review_dialog.dart': {
    'Punctual & On Time',
    'Professional Behavior',
    'Clean & Neat Work',
    'Expert Diagnosis',
    'Transparent Pricing',
    'Polite & Courteous',
  },
  'report_issue_sheet.dart': {
    'Service Quality Issue',
    'Work Not Completed',
    'DAMAGE',
    'Damage or Property Issue',
    'BILLING',
    'Billing / Overcharging',
    'Professional Conduct Issue',
    'OTHER',
    'Other Complaint',
    'Complaint',
    'OPEN',
    'CUSTOMER',
    'Customer reported issue regarding \u0000.',
  },
  'warranty_claim_sheet.dart': {
    'Work Quality Issue / Incomplete Fix',
    'Same Issue Reoccurred',
    'Fitted Component / Part Defect',
    'Follow-Up Inspection Required',
    'Other Quality Concern',
    'OTHER',
  },
  'customer_web_booking_details_modal.dart': {
    'Change of plans / Want to reschedule',
    'Booked by mistake',
    'Technician delayed / Slot inconvenient',
    'Found another repair alternative',
    'Service fee higher than expected',
    'Other reason',
    'Poor Quality',
    'Technician Misconduct',
    'Item Damaged',
    'Work Incomplete',
    'Wrong Service',
  },
  'customer_web_rating_view.dart': {
    'On Time',
    'Clean Work',
    'Polite Specialist',
    'Fast Repair',
    'Great Value',
    'Transparent Pricing',
  },
  'customer_web_support_modal.dart': {
    'Booking & Scheduling',
    'Technician Delay / No Show',
    'Payment, Refunds & Invoices',
    '30-Day Warranty & Rework Claim',
    'Other Service Issue',
  },
  'customer_web_catalog_view.dart': {'All Services', 'Saved Services'},
  'customer_web_chat_view.dart': {'CUSTOMER'},
  // Names saved as the address title or relationship, and the default city
  'address_form_sheet.dart': {'Home'},
  'select_address_screen.dart': {'Myself'},
  'customer_web_address_modal.dart': {'Other'},
  'customer_web_profile_view.dart': {'Gwalior'},
  // Debug-only login, e-mail subjects for support staff, a tag the screen does not show
  'customer_login_screen.dart': {'[DEV] Test Customer', 'CUSTOMER'},
  'customer_support_screen.dart': {'FixKaro Support Request', 'OPEN', 'GENERAL'},
  'profile_screen.dart': {'FixKaro Customer Support'},
  // Server ticket category, and a crash-report reason that never reaches the screen
  'report_problem_sheet.dart': {'TECHNICAL', 'Report a problem failed'},
  'home_screen.dart': {'Verified', 'Upfront'},
  // Worker app: server codes (shown through workerStatusLabel / ticketStatusLabel / a key map) ...
  'cash_upi_earnings_screen.dart': {'PENDING', 'BANK'},
  'worker_activity_view.dart': {'PROCESSED'},
  'worker_certificates_screen.dart': {'PENDING'},
  'worker_earnings_payout_screen.dart': {'REQUESTED', 'PROCESSING', 'PAID', 'FAILED', 'CANCELLED'},
  'worker_earnings_view.dart': {'REQUESTED', 'PROCESSING', 'PAID', 'FAILED', 'CANCELLED'},
  'worker_extra_work_quotes_screen.dart': {'EXECUTED'},
  'worker_incentives_screen.dart': {'CREDITED'},
  'worker_kyc_screen.dart': {'VERIFIED', 'PENDING', 'REJECTED', 'AADHAAR', 'PAN'},
  'worker_material_requests_screen.dart': {'PURCHASED', 'REQUESTED'},
  'worker_referrals_screen.dart': {'ACTIVE'},
  'worker_support_screen.dart': {
    'PAYMENT',
    'ACCOUNT',
    'TECHNICAL',
    'OTHER',
    'LOW',
    'MEDIUM',
    'HIGH',
    'OPEN',
    // Sent to support staff with the ticket
    '[Photo Attachment]: \u0000',
  },
  // ... and values sent to the server or stored as written, with a translated label on screen
  'worker_customer_no_show_screen.dart': {'CALL', 'CHAT', 'Attempted \u0000 contact with customer at doorstep'},
  'worker_dashboard_view.dart': {'Declined by worker'},
  'worker_documents_screen.dart': {'Not Started', 'VERIFIED', 'PENDING', 'PAN', 'Address Proof', 'Bank / Payment Proof', 'Not Uploaded'},
  'worker_earnings_dashboard_screen.dart': {'Last Month', 'Custom Date Range'},
  'worker_task_details_screen.dart': {
    '1. Initial Diagnostic & Client Consultation',
    '2. Safety Inspection & Electrical/Pressure Verification',
    '3. Part / Spare Material Verification & Installation',
    '4. Final Service Performance & Quality Test',
    '5. Work Area Clean-up & Client Sign-off',
    'Customer Unavailable at Address',
    'Address / Gate Access Problem',
    'Specialized Tool / Spare Part Missing',
    'Safety / Worksite Hazard',
    'Price / Scope Dispute with Client',
    'HIGH',
    'Field issue: \u0000 (\u0000)',
    'Declined by specialist',
    'Job completed and verified by client.',
  },
  // Debug builds only: the GPS test booking
  'worker_tasks_view.dart': {'Ensure backend is running.'},
  // Reminders are built in English and Hindi side by side
  'worker_job_reminder_service.dart': {
    '\u0000 starts in \u0000 min',
    '\u0000 starts in \u0000 min — get ready!',
    'Late arrival warning: \u0000 (\u0000 min overdue)',
  },
  // Exception text for the log; the screen shows its own translated message
  'truecaller_wiring.dart': {'Truecaller sign-in was refused'},
  // Image descriptions for the logo: the same in every language
  'fixkaro_logo.dart': {'FixKaro Logo', 'FixKaro Official Logo', 'FixKaro Brand', 'FixKaro Symbol', 'FixKaro App Icon'},
};

/// Lines whose strings are never shown: logs, errors, keys, formats, addresses of the server.
final _dataLine = RegExp(
  r'''^\s*(?:import|export|part)\s|debugPrint\(|\bprint\(|\bthrow\b|\bassert\(|\bKey\(|RegExp\(|DateFormat|\bUri\b|http|\blog\(|Logger|\bkey:|\bsemanticsLabel:\s*tr\(''',
);

/// What comes just before a string that is only compared or looked up, never shown.
final _dataPrefix = RegExp(
  r'''(?:\bcase\s|[=!]=\s*|[\w\]\)]\[\s*|\b(?:contains|startsWith|endsWith|replaceAll|replaceFirst|split|parse|tryParse|containsKey|byName|trim)\(\s*)$''',
);

/// The English after `l10n?.key ??`: the Hindi comes from lib/l10n/app_hi.arb.
final _arbFallback = RegExp(r'''(?:l10n|AppLocalizations\.of\(context\))\?\.\w+\s*\?\?\s*$''');

/// Two English words in a row, with an apostrophe or a symbol like `&` or `/` between them allowed.
final _englishWords = RegExp(r'[A-Za-z]{2,}(?: [&/–-]+)? [A-Za-z]{2,}');

/// A badge or button word on its own: UPPERCASE, or Word... while loading.
final _englishBadge = RegExp(r'^(?:[A-Z]{3,}(?: [A-Z]{2,})*|[A-Z][a-z]+(?:\.\.\.|…))$');

/// A label in front of a value: `'Reason: $reason'`.
final _englishLabel = RegExp('^[A-Z][a-z]{2,}(?: [A-Za-z]{2,})*: ');

/// One capitalised word is only text on screen when it is a ternary branch, a returned label
/// or the first argument of a private widget (`_DetailRow('Amount', ...)`).
final _englishWord = RegExp(r'^[A-Z][a-z]{2,}!?$');
final _wordPrefix = RegExp(r'(?:[?:]|\?\?|\breturn|\b_[A-Z]\w*\()\s*(?:const\s+)?$');

/// The same in every language.
final _sameInEveryLanguage = RegExp(r'^(?:UPI|OTP|GST|PIN|SOS|FAQ|WEB|INR|SMS|KYC|AC|OK|ID)$');

class _Lit {
  _Lit(this.start, this.end, this.text);
  final int start;
  final int end;
  final String text; // interpolations are replaced by \u0000
}

List<UiString> _findEnglishLiterals(String path, String source) {
  if (!_sentenceFolders.any(path.contains)) return const [];
  final literals = <_Lit>[];
  _scanCode(source, 0, literals, false);
  final name = path.split('/').last;
  // The worker voice and button dictionary: each entry holds the English and the Hindi (l10n_test checks both)
  if (name == 'worker_language_voice_service.dart') return const [];
  final found = <UiString>[];
  for (final lit in literals) {
    final text = lit.text;
    if (_sameInEveryLanguage.hasMatch(text)) continue;
    if (_dataLiterals[name]?.contains(text) ?? false) continue;
    final lineStart = source.lastIndexOf('\n', lit.start) + 1;
    final lineEnd = source.indexOf('\n', lit.start);
    final line = source.substring(lineStart, lineEnd < 0 ? source.length : lineEnd);
    final before = source.substring(lineStart, lit.start);
    final isWord = _englishWord.hasMatch(text) && _wordPrefix.hasMatch(before);
    if (!_englishWords.hasMatch(text.replaceAll("'", '')) && !_englishBadge.hasMatch(text) && !_englishLabel.hasMatch(text) && !isWord) continue;
    if (_dataLine.hasMatch(line)) continue;
    if (_dataPrefix.hasMatch(before)) continue;
    if (_arbFallback.hasMatch(source.substring(math.max(0, lit.start - 120), lit.start))) continue;
    // `'Booked by mistake' => tr(...)`: the English is the value being looked up, not shown
    if (RegExp(r'^\s*=>').hasMatch(source.substring(lit.end, math.min(source.length, lit.end + 12)))) continue;
    found.add(UiString(path, '\n'.allMatches(source.substring(0, lit.start)).length + 1, text));
  }
  return found;
}

/// Finds the string literals in Dart code, skipping comments. Fills [out] and returns where it stopped.
int _scanCode(String s, int i, List<_Lit> out, bool inInterpolation) {
  var depth = 0;
  while (i < s.length) {
    final c = s[i];
    if (s.startsWith('//', i)) {
      final end = s.indexOf('\n', i);
      i = end < 0 ? s.length : end;
    } else if (s.startsWith('/*', i)) {
      final end = s.indexOf('*/', i + 2);
      i = end < 0 ? s.length : end + 2;
    } else if (c == "'" || c == '"') {
      final raw = i > 0 && s[i - 1] == 'r' && (i < 2 || !RegExp(r'\w').hasMatch(s[i - 2]));
      i = _scanString(s, i, raw, out);
    } else {
      if (c == '{') depth++;
      if (c == '}') {
        if (inInterpolation && depth == 0) return i + 1;
        depth--;
      }
      i++;
    }
  }
  return i;
}

int _scanString(String s, int start, bool raw, List<_Lit> out) {
  final q = s[start];
  final triple = s.startsWith(q * 3, start);
  final quoteLength = triple ? 3 : 1;
  final buffer = StringBuffer();
  var i = start + quoteLength;
  while (i < s.length) {
    if (s.startsWith(triple ? q * 3 : q, i)) {
      i += quoteLength;
      break;
    }
    if (!triple && s[i] == '\n') break;
    if (!raw && s[i] == r'\' && i + 1 < s.length) {
      buffer.write(s[i + 1] == 'n' ? ' ' : s[i + 1]);
      i += 2;
    } else if (!raw && s[i] == r'$' && i + 1 < s.length && s[i + 1] == '{') {
      buffer.write('\u0000');
      i = _scanCode(s, i + 2, out, true);
    } else if (!raw && s[i] == r'$' && i + 1 < s.length && RegExp(r'[A-Za-z_]').hasMatch(s[i + 1])) {
      buffer.write('\u0000');
      i += 2;
      while (i < s.length && RegExp(r'\w').hasMatch(s[i])) {
        i++;
      }
    } else {
      buffer.write(s[i]);
      i++;
    }
  }
  if (!raw) out.add(_Lit(start, i, buffer.toString()));
  return i;
}
