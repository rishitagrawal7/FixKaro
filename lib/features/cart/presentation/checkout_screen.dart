import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/data/coupon_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/domain/payment_model.dart';
import '../../booking/presentation/address_form_sheet.dart';
import '../../booking/presentation/payment_method_selector_card.dart';
import '../data/cart_repository.dart';
import '../domain/cart_item.dart';
import 'review_order_screen.dart';
import '../../customer_web/presentation/views/customer_web_offers_modal.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';
import 'package:fixkaro_app/features/booking/domain/pricing_engine.dart';
import 'package:fixkaro_app/features/booking/presentation/late_fee_notice.dart';
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}
class _CheckoutScreenState extends State<CheckoutScreen> {
  final BookingRepository _bookingRepository = BookingRepository.instance;
  final CartRepository _cartRepository = CartRepository.instance;
  final CouponRepository _couponRepository = CouponRepository.instance;
  UserAddress? _selectedAddress;
  DateTime _selectedDate = BookingRepository.instance.getAvailableDates().first;
  String _selectedTimeSlot = '09:00 AM - 11:00 AM';
  PaymentMethodType _selectedPaymentMethod = PaymentMethodType.payOnCompletion;
  // Recipient state
  bool _isForSelf = true;
  final TextEditingController _recipientNameController = TextEditingController();
  final TextEditingController _recipientPhoneController = TextEditingController();
  final TextEditingController _customRelationshipController = TextEditingController();
  String _relationship = 'Friend';
  String? _recipientPhoneError;
  String? _customRelationshipError;
  static const List<String> _relationshipOptions = [
    'Parent',
    'Spouse',
    'Child',
    'Friend',
    'Relative',
    'Tenant',
    'Other',
  ];
  // Instructions state
  bool _callBeforeArriving = false;
  bool _isFlexibleTiming = false;
  final TextEditingController _gateInstructionsController = TextEditingController();
  final TextEditingController _houseNotesController = TextEditingController();
  // Coupon state
  final TextEditingController _couponCodeController = TextEditingController();
  String? _appliedCouponCode;
  double _discountAmount = 0.0;
  String? _couponMessage;
  bool _isCouponValid = false;
  // Service area eligibility state
  bool? _isServiceable; // null = unchecked, true = ok, false = blocked
  bool _isCheckingServiceability = false;
  String? _serviceabilityMessage;
  @override
  void initState() {
    super.initState();
    final addresses = _bookingRepository.getAddresses();
    if (addresses.isNotEmpty) {
      _selectedAddress = addresses.firstWhere(
        (a) => a.isDefault,
        orElse: () => addresses.first,
      );
      // Check serviceability for pre-selected address
      _checkServiceability(_selectedAddress!);
    } else {
      _bookingRepository.fetchAddressesFromBackend().then((list) {
        if (mounted && list.isNotEmpty && _selectedAddress == null) {
          setState(() {
            _selectedAddress =
                list.firstWhere((a) => a.isDefault, orElse: () => list.first);
          });
          _checkServiceability(_selectedAddress!);
        }
      });
    }
  }
  Future<void> _checkServiceability(UserAddress address) async {
    if (!mounted) return;
    setState(() {
      _isCheckingServiceability = true;
      _isServiceable = null;
      _serviceabilityMessage = null;
    });
    try {
      final result = await _bookingRepository.checkAreaBookable(
        pincode: address.pincode,
        city: address.city,
        latitude: address.latitude,
        longitude: address.longitude,
      );
      if (!mounted) return;
      if (result != null) {
        final serviceable = result['serviceAvailable'] as bool? ??
            result['isEligible'] as bool? ??
            result['eligible'] as bool? ??
            result['serviceable'] as bool? ??
            result['isServed'] as bool? ??
            false;
        setState(() {
          _isServiceable = serviceable;
          _serviceabilityMessage = result['noProOnline'] == true
              ? tr('area.no_pro_online')
              : serviceable
                  ? tr('checkout.serviceable')
                  : tr('checkout.not_serviceable_msg');
          _isCheckingServiceability = false;
        });
      } else {
        // Network/server error — allow proceeding (fail open) but warn
        setState(() {
          _isServiceable = null;
          _serviceabilityMessage = tr('checkout.verify_failed');
          _isCheckingServiceability = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isServiceable = null;
        _serviceabilityMessage = tr('checkout.verify_failed');
        _isCheckingServiceability = false;
      });
    }
  }
  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    _customRelationshipController.dispose();
    _gateInstructionsController.dispose();
    _houseNotesController.dispose();
    _couponCodeController.dispose();
    super.dispose();
  }
  Future<void> _applyCoupon() async {
    final code = _couponCodeController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponMessage = tr('booking_summary.coupon_code_needed');
        _isCouponValid = false;
      });
      return;
    }
    final cleanCode = code.toUpperCase();
    final subtotal = _cartRepository.subtotal;
    // First validate with backend server for authoritative eligibility, per-user limits, and expiry
    final result = await _couponRepository.validateCoupon(cleanCode, subtotal);
    if (!mounted) return;
    if (result.isValid) {
      setState(() {
        _couponMessage = result.message;
        _isCouponValid = true;
        _appliedCouponCode = result.coupon?.code ?? cleanCode;
        _discountAmount = result.discountAmount;
      });
      return;
    }
    setState(() {
      _couponMessage = (result.message != null && result.message!.isNotEmpty) ? result.message : tr('checkout.invalid_or_expired_coupon_code');
      _isCouponValid = false;
      _appliedCouponCode = null;
      _discountAmount = 0.0;
    });
  }
  void _removeCoupon() {
    setState(() {
      _couponCodeController.clear();
      _appliedCouponCode = null;
      _discountAmount = 0.0;
      _couponMessage = null;
      _isCouponValid = false;
    });
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('checkout.checkout')),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<List<CartItem>>(
          valueListenable: _cartRepository.itemsNotifier,
          builder: (context, cartItems, _) {
            if (cartItems.isEmpty) {
              return Center(
                child: FixKaroEmptyState(
                  title: tr('checkout.your_cart_is_empty'),
                  description: tr('checkout.empty_desc'),
                ),
              );
            }
            final pricing = _cartRepository.calculatePricing(
              discountAmount: _discountAmount,
              couponCode: _appliedCouponCode,
            );
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header Section
                            Text(
                              tr('checkout.review_selected_services', {'cartItems': cartItems.length}),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            // Items Breakdown
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: cartItems.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final item = cartItems[index];
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.cardSurface,
                                    borderRadius: BorderRadius.circular(
                                      FixKaroDesignSystem.radiusMd,
                                    ),
                                    border: Border.all(
                                      color: FixKaroDesignSystem.cardBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.service.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            const SizedBox(height: 4),
                                            Wrap(
                                              spacing: 6,
                                              children: [
                                                FixKaroStatusBadge(
                                                  label: item.selectedOption,
                                                  color: FixKaroTheme.softFawn,
                                                ),
                                                FixKaroStatusBadge(
                                                  label: tr('checkout.qty', {'quantity': item.quantity}),
                                                  color: FixKaroTheme.mutedText,
                                                ),
                                                if (item.estimatedDuration.isNotEmpty)
                                                  FixKaroStatusBadge(
                                                    label: item.estimatedDuration,
                                                    color: FixKaroTheme.mutedText,
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            tr('checkout.fmt_amount_itemtotal', {'itemTotal': item.itemTotal.toStringAsFixed(2)}),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 18,
                                            ),
                                            onPressed: () {
                                              _cartRepository.removeItem(item.id);
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Address Selection Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('checkout.service_address'),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          final newAddr =
                                              await AddressFormSheet.show(context);
                                          if (newAddr != null && mounted) {
                                            setState(() {
                                              _selectedAddress = newAddr;
                                            });
                                            _checkServiceability(newAddr);
                                          }
                                        },
                                        icon: const Icon(Icons.add_rounded, size: 16),
                                        label: Text(tr('checkout.add_new')),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ValueListenableBuilder<List<UserAddress>>(
                                    valueListenable:
                                        _bookingRepository.addressesNotifier,
                                    builder: (context, addresses, _) {
                                      if (addresses.isEmpty) {
                                        return Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(
                                            color: FixKaroDesignSystem.softSand,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                          ),
                                          child: Column(
                                            children: [
                                              const Icon(Icons.location_off_outlined,
                                                  size: 32, color: FixKaroTheme.mutedText),
                                              const SizedBox(height: 8),
                                              Text(
                                                tr('checkout.no_saved_addresses_found'),
                                                style: Theme.of(context).textTheme.titleMedium,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                tr('checkout.please_add_a_service_delivery'),
                                                style: Theme.of(context).textTheme.bodySmall,
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 12),
                                              ElevatedButton.icon(
                                                onPressed: () async {
                                                  final newAddr =
                                                      await AddressFormSheet.show(context);
                                                  if (newAddr != null && mounted) {
                                                    setState(() {
                                                      _selectedAddress = newAddr;
                                                    });
                                                    _checkServiceability(newAddr);
                                                  }
                                                },
                                                icon: const Icon(Icons.add_rounded, size: 16),
                                                label: Text(tr('checkout.add_address')),
                                              ),
                                            ],
                                          ),
                                        );
                                      }
                                      // Address cards — full-detail with Edit action
                                      return Column(
                                        children: addresses.map((addr) {
                                          final isSelected =
                                              _selectedAddress?.id == addr.id;
                                          return Padding(
                                            padding: const EdgeInsets.only(bottom: 10),
                                            child: InkWell(
                                              onTap: () {
                                                setState(() => _selectedAddress = addr);
                                                _checkServiceability(addr);
                                              },
                                              borderRadius: BorderRadius.circular(10),
                                              child: Container(
                                                padding: const EdgeInsets.all(12),
                                                decoration: BoxDecoration(
                                                  color: isSelected
                                                      ? FixKaroDesignSystem.heroSurface
                                                          .withValues(alpha: 0.45)
                                                      : FixKaroDesignSystem.cardSurface,
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: isSelected
                                                        ? FixKaroTheme.softFawn
                                                        : FixKaroDesignSystem.cardBorder,
                                                    width: isSelected ? 2 : 1,
                                                  ),
                                                ),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(top: 2),
                                                      child: Icon(
                                                        isSelected
                                                            ? Icons.radio_button_checked_rounded
                                                            : Icons.radio_button_off_rounded,
                                                        color: isSelected
                                                            ? FixKaroTheme.softFawn
                                                            : FixKaroTheme.mutedText,
                                                        size: 20,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment.start,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Flexible(
                                                                child: Text(
                                                                  addr.title,
                                                                  style: Theme.of(context)
                                                                      .textTheme
                                                                      .titleMedium
                                                                      ?.copyWith(
                                                                        fontWeight:
                                                                            FontWeight.bold,
                                                                      ),
                                                                ),
                                                              ),
                                                              if (addr.isDefault) ...[ 
                                                                const SizedBox(width: 6),
                                                                // Large system font: the badge may shrink, never push past the edge
                                                                Flexible(
                                                                child: Container(
                                                                  padding:
                                                                      const EdgeInsets.symmetric(
                                                                    horizontal: 6,
                                                                    vertical: 2,
                                                                  ),
                                                                  decoration: BoxDecoration(
                                                                    color: FixKaroTheme
                                                                        .softFawn
                                                                        .withValues(
                                                                            alpha: 0.2),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                            4),
                                                                  ),
                                                                  child: Text(
                                                                    tr('checkout.default'),
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                    style: Theme.of(context)
                                                                        .textTheme
                                                                        .labelSmall
                                                                        ?.copyWith(
                                                                          color: FixKaroTheme
                                                                              .softFawn,
                                                                          fontWeight:
                                                                              FontWeight.w600,
                                                                        ),
                                                                  ),
                                                                ),
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                          const SizedBox(height: 4),
                                                          // Full address details
                                                          if (addr.houseFlatNumber != null &&
                                                              addr.houseFlatNumber!
                                                                  .isNotEmpty)
                                                            Text(
                                                              addr.houseFlatNumber!,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodyMedium,
                                                            ),
                                                          if (addr.buildingSociety != null &&
                                                              addr.buildingSociety!
                                                                  .isNotEmpty)
                                                            Text(
                                                              addr.buildingSociety!,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodyMedium,
                                                            ),
                                                          if (addr.street.isNotEmpty)
                                                            Text(
                                                              addr.street,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodyMedium,
                                                            ),
                                                          if (addr.area.isNotEmpty)
                                                            Text(
                                                              addr.area,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodySmall,
                                                            ),
                                                          Text(
                                                            [
                                                              addr.city,
                                                              if (addr.state != null &&
                                                                  addr.state!.isNotEmpty)
                                                                addr.state!,
                                                              '- ${addr.pincode}',
                                                            ].join(', '),
                                                            style: Theme.of(context)
                                                                .textTheme
                                                                .bodySmall
                                                                ?.copyWith(
                                                                  color:
                                                                      FixKaroTheme.mutedText,
                                                                ),
                                                          ),
                                                          if (addr.landmark != null &&
                                                              addr.landmark!.isNotEmpty)
                                                            Text(
                                                              tr('checkout.landmark', {'landmark': addr.landmark}),
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodySmall
                                                                  ?.copyWith(
                                                                    color: FixKaroTheme
                                                                        .mutedText,
                                                                  ),
                                                            ),
                                                          const SizedBox(height: 6),
                                                          // Edit button
                                                          Align(
                                                            alignment:
                                                                Alignment.centerRight,
                                                            child: TextButton.icon(
                                                              onPressed: () async {
                                                                final updated =
                                                                    await AddressFormSheet
                                                                        .show(
                                                                  context,
                                                                  addressToEdit: addr,
                                                                );
                                                                if (updated != null &&
                                                                    mounted) {
                                                                  setState(() {
                                                                    if (_selectedAddress
                                                                            ?.id ==
                                                                        addr.id) {
                                                                      _selectedAddress =
                                                                          updated;
                                                                    }
                                                                  });
                                                                  if (_selectedAddress
                                                                          ?.id ==
                                                                      updated.id) {
                                                                    _checkServiceability(
                                                                        updated);
                                                                  }
                                                                }
                                                              },
                                                              style:
                                                                  TextButton.styleFrom(
                                                                minimumSize:
                                                                    const Size(0, 28),
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 4,
                                                                ),
                                                                tapTargetSize:
                                                                    MaterialTapTargetSize
                                                                        .shrinkWrap,
                                                              ),
                                                              icon: const Icon(
                                                                  Icons.edit_outlined,
                                                                  size: 14),
                                                              label: Text(tr('checkout.edit'),
                                                                  style: TextStyle(
                                                                      fontSize: 12)),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      );
                                    },
                                  ),
                                  // Serviceability status banner
                                  if (_selectedAddress != null) ...[ 
                                    const SizedBox(height: 8),
                                    if (_isCheckingServiceability)
                                      Row(
                                        children: [
                                          SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          ),
                                          SizedBox(width: 8),
                                          Expanded(child: Text(tr('checkout.checking_service_availability'))),
                                        ],
                                      )
                                    else if (_serviceabilityMessage != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: _isServiceable == false
                                              ? FixKaroDesignSystem.errorRose
                                                  .withValues(alpha: 0.12)
                                              : _isServiceable == true
                                                  ? FixKaroDesignSystem
                                                      .successGreen
                                                      .withValues(alpha: 0.12)
                                                  : FixKaroDesignSystem.softSand,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: _isServiceable == false
                                                ? FixKaroDesignSystem.errorRose
                                                : _isServiceable == true
                                                    ? FixKaroDesignSystem
                                                        .successGreen
                                                    : FixKaroDesignSystem
                                                        .cardBorder,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              _isServiceable == false
                                                  ? Icons.cancel_outlined
                                                  : _isServiceable == true
                                                      ? Icons
                                                          .check_circle_outline
                                                      : Icons.info_outline,
                                              size: 16,
                                              color: _isServiceable == false
                                                  ? FixKaroDesignSystem
                                                      .errorRose
                                                  : _isServiceable == true
                                                      ? FixKaroDesignSystem
                                                          .successGreen
                                                      : FixKaroDesignSystem
                                                          .mutedBrown,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _serviceabilityMessage!,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: _isServiceable ==
                                                              false
                                                          ? FixKaroDesignSystem
                                                              .errorRose
                                                          : _isServiceable ==
                                                                  true
                                                              ? FixKaroDesignSystem
                                                                  .successGreen
                                                              : FixKaroDesignSystem
                                                                  .mutedBrown,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Recipient Details Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('checkout.booking_for'),
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  SegmentedButton<bool>(
                                    segments: [
                                      ButtonSegment(
                                        value: true,
                                        label: Text(tr('checkout.myself')),
                                        icon: Icon(Icons.person_rounded),
                                      ),
                                      ButtonSegment(
                                        value: false,
                                        label: Text(tr('checkout.someone_else')),
                                        icon: Icon(Icons.people_alt_rounded),
                                      ),
                                    ],
                                    selected: {_isForSelf},
                                    onSelectionChanged: (set) {
                                      setState(() {
                                        _isForSelf = set.first;
                                      });
                                    },
                                  ),
                                   if (!_isForSelf) ...[
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _recipientNameController,
                                      decoration: InputDecoration(
                                        labelText: tr('checkout.recipient_name'),
                                        hintText: tr('checkout.e_g_priya_sharma'),
                                        prefixIcon: Icon(Icons.person_outline),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: _recipientPhoneController,
                                      keyboardType: TextInputType.number,
                                      maxLength: 10,
                                      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(10),
                                      ],
                                      onChanged: (_) {
                                        if (_recipientPhoneError != null) {
                                          setState(() => _recipientPhoneError = null);
                                        }
                                      },
                                      decoration: InputDecoration(
                                        labelText: tr('checkout.recipient_mobile_number'),
                                        hintText: '98765 00000',
                                        prefixText: '+91 ',
                                        prefixIcon: const Icon(Icons.phone_outlined),
                                        errorText: _recipientPhoneError,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    DropdownButtonFormField<String>(
                                      initialValue: _relationship,
                                      decoration: InputDecoration(
                                        labelText: tr('checkout.relationship'),
                                        prefixIcon: Icon(Icons.people_outline),
                                      ),
                                      items: _relationshipOptions.map((rel) {
                                        return DropdownMenuItem<String>(
                                          value: rel,
                                          child: Text(rel),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _relationship = val;
                                            if (val != 'Other') {
                                              _customRelationshipController.clear();
                                              _customRelationshipError = null;
                                            }
                                          });
                                        }
                                      },
                                    ),
                                    if (_relationship == 'Other') ...[
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _customRelationshipController,
                                        decoration: InputDecoration(
                                          labelText: tr('checkout.specify_relationship'),
                                          hintText: tr('checkout.e_g_brother_sister_colleague'),
                                          prefixIcon: const Icon(Icons.edit_outlined),
                                          errorText: _customRelationshipError,
                                        ),
                                        onChanged: (_) {
                                          if (_customRelationshipError != null) {
                                            setState(() => _customRelationshipError = null);
                                          }
                                        },
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Schedule Selection Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('checkout.preferred_date_time'),
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    tr('checkout.select_date'),
                                    style: Theme.of(context).textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 6),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: _bookingRepository
                                          .getAvailableDates()
                                          .map((d) {
                                        final isSelected =
                                            d.day == _selectedDate.day &&
                                                d.month == _selectedDate.month;
                                        final months = [
                                          'Jan',
                                          'Feb',
                                          'Mar',
                                          'Apr',
                                          'May',
                                          'Jun',
                                          'Jul',
                                          'Aug',
                                          'Sep',
                                          'Oct',
                                          'Nov',
                                          'Dec'
                                        ];
                                        return Padding(
                                          padding: const EdgeInsets.only(right: 8),
                                          child: ChoiceChip(
                                            label: Text(
                                                tr('checkout.fmt_day_months', {'day': d.day, 'months': months[d.month - 1]})),
                                            selected: isSelected,
                                            selectedColor: FixKaroTheme.softFawn,
                                            labelStyle: TextStyle(
                                              color: isSelected
                                                  ? FixKaroDesignSystem.cardSurface
                                                  : FixKaroTheme.carbonBlack,
                                            ),
                                            onSelected: (sel) {
                                              if (sel) {
                                                setState(() => _selectedDate = d);
                                              }
                                            },
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr('checkout.select_time_slot'),
                                          style: Theme.of(context).textTheme.labelLarge,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          final time = await showTimePicker(
                                            context: this.context,
                                            initialTime: const TimeOfDay(hour: 10, minute: 0),
                                            helpText: tr('checkout.pick_custom_time'),
                                          );
                                          if (time != null) {
                                            if (!mounted) return;
                                            // Validate the full date+time is at least 2 hours from now
                                            final chosen = DateTime(
                                              _selectedDate.year,
                                              _selectedDate.month,
                                              _selectedDate.day,
                                              time.hour,
                                              time.minute,
                                            );
                                            final earliest = DateTime.now().add(
                                              const Duration(hours: 2),
                                            );
                                            if (chosen.isBefore(earliest)) {
                                              ScaffoldMessenger.of(this.context)
                                                ..hideCurrentSnackBar()
                                                ..showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      tr('checkout.custom_time_must_be_at'),
                                                    ),
                                                  ),
                                                );
                                              return;
                                            }
                                            // Written one way whatever the phone's clock or language, so it can be read back
                                            final formattedTime =
                                                '${time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod}:${time.minute.toString().padLeft(2, '0')} ${time.period == DayPeriod.am ? 'AM' : 'PM'}';
                                            setState(() {
                                              _selectedTimeSlot = 'Custom Slot ($formattedTime)';
                                            });
                                          }
                                        },
                                        icon: const Icon(Icons.access_time_rounded, size: 16),
                                        label: Text(tr('checkout.custom_time')),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: _bookingRepository.getAvailableTimeSlots().contains(_selectedTimeSlot)
                                        ? _selectedTimeSlot
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: tr('checkout.time_slot'),
                                      hintText: _selectedTimeSlot.startsWith('Custom Slot')
                                          ? timeSlotLabel(_selectedTimeSlot)
                                          : tr('checkout.select_slot'),
                                    ),
                                    items: _bookingRepository
                                        .getAvailableTimeSlots()
                                        .map((slot) => DropdownMenuItem(
                                              value: slot,
                                              child: Text(slot),
                                            ))
                                        .toList(),
                                    onChanged: (slot) {
                                      if (slot != null) {
                                        setState(() => _selectedTimeSlot = slot);
                                      }
                                    },
                                  ),
                                  if (_selectedTimeSlot.startsWith('Custom Slot')) ...[
                                    const SizedBox(height: 8),
                                    Chip(
                                      avatar: const Icon(Icons.star_rounded, size: 16, color: FixKaroTheme.softFawn),
                                      label: Text(tr('checkout.requested_custom_time', {'replaceAll': _selectedTimeSlot.replaceAll('Custom Slot (', '').replaceAll(')', '')})),
                                      onDeleted: () {
                                        setState(() {
                                          _selectedTimeSlot = _bookingRepository.getAvailableTimeSlots().first;
                                        });
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Special Instructions Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('checkout.special_instructions_access_notes'),
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  CheckboxListTile(
                                    title: Text(tr('checkout.message_me_before_arriving')),
                                    value: _callBeforeArriving,
                                    onChanged: (val) => setState(
                                      () => _callBeforeArriving = val ?? false,
                                    ),
                                  ),
                                  CheckboxListTile(
                                    title: Text(tr('checkout.flexible_timing_1_hr')),
                                    value: _isFlexibleTiming,
                                    onChanged: (val) => setState(
                                      () => _isFlexibleTiming = val ?? false,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _gateInstructionsController,
                                    decoration: InputDecoration(
                                      labelText: tr('checkout.gate_security_code'),
                                      hintText: tr('checkout.e_g_code_4920_or'),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _houseNotesController,
                                    decoration: InputDecoration(
                                      labelText: tr('checkout.house_service_notes'),
                                      hintText: tr('checkout.e_g_ring_bell_twice'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Coupon Code Section
                            FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        tr('checkout.apply_coupon'),
                                        style: Theme.of(context).textTheme.titleLarge,
                                      ),
                                      TextButton.icon(
                                        onPressed: () {
                                          CustomerWebOffersModal.show(
                                            context,
                                            onApplyCoupon: (code) {
                                              _couponCodeController.text = code;
                                              _applyCoupon();
                                            },
                                          );
                                        },
                                        icon: const Icon(Icons.local_offer_outlined, size: 16),
                                        label: Text(tr('checkout.view_offers')),
                                        style: TextButton.styleFrom(
                                          foregroundColor: FixKaroTheme.softFawn,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _couponCodeController,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          decoration: InputDecoration(
                                            labelText: tr('checkout.coupon_code'),
                                            hintText: tr('checkout.coupon_code_2'),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: _applyCoupon,
                                        child: Text(tr('checkout.apply')),
                                      ),
                                    ],
                                  ),
                                  if (_couponMessage != null) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(
                                          _isCouponValid
                                              ? Icons.check_circle_rounded
                                              : Icons.error_outline_rounded,
                                          color: _isCouponValid
                                              ? FixKaroDesignSystem.successGreen
                                              : FixKaroDesignSystem.errorRose,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            _couponMessage!,
                                            style: TextStyle(
                                              color: _isCouponValid
                                                  ? FixKaroDesignSystem.successGreen
                                                  : FixKaroDesignSystem.errorRose,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        if (_isCouponValid)
                                          TextButton(
                                            onPressed: _removeCoupon,
                                            child: Text(tr('checkout.remove')),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Payment Method Selection Card (Authoritative Parity with Direct Book)
                            PaymentMethodSelectorCard(
                              selectedMethod: _selectedPaymentMethod,
                              onChanged: (method) {
                                setState(() {
                                  _selectedPaymentMethod = method;
                                });
                              },
                            ),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            // Expandable Pricing Summary Section
                            FixKaroSectionCard(
                              padding: EdgeInsets.zero,
                              child: ExpansionTile(
                                initiallyExpanded: true,
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        tr('checkout.taxes_fees_breakdown'),
                                        style: Theme.of(context).textTheme.titleLarge,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      tr('checkout.fmt_amount_totalamount', {'totalAmount': pricing.totalAmount.toStringAsFixed(2)}),
                                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: FixKaroTheme.carbonBlack,
                                          ),
                                    ),
                                  ],
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                tr('checkout.item_subtotal_items', {'totalItemCount': _cartRepository.totalItemCount}),
                                                style: Theme.of(context).textTheme.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              tr('checkout.fmt_amount_baseprice', {'basePrice': pricing.basePrice.toStringAsFixed(2)}),
                                              style: Theme.of(context).textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                tr('checkout.taxes_gst_18', {'gst': PricingEngine.gstPercentLabel}),
                                                style: Theme.of(context).textTheme.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              tr('checkout.fmt_amount_tax', {'tax': pricing.tax.toStringAsFixed(2)}),
                                              style: Theme.of(context).textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                        if (_discountAmount > 0) ...[
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  tr('checkout.coupon_discount', {'_appliedCouponCode': _appliedCouponCode}),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        color: FixKaroDesignSystem.successGreen,
                                                      ),
                                                ),
                                              ),
                                              Text(
                                                tr('checkout.fmt_amount_discountamount', {'_discountAmount': _discountAmount.toStringAsFixed(2)}),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: FixKaroDesignSystem.successGreen,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ],
                                        const Divider(height: 24),
                                        const LateFeeNotice(),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                tr('checkout.final_payable_amount'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              tr('checkout.fmt_amount_totalamount', {'totalAmount': pricing.totalAmount.toStringAsFixed(2)}),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .headlineMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: FixKaroTheme.carbonBlack,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Sticky Bottom Action Bar
                Container(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  decoration: const BoxDecoration(
                    color: FixKaroDesignSystem.cardSurface,
                    border: Border(
                      top: BorderSide(color: FixKaroDesignSystem.cardBorder),
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isServiceable == false)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Icon(Icons.location_off_outlined,
                                        size: 14,
                                        color: FixKaroDesignSystem.errorRose),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        tr('checkout.service_not_available_at_selected'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color: FixKaroDesignSystem
                                                    .errorRose),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: (_isCheckingServiceability ||
                                        _isServiceable == false)
                                    ? null
                                    : () {
                            if (_selectedAddress == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(tr('checkout.please_select_a_service_address')),
                                ),
                              );
                              return;
                            }
                            if (!_isForSelf) {
                              final name = _recipientNameController.text.trim();
                              // Phone digits are already enforced by formatters;
                              // only digits 0–9 admitted, max 10 chars.
                              final phone = _recipientPhoneController.text.trim();
                              if (name.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(tr('checkout.please_enter_recipient_name')),
                                  ),
                                );
                                return;
                              }
                              if (phone.length != 10) {
                                setState(() {
                                  _recipientPhoneError = tr('checkout.phone_ten_digits');
                                });
                                return;
                              }
                              if (_relationship == 'Other' &&
                                  _customRelationshipController.text.trim().isEmpty) {
                                setState(() {
                                  _customRelationshipError = tr('checkout.relationship_required');
                                });
                                return;
                              }
                            }
                            final effectiveRelationship = (_relationship == 'Other')
                                ? _customRelationshipController.text.trim()
                                : _relationship;
                            final recipient = _isForSelf
                                ? const BookingRecipient(isForSelf: true)
                                : BookingRecipient(
                                    isForSelf: false,
                                    recipientName:
                                        _recipientNameController.text.trim(),
                                    recipientPhone:
                                        _recipientPhoneController.text.trim(),
                                    relationship: effectiveRelationship,
                                  );
                            final instructions = SpecialInstructions(
                              callBeforeArriving: _callBeforeArriving,
                              isFlexibleTiming: _isFlexibleTiming,
                              gateInstructions:
                                  _gateInstructionsController.text.trim(),
                              houseNotes: _houseNotesController.text.trim(),
                            );
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReviewOrderScreen(
                                  cartItems: cartItems,
                                  address: _selectedAddress!,
                                  date: _selectedDate,
                                  timeSlot: _selectedTimeSlot,
                                  recipient: recipient,
                                  instructions: instructions,
                                  couponCode: _appliedCouponCode,
                                  discountAmount: _discountAmount,
                                  paymentMethod: _selectedPaymentMethod,
                                ),
                              ),
                            );
                                    },
                                icon: _isCheckingServiceability
                                    ? const SizedBox(
                                        width: 16, height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.arrow_forward_rounded,
                                        size: 18),
                                label: Text(_isCheckingServiceability
                                    ? tr('checkout.checking_area')
                                    : _isServiceable == false
                                        ? tr('checkout.area_not_serviceable')
                                        : tr('checkout.continue_review')),
                              ),
                            ),
                          ],
                        ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}