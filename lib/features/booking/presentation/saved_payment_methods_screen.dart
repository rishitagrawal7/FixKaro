import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';

/// Saved Payment Methods screen.
///
/// [onNavigateToTab] — optional callback to switch HomeScreen tabs.
/// When provided, "Book a Service" navigates to tab 0 (Services).
/// When absent (e.g. standalone push), "Book a Service" pops to root.
class SavedPaymentMethodsScreen extends StatefulWidget {
  const SavedPaymentMethodsScreen({
    super.key,
    this.onNavigateToTab,
  });

  /// Callback from [HomeScreen] → switches to the given tab index.
  /// Tab 0 = Services/Home (service discovery).
  final ValueChanged<int>? onNavigateToTab;

  @override
  State<SavedPaymentMethodsScreen> createState() =>
      _SavedPaymentMethodsScreenState();
}

class _SavedPaymentMethodsScreenState
    extends State<SavedPaymentMethodsScreen> {
  List<Map<String, dynamic>> _methods = [];
  bool _isLoading = true;
  String? _error;

  /// Guards against double-tap on refresh / retry.
  bool _isRefreshing = false;
  /// Guards against double-tap on remove.
  bool _isRemoving = false;
  /// Guards against double-tap on set-default.
  bool _isSettingDefault = false;
  /// Guards against double-tap on "Book a Service".
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ─── Data Loading ────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (_isRefreshing) return;
    setState(() {
      _isRefreshing = true;
      _isLoading = _methods.isEmpty; // skeleton only on first load
      _error = null;
    });
    try {
      final data = await BookingRepository.instance.fetchSavedPaymentMethods();
      if (!mounted) return;
      setState(() {
        _methods = data;
        _isLoading = false;
        _isRefreshing = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final errStr = e.toString();
      final isConnectionError = errStr.contains('Failed to fetch') ||
          errStr.contains('SocketException') ||
          errStr.contains('ClientException') ||
          errStr.contains('XMLHttpRequest') ||
          errStr.contains('ECONNREFUSED') ||
          errStr.contains('Connection refused');
      final isAuthError = errStr.contains('401') ||
          errStr.contains('403') ||
          errStr.contains('UNAUTHORIZED');
      setState(() {
        _isLoading = false;
        _isRefreshing = false;
        if (isConnectionError) {
          _error =
              'Unable to load saved payment methods. Please check your connection and try again.';
        } else if (isAuthError) {
          _error = 'Please log in to view saved payment methods.';
        } else {
          _error =
              'Unable to load payment methods right now. Please try again.';
        }
      });
    }
  }

  // ─── Actions ─────────────────────────────────────────────────────────────

  Future<void> _setDefault(String id) async {
    if (_isSettingDefault) return;
    setState(() => _isSettingDefault = true);
    try {
      final ok =
          await BookingRepository.instance.setDefaultSavedPaymentMethod(id);
      if (!mounted) return;
      if (ok) {
        await _load();
      } else {
        _showSnackBar(
          'Unable to set default payment method. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSettingDefault = false);
    }
  }

  Future<void> _remove(String id, String label) async {
    if (_isRemoving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        ),
        title: const Text('Remove Payment Method'),
        content: Text(
          'Remove "$label" from your saved methods?\n\nYou can add it again after your next successful online booking.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isRemoving = true);
    try {
      final ok =
          await BookingRepository.instance.removeSavedPaymentMethod(id);
      if (!mounted) return;
      if (ok) {
        _showSnackBar('Payment method removed successfully.');
        await _load();
      } else {
        _showSnackBar(
          'Unable to remove payment method. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isRemoving = false);
    }
  }

  void _onAddPaymentMethod() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(FixKaroDesignSystem.radiusXl)),
      ),
      backgroundColor: FixKaroDesignSystem.cardSurface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.cardBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Icon(
                Icons.lock_rounded,
                color: FixKaroTheme.softFawn,
                size: 36,
              ),
              const SizedBox(height: 14),
              Text(
                'How Payment Methods Are Saved',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'FixKaro saves your payment instrument automatically '
                'when you complete your first online booking payment '
                'via Razorpay.\n\n'
                'Raw card numbers and CVV are never stored — only the '
                'secure tokenised reference provided by Razorpay is retained.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: FixKaroTheme.mutedText,
                      height: 1.6,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              _SecurityBadgeRow(),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.home_repair_service_rounded, size: 18),
                  label: const Text('Book a Service Now'),
                  onPressed: () {
                    Navigator.of(context).pop(); // close bottom sheet
                    _navigateToServices();
                  },
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Navigate to services (tab 0) or pop to root.
  void _navigateToServices() {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);
    try {
      if (widget.onNavigateToTab != null) {
        // Pop back to HomeScreen while keeping it alive, then switch tab.
        Navigator.of(context).popUntil((route) => route.isFirst);
        widget.onNavigateToTab!(0);
      } else {
        // Standalone: pop all the way back to root (HomeScreen tab 0).
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } finally {
      // Reset guard — widget may be disposed after navigation.
      if (mounted) setState(() => _isNavigating = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isError ? FixKaroDesignSystem.errorRose : null,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  IconData _methodIcon(String? type) {
    switch (type?.toLowerCase()) {
      case 'card':
        return Icons.credit_card_rounded;
      case 'upi':
        return Icons.account_balance_wallet_rounded;
      case 'netbanking':
        return Icons.account_balance_rounded;
      case 'wallet':
        return Icons.wallet_rounded;
      default:
        return Icons.payment_rounded;
    }
  }

  String _methodTypeLabel(String? type) {
    switch (type?.toLowerCase()) {
      case 'card':
        return 'Credit / Debit Card';
      case 'upi':
        return 'UPI';
      case 'netbanking':
        return 'Net Banking';
      case 'wallet':
        return 'Wallet';
      default:
        return type ?? 'Payment Method';
    }
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Payment Methods'),
        actions: [
          IconButton(
            onPressed: _isRefreshing ? null : _load,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? _buildSkeleton()
            : _error != null
                ? _buildErrorState()
                : _methods.isEmpty
                    ? _buildEmptyState()
                    : _buildMethodsList(),
      ),
    );
  }

  Widget _buildSkeleton() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Loading saved payment methods…',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: FixKaroTheme.mutedText,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: FixKaroEmptyState(
            title: 'Unable to Load',
            description: _error!,
            action: ElevatedButton.icon(
              onPressed: _isRefreshing ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: FixKaroDesignSystem.spacingLg,
        vertical: FixKaroDesignSystem.spacingXl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Illustration
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.softSand,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.credit_card_rounded,
                  size: 44,
                  color: FixKaroTheme.softFawn,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'No Saved Payment Methods',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Your payment method is securely saved after you complete '
                'your first online payment for a booking.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: FixKaroTheme.mutedText,
                      height: 1.6,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              // Security info card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.softSand,
                  borderRadius:
                      BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded,
                            size: 16, color: FixKaroTheme.softFawn),
                        const SizedBox(width: 6),
                        Text(
                          'Secured by Razorpay',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: FixKaroTheme.carbonBlack),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _SecurityBadgeRow(),
                    const SizedBox(height: 8),
                    Text(
                      '• Card numbers and CVV are never stored\n'
                      '• Only masked / tokenised references are saved\n'
                      '• Remove saved methods at any time',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: FixKaroTheme.mutedText,
                            height: 1.6,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Primary CTA — Add Payment Method (explains flow, Case B)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _onAddPaymentMethod,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('+ Add Payment Method'),
                ),
              ),
              const SizedBox(height: 12),

              // Secondary CTA — Book a Service
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isNavigating ? null : _navigateToServices,
                  icon: const Icon(
                    Icons.home_repair_service_rounded,
                    size: 18,
                  ),
                  label: const Text('Book a Service'),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'After your first online payment, your method will appear here automatically.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: FixKaroTheme.mutedText,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMethodsList() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        itemCount: _methods.length + 1, // +1 for Add button at bottom
        separatorBuilder: (_, _) =>
            const SizedBox(height: FixKaroDesignSystem.spacingMd),
        itemBuilder: (context, index) {
          // Last item: Add Payment Method card
          if (index == _methods.length) {
            return _buildAddMethodCard();
          }
          final m = _methods[index];
          return _buildMethodCard(m);
        },
      ),
    );
  }

  Widget _buildMethodCard(Map<String, dynamic> m) {
    final id = m['id'] as String? ?? '';
    final isDefault = m['isDefault'] == true;
    final methodType = m['methodType'] as String?;
    final maskedDetails = m['maskedDetails'] as String? ?? '—';
    final expiry = m['expiry'] as String?;
    final network = m['network'] as String?; // e.g. 'Visa', 'Mastercard'

    final displayTitle = [
      if (network != null && network.isNotEmpty) network,
      maskedDetails,
    ].join(' ');

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: FixKaroSectionCard(
          child: Row(
            children: [
              // Method icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.softSand,
                  borderRadius:
                      BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                ),
                child: Icon(
                  _methodIcon(methodType),
                  color: FixKaroTheme.softFawn,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),

              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayTitle,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (isDefault)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.successGreen
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: FixKaroDesignSystem.successGreen
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              'Default',
                              style: TextStyle(
                                color: FixKaroDesignSystem.successGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _methodTypeLabel(methodType),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: FixKaroTheme.mutedText,
                          ),
                    ),
                    if (expiry != null && expiry.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Expires $expiry',
                        style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: FixKaroTheme.mutedText,
                                ),
                      ),
                    ],
                  ],
                ),
              ),

              // Actions menu
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded,
                    color: FixKaroTheme.mutedText),
                tooltip: 'Options',
                onSelected: (action) {
                  if (action == 'default') _setDefault(id);
                  if (action == 'remove') _remove(id, displayTitle);
                },
                itemBuilder: (_) => [
                  if (!isDefault)
                    const PopupMenuItem(
                      value: 'default',
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Set as Default'),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded,
                            size: 18, color: FixKaroDesignSystem.errorRose),
                        const SizedBox(width: 10),
                        Text(
                          'Remove',
                          style: TextStyle(
                              color: FixKaroDesignSystem.errorRose),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddMethodCard() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: InkWell(
          onTap: _onAddPaymentMethod,
          borderRadius:
              BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          child: Container(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
            decoration: BoxDecoration(
              borderRadius:
                  BorderRadius.circular(FixKaroDesignSystem.radiusLg),
              border: Border.all(
                color: FixKaroTheme.softFawn.withValues(alpha: 0.5),
                width: 1.5,
                strokeAlign: BorderSide.strokeAlignInside,
              ),
              color: FixKaroDesignSystem.softSand,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.add_rounded, color: FixKaroTheme.softFawn),
                const SizedBox(width: 8),
                Text(
                  '+ Add Payment Method',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: FixKaroTheme.softFawn,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small row of security indicators used in both the empty state and
/// the "Add Payment Method" bottom sheet.
class _SecurityBadgeRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: const [
        _SecurityChip(label: 'PCI-DSS Compliant'),
        _SecurityChip(label: 'Tokenised'),
        _SecurityChip(label: '256-bit SSL'),
      ],
    );
  }
}

class _SecurityChip extends StatelessWidget {
  const _SecurityChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_rounded,
              size: 11, color: FixKaroDesignSystem.successGreen),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: FixKaroDesignSystem.successGreen,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
