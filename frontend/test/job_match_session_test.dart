import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frontend/components/data_loading.dart';
import 'package:frontend/components/glass_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'package:frontend/context/job_match_provider.dart';
import 'package:frontend/context/resume_provider.dart';
import 'package:frontend/core/models/resume_model.dart';
import 'package:frontend/core/services/job_match_service.dart';
import 'package:frontend/core/theme.dart';
import 'package:frontend/screens/interview/job_match_screen.dart';
import 'package:frontend/screens/interview/saved_job_matches_screen.dart';

class MockMatchService extends Mock implements JobMatchService {}

class MockResumes extends Mock implements ResumeProvider {}

Finder glassAroundText(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byType(lg.GlassContainer),
);

JobMatchState saved({
  String id = 'jd-session-1',
  String title = 'Flutter engineer',
  int score = 82,
  int remaining = 3,
  String? pending,
  String? question,
  List<String>? questions,
  List<List<String>>? suggestedAnswers,
}) => JobMatchState.fromJson({
  'pending': pending,
  'analysis': {
    'analysisId': id,
    'resumeId': 'resume-1',
    'resumeName': 'Developer.pdf',
    'roleTitle': title,
    'matchScore': score,
    'threshold': 60,
    'eligible': true,
    'matchedSkills': ['Dart'],
    'missingSkills': ['Release management'],
    'expectedQuestions':
        questions ?? [question ?? 'How do you investigate slow startup?'],
    'suggestedAnswers': ?suggestedAnswers,
    'regenerationsRemaining': remaining,
  },
});

