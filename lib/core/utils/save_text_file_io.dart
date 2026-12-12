import 'dart:convert';

import 'package:share_plus/share_plus.dart';

Future<void> saveTextFile(String name, String text, {String mimeType = 'text/csv'}) => SharePlus.instance.share(
      ShareParams(files: [XFile.fromData(utf8.encode(text), mimeType: mimeType, name: name)], fileNameOverrides: [name]),
    );
