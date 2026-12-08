import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import '../../profile/presentation/customer_auth_gate.dart';
import 'address_form_sheet.dart';
import 'select_schedule_screen.dart';

class SelectAddressScreen extends StatefulWidget {
  const SelectAddressScreen({
    super.key,
    required this.service,
    this.quantity = 1,
  });

  final PopularService service;
  final int quantity;

  @override
  State<SelectAddressScreen> createState() => _SelectAddressScreenState();
}

class _SelectAddressScreenState extends State<SelectAddressScreen> {
  final BookingRepository _repository = BookingRepository.instance;
  late List<UserAddress> _addresses;
  UserAddress? _selectedAddress;

  bool _isForSelf = true;
  bool _isNavigating = false;
  final TextEditingController _recipientNameController = TextEditingController();
  final TextEditingController _recipientPhoneController = TextEditingController();
  final TextEditingController _customRelationshipController = TextEditingController();
  String _relationship = 'Parent';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final authed = await ensureCustomerAuthenticated(context);
      if (!authed && mounted) {
        Navigator.of(context).pop();
      }
    });
    _loadAddresses();
  }

  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientPhoneController.dispose();
    _customRelationshipController.dispose();
    super.dispose();
  }

  bool? _isServiceable;
  bool _isCheckingServiceability = false;
  String? _serviceabilityMessage;

  Future<void> _checkServiceability(UserAddress address) async {
    if (!mounted) return;
    setState(() {
      _isCheckingServiceability = true;
      _isServiceable = null;
      _serviceabilityMessage = null;
    });
    try {
      final result = await _repository.checkServiceEligibility(
        serviceId: widget.service.id,
        categorySlug: widget.service.categoryId,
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
                  ? 'Service is available at this address.'
                  : 'Sorry, this location is currently outside our service area.');
          _isCheckingServiceability = false;
        });
      } else {
        setState(() {
          _isServiceable = null;
          _serviceabilityMessage =
              'Could not verify service area. You may proceed.';
          _isCheckingServiceability = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isServiceable = null;
        _serviceabilityMessage =
            'Could not verify service area. You may proceed.';
        _isCheckingServiceability = false;
      });
    }
  }

  void _loadAddresses() {
    _addresses = _repository.getAddresses();
    if (_addresses.isNotEmpty && _selectedAddress == null) {
      _selectedAddress =
          _addresses.firstWhere((a) => a.isDefault, orElse: () => _addresses.first);
    }
    _repository.fetchAddressesFromBackend().then((list) {
      if (mounted && list.isNotEmpty) {
        setState(() {
          _addresses = list;
          if (_selectedAddress == null || !_addresses.any((a) => a.id == _selectedAddress!.id)) {
            _selectedAddress = _addresses.firstWhere((a) => a.isDefault, orElse: () => _addresses.first);
            _checkServiceability(_selectedAddress!);
          }
        });
      }
    }).catchError((_) {});
  }

  Future<void> _showAddAddressModal({UserAddress? addressToEdit}) async {
    final result = await AddressFormSheet.show(
      context,
      addressToEdit: addressToEdit,
    );
    if (result != null && mounted) {
      setState(() {
        _loadAddresses();
        _selectedAddress = result;
      });
    }
  }

  BookingRecipient _buildRecipient() {
    if (_isForSelf) {
      return const BookingRecipient(isForSelf: true, relationship: 'Myself');
    }
    final effectiveRelationship = (_relationship == 'Other')
        ? _customRelationshipController.text.trim()
        : _relationship;
    return BookingRecipient(
      isForSelf: false,
      recipientName: _recipientNameController.text.trim(),
      recipientPhone: _recipientPhoneController.text.trim(),
      relationship: effectiveRelationship,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Service Address'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Who is this booking for? Section
                        FixKaroSectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Who is this booking for?',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Specify whether you are booking for yourself or family/friends.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  ChoiceChip(
                                    label: const Text('Myself'),
                                    selected: _isForSelf,
                                    selectedColor: FixKaroDesignSystem.heroSurface,
                                    onSelected: (val) {
                                      if (val) setState(() => _isForSelf = true);
                                    },
                                  ),
                                  const SizedBox(width: 10),
                                  ChoiceChip(
                                    label: const Text('Someone Else'),
                                    selected: !_isForSelf,
                                    selectedColor: FixKaroDesignSystem.heroSurface,
                                    onSelected: (val) {
                                      if (val) setState(() => _isForSelf = false);
                                    },
                                  ),
                                ],
                              ),
                              if (!_isForSelf) ...[
                                const SizedBox(height: 14),
                                TextField(
                                  controller: _recipientNameController,
                                  decoration: const InputDecoration(
                                    labelText: 'Recipient Full Name *',
                                    hintText: 'e.g. Kamala Devi',
                                    prefixIcon: Icon(
                                      Icons.person_outline,
                                      color: FixKaroTheme.softFawn,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _recipientPhoneController,
                                  keyboardType: TextInputType.phone,
                                  maxLength: 10,
                                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(10),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Recipient Mobile Number *',
                                    hintText: '98765 00000',
                                    prefixText: '+91 ',
                                    prefixIcon: Icon(
                                      Icons.phone_outlined,
                                      color: FixKaroTheme.softFawn,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Relationship',
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<String>(
                                  initialValue: _relationship,
                                  decoration: const InputDecoration(
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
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
                                      labelText: 'Specify Relationship *',
                                      hintText: 'e.g. Brother, Sister, Colleague',
                                      prefixIcon:
                                          const Icon(Icons.edit_outlined),
                                      errorText: _customRelationshipError,
                                    ),
                                    onChanged: (_) {
                                      if (_customRelationshipError != null) {
                                        setState(
                                            () => _customRelationshipError = null);
                                      }
                                    },
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: FixKaroDesignSystem.spacingLg),

                        // Address List Header
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Your Saved Addresses',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _showAddAddressModal,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add New'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_addresses.isEmpty)
                          FixKaroEmptyState(
                            title: 'No addresses saved',
                            description:
                                'Please add an address where the service needs to be delivered.',
                            action: ElevatedButton(
                              onPressed: _showAddAddressModal,
                              child: const Text('Add Address'),
                            ),
                          )
                        else
                          ..._addresses.map(
                            (address) {
                              final isSelected =
                                  _selectedAddress?.id == address.id;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: InkWell(
                                  onTap: () {
                                    setState(() {
                                      _selectedAddress = address;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(
                                    FixKaroDesignSystem.radiusLg,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? FixKaroDesignSystem.heroSurface
                                              .withValues(alpha: 0.5)
                                          : FixKaroDesignSystem.cardSurface,
                                      borderRadius: BorderRadius.circular(
                                        FixKaroDesignSystem.radiusLg,
                                      ),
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
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Icon(
                                            isSelected
                                                ? Icons.radio_button_checked_rounded
                                                : Icons.radio_button_off_rounded,
                                            color: isSelected
                                                ? FixKaroTheme.carbonBlack
                                                : FixKaroTheme.mutedText,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      address.title,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleLarge,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  if (address.isDefault) ...[
                                                    const SizedBox(width: 8),
                                                    const FixKaroStatusBadge(
                                                      label: 'Default',
                                                      color:
                                                          FixKaroTheme.softFawn,
                                                    ),
                                                  ],
                                                  const Spacer(),
                                                  PopupMenuButton<String>(
                                                    icon: const Icon(
                                                      Icons.more_vert_rounded,
                                                      size: 20,
                                                      color: FixKaroTheme.mutedText,
                                                    ),
                                                    onSelected: (action) async {
                                                      if (action == 'edit') {
                                                        _showAddAddressModal(
                                                          addressToEdit: address,
                                                        );
                                                      } else if (action == 'default') {
                                                        await _repository.setDefaultAddressOnBackend(
                                                          address.id,
                                                        );
                                                        if (mounted) setState(() => _loadAddresses());
                                                      } else if (action == 'delete') {
                                                        await _repository.deleteAddressOnBackend(
                                                          address.id,
                                                        );
                                                        if (mounted) setState(() => _loadAddresses());
                                                      }
                                                    },
                                                    itemBuilder: (context) => [
                                                      const PopupMenuItem(
                                                        value: 'edit',
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.edit_outlined, size: 18),
                                                            SizedBox(width: 8),
                                                            Text('Edit'),
                                                          ],
                                                        ),
                                                      ),
                                                      if (!address.isDefault)
                                                        const PopupMenuItem(
                                                          value: 'default',
                                                          child: Row(
                                                            children: [
                                                              Icon(Icons.star_outline_rounded, size: 18),
                                                              SizedBox(width: 8),
                                                              Text('Set as Default'),
                                                            ],
                                                          ),
                                                        ),
                                                      const PopupMenuItem(
                                                        value: 'delete',
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.delete_outline, size: 18, color: FixKaroDesignSystem.errorRose),
                                                            SizedBox(width: 8),
                                                            Text('Delete', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                address.fullAddress,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom Sticky Action Bar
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
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isServiceable == false)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.location_off_outlined,
                                      size: 16,
                                      color: FixKaroDesignSystem.errorRose),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _serviceabilityMessage ??
                                          'Selected address is outside our active service area.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                              color: FixKaroDesignSystem.errorRose,
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () => _showAddAddressModal(),
                                  icon: const Icon(Icons.add_location_alt_outlined, size: 14),
                                  label: const Text('Add Serviceable Address',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  style: TextButton.styleFrom(
                                    foregroundColor: FixKaroTheme.carbonBlack,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (_serviceabilityMessage != null && _isServiceable == true)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 14,
                                  color: FixKaroDesignSystem.successGreen),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _serviceabilityMessage!,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                          color: FixKaroDesignSystem.successGreen),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: (_selectedAddress == null ||
                                  _isCheckingServiceability ||
                                  _isServiceable == false ||
                                  _isNavigating)
                              ? null
                              : () async {
                              if (!_isForSelf) {
                                final name = _recipientNameController.text.trim();
                                // Phone field only admits digits via formatters
                                final phone = _recipientPhoneController.text.trim();

                                if (name.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Please enter recipient full name.'),
                                    ),
                                  );
                                  return;
                                }

                                if (phone.length != 10) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Please enter a valid 10-digit mobile number for recipient.',
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                if (_relationship == 'Other' &&
                                    _customRelationshipController.text
                                        .trim()
                                        .isEmpty) {
                                  setState(() {
                                    _customRelationshipError =
                                        'Please specify the relationship';
                                  });
                                  return;
                                }
                              }

                              if (_selectedAddress!.id.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Selected address has not been saved to the server yet. Please add or select an address while connected.',
                                    ),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                                return;
                              }

                              setState(() => _isNavigating = true);
                              try {
                                final recipient = _buildRecipient();
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => SelectScheduleScreen(
                                      service: widget.service,
                                      quantity: widget.quantity,
                                      address: _selectedAddress!,
                                      recipient: recipient,
                                    ),
                                  ),
                                );
                              } finally {
                                if (mounted) {
                                  setState(() => _isNavigating = false);
                                }
                              }
                            },
                          icon: _isCheckingServiceability
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.arrow_forward_rounded, size: 18),
                          label: Text(_isCheckingServiceability
                              ? 'Checking service area...'
                              : _isServiceable == false
                                  ? 'Area not serviceable'
                                  : 'Continue to Schedule'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
