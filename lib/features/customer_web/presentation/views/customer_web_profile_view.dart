import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/profile/data/profile_repository.dart';
import '../views/customer_web_auth_modal.dart';
import '../views/customer_web_notifications_modal.dart';
import '../views/customer_web_saved_services_modal.dart';
import '../views/customer_web_support_modal.dart';
import '../../../../features/home/data/saved_services_repository.dart';
import '../../../../features/home/data/home_repository.dart';
import '../../../../core/services/localization_service.dart';
import '../widgets/customer_web_responsive_container.dart';
import 'customer_web_address_modal.dart';
import '../../../profile/presentation/referral_screen.dart';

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
                      Text(
                        tr('web.profile.edit_personal_info'),
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(tr('full_name'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                    decoration: _dialogInputDecoration(tr('web.profile.your_full_name')),
                  ),
                  const SizedBox(height: 12),
                  Text(tr('email_address'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: FixKaroDesignSystem.brandNavy),
                    decoration: _dialogInputDecoration(tr('web.profile.your_email_com')),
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
                          : Text(tr('save_changes'), style: TextStyle(fontWeight: FontWeight.bold)),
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

  Future<void> _removeAddress(UserAddress address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('web.profile.remove_this_address')),
        content: Text(address.fullAddress),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('web.profile.keep'))),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(tr('web.profile.remove'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = await _bookingRepository.deleteAddressOnBackend(address.id);
    if (!mounted) return;
    if (removed) {
      setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('web.profile.could_not_remove_the_address'))),
      );
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('web.profile.delete_your_account')),
        content: Text(tr('web.profile.delete_account_warning')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('web.profile.keep_account'))),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('web.profile.delete_account'), style: TextStyle(color: FixKaroDesignSystem.errorRose)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await _profileRepository.deleteAccount();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'] as String)));
    if (result['success'] == true) widget.onLoggedOut?.call();
  }

  void _showPreferencesDialog(dynamic profile) {
    bool notifs = profile.notificationsEnabled;
    final languages = FixKaroLocalization.supportedLanguages;
    String language = languages.contains(profile.preferredLanguage) ? profile.preferredLanguage : FixKaroLocalization.english;
    String city = profile.preferredLocation.isNotEmpty ? profile.preferredLocation : 'Gwalior';
    bool isSaving = false;

    final cities = {city, 'Gwalior'}.toList();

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
                  Text(tr('preferences'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(tr('web.profile.push_notifications'), style: TextStyle(fontSize: 14, color: FixKaroDesignSystem.brandNavy)),
                      Switch(
                        value: notifs,
                        activeThumbColor: FixKaroDesignSystem.successGreen,
                        onChanged: (val) => setDlgState(() => notifs = val),
                      ),
                    ],
                  ),
                  const Divider(color: FixKaroDesignSystem.cardBorder),
                  const SizedBox(height: 8),
                  Text(tr('preferred_language'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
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
                  Text(tr('web.profile.service_city'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: FixKaroDesignSystem.brandNavy)),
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
                          : Text(tr('web.profile.save_preferences'), style: TextStyle(fontWeight: FontWeight.bold)),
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
                  Text(
                    tr('web.profile.log_in_to_manage_your'),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('web.profile.save_addresses_manage_repair_preferences'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => CustomerWebAuthModal.show(context),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: Text(tr('web.profile.log_in_now'), style: TextStyle(fontWeight: FontWeight.bold)),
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
                Text(
                  tr('web.profile.customer_profile_settings'),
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
                                profile.name.isNotEmpty ? profile.name : tr('web.profile.fixkaro_customer'),
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    profile.phone.isNotEmpty
                                        ? (_isPhoneMasked ? _maskPhone(profile.phone) : profile.phone)
                                        : tr('web.profile.phone_not_set'),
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
                                tr('web.profile.member_since', {'year': profile.memberSince.year}),
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _showEditProfileDialog(profile),
                          icon: const Icon(Icons.edit_rounded, size: 14),
                          label: Text(tr('edit')),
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
                                profile.notificationsEnabled ? tr('web.profile.notifs_on') : tr('web.profile.notifs_off'),
                                profile.notificationsEnabled),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _prefChip(Icons.language_rounded,
                                FixKaroLocalization.supportedLanguages.contains(profile.preferredLanguage) ? profile.preferredLanguage : FixKaroLocalization.english, true),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _prefChip(Icons.location_city_rounded,
                                profile.preferredLocation.isNotEmpty ? profile.preferredLocation : 'Gwalior', true),
                          ),
                          const SizedBox(width: 10),
                          TextButton(
                            onPressed: () => _showPreferencesDialog(profile),
                            style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.brandOrange, padding: EdgeInsets.zero),
                            child: Text(tr('web.profile.edit_prefs'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
                  Text(
                    tr('saved_addresses'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                  ),
                  TextButton.icon(
                    onPressed: _showAddAddressDialog,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(tr('web.profile.add_address')),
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
                  child: Center(
                    child: Text(
                      tr('web.profile.no_saved_addresses_yet_add'),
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
                                addr.fullAddress,
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, color: FixKaroDesignSystem.brandNavy, size: 18),
                          tooltip: tr('web.profile.edit_address'),
                          onPressed: () => _showEditAddressDialog(addr),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                          tooltip: tr('web.profile.remove_address'),
                          onPressed: () => _removeAddress(addr),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 28),

              // Account & Support Settings
              Text(tr('web.profile.account_support'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
              const SizedBox(height: 12),
              // Refer & Earn Tile
              ListTile(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReferralScreen())),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.card_giftcard_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: Text(tr('web.profile.refer_earn_rewards'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(tr('web.profile.invite_friends_and_earn_rewards'), style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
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
                onTap: () => CustomerWebSavedServicesModal.show(context, onBookService: widget.onBookService),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.favorite_rounded, color: FixKaroDesignSystem.brandNavy, size: 20),
                ),
                title: Text(tr('saved_services'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: ValueListenableBuilder<Set<String>>(
                  valueListenable: SavedServicesRepository.instance.savedServiceIdsNotifier,
                  builder: (ctx, savedIds, _) => Text(
                    tr('web.profile.services_bookmarked_for_later', {'savedIdsCount': savedIds.length}),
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
                title: Text(tr('notifications'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(tr('web.profile.live_service_updates_booking_alerts'), style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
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
                title: Text(tr('web.profile.help_customer_support'), style: TextStyle(color: FixKaroDesignSystem.brandNavy, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(tr('web.profile.faqs_refunds_and_support_tickets'), style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 28),

              // Referral & Loyalty Card
              const SizedBox(height: 36),

              Center(
                child: TextButton(
                  onPressed: _confirmDeleteAccount,
                  child: Text(tr('web.profile.delete_my_account'), style: TextStyle(color: FixKaroDesignSystem.errorRose)),
                ),
              ),
              const SizedBox(height: 8),

              // Logout Button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    AuthRepository.instance.logout();
                    _profileRepository.isLoggedInNotifier.value = false;
                    widget.onLoggedOut?.call();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(tr('web.profile.logged_out_of_fixkaro_customer'))),
                    );
                  },
                  icon: const Icon(Icons.logout_rounded, color: FixKaroDesignSystem.errorRose),
                  label: Text(
                    tr('web.profile.log_out'),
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