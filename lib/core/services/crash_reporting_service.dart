abstract class CrashReportingService {
  static CrashReportingService? _instance;

  static CrashReportingService get instance {
    _instance ??= _NoOpCrashReportingService();
    return _instance!;
  }

  static void configure(CrashReportingService impl) {
    _instance = impl;
  }

  void recordError(Object error, StackTrace? stackTrace, {String? reason});
  void log(String message);
}

class _NoOpCrashReportingService extends CrashReportingService {
  @override
  void recordError(Object error, StackTrace? stackTrace, {String? reason}) {}
  @override
  void log(String message) {}
}
