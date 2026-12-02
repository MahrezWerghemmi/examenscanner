import 'package:flutter/material.dart';

import 'store.dart';
import 'screens/exams_screen.dart';
import 'screens/correction_screen.dart';
import 'screens/results_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.I.init();
  runApp(const ExamApp());
}

class ExamApp extends StatelessWidget {
  const ExamApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Exam Manager',
    debugShowCheckedModeBanner: false,
    themeMode: ThemeMode.system,
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
    ),
    home: const HomeShell(),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  @override
  Widget build(BuildContext context) {
    const pages = [ExamsScreen(), CorrectionScreen(), ResultsScreen()];
    return Scaffold(
      // Keep each tab mounted when switching navigation destinations. This
      // preserves tab state and avoids deactivating notifier-dependent widget
      // trees during the same frame as the navigation rebuild.
      body: IndexedStack(index: _i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => setState(() => _i = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.assignment), label: 'Examens'),
          NavigationDestination(
            icon: Icon(Icons.document_scanner),
            label: 'Correction',
          ),
          NavigationDestination(
            icon: Icon(Icons.fact_check),
            label: 'Resultats',
          ),
        ],
      ),
    );
  }
}
