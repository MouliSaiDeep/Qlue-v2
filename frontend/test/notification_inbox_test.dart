import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/context/auth_provider.dart';
import 'package:frontend/context/dashboard_provider.dart';
import 'package:frontend/context/notification_inbox_provider.dart';
import 'package:frontend/core/models/dashboard_model.dart';
import 'package:frontend/core/models/session_model.dart';
import 'package:frontend/core/network/dio_client.dart';
import 'package:frontend/core/services/dashboard_api_service.dart';
import 'package:frontend/core/theme.dart';
import 'package:frontend/core/update_service.dart';
import 'package:frontend/features/interview/providers/interview_provider.dart';
import 'package:frontend/screens/interview/feedback_report_screen.dart';
import 'package:frontend/screens/notifications_screen.dart';
import 'package:frontend/screens/tabs/dashboard_screen.dart';

class _Api extends Mock implements DashboardApiService {}

class _Auth extends Mock implements AuthProvider {}

class _Interview extends Mock implements InterviewProvider {}

class _Updates extends Mock implements UpdateService {}

SessionModel _session(
  String id,
  String status, {
  int day = 24,
  bool eligible = true,
  String attempt = 'attempt-1',
}) => SessionModel.fromJson({
  'sessionId': id,
  'userId': 'account-a',
  'moduleType': 'HR',
  'startedAt': DateTime(2026, 11, day).millisecondsSinceEpoch,
  'feedbackStatus': status,
  'feedbackAttemptId': attempt,
  'feedbackExpected': eligible,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'shows only completed unviewed feedback for each account and attempt',
    () async {
      final api = _Api();
      final dashboard = DashboardProvider(apiService: api);
      final active = _session('active', 'PENDING');
      final first = SessionHistoryPage(
        sessions: [
          active,
          _session('failed', 'FAILED'),
          _session('skip', 'COMPLETE', eligible: false),
        ],
        nextCursor: 'older',
      );
      when(() => api.getHistoryPage(limit: 25)).thenAnswer((_) async => first);
      when(() => api.getHistoryPage(limit: 25, after: first)).thenAnswer(
        (_) async => SessionHistoryPage(
          sessions: [_session('old', 'COMPLETE', day: 20)],
        ),
      );
      NotificationInboxProvider open(String userId) =>
          NotificationInboxProvider(
            userId: userId,
            dashboard: dashboard,
            apiService: api,
          );

      final inbox = open('account-a');
      await inbox.refresh();
      await pumpEventQueue();
      expect(inbox.items, isEmpty);
      expect(inbox.hasUnread, isFalse);
      await inbox.loadOlder();
      expect(inbox.canLoadOlder, isFalse);
      expect(
        (inbox.items.single as FeedbackNotification).session.sessionId,
        'old',
      );
      inbox.markFeedbackViewed('old', feedbackAttempt: 'attempt-1');
      expect(inbox.items, isEmpty);

      when(
        () => api.getSummary(),
      ).thenAnswer((_) async => DashboardSummary.initial());
      when(
        () => api.getModuleStats(),
      ).thenAnswer((_) async => RadarData.initial());
      when(
        () => api.getHistory(limit: 5),
      ).thenAnswer((_) async => [_session('active', 'COMPLETE')]);
      await dashboard.fetchDashboardData();
      expect(
        (inbox.items.single as FeedbackNotification).session.sessionId,
        'active',
      );
      expect(inbox.hasUnread, isTrue);
      inbox.markFeedbackViewed('active', feedbackAttempt: 'attempt-1');
      expect(inbox.items, isEmpty);
      await pumpEventQueue();
      inbox.dispose();

      final same = open('account-a');
      final otherDashboard = DashboardProvider(apiService: api);
      final other = NotificationInboxProvider(
        userId: 'account-b',
        dashboard: otherDashboard,
        apiService: api,
      );
      await pumpEventQueue();
      expect(same.items, isEmpty);
      expect(other.items, isEmpty);
      when(() => api.getHistoryPage(limit: 25)).thenAnswer(
        (_) async =>
            SessionHistoryPage(sessions: [_session('active', 'COMPLETE')]),
      );
      await other.refresh();
      expect(other.isUnread(other.items.single), isTrue);

      when(() => api.getHistory(limit: 5)).thenAnswer(
        (_) async => [_session('active', 'COMPLETE', attempt: 'attempt-2')],
      );
      await dashboard.fetchDashboardData();
      expect(
        (same.items.single as FeedbackNotification).session.feedbackAttempt,
        'attempt-2',
      );
      expect(same.hasUnread, isTrue);
      same.dispose();
      other.dispose();
      otherDashboard.dispose();
      dashboard.dispose();
    },
  );

  testWidgets(
    'keeps feedback after a failed open and clears it when the report displays',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await mockNetworkImagesFor(() async {
        final api = _Api();
        final auth = _Auth();
        final interview = _Interview();
        final service = _Updates();
        final feedback = _session('ready-session', 'COMPLETE');
        var showReport = false;
        final dio = DioClient().dio;
        final interceptors = dio.interceptors.toList();
        dio.interceptors.clear();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (!showReport) {
                handler.reject(
                  DioException.badResponse(
                    statusCode: 404,
                    requestOptions: options,
                    response: Response(
                      requestOptions: options,
                      statusCode: 404,
                    ),
                  ),
                );
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'session': {
                      'feedbackStatus': 'COMPLETE',
                      'feedbackAttemptId': 'attempt-1',
                    },
                    'feedback': {
                      'sessionId': 'ready-session',
                      'overallScore': 88,
                    },
                  },
                ),
              );
            },
          ),
        );
        addTearDown(
          () => dio.interceptors
            ..clear()
            ..addAll(interceptors),
        );
        final update = UpdateInfo(
          version: '1.0.11',
          downloadUrl: 'https://example.invalid/Qlue.apk',
          releaseNotes: 'Clearer feedback.',
          sizeBytes: 0,
          publishedAt: DateTime(2026, 11, 25),
        );
        final available = ValueNotifier<UpdateInfo?>(update);
        when(() => service.availableUpdate).thenReturn(available);
        when(() => service.checkForUpdate()).thenAnswer((_) async => update);
        when(
          () => api.getSummary(),
        ).thenAnswer((_) async => DashboardSummary.initial());
        when(
          () => api.getModuleStats(),
        ).thenAnswer((_) async => RadarData.initial());
        when(
          () => api.getHistory(limit: 5),
        ).thenAnswer((_) async => [feedback]);
        when(
          () => api.getHistoryPage(limit: 25),
        ).thenAnswer((_) async => SessionHistoryPage(sessions: [feedback]));
        when(
          () => auth.profileImageUrl,
        ).thenReturn('https://example.invalid/avatar.png');
        when(() => auth.displayName).thenReturn('Synthetic candidate');
        when(() => interview.sessionId).thenReturn(null);
        final dashboard = DashboardProvider(apiService: api);
        final inbox = NotificationInboxProvider(
          userId: 'account-a',
          dashboard: dashboard,
          apiService: api,
          updateService: service,
        );
        final router = GoRouter(
          initialLocation: '/dashboard',
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const DashboardScreen(),
            ),
            GoRoute(
              path: '/notifications',
              builder: (_, _) => const NotificationsScreen(),
            ),
            GoRoute(
              path: '/feedback/:sessionId',
              builder: (_, state) => FeedbackReportScreen(
                session: state.extra as SessionModel?,
                sessionId: state.pathParameters['sessionId'],
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        addTearDown(dashboard.dispose);
        addTearDown(available.dispose);
        addTearDown(inbox.dispose);

        await tester.pumpWidget(
          AppThemeColorsProvider(
            colors: AppThemeColors.dark,
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>.value(value: auth),
                ChangeNotifierProvider<InterviewProvider>.value(
                  value: interview,
                ),
                ChangeNotifierProvider<DashboardProvider>.value(
                  value: dashboard,
                ),
                ChangeNotifierProvider<NotificationInboxProvider>.value(
                  value: inbox,
                ),
              ],
              child: MaterialApp.router(routerConfig: router),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Notifications, unread activity'));
        await tester.pumpAndSettle();
        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('App update available'), findsOneWidget);
        expect(find.text('Feedback ready'), findsOneWidget);

        await tester.tap(find.text('App update available'));
        await tester.pumpAndSettle();
        expect(find.text('Clearer feedback.'), findsOneWidget);
        await tester.tap(find.text('Later'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Feedback ready'));
        await tester.pumpAndSettle();
        expect(find.text('This interview could not be found.'), findsOneWidget);
        expect(inbox.hasUnread, isTrue);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Feedback ready'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();

        showReport = true;
        unawaited(router.push<void>('/feedback/ready-session'));
        await tester.pumpAndSettle();
        expect(find.text('Performance Analysis'), findsOneWidget);
        expect(inbox.hasUnread, isFalse);
        expect(inbox.items.single, isA<AppUpdateNotification>());
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byTooltip('Notifications'), findsOneWidget);
      });
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
