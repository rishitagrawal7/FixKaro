import 'package:flutter/material.dart';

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
  DateTime _selectedDate = DateTime.now();
  String _selectedTimeSlot = '09:00 AM - 11:00 AM';
  PaymentMethodType _selectedPaymentMethod = PaymentMethodType.payOnCompletion;

  // Recipient state
  bool _isForSelf = true;
  final TextEditingController _recipientNameController = TextEditingController();
  final TextEditingController _recipientPhoneController = TextEditingController();
  String _relationship = 'Friend';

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
      final result = await _bookingRepository.checkServiceEligibility(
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
        final message =
            result['message'] as String? ?? result['reason'] as String?;
        setState(() {
          _isServiceable = serviceable;
          _serviceabilityMessage = message ??
              (serviceable
                  ? 'Service is available at your location.'
                  : 'Sorry, we don\'t currently serve this area.');
          _isCheckingServiceability = false;
        });
      } else {
        // Network/server error — allow proceeding (fail open) but warn
        setState(() {
          _isServiceable = null;
          _serviceabilityMessage = 'Could not verify service area. You may proceed.';
          _isCheckingServiceability = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isServiceable = null;
        _serviceabilityMessage = 'Could not verify service area. You may proceed.';
        _isCheckingServiceability = false;
      });
    }
  }

  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    _gateInstructionsController.dispose();
    _houseNotesController.dispose();
    _couponCodeController.dispose();
    super.dispose();
  }

  Future<void> _applyCoupon() async {
    final code = _couponCodeController.text.trim();
    final subtotal = _cartRepository.subtotal;
    final result = await _couponRepository.validateCoupon(code, subtotal);

    if (!mounted) return;
    setState(() {
      _couponMessage = result.message;
      _isCouponValid = result.isValid;
      if (result.isValid) {
        _appliedCouponCode = result.coupon?.code;
        _discountAmount = result.discountAmount;
      } else {
        _appliedCouponCode = null;
        _discountAmount = 0.0;
      }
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
        title: const Text('Checkout'),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<List<CartItem>>(
          valueListenable: _cartRepository.itemsNotifier,
          builder: (context, cartItems, _) {
            if (cartItems.isEmpty) {
              return const Center(
                child: FixKaroEmptyState(
                  title: 'Your cart is empty',
                  description: 'Add services to your cart before proceeding to checkout.',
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
                              'Review Selected Services (${cartItems.length})',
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
                                                  label: 'Qty: ${item.quantity}',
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
                                            '₹${item.itemTotal.toStringAsFixed(2)}',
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
                                          'Service Address',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          final newAddr =
                                              await showModalBottomSheet<UserAddress>(
                                            context: context,
                                            isScrollControlled: true,
                                            builder: (_) =>
                                                const AddressFormSheet(),
                                          );
                                           if (newAddr != null) {
                                            setState(() {
                                              _selectedAddress = newAddr;
                                            });
                                            _checkServiceability(newAddr);
                                          }
                                        },
                                        icon: const Icon(Icons.add_rounded, size: 16),
                                        label: const Text('Add New'),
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
                                                'No saved addresses found',
                                                style: Theme.of(context).textTheme.titleMedium,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Please add a service delivery address to proceed.',
                                                style: Theme.of(context).textTheme.bodySmall,
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 12),
                                              ElevatedButton.icon(
                                                onPressed: () async {
                                                  final newAddr =
                                                      await showModalBottomSheet<UserAddress>(
                                                    context: context,
                                                    isScrollControlled: true,
                                                    builder: (_) =>
                                                        const AddressFormSheet(),
                                                  );
                                                  if (newAddr != null) {
                                                    setState(() {
                                                      _selectedAddress = newAddr;
                                                    });
                                                    _checkServiceability(newAddr);
                                                  }
                                                },
                                                icon: const Icon(Icons.add_rounded, size: 16),
                                                label: const Text('Add Address'),
                                              ),
                                            ],
                                          ),
                                        );
                                      }

                                      return DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        initialValue: _selectedAddress?.id ??
                                            addresses.first.id,
                                        decoration: const InputDecoration(
                                          labelText: 'Choose Address',
                                        ),
                                        items: addresses.map((addr) {
                                          return DropdownMenuItem<String>(
                                            value: addr.id,
                                            child: Text(
                                              '${addr.title} - ${addr.area}, ${addr.city}',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          );
                                        }).toList(),
                                        onChanged: (id) {
                                          if (id != null) {
                                            final addr = addresses
                                                .firstWhere((a) => a.id == id);
                                            setState(() {
                                              _selectedAddress = addr;
                                            });
                                            _checkServiceability(addr);
                                          }
                                        },
                                      );
                                    },
                                  ),
                                  if (_selectedAddress != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: FixKaroDesignSystem.softSand,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _selectedAddress!.fullAddress,
                                        style: Theme.of(context).textTheme.bodyMedium,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    // Serviceability status banner
                                    if (_isCheckingServiceability)
                                      const Row(
                                        children: [
                                          SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          ),
                                          SizedBox(width: 8),
                                          Text('Checking service availability…'),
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
                                    'Booking For',
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  SegmentedButton<bool>(
                                    segments: const [
                                      ButtonSegment(
                                        value: true,
                                        label: Text('Myself'),
                                        icon: Icon(Icons.person_rounded),
                                      ),
                                      ButtonSegment(
                                        value: false,
                                        label: Text('Someone Else'),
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
                                      decoration: const InputDecoration(
                                        labelText: 'Recipient Name',
                                        hintText: 'e.g. Priya Sharma',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: _recipientPhoneController,
                                      keyboardType: TextInputType.phone,
                                      decoration: const InputDecoration(
                                        labelText: 'Recipient Phone Number',
                                        hintText: '+91 98765 00000',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    DropdownButtonFormField<String>(
                                      initialValue: _relationship,
                                      decoration: const InputDecoration(
                                        labelText: 'Relationship',
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'Parent', child: Text('Parent')),
                                        DropdownMenuItem(
                                            value: 'Friend', child: Text('Friend')),
                                        DropdownMenuItem(
                                            value: 'Spouse', child: Text('Spouse')),
                                        DropdownMenuItem(
                                            value: 'Tenant', child: Text('Tenant')),
                                        DropdownMenuItem(
                                            value: 'Other', child: Text('Other')),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() => _relationship = val);
                                        }
                                      },
                                    ),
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
                                    'Preferred Date & Time',
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Select Date:',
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
                                                '${d.day} ${months[d.month - 1]}'),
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
                                          'Select Time Slot:',
                                          style: Theme.of(context).textTheme.labelLarge,
                                        ),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          final time = await showTimePicker(
                                            context: this.context,
                                            initialTime: const TimeOfDay(hour: 10, minute: 0),
                                            helpText: 'Select custom appointment time',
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
                                                  const SnackBar(
                                                    content: Text(
                                                      'Custom time must be at least 2 hours from now. Please choose a later time.',
                                                    ),
                                                  ),
                                                );
                                              return;
                                            }
                                            final formattedTime = time.format(this.context);
                                            setState(() {
                                              _selectedTimeSlot = 'Custom Slot ($formattedTime)';
                                            });
                                          }
                                        },
                                        icon: const Icon(Icons.access_time_rounded, size: 16),
                                        label: const Text('Custom Time'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  DropdownButtonFormField<String>(
                                    initialValue: _bookingRepository.getAvailableTimeSlots().contains(_selectedTimeSlot)
                                        ? _selectedTimeSlot
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: 'Time Slot',
                                      hintText: _selectedTimeSlot.startsWith('Custom Slot')
                                          ? _selectedTimeSlot
                                          : 'Select slot',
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
                                      label: Text('Requested Custom Time: ${_selectedTimeSlot.replaceAll('Custom Slot (', '').replaceAll(')', '')}'),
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
                                    'Special Instructions & Access Notes',
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  CheckboxListTile(
                                    title: const Text('Call before arriving'),
                                    value: _callBeforeArriving,
                                    onChanged: (val) => setState(
                                      () => _callBeforeArriving = val ?? false,
                                    ),
                                  ),
                                  CheckboxListTile(
                                    title: const Text('Flexible timing (+/- 1 hr)'),
                                    value: _isFlexibleTiming,
                                    onChanged: (val) => setState(
                                      () => _isFlexibleTiming = val ?? false,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _gateInstructionsController,
                                    decoration: const InputDecoration(
                                      labelText: 'Gate / Security Code',
                                      hintText: 'e.g. Code 4920 or tell guard Flat 402',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _houseNotesController,
                                    decoration: const InputDecoration(
                                      labelText: 'House / Service Notes',
                                      hintText: 'e.g. Ring bell twice, beware of dog',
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
                                  Text(
                                    'Apply Coupon',
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _couponCodeController,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          decoration: const InputDecoration(
                                            labelText: 'Coupon Code',
                                            hintText: 'e.g. FIXKARO50, WELCOME10',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        onPressed: _applyCoupon,
                                        child: const Text('Apply'),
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
                                            child: const Text('Remove'),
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
                                        'Taxes & Fees Breakdown',
                                        style: Theme.of(context).textTheme.titleLarge,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      '₹${pricing.totalAmount.toStringAsFixed(2)}',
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
                                                'Item Subtotal (${_cartRepository.totalItemCount} items)',
                                                style: Theme.of(context).textTheme.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              '₹${pricing.basePrice.toStringAsFixed(2)}',
                                              style: Theme.of(context).textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Service / Platform Fee',
                                                style: Theme.of(context).textTheme.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              '₹${pricing.serviceFee.toStringAsFixed(2)}',
                                              style: Theme.of(context).textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Taxes (5% GST)',
                                                style: Theme.of(context).textTheme.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              '₹${pricing.tax.toStringAsFixed(2)}',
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
                                                  'Coupon Discount ($_appliedCouponCode)',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        color: FixKaroDesignSystem.successGreen,
                                                      ),
                                                ),
                                              ),
                                              Text(
                                                '-₹${_discountAmount.toStringAsFixed(2)}',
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
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Final Payable Amount',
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
                                              '₹${pricing.totalAmount.toStringAsFixed(2)}',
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
                                        'Service not available at selected address.',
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
                                const SnackBar(
                                  content: Text('Please select a service address.'),
                                ),
                              );
                              return;
                            }

                            if (!_isForSelf) {
                              final name = _recipientNameController.text.trim();
                              final phone = _recipientPhoneController.text.trim();
                              final digits = phone.replaceAll(RegExp(r'\D'), '');
                              String normalized = digits;
                              if (digits.startsWith('91') && digits.length == 12) {
                                normalized = digits.substring(2);
                              }

                              if (name.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter recipient name.'),
                                  ),
                                );
                                return;
                              }

                              if (normalized.length != 10) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Recipient phone number must be exactly 10 Indian mobile digits.'),
                                  ),
                                );
                                return;
                              }
                            }

                            final recipient = _isForSelf
                                ? const BookingRecipient(isForSelf: true)
                                : BookingRecipient(
                                    isForSelf: false,
                                    recipientName:
                                        _recipientNameController.text.trim(),
                                    recipientPhone:
                                        _recipientPhoneController.text.trim(),
                                    relationship: _relationship,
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
                                    ? 'Checking area...'
                                    : _isServiceable == false
                                        ? 'Area not serviceable'
                                        : 'Continue to Review Order'),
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
