import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/profile/data/profile_repository.dart';
import '../../data/loyalty_repository.dart';
import '../../data/membership_repository.dart';
import '../../data/wallet_repository.dart';
import '../views/customer_web_auth_modal.dart';
import '../views/customer_web_loyalty_modal.dart';
import '../views/customer_web_membership_modal.dart';
import '../views/customer_web_notifications_modal.dart';
import '../views/customer_web_saved_services_modal.dart';
import '../views/customer_web_support_modal.dart';
import '../views/customer_web_wallet_modal.dart';
import '../../../../features/home/data/saved_services_repository.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../core/services/localization_service.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../../../../core/services/storage_service.dart';
import 'customer_web_address_modal.dart';
import 'customer_web_referral_modal.dart';

class CustomerWebProfileView extends StatefulWidget {
  final VoidCallback? onLoggedOut;
  final ValueChanged<PopularService>? onBookService;

  const CustomerWebProfileView({super.key, this.onLoggedOut, this.onBookService});

  @override
  State<CustomerWebProfileView> createState() => _CustomerWebProfileViewState();
}

class _CustomerWebProfileViewState extends State<CustomerWebProfileView> {
  bool _isPhoneMasked = true;

  String _maskPhone(String phone) {
    if (phone.length <= 4) return phone;
    final last4 = phone.substring(phone.length - 4);
    return '+91 ••••• •$last4';
  }

