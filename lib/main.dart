// lib/main.dart
// BadminCAB Flutter Mobile App
// Version 20.26.8  Prod Owner Satheesh K.
//

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'app_state.dart';
import 'dashboard_screen.dart';
import 'players_management_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'license_screen.dart';
import 'app_theme.dart';
import 'club_profile.dart';
import 'screen_fit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Hides the Android system bars; a swipe shows them. No effect on Windows.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const BadminCABApp());
}

class BadminCABApp extends StatelessWidget {
  const BadminCABApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState(),
      // Consumer rebuilds MaterialApp when isLightTheme changes so the whole
      // app re-themes instantly without a restart.
      child: Consumer<AppState>(
        builder: (context, appState, _) => MaterialApp(
          title: 'BadminCAB',
          theme: appState.isLightTheme
              ? AppTheme.lightThemeData
              : AppTheme.themeData,
          builder: (context, child) => ScreenFit(child: child!),
          home: const LicenseGate(child: MainScreen()),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}

// ==================== MAIN SCREEN (Navigation shell) ====================
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    DashboardScreen(),
    PlayersManagementScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    // select: rebuild only when this changes, not on every timer tick.
    final timing = context
        .select<AppState, bool>((a) => a.isTimerRunning || a.isInBreak);
    final hideMenu = timing && _currentIndex == 0;

    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: hideMenu ? null : BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) async {
          // Leaving the Dashboard needs the club PIN.
          if (index != 0 && _currentIndex == 0) {
            if (!await ClubStore.unlock(context)) return;
          }
          if (mounted) setState(() => _currentIndex = index);
        },
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.navSelected,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(
              icon: Icon(Icons.people), label: 'Players'),
          BottomNavigationBarItem(
              icon: Icon(Icons.assessment), label: 'Reports'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}