import 'package:flutter/foundation.dart';
import '../../../core/services/storage_service.dart';

enum WorkerLanguage {
  english('en', 'English'),
  hindi('hi', 'हिंदी (Hindi)'),
  hinglish('hinglish', 'Hinglish');

  final String code;
  final String label;
  const WorkerLanguage(this.code, this.label);
}

class WorkerLanguageVoiceService {
  WorkerLanguageVoiceService._internal() {
    _loadSettings();
  }

  static final WorkerLanguageVoiceService instance =
      WorkerLanguageVoiceService._internal();

  static const String _keyLanguage = 'worker_pref_language';
  static const String _keyVoiceAssist = 'worker_pref_voice_assist_enabled';
  static const String _keyVoiceFeedback = 'worker_pref_voice_feedback_enabled';

  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  final ValueNotifier<WorkerLanguage> currentLanguageNotifier =
      ValueNotifier<WorkerLanguage>(WorkerLanguage.english);

  final ValueNotifier<bool> voiceAssistEnabledNotifier =
      ValueNotifier<bool>(false);

  final ValueNotifier<bool> voiceFeedbackNotifier =
      ValueNotifier<bool>(true);

  void _loadSettings() {
    final langStr = _storage.getString(_keyLanguage);
    if (langStr != null) {
      currentLanguageNotifier.value = WorkerLanguage.values.firstWhere(
        (l) => l.code == langStr,
        orElse: () => WorkerLanguage.english,
      );
    }
    voiceAssistEnabledNotifier.value =
        _storage.getString(_keyVoiceAssist) == 'true';
    voiceFeedbackNotifier.value =
        _storage.getString(_keyVoiceFeedback) != 'false';
  }

  Future<void> setLanguage(WorkerLanguage language) async {
    currentLanguageNotifier.value = language;
    await _storage.setString(_keyLanguage, language.code);
  }

  Future<void> setVoiceAssistEnabled(bool enabled) async {
    voiceAssistEnabledNotifier.value = enabled;
    await _storage.setString(_keyVoiceAssist, enabled ? 'true' : 'false');
  }

  Future<void> setVoiceFeedbackEnabled(bool enabled) async {
    voiceFeedbackNotifier.value = enabled;
    await _storage.setString(_keyVoiceFeedback, enabled ? 'true' : 'false');
  }

  // Authoritative operational localized terms
  String t(String key) {
    final lang = currentLanguageNotifier.value;
    final dict = _translations[key];
    if (dict == null) return key;
    return dict[lang] ?? dict[WorkerLanguage.english] ?? key;
  }

  static final Map<String, Map<WorkerLanguage, String>> _translations = {
    'accept_job': {
      WorkerLanguage.english: 'Accept Job',
      WorkerLanguage.hindi: 'काम स्वीकार करें',
      WorkerLanguage.hinglish: 'Job Accept Karo',
    },
    'decline_job': {
      WorkerLanguage.english: 'Decline Job',
      WorkerLanguage.hindi: 'काम अस्वीकार करें',
      WorkerLanguage.hinglish: 'Job Decline Karo',
    },
    'arrived_at_location': {
      WorkerLanguage.english: 'Arrived at Location',
      WorkerLanguage.hindi: 'लोकेशन पर पहुंच गए',
      WorkerLanguage.hinglish: 'Location Par Pahunch Gaye',
    },
    'start_service': {
      WorkerLanguage.english: 'Start Service',
      WorkerLanguage.hindi: 'काम शुरू करें',
      WorkerLanguage.hinglish: 'Service Start Karo',
    },
    'complete_service': {
      WorkerLanguage.english: 'Complete Service',
      WorkerLanguage.hindi: 'काम पूरा करें',
      WorkerLanguage.hinglish: 'Job Complete Karo',
    },
    'navigate': {
      WorkerLanguage.english: 'Start Navigation',
      WorkerLanguage.hindi: 'रास्ता देखें',
      WorkerLanguage.hinglish: 'Navigation Shuru Karo',
    },
    'earnings': {
      WorkerLanguage.english: 'My Earnings',
      WorkerLanguage.hindi: 'मेरी कमाई',
      WorkerLanguage.hinglish: 'Meri Earnings',
    },
    'active_jobs': {
      WorkerLanguage.english: 'Active Jobs',
      WorkerLanguage.hindi: 'चालू काम',
      WorkerLanguage.hinglish: 'Active Jobs',
    },
    'schedule': {
      WorkerLanguage.english: 'Schedule',
      WorkerLanguage.hindi: 'कार्य सूची',
      WorkerLanguage.hinglish: 'Mera Schedule',
    },
    'support': {
      WorkerLanguage.english: 'Helpline & Support',
      WorkerLanguage.hindi: 'हेल्पलाइन और सहायता',
      WorkerLanguage.hinglish: 'Helpline Aur Support',
    },
    'confirm_action': {
      WorkerLanguage.english: 'Please confirm this action',
      WorkerLanguage.hindi: 'कृपया इस कार्रवाई की पुष्टि करें',
      WorkerLanguage.hinglish: 'Kripya is action ko confirm karein',
    },
  };

  /// Interpret voice command string into an operational intent.
  /// Requires visual confirmation for state mutations.
  Map<String, dynamic>? parseVoiceCommand(String rawTranscript) {
    final lower = rawTranscript.toLowerCase().trim();
    if (lower.isEmpty) return null;

    if (lower.contains('accept') ||
        lower.contains('swikar') ||
        lower.contains('haan')) {
      return {
        'intent': 'ACCEPT_JOB',
        'label': t('accept_job'),
        'requiresVisualConfirmation': true,
      };
    }
    if (lower.contains('arrived') ||
        lower.contains('pahunch') ||
        lower.contains('reached')) {
      return {
        'intent': 'MARK_ARRIVED',
        'label': t('arrived_at_location'),
        'requiresVisualConfirmation': true,
      };
    }
    if (lower.contains('start') ||
        lower.contains('shuru') ||
        lower.contains('chalu')) {
      return {
        'intent': 'START_JOB',
        'label': t('start_service'),
        'requiresVisualConfirmation': true,
      };
    }
    if (lower.contains('complete') ||
        lower.contains('khatam') ||
        lower.contains('done') ||
        lower.contains('pura')) {
      return {
        'intent': 'COMPLETE_JOB',
        'label': t('complete_service'),
        'requiresVisualConfirmation': true,
      };
    }
    if (lower.contains('rasta') ||
        lower.contains('navigate') ||
        lower.contains('map')) {
      return {
        'intent': 'NAVIGATE',
        'label': t('navigate'),
        'requiresVisualConfirmation': false,
      };
    }
    if (lower.contains('kamai') ||
        lower.contains('earning') ||
        lower.contains('paisa')) {
      return {
        'intent': 'VIEW_EARNINGS',
        'label': t('earnings'),
        'requiresVisualConfirmation': false,
      };
    }

    return null;
  }
}
