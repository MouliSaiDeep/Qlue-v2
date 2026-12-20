import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:frontend/components/avatar.dart';
import 'package:frontend/components/glass_controls.dart';
import 'package:frontend/components/input_field.dart';
import 'package:frontend/components/resume_card.dart';
import 'package:frontend/components/spectral_input.dart';
import 'package:frontend/context/appearance_provider.dart';
import 'package:frontend/context/auth_provider.dart';
import 'package:frontend/context/dashboard_provider.dart';
import 'package:frontend/context/job_match_provider.dart';
import 'package:frontend/context/resume_provider.dart';
import 'package:frontend/core/models/dashboard_model.dart';
import 'package:frontend/core/models/resume_model.dart';
import 'package:frontend/core/models/session_model.dart';
import 'package:frontend/core/responsive.dart';
import 'package:frontend/core/services/job_match_service.dart';
import 'package:frontend/core/theme.dart';
import 'package:frontend/features/interview/providers/interview_provider.dart';
import 'package:frontend/screens/auth/login_screen.dart';
import 'package:frontend/screens/auth/register_screen.dart';
import 'package:frontend/screens/interview/saved_job_matches_screen.dart';
import 'package:frontend/screens/resume/resume_upload_screen.dart';
import 'package:frontend/screens/tabs/ai_modules_screen.dart';
import 'package:frontend/screens/tabs/dashboard_screen.dart';
import 'package:frontend/screens/tabs/history_screen.dart';
import 'package:frontend/screens/tabs/profile_screen.dart';

class _MockAuth extends Mock implements AuthProvider {}

class _MockDashboard extends Mock implements DashboardProvider {}

class _MockResume extends Mock implements ResumeProvider {}

class _MockJobMatchService extends Mock implements JobMatchService {}

class _MockInterview extends Mock implements InterviewProvider {}

class _MockAppearance extends Mock implements AppearanceProvider {}

const _profiles = <({String name, Size size, double textScale})>[
  (name: 'compact-320', size: Size(320, 568), textScale: 1.3),
  (name: 'small-360', size: Size(360, 640), textScale: 1.3),
  (name: 'standard-390', size: Size(390, 844), textScale: 1.0),
  (name: 'tablet-768', size: Size(768, 1024), textScale: 1.15),
];

