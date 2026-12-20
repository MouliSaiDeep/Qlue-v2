import 'dart:async';

import 'screens/interview/interview_screen_awake.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:frontend/screens/interview/feedback_report_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'context/auth_provider.dart';
import 'context/dashboard_provider.dart';
import 'context/job_match_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/tabs/tabs_screen.dart';
import 'screens/tabs/dashboard_screen.dart';
import 'screens/tabs/ai_modules_screen.dart';
import 'screens/tabs/history_screen.dart';
import 'screens/tabs/profile_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/interview/interview_session_screen.dart';
import 'screens/resume/resume_upload_screen.dart';
import 'screens/resume/resume_detail_screen.dart';
import 'core/models/session_model.dart';
import 'screens/interview/job_match_screen.dart';
import 'screens/interview/saved_job_matches_screen.dart';

CustomTransitionPage _buildSlideTransitionPage({
  required GoRouterState state,
  required Widget child,
  required int targetIndex,
}) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: RepaintBoundary(child: child),
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      // Determine direction based on the current active index and this page's index
      // But for secondary animation (exiting), we need to know the NEXT index
      // TODO: Refactor to use provider-based tab state instead of static variables
      // Current implementation uses statics for slide direction calculation
      final targetIsHigher = TabsScreen.currentIndex > targetIndex;

      // 1. INCOMING SLIDE (from animation)
      // If this page is the one being navigated TO
      final lastIndex = TabsScreen.lastIndex;
      final slideInFromRight = targetIndex > lastIndex;
      final beginIncoming = slideInFromRight
          ? const Offset(1.0, 0.0)
          : const Offset(-1.0, 0.0);

      final incomingTransition = animation.drive(
        Tween(
          begin: beginIncoming,
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutQuart)),
      );

      // 2. OUTGOING SLIDE (from secondaryAnimation)
      // If this page is the one being navigated AWAY FROM
      // If we are moving to a higher index, slide this page to the left
      final beginOutgoing = Offset.zero;
      final endOutgoing = targetIsHigher
          ? const Offset(-1.0, 0.0)
          : const Offset(1.0, 0.0);

      final outgoingTransition = secondaryAnimation.drive(
        Tween(
          begin: beginOutgoing,
          end: endOutgoing,
        ).chain(CurveTween(curve: Curves.easeOutQuart)),
      );

      return SlideTransition(
        position: incomingTransition,
        child: SlideTransition(position: outgoingTransition, child: child),
      );
    },
  );
}

class _SplashScreen extends StatefulWidget {
  const _SplashScreen();

  @override
  State<_SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<_SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _prefetchScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _animation = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    if (_prefetchScheduled || !auth.isAuthenticated) return;
    _prefetchScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.read<AuthProvider>().isAuthenticated) return;
      unawaited(context.read<DashboardProvider>().refreshNow());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FadeTransition(
          opacity: _animation,
          child: const Text(
            "Qlue AI",
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: 2,
            ),
          ),
        ),
      ),
    );
  }
}

GoRouter buildAppRouter(
  AuthProvider authProvider, {
  required ValueListenable<bool> splashFinished,
}) {
  return GoRouter(
    observers: [interviewRouteObserver],
    initialLocation: '/splash',
    refreshListenable: Listenable.merge([authProvider, splashFinished]),
    redirect: (context, state) {
      if (!splashFinished.value) {
        return state.matchedLocation == '/splash' ? null : '/splash';
      }

      final isAuthPage =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/register' ||
          state.matchedLocation == '/verify-email';

      if (authProvider.isInitializing) {
        return isAuthPage ? null : '/login';
      }

      final isAuthenticated = authProvider.isAuthenticated;
      if (authProvider.requiresEmailVerification) {
        return state.matchedLocation == '/verify-email'
            ? null
            : '/verify-email';
      }

      if (state.matchedLocation == '/splash') {
        return isAuthenticated ? '/dashboard' : '/login';
      }

      if (!isAuthenticated && state.matchedLocation == '/verify-email') {
        return '/login';
      }
      if (!isAuthenticated && !isAuthPage) {
        return '/login';
      }

      if (isAuthenticated && isAuthPage) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const ExactLoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const ExactRegisterScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (context, state) => const VerifyEmailScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => TabsScreen(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) => _buildSlideTransitionPage(
              state: state,
              child: const DashboardScreen(),
              targetIndex: 0,
            ),
          ),
          GoRoute(
            path: '/practice',
            pageBuilder: (context, state) => _buildSlideTransitionPage(
              state: state,
              child: const AIModulesScreen(),
              targetIndex: 1,
            ),
          ),
          GoRoute(
            path: '/history',
            pageBuilder: (context, state) => _buildSlideTransitionPage(
              state: state,
              child: const HistoryScreen(),
              targetIndex: 2,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/job-match',
        builder: (context, state) => SavedJobMatchesScreen(
          usePaste: state.uri.queryParameters['source'] == 'paste',
        ),
      ),
      GoRoute(
        path: '/job-match/new',
        redirect: (context, state) => '/job-match',
      ),
      GoRoute(
        path: '/job-match/session/:analysisId',
        builder: (context, state) => ChangeNotifierProvider(
          create: (context) => context.read<JobMatchProvider>().forAnalysis(state.pathParameters['analysisId']!),
          child: const JobMatchScreen(),
        ),
      ),
      GoRoute(
        path: '/interview/session/:sessionId',
        builder: (context, state) {
          final sessionId = state.pathParameters['sessionId']!;
          final resumeId = state.uri.queryParameters['resumeId'];
          final websiteUrl = state.uri.queryParameters['websiteUrl'];
          final moduleType = state.uri.queryParameters['moduleType'];

          return InterviewSessionScreen(
            interviewId: sessionId,
            resumeId: resumeId,
            websiteUrl: websiteUrl,
            moduleType: moduleType,
            analysisId: state.uri.queryParameters['analysisId'],
          );
        },
      ),
      GoRoute(
        path: '/resume/upload',
        builder: (context, state) => const ResumeUploadScreen(),
      ),
      GoRoute(
        path: '/resume/:resumeId',
        builder: (context, state) {
          final resumeId = state.pathParameters['resumeId']!;
          return ResumeDetailScreen(resumeId: resumeId);
        },
      ),
      GoRoute(
        path: '/feedback/:sessionId',
        builder: (context, state) {
          final sessionId = state.pathParameters['sessionId']!;
          final session = state.extra as SessionModel?;
          return FeedbackReportScreen(session: session, sessionId: sessionId);
        },
      ),
    ],
  );
}
