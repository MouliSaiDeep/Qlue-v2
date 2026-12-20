import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:frontend/app.dart';
import 'package:frontend/components/data_loading.dart';
import 'package:frontend/components/start_interview_prompt.dart';
import 'package:frontend/context/auth_provider.dart';
import 'package:frontend/context/dashboard_provider.dart';
import 'package:frontend/context/resume_provider.dart';
import 'package:frontend/core/models/dashboard_model.dart';
import 'package:frontend/core/models/resume_model.dart';
import 'package:frontend/core/models/session_model.dart';
import 'package:frontend/core/services/dashboard_api_service.dart';
import 'package:frontend/core/services/resume_api_service.dart';
import 'package:frontend/core/theme.dart';
import 'package:frontend/features/interview/providers/interview_provider.dart';
import 'package:frontend/screens/tabs/dashboard_screen.dart';
import 'package:frontend/screens/tabs/history_screen.dart';
import 'package:frontend/screens/resume/resume_upload_screen.dart';

class MockDataApi extends Mock implements DashboardApiService {}

class MockResumeApi extends Mock implements ResumeApiService {}

class MockAuth extends Mock implements AuthProvider {}

class MockInterview extends Mock implements InterviewProvider {}

void main() {
  late MockAuth auth;
  late MockInterview interview;
  setUp(() {
    auth = MockAuth();
    interview = MockInterview();
    when(
      () => auth.profileImageUrl,
    ).thenReturn('https://example.invalid/avatar.png');
    when(() => auth.displayName).thenReturn('Synthetic candidate');
    when(() => interview.sessionId).thenReturn(null);
  });

  Widget wrap(
    Widget screen, {
    DashboardProvider? dashboard,
    ResumeProvider? resumes,
    GoRouter? router,
  }) => AppThemeColorsProvider(
    colors: AppThemeColors.dark,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<InterviewProvider>.value(value: interview),
        if (dashboard != null)
          ChangeNotifierProvider<DashboardProvider>.value(value: dashboard),
        if (resumes != null)
          ChangeNotifierProvider<ResumeProvider>.value(value: resumes),
      ],
      child: router == null
          ? MaterialApp(home: screen)
          : MaterialApp.router(routerConfig: router),
    ),
  );

  for (final summaryReadyOnSplash in [true, false]) {
    testWidgets(
      'splash starts dashboard requests and leaves at the deadline '
      '(summary ready: $summaryReadyOnSplash)',
      (tester) async {
        await mockNetworkImagesFor(() async {
          when(() => auth.isInitializing).thenReturn(false);
          when(() => auth.isAuthenticated).thenReturn(true);
          when(() => auth.requiresEmailVerification).thenReturn(false);
          final api = MockDataApi();
          final summary = Completer<DashboardSummary>();
          when(() => api.getSummary()).thenAnswer((_) => summary.future);
          when(
            () => api.getModuleStats(),
          ).thenAnswer((_) async => RadarData.initial());
          when(() => api.getHistory(limit: 5)).thenAnswer((_) async => []);
          final dashboard = DashboardProvider(apiService: api);
          final splashFinished = ValueNotifier(false);
          final router = buildAppRouter(auth, splashFinished: splashFinished);

          await tester.pumpWidget(
            wrap(const SizedBox(), dashboard: dashboard, router: router),
          );
          await tester.pump();
          expect(find.text('Qlue AI'), findsOneWidget);
          expect(find.byType(DashboardScreen), findsNothing);
          verify(() => api.getSummary()).called(1);
          verify(() => api.getModuleStats()).called(1);
          verify(() => api.getHistory(limit: 5)).called(1);

          if (summaryReadyOnSplash) {
            summary.complete(DashboardSummary.initial());
          }
          await tester.pump();
          expect(find.byType(DashboardScreen), findsNothing);

          splashFinished.value = true;
          await tester.pumpAndSettle();
          expect(find.text('Qlue AI'), findsNothing);
          expect(find.byType(DashboardScreen), findsOneWidget);
          if (!summaryReadyOnSplash) {
            expect(find.byType(DataLoadingSkeleton), findsOneWidget);
            summary.complete(DashboardSummary.initial());
            await tester.pumpAndSettle();
          }
          expect(find.byType(DataLoadingSkeleton), findsNothing);
          expect(find.byType(StartInterviewPrompt), findsOneWidget);
          verifyNever(() => api.getSummary());

          await tester.pumpWidget(const SizedBox());
          router.dispose();
          splashFinished.dispose();
          dashboard.dispose();
        });
      },
    );
  }

  testWidgets(
    'empty history invites the user to start an interview from Practice',
    (tester) async {
      await mockNetworkImagesFor(() async {
        final api = MockDataApi();
        final gate = Completer<List<SessionModel>>();
        when(() => api.getHistory()).thenAnswer((_) => gate.future);
        final provider = DashboardProvider(apiService: api);
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const HistoryScreen()),
            GoRoute(
              path: '/practice',
              builder: (_, _) => const Scaffold(body: Text('Practice modules')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          wrap(const HistoryScreen(), dashboard: provider, router: router),
        );
        expect(find.byType(DataLoadingSkeleton), findsOneWidget);
        expect(find.byType(StartInterviewPrompt), findsNothing);
        gate.complete([]);
        await tester.pumpAndSettle();
        expect(find.byType(DataLoadingSkeleton), findsNothing);
        final prompt = find.byType(StartInterviewPrompt);
        expect(find.text('Ready for your first interview?'), findsOneWidget);
        final artwork = find.descendant(
          of: prompt,
          matching: find.byType(Image),
        );
        expect(
          (tester.widget<Image>(artwork).image as AssetImage).assetName,
          'assets/images/interview_invite_mascot.webp',
        );
        final start = find.text('Start an Interview');
        await tester.ensureVisible(start);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(find.text('Practice modules'), findsOneWidget);
        expect(provider.hasLoadedOnce, isFalse);
        verifyNever(() => api.getSummary());
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        provider.dispose();
      });
    },
  );

  testWidgets('history server error shows generic retry and recovers', (
    tester,
  ) async {
    await mockNetworkImagesFor(() async {
      final api = MockDataApi();
      when(() => api.getHistory()).thenThrow(
        DioException.badResponse(
          statusCode: 503,
          requestOptions: RequestOptions(),
          response: Response(requestOptions: RequestOptions(), statusCode: 503),
        ),
      );
      final provider = DashboardProvider(apiService: api);
      await tester.pumpWidget(wrap(const HistoryScreen(), dashboard: provider));
      await tester.pumpAndSettle();
      expect(find.byType(DataLoadError), findsOneWidget);
      expect(find.byType(DataLoadingSkeleton), findsNothing);
      expect(find.text('No connection'), findsNothing);
      when(() => api.getHistory()).thenAnswer((_) async => []);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(StartInterviewPrompt), findsOneWidget);
      verify(() => api.getHistory()).called(2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      provider.dispose();
    });
  });

  testWidgets(
    'dashboard connection failure shows offline artwork and retries',
    (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final api = MockDataApi();
        when(() => api.getSummary()).thenAnswer(
          (_) async => throw DioException.connectionError(
            requestOptions: RequestOptions(),
            reason: 'network is unreachable',
          ),
        );
        when(
          () => api.getModuleStats(),
        ).thenAnswer((_) async => RadarData.initial());
        when(() => api.getHistory(limit: 5)).thenAnswer((_) async => []);
        final provider = DashboardProvider(apiService: api);
        await tester.pumpWidget(
          wrap(const DashboardScreen(), dashboard: provider),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DataLoadError), findsOneWidget);
        expect(find.text('No connection'), findsOneWidget);
        expect(find.byType(StartInterviewPrompt), findsNothing);
        expect(find.text('Retry'), findsNothing);
        final mascot = find.descendant(
          of: find.byType(DataLoadError),
          matching: find.byType(Image),
        );
        expect(
          (tester.widget<Image>(mascot).image as AssetImage).assetName,
          'assets/images/offline_mascot.webp',
        );
        when(
          () => api.getSummary(),
        ).thenAnswer((_) async => DashboardSummary.initial());
        final retry = find.text('Try again');
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(provider.hasLoadedOnce, isTrue);
        expect(find.byType(DataLoadError), findsNothing);
        expect(find.byType(DataLoadingSkeleton), findsNothing);
        expect(find.byType(StartInterviewPrompt), findsOneWidget);
        await tester.ensureVisible(find.text('Start an Interview'));
        expect(find.text('Start an Interview').hitTestable(), findsOneWidget);
        verify(() => api.getSummary()).called(2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        provider.dispose();
      });
    },
  );

  testWidgets(
    'dashboard shows summary while radar and activity are still loading',
    (tester) async {
      await mockNetworkImagesFor(() async {
        final api = MockDataApi();
        final radar = Completer<RadarData>();
        final activity = Completer<List<SessionModel>>();
        when(() => api.getSummary()).thenAnswer(
          (_) async => DashboardSummary(
            totalSessions: 1,
            completedSessions: 1,
            averageScore: 80,
            bestScore: 85,
            moduleBreakdown: {'JD': 1},
            bestScoreByModule: {'JD': 85},
          ),
        );
        when(() => api.getModuleStats()).thenAnswer((_) => radar.future);
        when(() => api.getHistory(limit: 5)).thenAnswer((_) => activity.future);
        final provider = DashboardProvider(apiService: api);
        await tester.pumpWidget(
          wrap(const DashboardScreen(), dashboard: provider),
        );
        await tester.pump();
        expect(provider.hasLoadedOnce, isTrue);
        expect(provider.isRadarLoading, isTrue);
        expect(provider.isRecentLoading, isTrue);
        expect(find.text('Modules Overview').hitTestable(), findsOneWidget);
        expect(find.byType(DataLoadingSkeleton), findsNothing);

        radar.completeError(StateError('Radar unavailable'));
        activity.complete([]);
        await tester.pumpAndSettle();
        expect(provider.radarError, 'Could not load the performance radar.');
        expect(provider.recentError, isNull);
        expect(provider.error, isNull);
        expect(find.text('Modules Overview').hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        provider.dispose();
      });
    },
  );

  testWidgets('resume list keeps loading distinct from failure and empty', (
    tester,
  ) async {
    final api = MockResumeApi();
    final gate = Completer<Map<String, dynamic>>();
    when(() => api.getResumeList()).thenAnswer((_) => gate.future);
    final provider = ResumeProvider(apiService: api);
    final read = provider.fetchResumes();
    await tester.pumpWidget(
      wrap(const ResumeUploadScreen(), resumes: provider),
    );
    expect(find.byType(DataLoadingSkeleton), findsOneWidget);
    gate.completeError(StateError('synthetic read failure'));
    await read;
    await tester.pumpAndSettle();
    expect(find.byType(DataLoadError), findsOneWidget);
    when(
      () => api.getResumeList(),
    ).thenAnswer((_) async => {'resumes': <ResumeModel>[], 'maxAllowed': 5});
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No resumes uploaded.'), findsOneWidget);
    expect(find.byType(DataLoadError), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    provider.dispose();
  });
}
