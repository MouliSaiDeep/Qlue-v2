import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/components/data_loading.dart';
import 'package:frontend/components/glass_card.dart';
import 'package:frontend/components/avatar.dart';
import 'package:frontend/components/spider_chart.dart';
import 'package:frontend/core/theme.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;
import 'package:network_image_mock/network_image_mock.dart';
import 'dart:io';

void main() {
  setUpAll(() {
    HttpOverrides.global = null; // Ensure no global overrides interfere
  });

  group('UI Component Tests', () {
    testWidgets('GlassCard should render child and apply glass effect', (WidgetTester tester) async {
      await tester.pumpWidget(
        const AppThemeColorsProvider(
          colors: AppThemeColors.dark,
          child: MaterialApp(
            home: Scaffold(
              body: GlassCard(
                child: Text('Inside Glass'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Inside Glass'), findsOneWidget);
      // Liquid is the default style (no AppearanceProvider in tests), so the
      // card renders the library glass surface rather than a raw BackdropFilter.
      expect(find.byType(lg.GlassContainer), findsOneWidget);
    });

    testWidgets('Avatars without photos use initials or a local profile icon', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [Avatar(name: '  Ana María Silva  '), Avatar()],
            ),
          ),
        ),
      );

      expect(find.text('AS'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('A missing profile image keeps the initials visible', (tester) async {
      const source = 'missing-avatar-fixture.png';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Avatar(name: 'Mouli', imageUrl: source)),
        ),
      );
      expect(find.text('M'), findsOneWidget);
      final provider = tester.widget<Image>(find.byType(Image)).image;
      final stream = provider.resolve(ImageConfiguration.empty);
      stream.completer!.reportError(
        exception: const FileSystemException('Profile photo is unavailable'),
      );
      await tester.pumpAndSettle();
      expect(find.text('M'), findsOneWidget);
    });

    testWidgets('Avatar border overlays the full-size photo or initials', (
      tester,
    ) async {
      await mockNetworkImagesFor(() async {
        const photo = 'https://example.test/candidate.jpg';
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  Avatar(
                    name: 'Neha Iyengar',
                    isCircle: true,
                    border: Border.all(width: 4),
                  ),
                  Avatar(
                    imageUrl: photo,
                    isCircle: true,
                    border: Border.all(width: 4),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final initials = find.descendant(
          of: find.byType(Avatar).first,
          matching: find.byType(ColoredBox),
        );
        expect(find.text('NI'), findsOneWidget);
        expect(tester.getSize(initials), const Size.square(80));
        final photoView = find.byWidgetPredicate(
          (widget) => widget is Image && widget.image == const NetworkImage(photo),
        );
        expect(tester.getSize(photoView), const Size.square(80));
        expect(tester.widget<Image>(photoView).fit, BoxFit.cover);
      });
    });

    testWidgets('The loading shimmer respects reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        const AppThemeColorsProvider(
          colors: AppThemeColors.dark,
          child: MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: LoadingRows(label: 'Loading recent activity'),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(ShaderMask), findsNothing);
      final reduced = find.bySemanticsLabel('Loading recent activity');
      expect(reduced, findsOneWidget);
      expect(tester.getSemantics(reduced).value, isEmpty);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('SpiderChart renders with reduceMotion and fewer than 3 axes', (WidgetTester tester) async {
      await tester.pumpWidget(
        const AppThemeColorsProvider(
          colors: AppThemeColors.dark,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    SpiderChart(
                      data: {'Clarity': 0.8},
                      reduceMotion: true,
                    ),
                    SpiderChart(
                      data: {'Clarity': 0.8, 'Depth': 0.6},
                      reduceMotion: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(SpiderChart), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
