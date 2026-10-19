import 'package:flutter/material.dart';

import 'core/design_system/fixkaro_design_system.dart';
import 'core/services/customer_connectivity_service.dart';
import 'core/services/localization_service.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/profile/presentation/customer_login_screen.dart';

class FixKaroApp extends StatelessWidget {
  const FixKaroApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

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
          home: const HomeScreen(),
          routes: {
            CustomerLoginScreen.routeName: (_) => const CustomerLoginScreen(),
          },
          builder: (context, child) {
            return Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: CustomerConnectivityService.instance.isOnlineNotifier,
                  builder: (context, isOnline, _) {
                    if (isOnline) return const SizedBox.shrink();
                    return Material(
                      color: FixKaroDesignSystem.errorRose,
                      child: SafeArea(
                        bottom: false,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                          alignment: Alignment.center,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'No internet connection. Changes will sync when reconnected.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (child != null) Expanded(child: child),
              ],
            );
          },
        );
      },
    );
  }
}