void main() {
  Future<GoRouter> mount(
    WidgetTester tester,
    JobMatchProvider match, {
    bool settle = true,
    String? initialId = 'jd-session-1',
    List<ResumeModel> sampleResumes = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.binding.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    final resumes = MockResumes();
    when(() => resumes.resumes).thenReturn(sampleResumes);
    when(() => resumes.isLoading).thenReturn(false);
    when(() => resumes.fetchResumes()).thenAnswer((_) async {});
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Practice')),
        ),
        GoRoute(
          path: '/job-match',
          builder: (_, _) => const SavedJobMatchesScreen(),
        ),
        GoRoute(
          path: '/job-match/session/:analysisId',
          builder: (_, state) => ChangeNotifierProvider(
            create: (_) =>
                match.forAnalysis(state.pathParameters['analysisId']!),
            child: const JobMatchScreen(),
          ),
        ),
        GoRoute(
          path: '/interview/session/new',
          builder: (_, state) => Scaffold(
            body: Text(
              '${state.uri.queryParameters['analysisId']}/${state.uri.queryParameters['resumeId']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(match.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ResumeProvider>.value(value: resumes),
          ChangeNotifierProvider<JobMatchProvider>.value(value: match),
        ],
        child: AppThemeColorsProvider(
          colors: AppThemeColors.dark,
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    router.push(
      initialId == null ? '/job-match' : JobMatchScreen.savedPath(initialId),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    return router;
  }

  testWidgets(
    'the Job Match form works while the saved analyses fail to load',
    (tester) async {
      final service = MockMatchService();
      final pendingList = Completer<SavedJobMatchesPage>();
      when(() => service.list()).thenAnswer((_) => pendingList.future);
      when(() => service.submit(any())).thenAnswer((_) async => saved());
      when(
        () => service.loadAnalysis('jd-session-1'),
      ).thenAnswer((_) async => saved());
      await mount(
        tester,
        JobMatchProvider(service: service),
        initialId: null,
        settle: false,
        sampleResumes: [
          ResumeModel(
            resumeId: 'resume-1',
            fileName: 'Developer.pdf',
            fileSize: 1234,
            uploadedAt: 0,
            status: ResumeStatus.parsed,
          ),
        ],
      );
      final analyze = find.widgetWithText(AppButton, 'Analyze Match');
      expect(analyze.hitTestable(), findsOneWidget);
      expect(find.byType(LoadingRows), findsOneWidget);
      pendingList.completeError(StateError('Unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('Saved analyses could not be loaded.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'https://example.com/job');
      await tester.tap(analyze);
      await tester.pumpAndSettle();
      expect(find.text('Flutter engineer'), findsOneWidget);
      verifyNever(() => service.load());
      verify(
        () => service.submit({
          'resumeId': 'resume-1',
          'jobUrl': 'https://example.com/job',
        }),
      ).called(1);
    },
  );

  testWidgets('keeps the questions tab selected while opening a saved result', (
    tester,
  ) async {
    final service = MockMatchService();
    final result = Completer<JobMatchState>();
    when(
      () => service.loadAnalysis('jd-session-1'),
    ).thenAnswer((_) => result.future);
    await mount(tester, JobMatchProvider(service: service), settle: false);
    await tester.tap(find.text('Expected Questions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.bySemanticsLabel('Loading expected questions'), findsOneWidget);
    result.complete(saved());
    await tester.pumpAndSettle();
    expect(find.text('How do you investigate slow startup?'), findsOneWidget);
    verifyNever(() => service.submit(any()));
  });

  testWidgets('returns to the completed session after leaving while it runs', (
    tester,
  ) async {
    final service = MockMatchService();
    when(
      () => service.loadAnalysis('jd-session-1'),
    ).thenAnswer((_) async => JobMatchState.fromJson({'pending': 'initial'}));
    final router = await mount(
      tester,
      JobMatchProvider(service: service),
      settle: false,
    );
    expect(find.text('Analyzing your match'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    when(
      () => service.loadAnalysis('jd-session-1'),
    ).thenAnswer((_) async => saved());
    await tester.pump(const Duration(seconds: 3));
    router.push(JobMatchScreen.savedPath('jd-session-1'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter engineer'), findsOneWidget);
    verifyNever(() => service.submit(any()));
  });

  testWidgets(
    'the question deck supports next, previous, and direct selection',
    (tester) async {
      final service = MockMatchService();
      when(() => service.loadAnalysis('jd-session-1')).thenAnswer(
        (_) async => saved(
          questions: const [
            'How do you investigate slow startup?',
            'How do you stage a mobile release?',
            'How do you test an unreliable API?',
          ],
        ),
      );
      await mount(tester, JobMatchProvider(service: service));
      await tester.tap(find.text('Expected Questions'));
      await tester.pumpAndSettle();
      expect(find.text('Question 1 of 3'), findsOneWidget);
      expect(
        find.text('Suggested answer unavailable for this saved question.'),
        findsOneWidget,
      );
      final next = find.text('Next question');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('How do you stage a mobile release?'), findsOneWidget);
      final last = find.text('3');
      await tester.ensureVisible(last);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.text('Question 3 of 3'), findsOneWidget);
      expect(find.text('How do you test an unreliable API?'), findsOneWidget);
      final previous = find.text('Previous');
      await tester.ensureVisible(previous);
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(find.text('Question 2 of 3'), findsOneWidget);
      final all = find.text('View all questions');
      await tester.ensureVisible(all);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('How do you investigate slow startup?').last);
      await tester.pumpAndSettle();
      expect(find.text('Question 1 of 3'), findsOneWidget);
    },
  );

  testWidgets('saved flashcards reveal guidance and reset on navigation', (
    tester,
  ) async {
    const firstQuestion = 'How do you investigate slow startup?';
    const secondQuestion = 'How do you stage a mobile release?';
    const firstPoint = 'Measure cold start on a physical device.';
    const secondPoint = 'Start with a small rollout and monitor crashes.';
    final service = MockMatchService();
    when(() => service.loadAnalysis('jd-session-1')).thenAnswer(
      (_) async => saved(
        questions: [firstQuestion, secondQuestion],
        suggestedAnswers: [
          [firstPoint],
          [secondPoint],
        ],
      ),
    );
    await mount(tester, JobMatchProvider(service: service));
    await tester.tap(find.text('Expected Questions'));
    await tester.pumpAndSettle();

    expect(find.text(firstPoint), findsNothing);
    await tester.tap(find.text(firstQuestion));
    await tester.pumpAndSettle();
    expect(find.text('Suggested answer'), findsOneWidget);
    expect(find.text(firstPoint), findsOneWidget);
    expect(find.text(firstQuestion), findsNothing);

    await tester.tap(find.text(firstPoint));
    await tester.pumpAndSettle();
    expect(find.text(firstQuestion), findsOneWidget);
    expect(find.text(firstPoint), findsNothing);
    await tester.tap(find.text(firstQuestion));
    await tester.pumpAndSettle();

    final next = find.text('Next question');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text(secondQuestion), findsOneWidget);
    expect(find.text('Suggested answer'), findsNothing);
    await tester.tap(find.text(secondQuestion));
    await tester.pumpAndSettle();
    expect(find.text(secondPoint), findsOneWidget);
    expect(find.text(firstPoint), findsNothing);
    verify(() => service.loadAnalysis('jd-session-1')).called(1);
    verifyNever(() => service.submit(any()));
  });

  testWidgets(
    'reopening shows saved analysis and questions without regeneration',
    (tester) async {
      final service = MockMatchService();
      when(
        () => service.loadAnalysis('jd-session-1'),
      ).thenAnswer((_) async => saved());
      final router = await mount(tester, JobMatchProvider(service: service));
      expect(find.text('Dart'), findsOneWidget);
      expect(find.text('Release management'), findsOneWidget);
      await tester.tap(find.text('Expected Questions'));
      await tester.pumpAndSettle();
      expect(find.text('How do you investigate slow startup?'), findsOneWidget);
      expect(find.text('Start Practice Interview'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      router.push(JobMatchScreen.savedPath('jd-session-1'));
      await tester.pumpAndSettle();
      expect(find.text('82%'), findsOneWidget);
      final start = find.widgetWithText(AppButton, 'Start Practice Interview');
      expect(start.hitTestable(), findsOneWidget);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.text('jd-session-1/resume-1'), findsOneWidget);
      verify(() => service.loadAnalysis('jd-session-1')).called(2);
      verifyNever(() => service.submit(any()));
    },
  );

  testWidgets(
    'regeneration keeps the result visible and disables the fourth request',
    (tester) async {
      final service = MockMatchService();
      when(
        () => service.loadAnalysis('jd-session-1'),
      ).thenAnswer((_) async => saved(remaining: 1));
      when(
        () => service.submit(any()),
      ).thenAnswer((_) async => saved(remaining: 0, pending: 'regeneration'));
      await mount(tester, JobMatchProvider(service: service));
      final regenerate = find.widgetWithText(TextButton, 'Regenerate');
      await tester.ensureVisible(regenerate);
      await tester.tap(regenerate);
      await tester.pump();
      expect(find.text('Regenerating analysis and questions…'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget);
      when(() => service.loadAnalysis('jd-session-1')).thenAnswer(
        (_) async => saved(
          remaining: 0,
          question: 'How do you monitor a staged rollout?',
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(regenerate).onPressed, isNull);
      expect(find.text('0 of 3 regenerations left'), findsOneWidget);
      await tester.tap(find.text('Expected Questions'));
      await tester.pumpAndSettle();
      expect(find.text('How do you monitor a staged rollout?'), findsOneWidget);
      verify(
        () => service.submit({
          'analysisId': 'jd-session-1',
          'regenerationsRemaining': 1,
        }),
      ).called(1);
    },
  );

  testWidgets(
    'lists saved job dates and scores and opens the selected older analysis',
    (tester) async {
      final service = MockMatchService();
      when(() => service.list()).thenAnswer(
        (_) async => SavedJobMatchesPage.fromJson({
          'sessions': [
            {
              'analysisId': 'latest',
              'roleTitle': 'Flutter engineer',
              'createdAt': '2026-12-16T12:00:00Z',
              'matchScore': 82,
            },
          ],
          'nextCursor': 'next',
        }),
      );
      when(() => service.list(cursor: 'next')).thenAnswer(
        (_) async => SavedJobMatchesPage.fromJson({
          'sessions': [
            {
              'analysisId': 'older',
              'roleTitle': 'Mobile developer',
              'createdAt': '2026-12-10T12:00:00Z',
              'matchScore': 74,
            },
          ],
        }),
      );
      when(() => service.loadAnalysis('older')).thenAnswer(
        (_) async => saved(
          id: 'older',
          title: 'Mobile developer',
          score: 74,
          question: 'How would you stage a rollout?',
        ),
      );
      await mount(tester, JobMatchProvider(service: service), initialId: null);
      expect(find.text('Job Match'), findsOneWidget);
      expect(find.text('Saved analyses'), findsOneWidget);
      expect(glassAroundText('RESUME'), findsOneWidget);
      expect(glassAroundText('Flutter engineer'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Analyze Match')).dy,
        lessThan(tester.getTopLeft(find.text('Saved analyses')).dy),
      );
      expect(find.text('Flutter engineer'), findsOneWidget);
      expect(find.text('Dec 16, 2026'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget);
      final loadMore = find.text('Load more');
      await tester.ensureVisible(loadMore);
      await tester.pumpAndSettle();
      await tester.tap(loadMore);
      await tester.pumpAndSettle();
      expect(find.text('Dec 10, 2026'), findsOneWidget);
      expect(find.text('74%'), findsOneWidget);
      final older = find.text('Mobile developer');
      await tester.ensureVisible(older);
      await tester.pumpAndSettle();
      await tester.tap(older);
      await tester.pumpAndSettle();
      expect(find.text('74%'), findsOneWidget);
      expect(glassAroundText('Analysis'), findsNothing);
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.indicator, isNull);
      expect(tabBar.indicatorColor, AppThemeColors.dark.accentGreen);
      expect(glassAroundText('74%'), findsOneWidget);
      await tester.tap(find.text('Expected Questions'));
      await tester.pumpAndSettle();
      expect(find.text('How would you stage a rollout?'), findsOneWidget);
      expect(glassAroundText('How would you stage a rollout?'), findsOneWidget);
      verify(() => service.loadAnalysis('older')).called(1);
      verifyNever(() => service.submit(any()));
    },
  );
}
