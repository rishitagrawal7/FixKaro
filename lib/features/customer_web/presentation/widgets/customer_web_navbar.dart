import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/network/auth_repository.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/admin/data/admin_repository.dart';
import '../../../../features/admin/presentation/admin_shell.dart';
import '../../../../features/profile/data/notification_repository.dart';
import '../../../../features/profile/data/profile_repository.dart';
import '../../../../core/services/storage_service.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../cart/domain/cart_item.dart';
import '../../data/wallet_repository.dart';
import '../views/customer_web_auth_modal.dart';
import '../views/customer_web_cart_modal.dart';
import '../views/customer_web_notifications_modal.dart';
import '../views/customer_web_support_modal.dart';
import '../views/customer_web_wallet_modal.dart';
import '../../../home/data/location_state.dart';
import '../views/customer_web_location_modal.dart';
import 'customer_web_responsive_container.dart';

class CustomerWebNavbar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;
  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenCart;
  final ValueChanged<String>? onOpenBooking;

  const CustomerWebNavbar({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
    this.onOpenDrawer,
    this.onOpenCart,
    this.onOpenBooking,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    final isTablet = CustomerWebResponsiveContainer.isTablet(context);
    final isDesktop = CustomerWebResponsiveContainer.isDesktop(context);

    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: isMobile ? 0 : (isTablet ? 12 : 24),
        vertical: isMobile ? 0 : 12,
      ),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface.withValues(alpha: isMobile ? 1.0 : 0.96),
        borderRadius: BorderRadius.circular(isMobile ? 0 : 24),
        border: isMobile
            ? const Border(bottom: BorderSide(color: FixKaroDesignSystem.cardBorder))
            : Border.all(color: FixKaroDesignSystem.cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: FixKaroTheme.carbonBlack.withValues(alpha: isMobile ? 0.04 : 0.08),
            blurRadius: isMobile ? 10 : 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 4 : (isTablet ? 12 : 24),
        vertical: 12,
      ),
      child: CustomerWebResponsiveContainer(
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            if (isMobile) ...[
              IconButton(
                onPressed: onOpenDrawer,
                icon: const Icon(Icons.menu_rounded, color: FixKaroTheme.carbonBlack),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                splashRadius: 20,
              ),
              const SizedBox(width: 2),
            ],
            // Brand Logo & Name
            InkWell(
              onTap: () => onItemSelected(0),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.all(isMobile ? 4 : 6),
                    decoration: BoxDecoration(
                      color: FixKaroTheme.softFawn,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.home_repair_service_rounded,
                      color: FixKaroTheme.carbonBlack,
                      size: isMobile ? 16 : 18,
                    ),
                  ),
                  SizedBox(width: isMobile ? 6 : 8),
                  Text(
                    'FixKaro',
                    style: TextStyle(
                      fontSize: isMobile ? 18 : 20,
                      fontWeight: FontWeight.w800,
                      color: FixKaroTheme.carbonBlack,
                      letterSpacing: -0.5,
                    ),
                  ),
                  if (!isMobile) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.heroSurface,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: const Text(
                        'WEB',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!isMobile) SizedBox(width: isTablet ? 12 : 24),

            // Desktop Navigation Links
            if (!isMobile)
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNavLink(context, title: 'Home', index: 0),
                      _buildNavLink(context, title: 'Services', index: 1),
                      _buildNavLink(context, title: 'My Bookings', index: 2),
                      _buildNavLink(context, title: 'Live Tracking', index: 3),
                      _buildNavLink(context, title: 'Chat', index: 4),
                    ],
                  ),
                ),
              )
            else
              const Spacer(),

            // Actions (Location + Cart + Auth)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isDesktop) ...[
                  ValueListenableBuilder<FixKaroLocationState>(
                    valueListenable: CustomerWebLocationNotifier.instance.locationNotifier,
                    builder: (ctx, loc, _) {
                      return Tooltip(
                        message: 'Selected Service City & PIN: ${loc.displayName} (${loc.pincode ?? "110070"})',
                        child: InkWell(
                          onTap: () => CustomerWebLocationModal.show(context),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.35)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.location_on_rounded, size: 14, color: FixKaroTheme.carbonBlack),
                                const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 120),
                                  child: Text(
                                    loc.cityName ?? 'Delhi NCR',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: FixKaroTheme.carbonBlack,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: FixKaroTheme.carbonBlack),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                _buildCartButton(context),
                const SizedBox(width: 4),
                ValueListenableBuilder<bool>(
                  valueListenable: ProfileRepository.instance.isLoggedInNotifier,
                  builder: (context, isLoggedIn, _) {
                    if (!isLoggedIn) {
                      return ElevatedButton.icon(
                        onPressed: () => CustomerWebAuthModal.show(context),
                        icon: const Icon(Icons.person_outline, size: 14, color: FixKaroTheme.carbonBlack),
                        label: Text(isMobile ? 'Login' : 'Customer Login'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroTheme.softFawn,
                          foregroundColor: FixKaroTheme.carbonBlack,
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 8 : 18,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          ),
                          textStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: isMobile ? 12 : 13),
                          elevation: 0,
                        ),
                      );
                    }

                    final profile = ProfileRepository.instance.currentProfile;
                    final displayName = profile.name.isNotEmpty
                        ? profile.name
                        : (profile.phone.isNotEmpty ? profile.phone : 'Customer');

                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    // Notification Bell Button with Unread Badge (desktop, tablet, and mobile >= 375)
                    if (!isMobile || MediaQuery.sizeOf(context).width >= 375) ...[
                      ValueListenableBuilder<List<FixKaroNotification>>(
                        valueListenable: NotificationRepository.instance.notificationsNotifier,
                        builder: (ctx, notifications, _) {
                          final unreadCount = notifications.where((n) => !n.isRead).length;

                          return Stack(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.notifications_outlined, color: FixKaroTheme.carbonBlack, size: 22),
                                tooltip: 'Notifications',
                                padding: isMobile ? EdgeInsets.zero : const EdgeInsets.all(8),
                                constraints: isMobile
                                    ? const BoxConstraints(minWidth: 36, minHeight: 36)
                                    : const BoxConstraints(minWidth: 48, minHeight: 48),
                                onPressed: () => CustomerWebNotificationsModal.show(context, onOpenBooking: onOpenBooking),
                                splashRadius: 20,
                              ),
                              if (unreadCount > 0)
                                Positioned(
                                  right: 6,
                                  top: 6,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: FixKaroDesignSystem.errorRose,
                                      shape: BoxShape.circle,
                                    ),
                                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                    child: Text(
                                      unreadCount > 9 ? '9+' : '$unreadCount',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(width: 4),
                    ],

                    // FixKaro Wallet Button (Desktop Only to protect tablet width)
                    if (isDesktop) ...[
                      ValueListenableBuilder<double>(
                        valueListenable: WalletRepository.instance.balanceNotifier,
                        builder: (ctx, balance, _) {
                          return Tooltip(
                            message: 'FixKaro Wallet Balance: ₹${balance.toStringAsFixed(2)}',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => const CustomerWebWalletModal(),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.account_balance_wallet_rounded, color: FixKaroTheme.softFawn, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      '₹${balance.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        color: FixKaroTheme.carbonBlack,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                    ],

                    // User Profile Popup Menu
                    PopupMenuButton<String>(
                      color: FixKaroDesignSystem.cardSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                      ),
                      onSelected: (value) {
                        if (value == 'admin_mode') {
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
                              role: auth?.role ?? 'ADMIN',
                              token: token,
                            );
                            adminRepo.isAuthenticatedNotifier.value = true;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AdminShell(),
                            ),
                          );
                        } else if (value == 'profile') {
                          onItemSelected(5);
                        } else if (value == 'wallet') {
                          showDialog(
                            context: context,
                            builder: (_) => const CustomerWebWalletModal(),
                          );
                        } else if (value == 'bookings') {
                          onItemSelected(2);
                        } else if (value == 'notifications') {
                          CustomerWebNotificationsModal.show(context, onOpenBooking: onOpenBooking);
                        } else if (value == 'support') {
                          CustomerWebSupportModal.show(context);
                        } else if (value == 'logout') {
                          AuthRepository.instance.logout();
                          ProfileRepository.instance.isLoggedInNotifier.value = false;
                          onItemSelected(0);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Logged out of FixKaro Customer Web.')),
                          );
                        }
                      },
                      itemBuilder: (ctx) {
                        final auth = AuthRepository.instance.currentUserNotifier.value;
                        final adminCtx = AdminRepository.instance.adminContextNotifier.value;
                        final hasAdmin = (adminCtx != null) ||
                            (auth != null && (auth.role == 'ADMIN' || auth.role == 'STAFF' || auth.role == 'SUPERADMIN'));

                        return [
                          PopupMenuItem(
                            value: 'profile',
                            child: Row(
                              children: [
                                const Icon(Icons.person_outline, color: FixKaroTheme.carbonBlack, size: 18),
                                const SizedBox(width: 10),
                                Text(displayName, style: const TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          if (hasAdmin)
                            const PopupMenuItem(
                              value: 'admin_mode',
                              child: Row(
                                children: [
                                  Icon(Icons.admin_panel_settings_rounded, color: Color(0xFFD5B572), size: 18),
                                  SizedBox(width: 10),
                                  Text(
                                    'Admin Mode',
                                    style: TextStyle(
                                      color: Color(0xFF8C7132),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const PopupMenuItem(
                            value: 'bookings',
                            child: Row(
                              children: [
                                Icon(Icons.receipt_long_outlined, color: FixKaroTheme.carbonBlack, size: 18),
                                SizedBox(width: 10),
                                Text('My Bookings', style: TextStyle(color: FixKaroTheme.carbonBlack)),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'support',
                            child: Row(
                              children: [
                                Icon(Icons.headset_mic_outlined, color: FixKaroTheme.carbonBlack, size: 18),
                                SizedBox(width: 10),
                                Text('Help & Support', style: TextStyle(color: FixKaroTheme.carbonBlack)),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'logout',
                            child: Row(
                              children: [
                                Icon(Icons.logout_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                                SizedBox(width: 10),
                                Text('Log Out', style: TextStyle(color: FixKaroDesignSystem.errorRose)),
                              ],
                            ),
                          ),
                        ];
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.heroSurface.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: FixKaroTheme.softFawn,
                              child: Text(
                                displayName.isNotEmpty ? displayName[0].toUpperCase() : 'C',
                                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (!isMobile) ...[
                              const SizedBox(width: 8),
                              Text(
                                displayName,
                                style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.keyboard_arrow_down, color: FixKaroTheme.mutedText, size: 18),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ],
    ),
  ),
);
}

  Widget _buildCartButton(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    return ValueListenableBuilder<List<CartItem>>(
      valueListenable: CartRepository.instance.itemsNotifier,
      builder: (ctx, items, _) {
        final count = CartRepository.instance.totalItemCount;
        return Stack(
          children: [
            IconButton(
              icon: const Icon(Icons.shopping_bag_outlined, color: FixKaroTheme.carbonBlack, size: 22),
              tooltip: 'Cart ($count items)',
              padding: isMobile ? EdgeInsets.zero : const EdgeInsets.all(8),
              constraints: isMobile
                  ? const BoxConstraints(minWidth: 36, minHeight: 36)
                  : const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () {
                if (onOpenCart != null) {
                  onOpenCart!();
                } else {
                  CustomerWebCartModal.show(context);
                }
              },
              splashRadius: 20,
            ),
            if (count > 0)
              Positioned(
                right: 6,
                top: 6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: FixKaroTheme.softFawn,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    style: const TextStyle(
                      color: FixKaroTheme.carbonBlack,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildNavLink(
    BuildContext context, {
    required String title,
    required int index,
  }) {
    final isSelected = selectedIndex == index;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: () => onItemSelected(index),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? FixKaroDesignSystem.heroSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}
