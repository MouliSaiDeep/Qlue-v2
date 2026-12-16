import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/components/glass_card.dart';
import 'package:frontend/components/avatar.dart';
import 'package:frontend/components/spider_chart.dart';
import 'package:frontend/core/theme.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;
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
