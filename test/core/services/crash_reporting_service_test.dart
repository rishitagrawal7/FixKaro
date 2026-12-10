import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/crash_reporting_service.dart';

class TestCrashReporter extends CrashReportingService {
  final List<String> logs = [];
  final List<Object> errors = [];

  @override
  void log(String message) {
    logs.add(message);
  }

  @override
  void recordError(Object error, StackTrace? stackTrace, {String? reason}) {
    errors.add(error);
  }
}

void main() {
  test('CrashReportingService default instance does not throw', () {
    final reporter = CrashReportingService.instance;
    expect(() => reporter.log('test log'), returnsNormally);
    expect(() => reporter.recordError(Exception('test'), null, reason: 'test reason'), returnsNormally);
  });

  test('CrashReportingService configure overrides instance', () {
    final custom = TestCrashReporter();
    CrashReportingService.configure(custom);

    CrashReportingService.instance.log('custom log');
    CrashReportingService.instance.recordError(Exception('custom error'), null);

    expect(custom.logs, contains('custom log'));
    expect(custom.errors.length, equals(1));
  });
}
