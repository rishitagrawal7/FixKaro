import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:fixkaro_app/features/home/data/home_repository.dart';

void main() {
  group('Pillar 1: Address System Verification & Data Integrity', () {
    test('UserAddress separates label from street/building and maps to backend schema', () {
      final address = UserAddress(
        id: 'addr-test-101',
        title: 'Work',
        houseFlatNumber: 'Suite 404',
        buildingSociety: 'DLF Cyber City',
        street: 'DLF Cyber City, Sector 24',
        area: 'Cyber City',
        locality: 'DLF Phase 2',
        city: 'Gurugram',
        state: 'Haryana',
        pincode: '122002',
        landmark: 'Near Cyber Hub Metro Station',
        contactNumber: '9876543210',
        isDefault: true,
      );

      final json = address.toJson();

      // Verify label is separate from building and street data
      expect(json['label'], equals('WORK'));
      expect(json['title'], equals('Work'));
      expect(json['houseFlat'], equals('Suite 404'));
      expect(json['houseFlatNumber'], equals('Suite 404'));
      expect(json['buildingSociety'], equals('DLF Cyber City'));
      expect(json['street'], equals('DLF Cyber City, Sector 24'));
      expect(json['area'], equals('Cyber City'));
      expect(json['city'], equals('Gurugram'));
      expect(json['state'], equals('Haryana'));
      expect(json['pincode'], equals('122002'));
      expect(json['contactNumber'], equals('9876543210'));
      expect(json['isDefault'], isTrue);

      // Verify round-trip deserialization from backend JSON
      final deserialized = UserAddress.fromJson(json);
      expect(deserialized.id, equals('addr-test-101'));
      expect(deserialized.title, equals('WORK'));
      expect(deserialized.houseFlatNumber, equals('Suite 404'));
      expect(deserialized.buildingSociety, equals('DLF Cyber City'));
      expect(deserialized.street, equals('DLF Cyber City, Sector 24'));
      expect(deserialized.area, equals('Cyber City'));
      expect(deserialized.city, equals('Gurugram'));
      expect(deserialized.pincode, equals('122002'));
      expect(deserialized.contactNumber, equals('9876543210'));
      expect(deserialized.isDefault, isTrue);

      // Verify fullAddress formatting includes landmark and state
      expect(address.fullAddress, contains('Suite 404'));
      expect(address.fullAddress, contains('DLF Cyber City'));
      expect(address.fullAddress, contains('Near Cyber Hub Metro Station'));
      expect(address.fullAddress, contains('Gurugram, Haryana - 122002'));
    });

    test('BookingRecipient validates and serializes family and alternate contact info', () {
      const selfRecipient = BookingRecipient(isForSelf: true);
      expect(selfRecipient.displaySummary, equals('Myself'));

      const familyRecipient = BookingRecipient(
        isForSelf: false,
        recipientName: 'Kamala Sharma',
        recipientPhone: '9812345678',
        relationship: 'Mother',
      );

      expect(familyRecipient.displaySummary, equals('Kamala Sharma [Mother] (9812345678)'));

      final json = familyRecipient.toJson();
      expect(json['isForSelf'], isFalse);
      expect(json['recipientName'], equals('Kamala Sharma'));
      expect(json['recipientPhone'], equals('9812345678'));
      expect(json['relationship'], equals('Mother'));

      final reconstructed = BookingRecipient.fromJson(json);
      expect(reconstructed.recipientName, equals('Kamala Sharma'));
      expect(reconstructed.relationship, equals('Mother'));
    });

    test('SpecialInstructions persists gate and alternate emergency contacts', () {
      const instructions = SpecialInstructions(
        callBeforeArriving: true,
        gateInstructions: 'Enter code #4412 at Security Guard Post',
        houseNotes: 'Emergency Contact: +91 9988776655 | Watch out for pet dog',
        isFlexibleTiming: false,
      );

      final json = instructions.toJson();
      expect(json['callBeforeArriving'], isTrue);
      expect(json['gateInstructions'], contains('#4412'));
      expect(json['houseNotes'], contains('9988776655'));

      final reconstructed = SpecialInstructions.fromJson(json);
      expect(reconstructed.callBeforeArriving, isTrue);
      expect(reconstructed.gateInstructions, equals(instructions.gateInstructions));
      expect(reconstructed.houseNotes, equals(instructions.houseNotes));
    });
  });

  group('Pillar 2: Complete Service Catalog Pricing Audit', () {
    const homeRepo = HomeRepository();
    final allServices = homeRepo.getPopularServices();

    test('Complete service catalogue is extracted and contains all active categories', () {
      expect(allServices.isNotEmpty, isTrue);
      expect(allServices.length, greaterThanOrEqualTo(25));

      final categoryIds = allServices.map((s) => s.categoryId).toSet();
      expect(categoryIds, containsAll(['plumbing', 'electrical', 'ac', 'cleaning', 'carpentry', 'painting', 'pest', 'beauty', 'appliance', 'tutor']));
    });

    test('Every service has a valid parsed base price in rupees', () {
      for (final service in allServices) {
        final price = PricingEngine.parsePriceString(service.price);
        expect(price, greaterThan(0.0), reason: 'Service ${service.id} has invalid price ${service.price}');
        expect(price, greaterThanOrEqualTo(149.0), reason: 'Service ${service.id} price is suspiciously low');
        expect(price, lessThanOrEqualTo(5000.0), reason: 'Service ${service.id} price is suspiciously high');
      }
    });

    test('Investigate exact ?199 base + 18% GST = ?235 rounding math', () {
      // Prompt requirement: Investigate exact paise vs rupee rounding math
      // (?199 + ?35.82 GST = ?235 math: ?199 * 0.18 = ?35.82 -> ?234.82 rounded to ?235).
      const basePrice = 199.0;
      final quote = PricingEngine.calculateAuthoritative(
        basePrice: basePrice,
        quantity: 1,
        taxRateBasisPoints: 1800, // 18%
      );

      expect(quote['unitPricePaise'], equals(19900));
      expect(quote['subtotalPaise'], equals(19900));
      expect(quote['subtotalRupees'], equals(199.0));

      // 19900 * 1800 / 10000 = 3582 paise = ?35.82
      expect(quote['taxPaise'], equals(3582));
      expect(quote['taxRupees'], equals(35.82));

      // 19900 + 3582 = 23482 paise = ?234.82
      expect(quote['totalPaise'], equals(23482));
      expect(quote['totalRupees'], equals(234.82));

      // Rounded to nearest whole rupee = ?235
      expect(quote['roundedRupees'], equals(235));
    });

    test('Authoritative 18% GST calculation holds across every service in catalog', () {
      for (final service in allServices) {
        final base = PricingEngine.parsePriceString(service.price);
        final quote = PricingEngine.calculateAuthoritative(
          basePrice: base,
          quantity: 1,
          taxRateBasisPoints: 1800,
        );

        final expectedBasePaise = (base * 100).round();
        final expectedTaxPaise = (expectedBasePaise * 1800) ~/ 10000;
        final expectedTotalPaise = expectedBasePaise + expectedTaxPaise;

        expect(quote['subtotalPaise'], equals(expectedBasePaise));
        expect(quote['taxPaise'], equals(expectedTaxPaise));
        expect(quote['totalPaise'], equals(expectedTotalPaise));
        expect(quote['totalRupees'], equals(expectedTotalPaise / 100.0));
      }
    });

    test('Multi-quantity, tiers, express priority (+?100) and add-ons calculate accurately', () {
      // Tap & Pipe Repair base = ?299
      const base = 299.0;
      const expressExtra = 100.0;
      const sparePartsPrecheck = 99.0;
      const deepCleaningSanitization = 149.0;

      final unitPrice = base + expressExtra + sparePartsPrecheck + deepCleaningSanitization;
      expect(unitPrice, equals(647.0));

      const qty = 3;
      final quote = PricingEngine.calculateAuthoritative(
        basePrice: unitPrice,
        quantity: qty,
        taxRateBasisPoints: 1800,
      );

      final expectedSubtotal = (647.0 * qty * 100).round(); // 194100 paise = ?1,941.00
      expect(quote['subtotalPaise'], equals(expectedSubtotal));
      expect(quote['subtotalRupees'], equals(1941.0));

      final expectedTax = (expectedSubtotal * 1800) ~/ 10000; // 34938 paise = ?349.38
      expect(quote['taxPaise'], equals(expectedTax));
      expect(quote['taxRupees'], equals(349.38));

      final expectedTotal = expectedSubtotal + expectedTax; // 229038 paise = ?2,290.38
      expect(quote['totalPaise'], equals(expectedTotal));
      expect(quote['totalRupees'], equals(2290.38));
      expect(quote['roundedRupees'], equals(2290));
    });

    test('Coupons correctly deduct from subtotal and reduce taxable amount', () {
      const base = 500.0;
      const couponDiscount = 150.0; // FIXKARO150

      final quote = PricingEngine.calculateAuthoritative(
        basePrice: base,
        quantity: 1,
        discountRupees: couponDiscount,
        taxRateBasisPoints: 1800,
      );

      expect(quote['subtotalRupees'], equals(500.0));
      expect(quote['discountRupees'], equals(150.0));

      // Taxable amount = 500 - 150 = 350. Tax at 18% = 350 * 0.18 = 63.0
      expect(quote['taxRupees'], equals(63.0));
      expect(quote['totalRupees'], equals(413.0));
    });

    test('Negative-safe wallet and coin deductions: payable amount never becomes negative', () {
      const totalAmount = 300.0;

      // Case 1: Wallet balance greater than total amount
      final case1 = PricingEngine.calculateNetPayable(
        totalAmount: totalAmount,
        walletBalance: 500.0,
        useWallet: true,
        loyaltyCoinsToRedeem: 100,
      );
      expect(case1['effectiveWallet'], equals(300.0));
      expect(case1['effectiveCoins'], equals(0.0)); // No coins needed since wallet covered it
      expect(case1['finalPayable'], equals(0.0));

      // Case 2: Partial wallet + excess coins
      final case2 = PricingEngine.calculateNetPayable(
        totalAmount: totalAmount,
        walletBalance: 200.0,
        useWallet: true,
        loyaltyCoinsToRedeem: 250,
      );
      expect(case2['effectiveWallet'], equals(200.0));
      expect(case2['effectiveCoins'], equals(100.0)); // Remaining was 100, so only 100 coins redeemed
      expect(case2['finalPayable'], equals(0.0));

      // Case 3: Wallet not opted in, partial coins
      final case3 = PricingEngine.calculateNetPayable(
        totalAmount: totalAmount,
        walletBalance: 200.0,
        useWallet: false,
        loyaltyCoinsToRedeem: 50,
      );
      expect(case3['effectiveWallet'], equals(0.0));
      expect(case3['effectiveCoins'], equals(50.0));
      expect(case3['finalPayable'], equals(250.0));
    });

    test('Financial integrity: Worker net earnings and platform commission reconcile', () {
      final financials = PricingEngine.calculateFinancials(
        basePrice: 500.0,
        serviceFee: 49.0,
        commissionRate: 0.15,
        isCashPayment: false,
      );

      expect(financials.serviceTotal, equals(500.0));
      expect(financials.serviceFee, equals(49.0));
      expect(financials.tax, equals(27.45)); // 5% of 549 = 27.45
      expect(financials.paymentAmount, equals(576.45));

      // Worker gross is 500. Commission is 15% of 500 = 75. Worker net = 425.
      expect(financials.platformCommission, equals(75.0));
      expect(financials.workerNet, equals(425.0));
      expect(financials.workerGross, equals(500.0));
      expect(financials.workerPayoutDue, equals(425.0));
    });
  });
}