  void _showGstDetailsDialog() {
    final currentGst = FixKaroStorageService.instance.getString('user_gstin') ?? '';
    final controller = TextEditingController(text: currentGst);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Corporate / GSTIN Details',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Save your 15-character GST identification number for automated business invoicing.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: controller,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 15,
                    style: const TextStyle(fontSize: 13, letterSpacing: 1.2, color: FixKaroDesignSystem.brandNavy),
                    decoration: InputDecoration(
                      labelText: 'GSTIN',
                      labelStyle: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                      hintText: 'e.g. 29ABCDE1234F1Z5',
                      hintStyle: const TextStyle(color: Color(0xFF64748B)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 1.5)),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return null;
                      final regex = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
                      if (!regex.hasMatch(val.trim())) return 'Invalid GSTIN format (15 characters)';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          if (formKey.currentState?.validate() == true) {
                            FixKaroStorageService.instance.setString('user_gstin', controller.text.trim().toUpperCase());
                            setState(() {});
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('GSTIN details updated successfully!')),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandOrange,
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                        ),
                        child: const Text('Save Details', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  final ProfileRepository _profileRepository = ProfileRepository.instance;
  final BookingRepository _bookingRepository = BookingRepository.instance;

  void _showAddAddressDialog() async {
    final saved = await CustomerWebAddressModal.show(context);
    if (saved != null && mounted) {
      setState(() {});
    }
  }

  void _showEditAddressDialog(UserAddress addr) async {
    final updated = await CustomerWebAddressModal.show(context, addressToEdit: addr);
    if (updated != null && mounted) {
      setState(() {});
    }
  }

  void _showEditProfileDialog(dynamic profile) {
    final nameController = TextEditingController(text: profile.name);
    final emailController = TextEditingController(text: profile.email);
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Edit Personal Info',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Full Name', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                    decoration: _dialogInputDecoration('Your full name'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Email Address', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                    decoration: _dialogInputDecoration('your@email.com'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              setDlgState(() => isSaving = true);
                              try {
                                await _profileRepository.updateProfile(
                                  name: nameController.text.trim(),
                                  email: emailController.text.trim(),
                                );
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                if (mounted) setState(() {});
                              } catch (_) {
                                setDlgState(() => isSaving = false);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        elevation: 2,
                        shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: isSaving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showPreferencesDialog(dynamic profile) {
    bool notifs = profile.notificationsEnabled;
    String language = profile.preferredLanguage.isNotEmpty ? profile.preferredLanguage : 'English';
    String city = profile.preferredLocation.isNotEmpty ? profile.preferredLocation : 'Delhi';
    bool isSaving = false;

    final languages = ['English', 'Hindi', 'Marathi', 'Tamil', 'Telugu', 'Kannada', 'Bengali', 'Gujarati'];
    final cities = ['Delhi', 'Mumbai', 'Bangalore', 'Chennai', 'Hyderabad', 'Pune', 'Kolkata', 'Ahmedabad', 'Jaipur'];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Preferences', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Push Notifications', style: TextStyle(fontSize: 14, color: FixKaroDesignSystem.brandNavy)),
                      Switch(
                        value: notifs,
                        activeThumbColor: FixKaroDesignSystem.successGreen,
                        onChanged: (val) => setDlgState(() => notifs = val),
                      ),
                    ],
                  ),
                  const Divider(color: FixKaroDesignSystem.cardBorder),
                  const SizedBox(height: 8),
                  const Text('Preferred Language', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: language,
                        isExpanded: true,
                        style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                        items: languages.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                        onChanged: (v) { if (v != null) setDlgState(() => language = v); },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Service City', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: city,
                        isExpanded: true,
                        style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                        items: cities.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                        onChanged: (v) { if (v != null) setDlgState(() => city = v); },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              setDlgState(() => isSaving = true);
                              try {
                                await _profileRepository.updatePreferences(
                                  notificationsEnabled: notifs,
                                  preferredLanguage: language,
                                  preferredLocation: city,
                                );
                                FixKaroLocalization.instance.setLanguage(language);
                                if (!ctx.mounted) return;
                                Navigator.of(ctx).pop();
                                if (mounted) setState(() {});
                              } catch (_) {
                                setDlgState(() => isSaving = false);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: FixKaroDesignSystem.brandOrange,
                        foregroundColor: Colors.white,
                        elevation: 2,
                        shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: isSaving
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Save Preferences', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _prefChip(IconData icon, String label, bool active) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: active ? FixKaroDesignSystem.brandNavy : const Color(0xFF64748B)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? FixKaroDesignSystem.brandNavy : const Color(0xFF64748B),
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _dialogInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: FixKaroDesignSystem.brandNavy, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _profileRepository.isLoggedInNotifier,
      builder: (context, isLoggedIn, _) {
        if (!isLoggedIn) {
          return CustomerWebResponsiveContainer(
            padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 20),
            child: Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Icon(Icons.person_outline_rounded, color: FixKaroDesignSystem.brandNavy, size: 48),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Log In to Manage Your Account',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Save addresses, manage repair preferences, and view your account details.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => CustomerWebAuthModal.show(context),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Log In Now', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FixKaroDesignSystem.brandOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 2,
                      shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final profile = _profileRepository.currentProfile;
        final addresses = _bookingRepository.getAddresses();

        return CustomerWebResponsiveContainer(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Customer Profile & Settings',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: FixKaroDesignSystem.brandNavy,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 24),

              // Profile Details Card
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 4),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: FixKaroDesignSystem.brandNavy,
                          child: Text(
                            profile.name.isNotEmpty ? profile.name[0].toUpperCase() : 'C',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name.isNotEmpty ? profile.name : 'FixKaro Customer',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    profile.phone.isNotEmpty
                                        ? (_isPhoneMasked ? _maskPhone(profile.phone) : profile.phone)
                                        : 'Phone not set',
                                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  if (profile.phone.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => setState(() => _isPhoneMasked = !_isPhoneMasked),
                                      child: Icon(
                                        _isPhoneMasked ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                        size: 15,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (profile.email.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(profile.email, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                'Member since ${profile.memberSince.year}',
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _showEditProfileDialog(profile),
                          icon: const Icon(Icons.edit_rounded, size: 14),
                          label: const Text('Edit'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FixKaroDesignSystem.brandNavy,
                            side: BorderSide(color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Preferences quick row
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _prefChip(Icons.notifications_outlined,
                                profile.notificationsEnabled ? 'Notifs ON' : 'Notifs OFF',
                                profile.notificationsEnabled),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _prefChip(Icons.language_rounded,
                                profile.preferredLanguage.isNotEmpty ? profile.preferredLanguage : 'English', true),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _prefChip(Icons.location_city_rounded,
                                profile.preferredLocation.isNotEmpty ? profile.preferredLocation : 'Delhi', true),
                          ),
                          const SizedBox(width: 10),
                          TextButton(
                            onPressed: () => _showPreferencesDialog(profile),
                            style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.brandOrange, padding: EdgeInsets.zero),
                            child: const Text('Edit Prefs', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Saved Addresses
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Saved Addresses',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                  ),
                  TextButton.icon(
                    onPressed: _showAddAddressDialog,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add Address'),
                    style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.brandOrange),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (addresses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                  ),
                  child: const Center(
                    child: Text(
                      'No saved addresses yet. Add one for faster booking.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                    ),
                  ),
                )
              else
                ...addresses.map(
                  (addr) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                addr.title,
                                style: const TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              Text(
                                '${addr.fullAddress} (${addr.pincode})',
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, color: FixKaroDesignSystem.brandNavy, size: 18),
                          tooltip: 'Edit address',
                          onPressed: () => _showEditAddressDialog(addr),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                          tooltip: 'Remove address',
                          onPressed: () {
                            _bookingRepository.deleteAddress(addr.id);
                            setState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 28),

              // Account & Support Settings
              const Text('Account & Support', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              const SizedBox(height: 12),
              ListTile(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const CustomerWebWalletModal(),
                  );
                },
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.account_balance_wallet_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('FixKaro Wallet', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: ValueListenableBuilder<double>(
                  valueListenable: WalletRepository.instance.balanceNotifier,
                  builder: (ctx, bal, _) => Text(
                    'Available Balance: ₹${bal.toStringAsFixed(2)}',
                    style: const TextStyle(color: FixKaroDesignSystem.brandOrange, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // AMC Membership Tile
              ListTile(
                onTap: () => CustomerWebMembershipModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.shield_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('FixKaro AMC Membership', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: ValueListenableBuilder<UserMembership?>(
                  valueListenable: MembershipRepository.instance.activeMembershipNotifier,
                  builder: (ctx, mem, _) => Text(
                    mem != null ? '${mem.discountPercentage}% discount active • ${mem.freeServicesRemaining} free visits remaining' : 'Annual protection plans starting ₹999/yr',
                    style: TextStyle(color: mem != null ? FixKaroDesignSystem.successGreen : const Color(0xFF64748B), fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Refer & Earn Tile
              ListTile(
                onTap: () => CustomerWebReferralModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.card_giftcard_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('Refer & Earn Rewards', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Give ₹50, Get ₹100 for every friend on first repair visit', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Corporate / GSTIN Tile
              ListTile(
                onTap: _showGstDetailsDialog,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.business_center_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('Corporate / GST Billing Info', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(
                  FixKaroStorageService.instance.getString('user_gstin')?.isNotEmpty == true
                      ? 'GSTIN: ${FixKaroStorageService.instance.getString("user_gstin")}'
                      : 'Add GSTIN for business tax invoices',
                  style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Loyalty Rewards Tile
              ListTile(
                onTap: () => CustomerWebLoyaltyModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.stars_rounded, color: FixKaroDesignSystem.brandOrange, size: 20),
                ),
                title: const Text('Loyalty Rewards & Tier', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: ValueListenableBuilder<int>(
                  valueListenable: LoyaltyRepository.instance.pointsBalanceNotifier,
                  builder: (ctx, pts, _) => Text(
                    '${LoyaltyRepository.instance.tierName} Member • $pts pts available',
                    style: const TextStyle(color: FixKaroDesignSystem.brandOrange, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Saved Services Tile
              ListTile(
                onTap: () => CustomerWebSavedServicesModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.favorite_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('Saved Services', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: ValueListenableBuilder<Set<String>>(
                  valueListenable: SavedServicesRepository.instance.savedServiceIdsNotifier,
                  builder: (ctx, savedIds, _) => Text(
                    '${savedIds.length} services bookmarked for later',
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                onTap: () => CustomerWebNotificationsModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.notifications_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('Notifications', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Live service updates & booking alerts', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                onTap: () => CustomerWebSupportModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.headset_mic_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: const Text('Help & Customer Support', style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('FAQs, refund queries & 24×7 helpline', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 28),

              // Referral & Loyalty Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      FixKaroDesignSystem.brandNavy,
                      Color(0xFF1A3A5C),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 3),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard_rounded, color: FixKaroDesignSystem.brandOrange, size: 32),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Refer & Earn ₹150',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Share code FIXKARO150 with neighbors & friends.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: FixKaroDesignSystem.brandOrange),
                      ),
                      child: const Text(
                        'FIXKARO150',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 36),

              // Logout Button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    AuthRepository.instance.logout();
                    _profileRepository.isLoggedInNotifier.value = false;
                    widget.onLoggedOut?.call();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Logged out of FixKaro Customer Web.')),
                    );
                  },
                  icon: const Icon(Icons.logout_rounded, color: FixKaroDesignSystem.errorRose),
                  label: const Text(
                    'Log Out',
                    style: TextStyle(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      },
    );
  }
}