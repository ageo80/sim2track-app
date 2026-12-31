import 'dart:async';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'native.dart';
import 'pages/box_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/portal_page.dart';
import 'pages/sessions_page.dart';
import 'pages/setup_page.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  app = AppState(Native());
  unawaited(app.load());
  runApp(const Sim2TrackApp());
}

class Sim2TrackApp extends StatelessWidget {
  const Sim2TrackApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Sim2Track',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: ListenableBuilder(
          listenable: app,
          builder: (context, _) => !app.loaded ? const Scaffold(body: Center(child: CircularProgressIndicator())) : (app.signedIn ? HomePage(key: ValueKey(app.code)) : const OnboardingPage()),
        ),
      );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  /// Tasto indietro: prima le pagine del portale, poi la scheda Box, poi si esce.
  Future<void> _back() async {
    if (app.tab == AppState.portalTab && await app.native.portalBack()) return;
    app.showTab(0);
  }

  void _select(int i) => i == AppState.portalTab && app.tab == i ? app.showPortal(AppState.portalHome) : app.showTab(i);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: app.tab == 0,
        onPopInvokedWithResult: (done, _) { if (!done) unawaited(_back()); },
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: IndexedStack(index: app.tab, children: [const BoxPage(), const SetupPage(), const SessionsPage(), PortalPage(active: app.tab == AppState.portalTab)]),
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: S2T.surface,
            selectedIndex: app.tab,
            onDestinationSelected: _select,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.download_outlined), selectedIcon: Icon(Icons.download), label: 'Box'),
              NavigationDestination(icon: Icon(Icons.tune), label: 'Assetto'),
              NavigationDestination(icon: Icon(Icons.timer_outlined), selectedIcon: Icon(Icons.timer), label: 'Turni'),
              NavigationDestination(icon: Icon(Icons.public_outlined), selectedIcon: Icon(Icons.public), label: 'Portale'),
            ],
          ),
        ),
      );
}
