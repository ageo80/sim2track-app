import 'dart:async';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'native.dart';
import 'pages/box_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/sessions_page.dart';
import 'pages/settings_page.dart';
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
          builder: (context, _) => !app.loaded ? const Scaffold(body: Center(child: CircularProgressIndicator())) : (app.signedIn ? const HomePage() : const OnboardingPage()),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: _tab, children: const [BoxPage(), SetupPage(), SessionsPage(), SettingsPage()]),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: S2T.surface,
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.download_outlined), selectedIcon: Icon(Icons.download), label: 'Box'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Assetto'),
            NavigationDestination(icon: Icon(Icons.timer_outlined), selectedIcon: Icon(Icons.timer), label: 'Turni'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Impostazioni'),
          ],
        ),
      );
}
