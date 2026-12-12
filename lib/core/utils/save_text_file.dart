/// `saveTextFile(name, text)`: a download in the browser, the share sheet on a phone.
library;

export 'save_text_file_io.dart' if (dart.library.js_interop) 'save_text_file_web.dart';
