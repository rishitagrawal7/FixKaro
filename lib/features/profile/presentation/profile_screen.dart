import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/auth_repository.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../admin/data/admin_repository.dart';
import '../../admin/presentation/admin_shell.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/presentation/address_form_sheet.dart';
import 'package:fixkaro_app/features/booking/presentation/payment_history_screen.dart';
import 'package:fixkaro_app/features/booking/presentation/saved_payment_methods_screen.dart';
import '../data/notification_repository.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile_model.dart';
import 'customer_auth_gate.dart';
import '../../../core/config/support_config.dart';
import 'customer_support_screen.dart';
import 'fixkaro_club_screen.dart';
import 'notifications_screen.dart';
import 'referral_screen.dart';
import 'refund_policy_screen.dart';
import 'rewards_wallet_screen.dart';
import '../../booking/presentation/select_address_screen.dart';
import '../../booking/presentation/service_details_screen.dart';
import '../../home/data/home_repository.dart';
import '../../home/data/saved_services_repository.dart';
import '../../customer_web/presentation/views/customer_web_membership_modal.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    this.onNavigateToTab,
  });

  final ValueChanged<int>? onNavigateToTab;

  @override
  Widget build(BuildContext context) {
    final repository = ProfileRepository.instance;

    return ValueListenableBuilder<bool>(
      valueListenable: repository.isLoggedInNotifier,
      builder: (context, isLoggedIn, _) {
        if (!isLoggedIn) {
          return _buildLoggedOutState(context, repository);
        }

        return ValueListenableBuilder<UserProfile>(
          valueListenable: repository.profileNotifier,
          builder: (context, profile, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                FixKaroDesignSystem.spacingMd,
                FixKaroDesignSystem.spacingMd,
                FixKaroDesignSystem.spacingMd,
                FixKaroDesignSystem.spacingXXl,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildProfileHeader(context, profile, repository),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      _buildAdminModeSection(context),
                      _buildAccountSection(context, profile, repository),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      _buildPreferencesSection(context, profile, repository),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      _buildSupportSection(context),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      _buildLegalSection(context),
                      const SizedBox(height: FixKaroDesignSystem.spacingLg),
                      _buildLogoutSection(context, repository),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLoggedOutState(
    BuildContext context,
    ProfileRepository repository,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: FixKaroEmptyState(
          title: 'You are Logged Out',
          description:
              'Log in to view your profile, manage addresses, check bookings, and update preferences.',
          action: ElevatedButton.icon(
            onPressed: () {
              ensureCustomerAuthenticated(context);
            },
            icon: const Icon(Icons.login_rounded),
            label: const Text('Log In'),
          ),
        ),
      ),
    );
  }


  Widget _buildProfileHeader(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    return FixKaroSectionCard(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
      child: Row(
        children: [
          InkWell(
            onTap: () => _showEditProfileSheet(context, profile, repository),
            borderRadius: BorderRadius.circular(36),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: FixKaroDesignSystem.heroSurface,
                  child: Text(
                    profile.initials,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: FixKaroTheme.carbonBlack,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: FixKaroTheme.softFawn,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.edit_rounded,
                      size: 14,
                      color: FixKaroTheme.carbonBlack,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: FixKaroDesignSystem.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.phone_outlined,
                      size: 14,
                      color: FixKaroTheme.mutedText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      profile.phone,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.email_outlined,
                      size: 14,
                      color: FixKaroTheme.mutedText,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        profile.email,
                        style: Theme.of(context).textTheme.bodyMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _showEditProfileSheet(context, profile, repository),
            child: const Text('Edit'),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminModeSection(BuildContext context) {
    return ValueListenableBuilder<AdminContext?>(
      valueListenable: AdminRepository.instance.adminContextNotifier,
      builder: (context, adminCtx, _) {
        final authUser = AuthRepository.instance.currentUserNotifier.value;
        final hasAdminRole = authUser != null &&
            (authUser.role == 'ADMIN' ||
             authUser.role == 'STAFF' ||
             authUser.role == 'SUPERADMIN');

        // Show only if authenticated user is confirmed ADMIN / STAFF by backend
        if (adminCtx == null && !hasAdminRole) {
          return const SizedBox.shrink();
        }

        final roleLabel = adminCtx?.isSuperAdmin == true || (adminCtx?.role == 'ADMIN')
            ? 'Super Admin'
            : (adminCtx?.role ?? authUser?.role ?? 'Admin');

        return Column(
          children: [
            FixKaroSectionCard(
              padding: const EdgeInsets.symmetric(
                horizontal: FixKaroDesignSystem.spacingMd,
                vertical: FixKaroDesignSystem.spacingSm,
              ),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5B572).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    border: Border.all(
                      color: const Color(0xFFD5B572).withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFFD5B572),
                    size: 24,
                  ),
                ),
                title: Row(
                  children: [
                    const Text(
                      'Universal Admin Mode',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: FixKaroTheme.carbonBlack,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD5B572).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        roleLabel.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF8C7132),
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: const Text(
                  'Access Operations Console, Bookings, Workers & Controls',
                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Color(0xFFD5B572),
                ),
                onTap: () {
                  final adminRepo = AdminRepository.instance;
                  if (adminRepo.currentAdminNotifier.value == null) {
                    final auth = AuthRepository.instance.currentUserNotifier.value;
                    final prof = ProfileRepository.instance.currentProfile;
                    final token = FixKaroStorageService.instance.getAccessToken();
                    adminRepo.currentAdminNotifier.value = AdminUser(
                      id: auth?.id ?? prof.id,
                      phone: auth?.phone ?? prof.phone,
                      email: prof.email,
                      name: prof.name.isNotEmpty ? prof.name : 'Administrator',
                      role: auth?.role ?? adminCtx?.role ?? 'ADMIN',
                      token: token,
                    );
                    adminRepo.isAuthenticatedNotifier.value = true;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AdminShell(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: FixKaroDesignSystem.spacingLg),
          ],
        );
      },
    );
  }

  Widget _buildAccountSection(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    return _ProfileGroup(
      title: 'Account',
      children: [
        _ProfileTile(
          icon: Icons.person_outline_rounded,
          title: 'Personal Information',
          subtitle: 'View your profile details & account ID',
          onTap: () => _showPersonalInfoModal(context, profile),
        ),
        _ProfileTile(
          icon: Icons.location_on_outlined,
          title: 'Saved Addresses',
          subtitle: '${BookingRepository.instance.getAddresses().length} saved addresses',
          onTap: () => _showSavedAddressesModal(context),
        ),
        _ProfileTile(
          icon: Icons.receipt_long_rounded,
          title: 'My Bookings',
          subtitle: 'View active and past bookings',
          onTap: () {
            if (onNavigateToTab != null) {
              onNavigateToTab!(1);
            }
          },
        ),
        ValueListenableBuilder<Set<String>>(
          valueListenable: SavedServicesRepository.instance.savedServiceIdsNotifier,
          builder: (context, savedIds, _) {
            final count = savedIds.length;
            return _ProfileTile(
              icon: count > 0 ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              title: 'Saved Services',
              subtitle: count == 0
                  ? 'No saved services'
                  : '$count saved ${count == 1 ? 'service' : 'services'}',
              onTap: () => _showSavedServicesModal(context),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Rewards & Wallet',
          subtitle: 'Referral rewards, credits & refunds',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RewardsWalletScreen()),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.history_rounded,
          title: 'Payment History',
          subtitle: 'Past payments, refunds & transactions',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PaymentHistoryScreen()),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.credit_card_rounded,
          title: 'Saved Payment Methods',
          subtitle: 'Manage UPI, cards & saved instruments',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SavedPaymentMethodsScreen(
                  // Pass tab-switch callback so "Book a Service" switches
                  // HomeScreen to tab 0 (service discovery), not just pops.
                  onNavigateToTab: onNavigateToTab,
                ),
              ),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.shield_outlined,
          title: 'FixKaro Shield AMC',
          subtitle: 'Annual maintenance & priority repair discounts',
          onTap: () => CustomerWebMembershipModal.show(context),
        ),
        _ProfileTile(
          icon: Icons.military_tech_outlined,
          title: 'FixKaro Club & Loyalty',
          subtitle: 'Tier perks, cashback & reward points',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FixKaroClubScreen()),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.card_giftcard_rounded,
          title: 'Refer & Earn',
          subtitle: 'Invite friends and earn rewards',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReferralScreen()),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPreferencesSection(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    return _ProfileGroup(
      title: 'Preferences',
      children: [
        ValueListenableBuilder<List<FixKaroNotification>>(
          valueListenable: NotificationRepository.instance.notificationsNotifier,
          builder: (context, notifs, _) {
            final unreadCount = notifs.where((n) => !n.isRead).length;
            return _ProfileTile(
              icon: Icons.notifications_none_rounded,
              title: unreadCount > 0
                  ? 'Notifications ($unreadCount new)'
                  : 'Notifications',
              subtitle: profile.notificationsEnabled
                  ? 'Push notifications enabled'
                  : 'Push notifications disabled',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                );
              },
            );
          },
        ),
        _ProfileTile(
          icon: Icons.language_rounded,
          title: 'Language',
          subtitle: profile.preferredLanguage,
          onTap: () => _showLanguageModal(context, profile, repository),
        ),
        _ProfileTile(
          icon: Icons.my_location_rounded,
          title: 'Location Preferences',
          subtitle: 'Default city: ${profile.preferredLocation}',
          onTap: () => _showLocationPrefModal(context, profile, repository),
        ),
      ],
    );
  }

  Widget _buildSupportSection(BuildContext context) {
    return _ProfileGroup(
      title: 'Support',
      children: [
        _ProfileTile(
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          subtitle: 'Guides and assistance for service issues',
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CustomerSupportScreen()),
            );
          },
        ),
        _ProfileTile(
          icon: Icons.question_answer_outlined,
          title: 'FAQs',
          subtitle: 'Frequently asked questions',
          onTap: () => _showFaqsModal(context),
        ),
        _ProfileTile(
          icon: Icons.support_agent_rounded,
          title: 'Contact Us',
          subtitle: 'Support hours, phone, & email',
          onTap: () => _showContactUsModal(context),
        ),
      ],
    );
  }

  Widget _buildLegalSection(BuildContext context) {
    return _ProfileGroup(
      title: 'Legal',
      children: [
        _ProfileTile(
          icon: Icons.gavel_rounded,
          title: 'Terms & Conditions',
          subtitle: 'Service rules & customer agreement',
          onTap: () => _showTermsModal(context),
        ),
        _ProfileTile(
          icon: Icons.privacy_tip_outlined,
          title: 'Privacy Policy',
          subtitle: 'Data usage & protection principles',
          onTap: () => _showPrivacyModal(context),
        ),
        _ProfileTile(
          icon: Icons.policy_outlined,
          title: 'Cancellation & Refund Policy',
          subtitle: 'Tiers, ₹99 dispatch fee, & refund rules',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const RefundPolicyScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildLogoutSection(
    BuildContext context,
    ProfileRepository repository,
  ) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            ),
            leading: const Icon(
              Icons.logout_rounded,
              color: FixKaroDesignSystem.errorRose,
            ),
            title: const Text(
              'Logout',
              style: TextStyle(
                color: FixKaroDesignSystem.errorRose,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text('Sign out of your FixKaro account'),
            onTap: () => _confirmLogout(context, repository),
          ),
          const Divider(height: 1),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
            ),
            leading: const Icon(
              Icons.delete_outline_rounded,
              color: FixKaroDesignSystem.errorRose,
            ),
            title: const Text(
              'Delete Account',
              style: TextStyle(
                color: FixKaroDesignSystem.errorRose,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text('Permanently delete account and personal data'),
            onTap: () => _confirmDeleteAccount(context, repository),
          ),
        ],
      ),
    );
  }

  // --- MODALS & SHEETS ---

  static String extractLocalIndianPhoneDigits(String rawPhone) {
    String digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('91') && digits.length > 10) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length > 10) {
      digits = digits.substring(1);
    }
    if (digits.length > 10) {
      digits = digits.substring(digits.length - 10);
    }
    return digits;
  }

  void _showEditProfileSheet(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    final nameController = TextEditingController(text: profile.name);
    final emailController = TextEditingController(text: profile.email);
    final initialDigits = extractLocalIndianPhoneDigits(profile.phone);
    final phoneController = TextEditingController(text: initialDigits);
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: FixKaroDesignSystem.spacingLg,
                right: FixKaroDesignSystem.spacingLg,
                top: FixKaroDesignSystem.spacingLg,
                bottom: MediaQuery.of(context).viewInsets.bottom +
                    FixKaroDesignSystem.spacingXl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Edit Profile', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Update your personal information below.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),
                  FixKaroInputField(
                    label: 'Full Name',
                    hintText: 'Enter your full name',
                    prefixIcon: Icons.person_outline,
                    controller: nameController,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingSm),
                  FixKaroInputField(
                    label: 'Email Address',
                    hintText: 'Enter your email',
                    prefixIcon: Icons.email_outlined,
                    controller: emailController,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingSm),
                  FixKaroInputField(
                    label: 'Mobile Number',
                    hintText: '98765 43210',
                    prefixIcon: Icons.phone_outlined,
                    prefixText: '+91 ',
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    enabled: false,
                    readOnly: true,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Mobile number is verified and linked to your account.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FixKaroTheme.mutedText,
                        ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final newName = nameController.text.trim();
                              final newEmail = emailController.text.trim();

                              if (newName.isEmpty || newName.length < 2) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Name must be at least 2 characters.')),
                                );
                                return;
                              }

                              if (newEmail.isNotEmpty) {
                                final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                                if (!emailRegex.hasMatch(newEmail)) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('Please enter a valid email address.')),
                                  );
                                  return;
                                }
                              }

                              setSheetState(() => isSaving = true);

                              try {
                                final success = await repository.updateProfile(
                                  name: newName,
                                  email: newEmail.isNotEmpty ? newEmail : null,
                                  phone: profile.phone,
                                );
                                if (context.mounted) {
                                  // Local state is already updated optimistically by updateProfile.
                                  // Always close the sheet; show warning only if backend sync failed.
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    success
                                        ? const SnackBar(
                                            content: Text('Profile updated successfully.'))
                                        : const SnackBar(
                                            content: Text(
                                                'Profile saved locally. Could not sync to server — will retry on next login.'),
                                            duration: Duration(seconds: 4),
                                          ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Profile saved locally. Could not connect to server to sync changes.'),
                                      duration: Duration(seconds: 4),
                                    ),
                                  );
                                }
                              } finally {
                                if (sheetContext.mounted) {
                                  setSheetState(() => isSaving = false);
                                }
                              }
                            },
                      child: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Changes'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showPersonalInfoModal(BuildContext context, UserProfile profile) {
    final memberDateStr =
        '${profile.memberSince.day}/${profile.memberSince.month}/${profile.memberSince.year}';

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personal Information',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                _InfoRow(label: 'Account ID', value: profile.id),
                _InfoRow(label: 'Full Name', value: profile.name),
                _InfoRow(label: 'Email Address', value: profile.email),
                _InfoRow(label: 'Mobile Number', value: profile.phone),
                _InfoRow(label: 'Member Since', value: memberDateStr),
                _InfoRow(
                  label: 'Default City',
                  value: profile.preferredLocation,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSavedServicesModal(BuildContext context) {
    final services = const HomeRepository().getPopularServices();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: ValueListenableBuilder<Set<String>>(
              valueListenable:
                  SavedServicesRepository.instance.savedServiceIdsNotifier,
              builder: (context, savedIds, _) {
                final savedServices = SavedServicesRepository.instance
                    .getSavedServices(services);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved Services (${savedServices.length})',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (savedServices.isEmpty)
                      FixKaroEmptyState(
                        title: 'No saved services',
                        description:
                            'Bookmark services on Home or Service details to easily find them later.',
                        action: ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            if (onNavigateToTab != null) {
                              onNavigateToTab!(0);
                            }
                          },
                          child: const Text('Browse Services'),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: savedServices.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final service = savedServices[index];
                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: FixKaroDesignSystem.heroSurface,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Icon(
                                          Icons.build_circle_outlined,
                                          color: FixKaroTheme.softFawn,
                                          size: 24,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              service.name,
                                              style: Theme.of(context).textTheme.titleMedium,
                                            ),
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.star_rounded,
                                                  size: 16,
                                                  color: FixKaroDesignSystem.warningAmber,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '${service.rating}',
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                                ),
                                                const SizedBox(width: 8),
                                                const Text('•', style: TextStyle(color: Colors.grey)),
                                                const SizedBox(width: 8),
                                                Icon(
                                                  Icons.schedule_rounded,
                                                  size: 14,
                                                  color: Colors.grey[600],
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  service.duration,
                                                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              service.price,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: FixKaroTheme.carbonBlack,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.favorite_rounded,
                                          color: FixKaroDesignSystem.errorRose,
                                        ),
                                        tooltip: 'Remove from Saved',
                                        onPressed: () {
                                          SavedServicesRepository.instance.toggleSave(service);
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () {
                                            Navigator.of(context).pop();
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => ServiceDetailsScreen(service: service),
                                              ),
                                            );
                                          },
                                          child: const Text('View Details'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: () {
                                            Navigator.of(context).pop();
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => SelectAddressScreen(service: service),
                                              ),
                                            );
                                          },
                                          child: const Text('Book Now'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _showSavedAddressesModal(BuildContext context) {
    if (BookingRepository.instance.getAddresses().isEmpty) {
      BookingRepository.instance.fetchAddressesFromBackend();
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return ValueListenableBuilder<List<UserAddress>>(
              valueListenable: BookingRepository.instance.addressesNotifier,
              builder: (context, addresses, _) {

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Saved Addresses',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.add_location_alt_rounded),
                          tooltip: 'Add New Address',
                          onPressed: () async {
                            final res = await AddressFormSheet.show(context);
                            if (res != null) {
                              setModalState(() {});
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (addresses.isEmpty)
                      FixKaroEmptyState(
                        title: 'No addresses saved',
                        description:
                            'Add your home or office address for fast checkout.',
                        action: ElevatedButton.icon(
                          onPressed: () async {
                            final res = await AddressFormSheet.show(context);
                            if (res != null) {
                              setModalState(() {});
                            }
                          },
                          icon: const Icon(Icons.add_location_alt_rounded,
                              size: 16),
                          label: const Text('Add Address'),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: addresses.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final addr = addresses[index];
                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    addr.title.toLowerCase().contains('home')
                                        ? Icons.home_rounded
                                        : Icons.work_rounded,
                                    color: FixKaroTheme.softFawn,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              addr.title,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelLarge,
                                            ),
                                            if (addr.isDefault) ...[
                                              const SizedBox(width: 8),
                                              const FixKaroStatusBadge(
                                                label: 'Default',
                                                color: FixKaroDesignSystem.successGreen,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          addr.fullAddress,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ),
                                   IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    tooltip: 'Edit Address',
                                    onPressed: () async {
                                      final res = await AddressFormSheet.show(
                                        context,
                                        addressToEdit: addr,
                                      );
                                      if (res != null) {
                                        setModalState(() {});
                                      }
                                    },
                                  ),
                                  PopupMenuButton<String>(
                                    icon: const Icon(Icons.more_vert_rounded, size: 18),
                                    tooltip: 'More options',
                                    onSelected: (action) async {
                                      if (action == 'default' && !addr.isDefault) {
                                        await BookingRepository.instance
                                            .setDefaultAddressOnBackend(addr.id);
                                        setModalState(() {});
                                      } else if (action == 'delete') {
                                        final confirm = await showDialog<bool>(
                                          context: context,
                                          builder: (_) => AlertDialog(
                                            title: const Text('Delete Address'),
                                            content: Text(
                                                'Remove "${addr.title}"? This cannot be undone.'),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(context, false),
                                                child: const Text('Cancel'),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(context, true),
                                                child: const Text('Delete',
                                                    style: TextStyle(
                                                        color: Colors.red)),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirm == true) {
                                          await BookingRepository.instance
                                              .deleteAddressOnBackend(addr.id);
                                          setModalState(() {});
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      if (!addr.isDefault)
                                        const PopupMenuItem(
                                          value: 'default',
                                          child: Row(
                                            children: [
                                              Icon(Icons.check_circle_outline,
                                                  size: 18,
                                                  color: Colors.green),
                                              SizedBox(width: 8),
                                              Text('Set as Default'),
                                            ],
                                          ),
                                        ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Row(
                                          children: [
                                            Icon(Icons.delete_outline_rounded,
                                                size: 18, color: Colors.red),
                                            SizedBox(width: 8),
                                            Text('Delete',
                                                style:
                                                    TextStyle(color: Colors.red)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: FixKaroDesignSystem.spacingLg),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final res = await AddressFormSheet.show(context);
                          if (res != null) {
                            setModalState(() {});
                          }
                        },
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add New Address'),
                      ),
                    ),
                  ],
                ),
              ),
            );
              },
            );
          },
        );
      },
    );
  }


  void _showLanguageModal(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    final languages = [
      'English',
      'Hindi (हिंदी)',
      'Tamil (தமிழ்)',
      'Telugu (తెలుగు)',
      'Marathi (मराठी)',
      'Bengali (বাংলা)',
      'Gujarati (ગુજરાતી)',
      'Kannada (ಕನ್ನಡ)',
      'Malayalam (മലയാളം)',
      'Punjabi (ਪੰਜਾਬੀ)'
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    FixKaroDesignSystem.spacingLg,
                    FixKaroDesignSystem.spacingMd,
                    FixKaroDesignSystem.spacingLg,
                    FixKaroDesignSystem.spacingMd,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: FixKaroTheme.mutedText.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Text(
                        'Select Language',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'App interface will update to the selected language.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: languages.map(
                      (lang) {
                        final cleanLang = lang.split(' ')[0];
                        final isSelected =
                            profile.preferredLanguage.contains(cleanLang);
                        return ListTile(
                          title: Text(lang),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: FixKaroTheme.softFawn,
                                )
                              : null,
                          onTap: () {
                            repository.updatePreferences(
                                preferredLanguage: lang);
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Language changed to $lang.')),
                            );
                          },
                        );
                      },
                    ).toList(),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showLocationPrefModal(
    BuildContext context,
    UserProfile profile,
    ProfileRepository repository,
  ) {
    final cities = ['Delhi', 'Mumbai', 'Bengaluru', 'Hyderabad', 'Pune', 'Chennai'];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Location Preference',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose your preferred primary city for service recommendations.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                ...cities.map(
                  (city) {
                    final isSelected = profile.preferredLocation == city;
                    return ListTile(
                      title: Text(city),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: FixKaroTheme.softFawn,
                            )
                          : null,
                      onTap: () {
                        repository.updatePreferences(
                          preferredLocation: city,
                        );
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Default city updated to $city.'),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }



  void _showFaqsModal(BuildContext context) {
    final faqs = [
      {
        'q': 'How do I book a home service on FixKaro?',
        'a': 'Select a service from the Home tab, review details, pick your address and date/time slot, and tap Confirm Booking.'
      },
      {
        'q': 'What if I need to reschedule my booking?',
        'a': 'You can reschedule any active booking from the My Bookings tab up to 2 hours before your chosen slot.'
      },
      {
        'q': 'Are FixKaro service professionals background checked?',
        'a': 'Yes! All technicians undergo identity verification, skills assessment, and police background verification.'
      },
      {
        'q': 'What is the 30-day FixKaro Guarantee?',
        'a': 'If the issue recurs within 30 days of service, our technician will re-examine and fix it free of charge.'
      },
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Frequently Asked Questions',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),
                  ...faqs.map(
                    (faq) => ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        faq['q']!,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            faq['a']!,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showContactUsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Contact Us',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  SupportConfig.is24x7
                      ? 'Our support team is available 24x7.'
                      : 'Support available ${SupportConfig.supportHours}.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                if (SupportConfig.supportPhone.isNotEmpty) ...[
                  ListTile(
                    leading: const Icon(Icons.phone_rounded, color: FixKaroTheme.softFawn),
                    title: const Text('Toll-Free Support Line'),
                    subtitle: Text(SupportConfig.supportPhoneDisplay),
                    trailing: const Icon(Icons.call, size: 20),
                    onTap: () => SupportService.launchCall(),
                  ),
                ],
                if (SupportConfig.supportWhatsapp.isNotEmpty) ...[
                  ListTile(
                    leading: const Icon(Icons.chat_bubble_rounded, color: FixKaroTheme.softFawn),
                    title: const Text('WhatsApp Support'),
                    subtitle: Text(SupportConfig.supportWhatsappDisplay),
                    trailing: const Icon(Icons.open_in_new, size: 20),
                    onTap: () => SupportService.launchWhatsapp(),
                  ),
                ],
                if (SupportConfig.supportEmail.isNotEmpty) ...[
                  ListTile(
                    leading: const Icon(Icons.email_rounded, color: FixKaroTheme.softFawn),
                    title: const Text('Email Support'),
                    subtitle: Text(SupportConfig.supportEmail),
                    trailing: const Icon(Icons.mail_outline, size: 20),
                    onTap: () => SupportService.launchEmail(subject: 'FixKaro Customer Support'),
                  ),
                ],
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showTermsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Terms & Conditions',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),
                  Text(
                    '1. Service Agreement\nFixKaro acts as an aggregator connecting customers with background-verified service professionals.\n\n'
                    '2. Pricing & Payments\nAll estimates provided are transparent base charges. Final costs may vary if additional parts or scope of work are approved by customer.\n\n'
                    '3. Cancellation Policy\nFree cancellation is available up to 2 hours prior to scheduled slot time.\n\n'
                    '4. FixKaro Guarantee\nOur 30-day service warranty covers rework for the specific scope of service delivered.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('I Understand'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showPrivacyModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Privacy Policy',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),
                  Text(
                    '1. Data Collection\nWe collect personal details (name, email, phone, location) solely to fulfill home service bookings and improve user experience.\n\n'
                    '2. Data Protection\nYour personal data is encrypted in transit and at rest. We never sell your personal contact information to third parties.\n\n'
                    '3. Location Permissions\nLocation access is strictly used to match you with nearby service technicians and present relevant local services.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _confirmLogout(
    BuildContext context,
    ProfileRepository repository,
  ) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Log Out'),
          content: const Text('Are you sure you want to log out of FixKaro?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.errorRose,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(context).pop();
                repository.logout();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Logged out successfully.')),
                );
              },
              child: const Text('Log Out'),
            ),
          ],
        );
      },
    );
  }

  void _confirmDeleteAccount(
    BuildContext context,
    ProfileRepository repository,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        bool isDeleting = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Delete Account?'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'This action permanently deletes your account, personal data, and all service history from FixKaro. This cannot be undone.',
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, size: 18, color: FixKaroDesignSystem.errorRose),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Accounts with active bookings cannot be deleted.',
                              style: TextStyle(fontSize: 12, color: FixKaroDesignSystem.errorRose),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDeleting) ...[ 
                      const SizedBox(height: 16),
                      const Center(child: CircularProgressIndicator()),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Keep Account'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FixKaroDesignSystem.errorRose,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isDeleting
                      ? null
                      : () async {
                          setDialogState(() => isDeleting = true);
                          final result = await repository.deleteAccount();
                          if (!dialogContext.mounted) return;
                          Navigator.of(dialogContext).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(result['message'] as String? ?? ''),
                                duration: const Duration(seconds: 4),
                              ),
                            );
                          }
                        },
                  child: const Text('Delete Account'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        FixKaroSectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: FixKaroDesignSystem.cardBorder,
                    indent: 52,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: FixKaroTheme.softFawn),
      title: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          Text(value, style: Theme.of(context).textTheme.labelLarge),
        ],
      ),
    );
  }
}

class IndianPhoneInputFormatter extends TextInputFormatter {
  const IndianPhoneInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('91') && digits.length > 10) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length > 10) {
      digits = digits.substring(1);
    }
    if (digits.length > 10) {
      digits = digits.substring(0, 10);
    }
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}


