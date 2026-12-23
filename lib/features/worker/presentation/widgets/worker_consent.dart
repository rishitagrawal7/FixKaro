import 'package:flutter/material.dart';

import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../profile/presentation/legal_pages.dart';

/// The worker's consent for ID documents (PJ-23) and the location disclosure (PJ-43).
///
/// Kept on the phone with the time it was given. The server does not store it yet; that is a
/// backend follow-up (Agent 2).
class WorkerConsent {
  WorkerConsent._();

  static const idConsentKey = 'worker_id_consent_at';
  static const locationDisclosureKey = 'worker_location_disclosure_at';

  static bool _has(String key) {
    try {
      return (FixKaroStorageService.instance.getString(key) ?? '').isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _record(String key) async {
    try {
      await FixKaroStorageService.instance.setString(key, DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }

  static bool get idConsentGiven => _has(idConsentKey);
  static Future<void> recordIdConsent() => _record(idConsentKey);

  static Future<void> clearIdConsent() async {
    try {
      await FixKaroStorageService.instance.setString(idConsentKey, '');
    } catch (_) {}
  }

  static bool get locationDisclosureAccepted => _has(locationDisclosureKey);
  static Future<void> recordLocationDisclosure() => _record(locationDisclosureKey);
}

/// Shown before the system location prompt: why the partner app uses location and when.
/// Returns true when the worker agrees; agreement is remembered, so it is asked once.
Future<bool> showWorkerLocationDisclosure(BuildContext context) async {
  if (WorkerConsent.locationDisclosureAccepted) return true;
  final agreed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      key: const Key('worker_location_disclosure'),
      icon: const Icon(Icons.location_on_rounded, color: FixKaroDesignSystem.brandNavy),
      title: Text(tr('worker.consent.location_title')),
      content: SingleChildScrollView(child: Text(tr('worker.consent.location_body'))),
      actions: [
        TextButton(
          key: const Key('worker_location_disclosure_no'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(tr('worker.consent.not_now')),
        ),
        ElevatedButton(
          key: const Key('worker_location_disclosure_yes'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(tr('worker.consent.agree_continue')),
        ),
      ],
    ),
  );
  if (agreed == true) await WorkerConsent.recordLocationDisclosure();
  return agreed == true;
}

/// Checkbox the worker must tick before adding an ID document photo, with the privacy and
/// terms links next to it.
class WorkerIdConsentTile extends StatelessWidget {
  const WorkerIdConsentTile({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          key: const Key('kyc_consent'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          title: Text(tr('worker.consent.id_text'), style: const TextStyle(fontSize: 13)),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              key: const Key('kyc_privacy_link'),
              onPressed: () => showPrivacyPolicy(context),
              child: Text(tr('legal_privacy_title')),
            ),
            TextButton(
              key: const Key('kyc_terms_link'),
              onPressed: () => showTerms(context),
              child: Text(tr('legal_terms_title')),
            ),
          ],
        ),
      ],
    );
  }
}
