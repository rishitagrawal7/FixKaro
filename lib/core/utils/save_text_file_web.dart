import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<void> saveTextFile(String name, String text, {String mimeType = 'text/csv'}) async {
  // The byte-order mark makes Excel read Hindi names as UTF-8
  final blob = web.Blob(<web.BlobPart>['﻿$text'.toJS].toJS, web.BlobPropertyBag(type: '$mimeType;charset=utf-8'));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.appendChild(link);
  link.click();
  link.remove();
  web.URL.revokeObjectURL(url);
}
