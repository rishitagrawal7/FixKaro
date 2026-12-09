import 'dart:io';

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
];

/// Where a string literal is shown to people: widget text, labels, hints, titles, messages.
/// The label passed first to a row, tile or item builder, e.g. `_buildInfoRow(context, Icons.phone, 'Phone', ...)`.
final _helperArgument = RegExp(
  r'''(?:_build\w*(?:Row|Tile|Item|Card|Chip|Header)|_(?:item|row|stat|info|label)\w*)\(\s*(?:context,\s*)?(?:(?:const\s+)?Icons\.\w+,\s*)?(['"])((?:(?!\1).)*[A-Za-z](?:(?!\1).)*)\1''',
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
      for (final m in [..._shown.allMatches(source), ..._helperArgument.allMatches(source)]) {
        final lineStart = source.lastIndexOf('\n', m.start) + 1;
        final lineEnd = source.indexOf('\n', m.start);
        final lineText = source.substring(lineStart, lineEnd < 0 ? source.length : lineEnd);
        if (lineText.trimLeft().startsWith('//') || lineText.contains('debugPrint(')) continue;
        final text = m.group(2)!;
        // Only data in it (a date, a rating): nothing to translate
        if (!RegExp('[A-Za-z]').hasMatch(text.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), ''))) continue;
        // Brand names and bare symbols are the same in every language
        if (RegExp(r'^(FixKaro|UPI|OTP|GST|PIN|SOS|ID|OK|₹?[\d\s.,:%+/-]*|\$\{[^}]*\}|[A-Z]{1,3})$').hasMatch(text.trim())) continue;
        found.add(UiString(path, '\n'.allMatches(source.substring(0, m.start)).length + 1, text));
      }
    }
  }
  return found;
}
