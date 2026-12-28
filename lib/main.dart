import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/audit_service.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'features/app_shell.dart';
import 'features/auth/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (details) {
    return Material(
      color: const Color(0xFFF8FAFC),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'UI Error:\n${details.exceptionAsString()}',
            style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
          ),
        ),
      ),
    );
  };

  Object? initError;
  try {
    if (kIsWeb) {
      await Firebase.initializeApp(options: webFirebaseOptions());
    } else {
      await Firebase.initializeApp();
    }
    try {
      FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
    } catch (_) {}
    AuditService.init();
  } catch (e) {
    initError = e;
    debugPrint('Firebase initialization failed: $e');
  }

  if (initError != null) {
    runApp(_InitErrorApp(error: initError));
    return;
  }

  runApp(const ProviderScope(child: ItDailyTasksApp()));
}

class _InitErrorApp extends StatelessWidget {
  const _InitErrorApp({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 56, color: Colors.red),
                  const SizedBox(height: 12),
                  const Text('Firebase initialization failed',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('$error', textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ItDailyTasksApp extends ConsumerStatefulWidget {
  const ItDailyTasksApp({super.key});
  @override
  ConsumerState<ItDailyTasksApp> createState() => _ItDailyTasksAppState();
}

class _ItDailyTasksAppState extends ConsumerState<ItDailyTasksApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    return MaterialApp(
      title: 'IT Daily Tasks',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _themeMode,
      home: auth.when(
        loading: () => const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Loading...'),
              ],
            ),
          ),
        ),
        error: (error, _) => Scaffold(
          body: Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Firebase auth error: $error'))),
        ),
        data: (user) => user == null
            ? const LoginScreen()
            : AppShell(onThemeModeChanged: (mode) => setState(() => _themeMode = mode)),
      ),
    );
  }
}
