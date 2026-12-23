import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../features/profile/presentation/legal_pages.dart';
import '../services/localization_service.dart';
import '../services/storage_service.dart';

/// Privacy-policy and terms links, shown on sign-in screens and in settings (PV-03 / PV-10).
/// They open the in-app text, which works offline and never points at a page that does not exist.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 12, decoration: TextDecoration.underline, color: color);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      children: [
        TextButton(
          key: const Key('legal_privacy_link'),
          onPressed: () => showPrivacyPolicy(context),
          child: Text(tr('legal_privacy_title'), style: style),
        ),
        TextButton(
          key: const Key('legal_terms_link'),
          onPressed: () => showTerms(context),
          child: Text(tr('legal_terms_title'), style: style),
        ),
      ],
    );
  }
}

/// "I am 18 or older", asked before sign-up (PV-08). Kept on the phone with the time it was given;
/// storing it on the server is a backend follow-up.
class AgeDeclaration {
  AgeDeclaration._();

  static const storageKey = 'age_18_declared_at';

  static bool get declared {
    try {
      return (FixKaroStorageService.instance.getString(storageKey) ?? '').isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> set(bool value) async {
    try {
      await FixKaroStorageService.instance.setString(storageKey, value ? DateTime.now().toUtc().toIso8601String() : '');
    } catch (_) {}
  }
}

class AgeDeclarationTile extends StatelessWidget {
  const AgeDeclarationTile({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      key: const Key('age_18_confirm'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: value,
      onChanged: (v) {
        final ticked = v ?? false;
        AgeDeclaration.set(ticked);
        onChanged(ticked);
      },
      title: Text(tr('legal.age_18_declaration'), style: const TextStyle(fontSize: 13)),
    );
  }
}

/// The system permissions the apps explain before asking (PV-04).
enum PermissionReason { notifications, customerLocation }

/// Shows why the app needs a permission before the system prompt; asked once per kind.
/// Waits briefly for the first screen (start-up code may ask before it exists). Returns false, so the
/// caller does not show the system prompt, when the person says "Not now" or no screen appears.
Future<bool> explainPermission(PermissionReason kind, {Duration waitForScreen = const Duration(seconds: 10)}) async {
  final key = 'permission_reason_${kind.name}';
  try {
    if ((FixKaroStorageService.instance.getString(key) ?? '').isNotEmpty) return true;
  } catch (_) {}
  var context = FixKaroApp.navigatorKey.currentContext;
  final until = DateTime.now().add(waitForScreen);
  while ((context == null || !context.mounted) && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    context = FixKaroApp.navigatorKey.currentContext;
  }
  if (context == null || !context.mounted) return false;
  final agreed = await showPermissionReasonDialog(context, kind);
  if (agreed) {
    try {
      await FixKaroStorageService.instance.setString(key, DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }
  return agreed;
}

Future<bool> showPermissionReasonDialog(BuildContext context, PermissionReason kind) async {
  final (icon, title, body) = switch (kind) {
    PermissionReason.notifications => (Icons.notifications_active_rounded, 'permission.notifications_title', 'permission.notifications_body'),
    PermissionReason.customerLocation => (Icons.my_location_rounded, 'permission.location_title', 'permission.location_body'),
  };
  final agreed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      key: Key('permission_reason_${kind.name}'),
      icon: Icon(icon),
      title: Text(tr(title)),
      content: SingleChildScrollView(child: Text(tr(body))),
      actions: [
        TextButton(
          key: const Key('permission_reason_no'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(tr('permission.not_now')),
        ),
        ElevatedButton(
          key: const Key('permission_reason_yes'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(tr('permission.continue')),
        ),
      ],
    ),
  );
  return agreed == true;
}
