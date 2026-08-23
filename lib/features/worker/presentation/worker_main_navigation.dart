import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';
import 'worker_dashboard_view.dart';
import 'worker_login_screen.dart';
import 'worker_profile_view.dart';
import 'worker_tasks_view.dart';

class WorkerMainNavigation extends StatefulWidget {
  const WorkerMainNavigation({super.key});

  @override
  State<WorkerMainNavigation> createState() => _WorkerMainNavigationState();
}

class _WorkerMainNavigationState extends State<WorkerMainNavigation> {
  int _currentIndex = 0;
  final WorkerRepository _repository = WorkerRepository.instance;

  void _onTabSelected(int index) {
    setState(() => _currentIndex = index);
  }

  Future<void> _handleLogout() async {
    await _repository.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const WorkerLoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (label: 'Home', title: 'Home'),
      (label: 'Jobs', title: 'My Jobs'),
      (label: 'Profile', title: 'My Profile'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.engineering_rounded,
                color: FixKaroTheme.softFawn, size: 22),
            const SizedBox(width: 8),
            Text(tabs[_currentIndex].title),
          ],
        ),
        actions: [
          if (_currentIndex == 0)
            ValueListenableBuilder(
              valueListenable: _repository.profileNotifier,
              builder: (_, profile, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: profile.isOnline
                            ? FixKaroDesignSystem.successGreen
                            : FixKaroTheme.mutedText,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      profile.isOnline ? 'Online' : 'Offline',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: profile.isOnline
                            ? FixKaroDesignSystem.successGreen
                            : FixKaroTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          WorkerDashboardView(onNavigateToTab: _onTabSelected),
          const WorkerTasksView(),
          WorkerProfileView(onLogout: _handleLogout),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.work_outline_rounded),
            selectedIcon: Icon(Icons.work_rounded),
            label: 'Jobs',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