void main() {
  late _MockAuth auth;
  late _MockDashboard dashboard;
  late _MockResume resume;
  late _MockInterview interview;
  late _MockAppearance appearance;

  setUp(() {
    auth = _MockAuth();
    dashboard = _MockDashboard();
    resume = _MockResume();
    interview = _MockInterview();
    appearance = _MockAppearance();

    when(() => appearance.isLiquid).thenReturn(false);
    when(() => appearance.glassIntensity).thenReturn(1.0);
    when(() => appearance.reduceMotion).thenReturn(true);

    when(() => auth.accountDeletionNotice).thenReturn(null);
    when(() => auth.displayName).thenReturn('Alexandra Montgomery-Smythe');
    when(
      () => auth.profession,
    ).thenReturn('Principal Distributed Systems Architect');
    when(
      () => auth.email,
    ).thenReturn('alexandra.montgomery@example-enterprise.com');
    when(() => auth.profileImageUrl).thenReturn('');
    when(
      () => auth.skills,
    ).thenReturn(['Flutter', 'Dart', 'AWS Lambda', 'Kubernetes']);
    when(() => auth.voiceId).thenReturn('Ruth');
    when(() => auth.isPremiumVoice).thenReturn(false);

    when(() => interview.sessionId).thenReturn(null);
    when(() => interview.isSessionEnded).thenReturn(false);

    final sampleSessions = [
      SessionModel(
        sessionId: 's1',
        userId: 'u1',
        moduleType: 'RESUME',
        startedAt: DateTime(2026, 12, 1),
        accumulatedScores: {'Overall': 88},
        status: 'COMPLETED',
      ),
      SessionModel(
        sessionId: 's2',
        userId: 'u1',
        moduleType: 'HR',
        startedAt: DateTime(2026, 11, 29),
        accumulatedScores: {'Overall': 92},
        status: 'COMPLETED',
      ),
    ];

    when(() => dashboard.hasLoadedOnce).thenReturn(true);
    when(() => dashboard.hasLoadedHistory).thenReturn(true);
    when(() => dashboard.error).thenReturn(null);
    when(() => dashboard.historyError).thenReturn(null);
    when(() => dashboard.recentHistory).thenReturn(sampleSessions);
    when(() => dashboard.isRadarLoading).thenReturn(false);
    when(() => dashboard.isRecentLoading).thenReturn(false);
    when(() => dashboard.history).thenReturn(sampleSessions);
    when(
      () => dashboard.fetchDashboardData(silent: any(named: 'silent')),
    ).thenAnswer((_) async {});
    when(() => dashboard.refreshNow()).thenAnswer((_) async {});
    when(
      () => dashboard.fetchHistory(moduleType: any(named: 'moduleType')),
    ).thenAnswer((_) async {});
    when(() => dashboard.summary).thenReturn(
      DashboardSummary(
        totalSessions: 12,
        completedSessions: 12,
        averageScore: 88,
        bestScore: 95,
        moduleBreakdown: {'RESUME': 4, 'HR': 3, 'WEBSITE': 2, 'INTRO': 3},
        bestScoreByModule: {'RESUME': 95, 'HR': 90, 'WEBSITE': 84, 'INTRO': 88},
        strengths: ['Clear system design trade-offs', 'Concise STAR framing'],
        improvements: ['Quantify latency impact earlier'],
        tip:
            'Keep your opening 30 seconds crisp and focused on measurable impact.',
      ),
    );
    when(() => dashboard.radarData).thenReturn(
      RadarData(
        data: {
          'OVERALL': {
            'clarity': 88,
            'technicalDepth': 91,
            'structure': 85,
            'relevance': 90,
            'conciseness': 82,
          },
        },
      ),
    );

    final sampleResume = ResumeModel(
      resumeId: 'r1',
      fileName: 'Alexandra_Principal_Architect_Resume_2026_Final.pdf',
      fileSize: 2450000,
      uploadedAt: 1733011200000,
      status: ResumeStatus.parsed,
      parsedData: ParsedDataModel(
        skills: ['Flutter', 'Dart', 'AWS', 'Kubernetes', 'Terraform'],
      ),
    );
    when(() => resume.resumes).thenReturn([sampleResume]);
    when(() => resume.activeResume).thenReturn(sampleResume);
    when(() => resume.isLoading).thenReturn(false);
    when(() => resume.error).thenReturn(null);
    when(() => resume.maxAllowed).thenReturn(5);
    when(() => resume.fetchResumes()).thenAnswer((_) async {});
  });

  Widget wrap(Widget child, {required Size size, required double textScale}) {
    final baseMq = MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
    );
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<DashboardProvider>.value(value: dashboard),
        ChangeNotifierProvider<ResumeProvider>.value(value: resume),
        ChangeNotifierProvider(
          create: (_) {
            final service = _MockJobMatchService();
            when(() => service.list()).thenAnswer(
              (_) async => SavedJobMatchesPage.fromJson({'sessions': []}),
            );
            return JobMatchProvider(service: service);
          },
        ),
        ChangeNotifierProvider<InterviewProvider>.value(value: interview),
        ChangeNotifierProvider<AppearanceProvider>.value(value: appearance),
      ],
      child: AppThemeColorsProvider(
        colors: AppThemeColors.dark,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: Responsive.clampMediaQuery(baseMq),
            child: child,
          ),
        ),
      ),
    );
  }

  Future<void> pumpAndVerifyNoOverflow(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    required double textScale,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };
    try {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(wrap(screen, size: size, textScale: textScale));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      });
    } finally {
      FlutterError.onError = prevOnError;
    }

    final overflowErrors = errors
        .where((e) => e.exceptionAsString().contains('overflowed'))
        .toList();
    expect(
      overflowErrors,
      isEmpty,
      reason: 'Unexpected overflow on $size @ ${textScale}x: $overflowErrors',
    );
    expect(errors, isEmpty);
  }

  test('Responsive.clampMediaQuery bounds extreme OS text scales', () {
    final low = Responsive.clampMediaQuery(
      const MediaQueryData(textScaler: TextScaler.linear(0.5)),
    );
    final high = Responsive.clampMediaQuery(
      const MediaQueryData(textScaler: TextScaler.linear(1.8)),
    );
    final mid = Responsive.clampMediaQuery(
      const MediaQueryData(textScaler: TextScaler.linear(1.0)),
    );
    expect(low.textScaler.scale(1.0), Responsive.minTextScale);
    expect(high.textScaler.scale(1.0), Responsive.maxTextScale);
    expect(mid.textScaler.scale(1.0), 1.0);
  });

  testWidgets('shared controls never overflow on compact 320dp viewport', (
    tester,
  ) async {
    await pumpAndVerifyNoOverflow(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SizedBox(
                width: 160,
                child: AppButton(
                  label: 'Start Practice Interview Session',
                  icon: Icons.mic,
                  onTap: () {},
                ),
              ),
              const SizedBox(height: 12),
              InputField(
                label: 'FULL NAME',
                placeholder: 'Enter name',
                value: '',
                onChangeText: (_) {},
              ),
              const SizedBox(height: 12),
              const SpectralInput(
                label: 'EMAIL ADDRESS',
                hint: 'name@example.com',
              ),
              const SizedBox(height: 12),
              ResumeCard(resume: resume.resumes.first, onDelete: () {}),
            ],
          ),
        ),
      ),
      size: const Size(320, 568),
      textScale: 1.5,
    );
  });

  for (final profile in _profiles) {
    testWidgets('Login & Register fit without overflow on ${profile.name}', (
      tester,
    ) async {
      await pumpAndVerifyNoOverflow(
        tester,
        const ExactLoginScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
      await pumpAndVerifyNoOverflow(
        tester,
        const ExactRegisterScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
    });

    testWidgets('Dashboard fits without overflow on ${profile.name}', (
      tester,
    ) async {
      await pumpAndVerifyNoOverflow(
        tester,
        const DashboardScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
    });

    testWidgets(
      'Practice (AIModules) fits without overflow on ${profile.name}',
      (tester) async {
        await pumpAndVerifyNoOverflow(
          tester,
          const AIModulesScreen(),
          size: profile.size,
          textScale: profile.textScale,
        );
      },
    );

    testWidgets('History fits without overflow on ${profile.name}', (
      tester,
    ) async {
      await pumpAndVerifyNoOverflow(
        tester,
        const HistoryScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
    });

    testWidgets('Profile fits without overflow on ${profile.name}', (
      tester,
    ) async {
      await pumpAndVerifyNoOverflow(
        tester,
        const ProfileScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
    });

    testWidgets('JobMatch fits without overflow on ${profile.name}', (
      tester,
    ) async {
      await pumpAndVerifyNoOverflow(
        tester,
        const SavedJobMatchesScreen(),
        size: profile.size,
        textScale: profile.textScale,
      );
    });
  }

  testWidgets('Profile can replace a legacy avatar with a bundled preset', (
    tester,
  ) async {
    when(() => auth.profileImageUrl).thenReturn(
      'https://api.dicebear.com/7.x/avataaars/png?seed=Felix&backgroundColor=b6e3f4',
    );
    when(
      () => auth.updateUserProfile(imageUrl: AvatarPreset.jade.profileValue),
    ).thenAnswer((_) async {});
    await pumpAndVerifyNoOverflow(
      tester,
      const ProfileScreen(),
      size: const Size(320, 568),
      textScale: 1.3,
    );
    final profileAvatar = find.byType(Avatar);
    expect(tester.widget<Avatar>(profileAvatar).isCircle, isTrue);
    final photo = find.descendant(
      of: profileAvatar,
      matching: find.byType(Image),
    );
    expect(tester.widget<Image>(photo).image, isA<AssetImage>());
    await tester.tap(profileAvatar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avatar Library'));
    await tester.pumpAndSettle();

    final grid = find.byType(GridView);
    expect(
      find.descendant(of: grid, matching: find.byType(Avatar)),
      findsNWidgets(6),
    );
    final jade = find.descendant(
      of: grid,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Avatar &&
            widget.imageUrl == AvatarPreset.jade.profileValue,
      ),
    );
    await tester.tap(jade);
    await tester.pumpAndSettle();
    verify(
      () => auth.updateUserProfile(imageUrl: AvatarPreset.jade.profileValue),
    ).called(1);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Practice mascot images keep full flex:3 size on 390dp phone', (
    tester,
  ) async {
    await pumpAndVerifyNoOverflow(
      tester,
      const AIModulesScreen(),
      size: const Size(390, 844),
      textScale: 1.0,
    );
    final mascots = tester
        .widgetList<Hero>(
          find.byWidgetPredicate(
            (w) => w is Hero && w.tag.toString().startsWith('knight_'),
          ),
        )
        .toList();
    expect(mascots, isNotEmpty);
    for (final hero in mascots) {
      final box = tester.getSize(find.byWidget(hero));
      expect(box.width, greaterThanOrEqualTo(115));
      expect(box.height, greaterThanOrEqualTo(190));
    }
  });

  for (final isLiquid in [false, true]) {
    for (final profile in [
      (name: 'compact-320', size: const Size(320, 568), textScale: 1.3),
      (name: 'standard-390', size: const Size(390, 844), textScale: 1.0),
    ]) {
      testWidgets(
        'ResumeUpload FAB stays compact on ${profile.name} (liquid=$isLiquid)',
        (tester) async {
          when(() => appearance.isLiquid).thenReturn(isLiquid);
          await pumpAndVerifyNoOverflow(
            tester,
            const ResumeUploadScreen(),
            size: profile.size,
            textScale: profile.textScale,
          );
          final fabFinder = find.ancestor(
            of: find.text('Upload New'),
            matching: find.byType(AppButton),
          );
          expect(fabFinder, findsOneWidget);
          final fabRect = tester.getRect(fabFinder);
          expect(
            fabRect.height,
            lessThanOrEqualTo(64),
            reason: 'FAB height should stay compact (~54dp), got $fabRect',
          );
          expect(
            fabRect.width,
            lessThan(240),
            reason: 'FAB width should stay compact around label, got $fabRect',
          );
          expect(
            fabRect.top,
            greaterThan(profile.size.height * 0.6),
            reason: 'FAB should stay near bottom, got $fabRect',
          );
        },
      );
    }
  }
}
