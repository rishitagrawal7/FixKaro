import 'package:fixkaro_app/features/onboarding/first_run_intro.dart';
import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'core/services/app_config_service.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/localization_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'core/widgets/app_status_views.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/profile/presentation/customer_login_screen.dart';

class FixKaroApp extends StatelessWidget {
  const FixKaroApp({super.key, this.showIntro = false});

  /// The first-run screens, shown once. Off unless the app asks (main.dart).
  final bool showIntro;

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static void _checkAgain() {
    AppConfigService.instance.initialize(clientType: AppClientType.customerApp);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: FixKaroLocalization.instance.currentLanguageNotifier,
      builder: (context, language, _) {
        return MaterialApp(
          key: ValueKey(language),
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          title: FixKaroLocalization.tr('app_name'),
          theme: FixKaroTheme.lightTheme,
          home: showIntro ? const FirstRunGate(child: HomeScreen()) : const HomeScreen(),
          routes: {
            CustomerLoginScreen.routeName: (_) => const CustomerLoginScreen(),
          },
          locale: Locale(FixKaroLocalization.instance.languageCode),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) {
            return ValueListenableBuilder<bool>(
              valueListenable: AppConfigService.instance.isMaintenanceActiveNotifier,
              builder: (context, isMaintenance, _) {
                if (isMaintenance) {
                  return AppMaintenanceView(onCheckAgain: _checkAgain);
                }

                return ValueListenableBuilder<bool>(
                  valueListenable: AppConfigService.instance.isForceUpdateRequiredNotifier,
                  builder: (context, isForceUpdate, _) {
                    if (isForceUpdate) {
                      return AppUpdateRequiredView(
                        onCheckAgain: _checkAgain,
                      );
                    }

                    return Column(
                      children: [
                        ValueListenableBuilder<bool>(
                          valueListenable: CustomerConnectivityService.instance.isOnlineNotifier,
                          builder: (context, isOnline, _) {
                            if (isOnline) return const SizedBox.shrink();
                            return const AppOfflineBanner();
                          },
                        ),
                        if (child != null) Expanded(child: UpdateAvailableHost(child: child)),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
