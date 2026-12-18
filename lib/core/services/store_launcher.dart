import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens this app's Play Store page so a person who must update can do it in one tap.
/// Returns false when no store app or browser could be opened.
Future<bool> openStoreListing(String packageId) async {
  final targets = <Uri>[
    Uri.parse('market://details?id=$packageId'),
    Uri.parse('https://play.google.com/store/apps/details?id=$packageId'),
  ];
  for (final uri in targets) {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return true;
    } catch (e) {
      debugPrint('openStoreListing: $uri failed: $e');
    }
  }
  return false;
}
