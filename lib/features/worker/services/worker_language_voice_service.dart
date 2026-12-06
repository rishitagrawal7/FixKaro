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

  static Iterable<String> get allKeys => _translations.keys;

  static bool hasTranslation(String key, WorkerLanguage lang) {
    final val = _translations[key]?[lang];
    return val != null && val.trim().isNotEmpty;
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
      WorkerLanguage.hindi: 'काम छोड़ें',
      WorkerLanguage.hinglish: 'Job Decline Karo',
    },
    'arrived_at_location': {
      WorkerLanguage.english: 'Arrived at Location (Start Task)',
      WorkerLanguage.hindi: 'पते पर पहुँच गए',
      WorkerLanguage.hinglish: 'Location Par Pahunch Gaye',
    },
    'start_service': {
      WorkerLanguage.english: 'Start Service',
      WorkerLanguage.hindi: 'काम शुरू करें',
      WorkerLanguage.hinglish: 'Service Start Karo',
    },
    'complete_service': {
      WorkerLanguage.english: 'Complete Task',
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
      WorkerLanguage.hindi: 'चल रहे काम',
      WorkerLanguage.hinglish: 'Active Jobs',
    },
    'schedule': {
      WorkerLanguage.english: 'Schedule',
      WorkerLanguage.hindi: 'समय सारणी',
      WorkerLanguage.hinglish: 'Mera Schedule',
    },
    'support': {
      WorkerLanguage.english: 'Helpline & Support',
      WorkerLanguage.hindi: 'मदद और हेल्पलाइन',
      WorkerLanguage.hinglish: 'Helpline Aur Support',
    },
    'confirm_action': {
      WorkerLanguage.english: 'Please confirm this action',
      WorkerLanguage.hindi: 'कृपया पक्का करें',
      WorkerLanguage.hinglish: 'Kripya is action ko confirm karein',
    },
    'go_online': {
      WorkerLanguage.english: 'Go Online',
      WorkerLanguage.hindi: 'ऑनलाइन हों',
      WorkerLanguage.hinglish: 'Online Ho Jao',
    },
    'go_offline': {
      WorkerLanguage.english: 'You are Offline',
      WorkerLanguage.hindi: 'आप ऑफ़लाइन हैं',
      WorkerLanguage.hinglish: 'Aap Offline Hain',
    },
    'you_are_online': {
      WorkerLanguage.english: 'You are Online',
      WorkerLanguage.hindi: 'आप ऑनलाइन हैं',
      WorkerLanguage.hinglish: 'Aap Online Hain',
    },
    'new_offers': {
      WorkerLanguage.english: 'New Job Offers',
      WorkerLanguage.hindi: 'नए काम के ऑफर',
      WorkerLanguage.hinglish: 'Naye Job Offers',
    },
    'offer_expires_in': {
      WorkerLanguage.english: 'Accept within',
      WorkerLanguage.hindi: 'जल्दी चुनें',
      WorkerLanguage.hinglish: 'Jaldi accept karein',
    },
    'no_jobs_yet': {
      WorkerLanguage.english: 'No jobs right now',
      WorkerLanguage.hindi: 'अभी कोई काम नहीं है',
      WorkerLanguage.hinglish: 'Abhi koi job nahi hai',
    },
    'search_jobs_hint': {
      WorkerLanguage.english: 'Search jobs by service, area, client...',
      WorkerLanguage.hindi: 'काम, इलाका या नाम खोजें...',
      WorkerLanguage.hinglish: 'Service, area ya naam search karein...',
    },
    'sos_emergency': {
      WorkerLanguage.english: 'Emergency SOS',
      WorkerLanguage.hindi: 'आपातकालीन मदद (SOS)',
      WorkerLanguage.hinglish: 'Emergency SOS',
    },
    'sos_queued_offline': {
      WorkerLanguage.english: 'No internet. SOS saved and will send as soon as network returns. Call 112 in emergency.',
      WorkerLanguage.hindi: 'इंटरनेट नहीं है। SOS सेव हो गया है, नेटवर्क आते ही भेजा जाएगा। तुरंत मदद के लिए 112 पर कॉल करें।',
      WorkerLanguage.hinglish: 'Internet nahi hai. SOS save ho gaya hai, network aate hi bheja jayega. 112 par call karein.',
    },
    'offline_queued': {
      WorkerLanguage.english: 'Saved offline. Will sync automatically when online.',
      WorkerLanguage.hindi: 'ऑफ़लाइन सेव हुआ। नेटवर्क आने पर अपने-आप अपडेट होगा।',
      WorkerLanguage.hinglish: 'Offline save ho gaya. Online aate hi sync hoga.',
    },
    'retry': {
      WorkerLanguage.english: 'Retry',
      WorkerLanguage.hindi: 'फिर कोशिश करें',
      WorkerLanguage.hinglish: 'Dobara Try Karein',
    },
    'cash_limit_warning': {
      WorkerLanguage.english: 'Cash-in-hand is near limit. Please deposit soon to keep getting jobs.',
      WorkerLanguage.hindi: 'हाथ में नकद सीमा के करीब है। काम जारी रखने के लिए जल्द जमा करें।',
      WorkerLanguage.hinglish: 'Cash-in-hand limit ke paas hai. Jaldi deposit karein.',
    },
    'cash_limit_blocked': {
      WorkerLanguage.english: 'Cash limit reached. Deposit cash to accept new jobs.',
      WorkerLanguage.hindi: 'नकद सीमा पूरी हो गई। नए काम के लिए पहले नकद जमा करें।',
      WorkerLanguage.hinglish: 'Cash limit poori ho gayi. Naye job ke liye cash jama karein.',
    },
    'kyc_pending': {
      WorkerLanguage.english: 'KYC Under Review',
      WorkerLanguage.hindi: 'दस्तावेज़ जांच में हैं',
      WorkerLanguage.hinglish: 'KYC Check Ho Raha Hai',
    },
    'kyc_verified': {
      WorkerLanguage.english: 'KYC Verified',
      WorkerLanguage.hindi: 'KYC पूरा और सत्यापित',
      WorkerLanguage.hinglish: 'KYC Verified Hai',
    },
    'kyc_rejected': {
      WorkerLanguage.english: 'KYC Needs Re-upload',
      WorkerLanguage.hindi: 'KYC दोबारा अपलोड करें',
      WorkerLanguage.hinglish: 'KYC Dobara Upload Karein',
    },
    'account_suspended': {
      WorkerLanguage.english: 'Account Suspended — Contact Support',
      WorkerLanguage.hindi: 'खाता अस्थायी रूप से बंद है — सहायता से बात करें',
      WorkerLanguage.hinglish: 'Account Band Hai — Support Se Baat Karein',
    },
    'payout_request': {
      WorkerLanguage.english: 'Request Payout',
      WorkerLanguage.hindi: 'पैसे निकालें',
      WorkerLanguage.hinglish: 'Payout Request Karein',
    },
    'masked_contact_notice': {
      WorkerLanguage.english: 'Full address & phone unlock after you accept the job.',
      WorkerLanguage.hindi: 'काम स्वीकार करने के बाद पूरा पता और फ़ोन नंबर दिखेगा।',
      WorkerLanguage.hinglish: 'Job accept karne ke baad poora address aur number dikhega.',
    },
    'earnings_breakdown': {
      WorkerLanguage.english: 'Earnings Breakdown',
      WorkerLanguage.hindi: 'कमाई का हिसाब',
      WorkerLanguage.hinglish: 'Kamai Ka Hisab',
    },
    'network_error_plain': {
      WorkerLanguage.english: 'Could not connect. Check internet and tap Retry.',
      WorkerLanguage.hindi: 'कनेक्शन नहीं हो पाया। इंटरनेट जांचें और फिर कोशिश करें।',
      WorkerLanguage.hinglish: 'Connect nahi ho paya. Internet check karke Retry karein.',
    },
    'digital_id': {
      WorkerLanguage.english: 'Worker Digital ID',
      WorkerLanguage.hindi: 'पहचान पत्र (Digital ID)',
      WorkerLanguage.hinglish: 'Worker Digital ID',
    },
    'logout': {
      WorkerLanguage.english: 'Log Out',
      WorkerLanguage.hindi: 'लॉग आउट करें',
      WorkerLanguage.hinglish: 'Log Out Karein',
    },
    'login_title': {
      WorkerLanguage.english: 'FixKaro Partner Login',
      WorkerLanguage.hindi: 'फिक्सकरो पार्टनर लॉगिन',
      WorkerLanguage.hinglish: 'FixKaro Partner Login',
    },
    'mobile_number': {
      WorkerLanguage.english: '10-digit mobile number',
      WorkerLanguage.hindi: '10 अंकों का मोबाइल नंबर',
      WorkerLanguage.hinglish: '10-digit mobile number',
    },
    'get_otp': {
      WorkerLanguage.english: 'Get OTP',
      WorkerLanguage.hindi: 'ओटीपी पाएं',
      WorkerLanguage.hinglish: 'OTP Paayein',
    },
    'verify_otp': {
      WorkerLanguage.english: 'Verify & Continue',
      WorkerLanguage.hindi: 'सत्यापित करें और आगे बढ़ें',
      WorkerLanguage.hinglish: 'Verify Aur Aage Badhein',
    },
    'enter_otp': {
      WorkerLanguage.english: 'Enter 6-digit OTP',
      WorkerLanguage.hindi: '6 अंकों का ओटीपी दर्ज करें',
      WorkerLanguage.hinglish: '6-digit OTP daalein',
    },
    'request_payout': {
      WorkerLanguage.english: 'Request Payout',
      WorkerLanguage.hindi: 'भुगतान मांगें',
      WorkerLanguage.hinglish: 'Payout Request Karein',
    },
    'shift_attendance': {
      WorkerLanguage.english: 'Shift & Attendance',
      WorkerLanguage.hindi: 'शिफ्ट और हाज़िरी',
      WorkerLanguage.hinglish: 'Shift & Attendance',
    },
    'start_shift': {
      WorkerLanguage.english: 'Start Shift',
      WorkerLanguage.hindi: 'शिफ्ट शुरू करें',
      WorkerLanguage.hinglish: 'Shift Start Karein',
    },
    'end_shift': {
      WorkerLanguage.english: 'End Shift',
      WorkerLanguage.hindi: 'शिफ्ट समाप्त करें',
      WorkerLanguage.hinglish: 'Shift End Karein',
    },
    'inventory_stock': {
      WorkerLanguage.english: 'Inventory Stock',
      WorkerLanguage.hindi: 'सामान स्टॉक',
      WorkerLanguage.hinglish: 'Inventory Stock',
    },
    'extra_work_quote': {
      WorkerLanguage.english: 'Extra Work Quotation',
      WorkerLanguage.hindi: 'अतिरिक्त काम का खर्च',
      WorkerLanguage.hinglish: 'Extra Work Quote',
    },
    'before_after_proof': {
      WorkerLanguage.english: 'Before & After Proof',
      WorkerLanguage.hindi: 'काम से पहले और बाद की फ़ोटो',
      WorkerLanguage.hinglish: 'Before & After Photo',
    },
    'before_photo': {
      WorkerLanguage.english: 'Before Photo',
      WorkerLanguage.hindi: 'काम से पहले की फ़ोटो',
      WorkerLanguage.hinglish: 'Before Photo',
    },
    'after_photo': {
      WorkerLanguage.english: 'After Photo',
      WorkerLanguage.hindi: 'काम के बाद की फ़ोटो',
      WorkerLanguage.hinglish: 'After Photo',
    },
    'notifications': {
      WorkerLanguage.english: 'Notifications',
      WorkerLanguage.hindi: 'सूचनाएं',
      WorkerLanguage.hinglish: 'Notifications',
    },
    'language_voice': {
      WorkerLanguage.english: 'Language & Voice',
      WorkerLanguage.hindi: 'भाषा और आवाज़',
      WorkerLanguage.hinglish: 'Language & Voice',
    },
    'support_tickets': {
      WorkerLanguage.english: 'Support Tickets',
      WorkerLanguage.hindi: 'सहायता टिकट',
      WorkerLanguage.hinglish: 'Support Tickets',
    },
    'raise_ticket': {
      WorkerLanguage.english: 'Raise Support Ticket',
      WorkerLanguage.hindi: 'मदद के लिए टिकट बनाएं',
      WorkerLanguage.hinglish: 'Support Ticket Banayein',
    },
    'all_jobs': {
      WorkerLanguage.english: 'All Jobs',
      WorkerLanguage.hindi: 'सभी काम',
      WorkerLanguage.hinglish: 'Sabhi Jobs',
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
