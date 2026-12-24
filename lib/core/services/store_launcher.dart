import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// The download link from remote config, or null when it is missing or not a usable https link.
Uri? parseUpdateUrl(Object? value) {
  final uri = Uri.tryParse(value?.toString().trim() ?? '');
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? uri : null;
}

/// Opens the download link. Returns false when no app could open it.
Future<bool> openUpdateLink(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('openUpdateLink failed: $e');
    return false;
  }
}
