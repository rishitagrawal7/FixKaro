import '../../../core/network/api_client.dart';

class WorkerErrorHelper {
  const WorkerErrorHelper._();

  static String friendlyMessage(Object error, {bool isHindi = false}) {
    if (error is ApiException) {
      if (error.outcomeUnknown) {
        return isHindi
            ? 'पता नहीं चल सका कि काम हुआ या नहीं। दोबारा कोशिश करने से पहले जांच लें।'
            : 'We could not confirm if this went through. Please check before trying again.';
      }
      if (error.statusCode == 409) {
        return isHindi
            ? 'यह काम पहले ही किसी अन्य पार्टनर द्वारा लिया जा चुका है या समय टकरा रहा है।'
            : 'This job was already taken or conflicts with another scheduled job.';
      }
      if (error.statusCode == 403) {
        return isHindi
            ? 'आपका खाता अभी इस कार्य के लिए अनुमत नहीं है (KYC या सीमा जांचें)।'
            : 'Action not allowed right now. Please check your KYC or cash limit.';
      }
      if (error.statusCode == 401) {
        return isHindi
            ? 'आपका सत्र समाप्त हो गया है। कृपया पुनः लॉगिन करें।'
            : 'Your session expired. Please log in again.';
      }
      if (error.statusCode == 408 || error.statusCode >= 500) {
        return isHindi
            ? 'सर्वर से संपर्क नहीं हो पा रहा है। कृपया कुछ देर बाद प्रयास करें।'
            : 'Server is temporarily unavailable. Please try again shortly.';
      }
      if (error.message.trim().isNotEmpty &&
          !error.message.contains('ApiException') &&
          !error.message.contains('status code')) {
        return error.message;
      }
    }

    final raw = error.toString().toLowerCase();
    if (raw.contains('socketexception') ||
        raw.contains('network') ||
        raw.contains('timeout') ||
        raw.contains('failed host lookup')) {
      return isHindi
          ? 'इंटरनेट कनेक्शन कमजोर या बंद है। कृपया नेटवर्क जांचें।'
          : 'Weak or offline internet connection. Please check your network.';
    }

    return isHindi
        ? 'कुछ गलत हो गया। कृपया पुनः प्रयास करें।'
        : 'Something went wrong. Please try again.';
  }
}
