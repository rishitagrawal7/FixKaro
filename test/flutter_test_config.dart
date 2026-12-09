import 'dart:async';

import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

import 'support/test_catalog.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Every app's strings, since tests open screens from all of them
  FixKaroLocalization.addStrings(customerStrings);
  FixKaroLocalization.addStrings(customerWebStrings);
  FixKaroLocalization.addStrings(workerStrings);
  HomeRepository.seedCatalog(testCategories, testServices);
  BookingRepository.instance.addressesNotifier.value = const [
    UserAddress(
      id: 'addr-default-1',
      title: 'Home',
      houseFlatNumber: 'Flat 402, Lotus Heights',
      street: '12th Main, Vasant Kunj',
      area: 'Vasant Kunj',
      city: 'Delhi',
      state: 'Delhi',
      pincode: '110070',
      isDefault: true,
    ),
  ];
  await testMain();
}
