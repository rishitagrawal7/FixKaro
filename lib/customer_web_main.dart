import 'package:flutter/material.dart';
import 'core/design_system/fixkaro_design_system.dart';
import 'core/network/auth_repository.dart';
import 'core/services/feature_flag_service.dart';
import 'core/services/localization_service.dart';
import 'core/services/storage_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/customer_web/presentation/customer_web_shell.dart';
import 'features/profile/data/profile_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize storage and restore customer session if available
  await FixKaroStorageService.instance.init();
  await AuthRepository.instance.init();
  // Fetch remote feature flags and emergency controls from backend
  FeatureFlagService.instance.refresh();

  if (AuthRepository.instance.isAuthenticated) {
    final user = AuthRepository.instance.currentUserNotifier.value;
    if (user != null) {
      if (user.role == 'CUSTOMER' || user.role == 'ADMIN' || user.role == 'STAFF') {
        await ProfileRepository.instance.onLoginSuccess(user.phone);
      } else {
        // Reject non-customer/non-admin session (e.g. WORKER role) on customer web portal
        await AuthRepository.instance.logout();
      }
    }
  }

  runApp(const FixKaroCustomerWebApp());
}

class FixKaroCustomerWebApp extends StatelessWidget {
  final String? initialPath;

  const FixKaroCustomerWebApp({
    super.key,
    this.initialPath,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        return MaterialApp(
          key: ValueKey(language),
          debugShowCheckedModeBanner: false,
          title: FixKaroLocalization.tr('app_name'),
          theme: FixKaroTheme.lightTheme.copyWith(
            scaffoldBackgroundColor: FixKaroDesignSystem.ivoryMist,
            colorScheme: FixKaroTheme.lightTheme.colorScheme.copyWith(
              primary: FixKaroTheme.softFawn,
              surface: FixKaroDesignSystem.cardSurface,
              onSurface: FixKaroTheme.carbonBlack,
            ),
          ),
          home: CustomerWebShell(initialPath: initialPath),
          onGenerateRoute: (settings) {
            return MaterialPageRoute(
              settings: settings,
              builder: (context) => CustomerWebShell(
                initialPath: settings.name ?? initialPath,
              ),
            );
          },
        );
      },
    );
  }
}
