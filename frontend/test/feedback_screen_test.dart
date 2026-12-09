import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:frontend/screens/interview/feedback_report_screen.dart';
import 'package:frontend/core/models/feedback_report_model.dart';
import 'package:frontend/context/auth_provider.dart';
import 'package:frontend/core/theme.dart';
import 'package:frontend/core/network/dio_client.dart';
import 'package:dio/dio.dart';
import 'dart:typed_data';

class NoFeedbackAdapter implements HttpClientAdapter {
  int requests = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      '{"session":{"feedbackExpected":false},"feedback":null}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class UnavailableFeedbackAdapter implements HttpClientAdapter {
  int requests = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      '{"error":"ASSESSMENT_UNAVAILABLE","retryable":true}',
      422,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// The feedback screen self-fetches its report via Dio; these tests use the
// screen's @visibleForTesting hooks (initialReport / initialError / autoFetch)
// to render each state deterministically without network or Firebase.

class RetryFeedbackAdapter implements HttpClientAdapter {
  int getRequests = 0;
  int regenerateRequests = 0;
  bool succeedOnThirdRetry = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.contains('/interview/feedback/regenerate')) {
      regenerateRequests++;
      return ResponseBody.fromString(
        '{"status":"PENDING","regenerated":true,"feedbackRetryCount":$regenerateRequests}',
        202,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    getRequests++;
    if (succeedOnThirdRetry && regenerateRequests >= 2) {
      return ResponseBody.fromString(
        '{"session":{"sessionId":"retry-session","feedbackRetryCount":$regenerateRequests},"feedback":{"sessionId":"retry-session","overallScore":91,"dimensionScores":{"Clarity":90,"Depth":92,"Relevance":91},"strengths":["Clear"],"weaknesses":[],"recommendations":[],"executiveSummary":"Recovered cleanly."}}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(
      '{"error":"ASSESSMENT_UNAVAILABLE","retryable":true,"feedbackRetryCount":$regenerateRequests}',
      422,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class MockAuthProvider extends Mock implements AuthProvider {}

void main() {
  late MockAuthProvider mockAuthProvider;

  setUp(() {
    mockAuthProvider = MockAuthProvider();
    when(() => mockAuthProvider.displayName).thenReturn('Alex Doe');
    when(() => mockAuthProvider.profession).thenReturn('Engineer');
  });

  Widget wrap(Widget child) {
    return AppThemeColorsProvider(
      colors: AppThemeColors.dark,
      child: ChangeNotifierProvider<AuthProvider>.value(
        value: mockAuthProvider,
        child: MaterialApp(home: child),
      ),
    );
  }

  testWidgets('renders loading state', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const FeedbackReportScreen(sessionId: 'test-session', autoFetch: false),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Analyzing your transcription...'), findsOneWidget);
  });

  testWidgets(
    'answerless termination stops feedback polling and shows retained-text explanation',
    (tester) async {
      final dio = DioClient().dio;
      final interceptors = dio.interceptors.toList();
      final previous = dio.httpClientAdapter;
      final adapter = NoFeedbackAdapter();
      dio.interceptors.clear();
      dio.httpClientAdapter = adapter;
      addTearDown(() {
        dio.httpClientAdapter = previous;
        dio.interceptors.addAll(interceptors);
      });
      await tester.pumpWidget(
        wrap(const FeedbackReportScreen(sessionId: 'no-accepted-answer')),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 9));
      expect(adapter.requests, 1);
      expect(find.textContaining('No answer was accepted'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );

  testWidgets('renders error state', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const FeedbackReportScreen(
          sessionId: 'test-session',
          initialError: 'Failed to load',
        ),
      ),
    );

    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('Go Back'), findsOneWidget);
  });

  testWidgets(
    'terminal assessment failure stops loading without polling again',
    (tester) async {
      final dio = DioClient().dio;
      final interceptors = dio.interceptors.toList();
      final previous = dio.httpClientAdapter;
      final adapter = UnavailableFeedbackAdapter();
      dio.interceptors.clear();
      dio.httpClientAdapter = adapter;
      addTearDown(() {
        dio.httpClientAdapter = previous;
        dio.interceptors.addAll(interceptors);
      });
      await tester.pumpWidget(
        wrap(const FeedbackReportScreen(sessionId: 'failed-assessment')),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 12));
      expect(adapter.requests, 1);
      expect(find.textContaining('No score was assigned'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );

  testWidgets('renders report data', (WidgetTester tester) async {
    final report = FeedbackReportModel(
      sessionId: 'test-session',
      overallScore: 88,
      dimensionScores: {'Clarity': 90, 'Fluency': 80, 'Vocabulary': 85},
      strengths: ['Great energy'],
      weaknesses: ['Umms and ahhs'],
      recommendations: [],
      executiveSummary: 'Very impressive performance.',
    );

    await tester.pumpWidget(
      wrap(
        FeedbackReportScreen(sessionId: 'test-session', initialReport: report),
      ),
    );
    await tester.pump();

    expect(find.text('88'), findsOneWidget); // Overall score
    expect(find.text('Performance Analysis'), findsOneWidget);
    expect(find.text('Very impressive performance.'), findsOneWidget);

    // Section tabs. The glass tab bar renders each label in two layers (a base
    // row plus a masked selected-overlay row), so a label can appear more than
    // once in the tree; assert presence rather than an exact count. "To Improve"
    // and "Strengths" open glass pop-up sheets; "Summary" is the resting section.
    expect(find.text('Summary'), findsWidgets);
    expect(find.text('Strengths'), findsWidgets);
    expect(find.text('To Improve'), findsWidgets);
  });

  testWidgets(
    'failed feedback shows Retry Feedback button and enforces max 3 retries',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final dio = DioClient().dio;
      final interceptors = dio.interceptors.toList();
      final previous = dio.httpClientAdapter;
      final adapter = RetryFeedbackAdapter();
      dio.interceptors.clear();
      dio.httpClientAdapter = adapter;
      addTearDown(() {
        dio.httpClientAdapter = previous;
        dio.interceptors.addAll(interceptors);
      });

      await tester.pumpWidget(
        wrap(const FeedbackReportScreen(sessionId: 'retry-session')),
      );
      await tester.pumpAndSettle();

      // 3 retries remaining initially
      expect(find.text('Retry Feedback (3/3 left)'), findsOneWidget);
      await tester.tap(find.text('Retry Feedback (3/3 left)'));
      await tester.pumpAndSettle();

      expect(adapter.regenerateRequests, 1);
      expect(find.text('Retry Feedback (2/3 left)'), findsOneWidget);
      await tester.tap(find.text('Retry Feedback (2/3 left)'));
      await tester.pumpAndSettle();

      expect(adapter.regenerateRequests, 2);
      expect(find.text('Retry Feedback (1/3 left)'), findsOneWidget);
      await tester.tap(find.text('Retry Feedback (1/3 left)'));
      await tester.pumpAndSettle();

      expect(adapter.regenerateRequests, 3);
      expect(find.textContaining('Retry Feedback'), findsNothing);
      expect(find.text('Maximum retries reached (3/3).'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );

  testWidgets(
    'Retry Feedback recovers report when regeneration succeeds within limit',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final dio = DioClient().dio;
      final interceptors = dio.interceptors.toList();
      final previous = dio.httpClientAdapter;
      final adapter = RetryFeedbackAdapter()..succeedOnThirdRetry = true;
      dio.interceptors.clear();
      dio.httpClientAdapter = adapter;
      addTearDown(() {
        dio.httpClientAdapter = previous;
        dio.interceptors.addAll(interceptors);
      });

      await tester.pumpWidget(
        wrap(const FeedbackReportScreen(sessionId: 'retry-session')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Retry Feedback (3/3 left)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry Feedback (2/3 left)'));
      await tester.pumpAndSettle();

      expect(find.text('91'), findsOneWidget);
      expect(find.text('Recovered cleanly.'), findsOneWidget);
    },
  );
}
