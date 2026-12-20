import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'core/env.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'context/auth_provider.dart';
import 'features/interview/providers/interview_provider.dart';
import 'context/resume_provider.dart';
import 'context/dashboard_provider.dart';
import 'context/job_match_provider.dart';
import 'context/notification_inbox_provider.dart';
import 'context/appearance_provider.dart';
import 'core/theme.dart';
import 'core/responsive.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // Fail fast if the build is missing --dart-define-from-file=env.json.
    Env.validate();

    // Disable runtime fetching to use local bundled fonts
    GoogleFonts.config.allowRuntimeFetching = false;

    final shaderWarmup = _warmLiquidGlass();
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: Env.firebaseApiKey,
        appId: Env.firebaseAppId,
        messagingSenderId: Env.messagingSenderId,
        projectId: Env.firebaseProjectId,
        measurementId: Env.measurementId,
      ),
    );
    await shaderWarmup;

    // Wrap the app in the liquid-glass infrastructure. `brightnessResolver`
    // bridges Material's ThemeMode into the glass brightness cascade so the
    // nav bar's glass follows the app's light/dark theme under MaterialApp.
    runApp(
      LiquidGlassWidgets.wrap(
        child: const QlueApp(),
        brightnessResolver: Theme.maybeBrightnessOf,
      ),
    );
  } catch (e, stack) {
    // Show startup configuration failures on-device.
    debugPrint('FATAL: app initialization failed: $e\n$stack');
    runApp(_StartupErrorApp(error: e.toString()));
  }
}

Future<void> _warmLiquidGlass() async {
  // Warm the shader before the first glass surface renders to avoid a flash.
  try {
    await LiquidGlassWidgets.initialize();
  } catch (e) {
    debugPrint('[LiquidGlass] shader pre-warm skipped: $e');
  }
}

/// Minimal fallback UI shown when startup initialization throws, so the app
/// surface is never blank. Deliberately depends on nothing but material.
class _StartupErrorApp extends StatelessWidget {
  final String error;
  const _StartupErrorApp({required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: Colors.redAccent,
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Qlue failed to start',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class QlueApp extends StatefulWidget {
  const QlueApp({super.key});

  @override
  State<QlueApp> createState() => _QlueAppState();
}

class _QlueAppState extends State<QlueApp> {
  final _splashFinished = ValueNotifier(false);
  late final Timer _splashTimer;

  @override
  void initState() {
    super.initState();
    // Keep one deadline even if restoring the user rebuilds the account scope.
    _splashTimer = Timer(const Duration(seconds: 2), () {
      _splashFinished.value = true;
    });
  }

  @override
  void dispose() {
    _splashTimer.cancel();
    _splashFinished.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AppearanceProvider()),
        ChangeNotifierProvider(create: (_) => ThemeNotifier()),
      ],
      child: Consumer<AuthProvider>(
        builder: (_, auth, _) => MultiProvider(
          // Discard account-owned data, timers, routes and sockets on deletion,
          // sign-out or account switching. Appearance preferences remain shared.
          key: ValueKey(auth.currentUser?.uid),
          providers: [
            ChangeNotifierProvider(
              create: (_) =>
                  InterviewProvider()..resetForUser(auth.currentUser?.uid),
            ),
            ChangeNotifierProvider(create: (_) => ResumeProvider()),
            ChangeNotifierProvider(create: (_) => DashboardProvider()),
            ChangeNotifierProvider(create: (_) => JobMatchProvider()),
            ChangeNotifierProvider(
              create: (context) => NotificationInboxProvider(
                userId: auth.currentUser?.uid ?? '',
                dashboard: context.read<DashboardProvider>(),
              ),
            ),
          ],
          child: RouterWrapper(splashFinished: _splashFinished),
        ),
      ),
    );
  }
}

class RouterWrapper extends StatefulWidget {
  const RouterWrapper({super.key, required this.splashFinished});

  final ValueListenable<bool> splashFinished;

  @override
  State<RouterWrapper> createState() => _RouterWrapperState();
}

class _RouterWrapperState extends State<RouterWrapper> {
  late GoRouter _router;

  @override
  void initState() {
    super.initState();
    // Build the router once and let GoRouter handle updates via refreshListenable
    _router = buildAppRouter(
      context.read<AuthProvider>(),
      splashFinished: widget.splashFinished,
    );
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeNotifier = Provider.of<ThemeNotifier>(context);
    return AppThemeColorsProvider(
      colors: themeNotifier.colors,
      child: MaterialApp.router(
        title: 'Qlue AI',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        themeMode: themeNotifier.themeMode,
        routerConfig: _router,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: Responsive.clampMediaQuery(mq),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
    );
  }
}
