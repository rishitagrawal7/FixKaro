import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_profile_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';

Map<String, dynamic> _data(String name) {
  final body = jsonDecode(File('test/fixtures/worker/$name.json').readAsStringSync()) as Map<String, dynamic>;
  final data = body['data'];
  return (data is List ? data.first : data) as Map<String, dynamic>;
}

void main() {
  test('eligible job: worker share, area and neutral customer label', () {
    final t = WorkerTask.fromBackendJson(_data('jobs_eligible'));
    expect(t.estimatedEarnings, 528.8);
    expect(t.city, 'Gwalior');
    expect(t.pincode, (_data('jobs_eligible')['area'] as Map)['pincode']);
    expect(t.address, 'Phool Bagh');
    expect(t.clientName, 'Customer');
  });

  test('active job: worker share and customer first name', () {
    final t = WorkerTask.fromBackendJson(_data('jobs_active'));
    expect(t.estimatedEarnings, 528.8);
    expect(t.city, 'Gwalior');
    expect(t.clientName, 'Asha');
  });

  test('job detail: worker share, name and customerNotes', () {
    final t = WorkerTask.fromBackendJson(_data('job_detail'));
    expect(t.estimatedEarnings, 528.8);
    expect(t.city, 'Gwalior');
    expect(t.clientName, 'Asha');
    expect(t.customerNotes, isNull);
    final withNotes = WorkerTask.fromBackendJson({..._data('job_detail'), 'customerNotes': 'Ring the bell twice'});
    expect(withNotes.customerNotes, 'Ring the bell twice');
  });

  // The real worker payloads carry start/end only: the appointment time must still be shown
  test('appointment time and date come from start/end, in local time', () {
    final data = {..._data('job_detail'), 'scheduledStartTime': '2026-12-30T04:30:00.000Z', 'scheduledEndTime': '2026-12-30T06:30:00.000Z'};
    expect(data.containsKey('timeSlot'), isFalse);
    final t = WorkerTask.fromBackendJson(data);
    final start = DateTime.utc(2026, 12, 30, 4, 30).toLocal();
    final end = DateTime.utc(2026, 12, 30, 6, 30).toLocal();
    expect(t.timeSlot, BookingModel.formatTimeSlot(start, end));
    expect(t.timeSlot, contains(' - '));
    expect(t.scheduledDate.isUtc, isFalse);
    expect(t.scheduledDate, start);
  });

  test('the profile carries the worker earnings, verification and service areas', () {
    final p = WorkerProfile.fromBackendJson(_data('profile'));
    expect(p.verificationStatus, 'VERIFIED');
    expect(p.serviceAreaCount, 1);
    expect(p.monthEarnings, greaterThan(0));
    expect(p.cashInHand, greaterThan(0));
  });
}
