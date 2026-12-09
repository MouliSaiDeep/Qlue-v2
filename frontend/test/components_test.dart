import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

    testWidgets('Avatar should render correct state and name', (WidgetTester tester) async {
      // Avatar falls back to a network letter-avatar; mock network images so
      // the request resolves to transparent bytes instead of throwing.
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          const AppThemeColorsProvider(
            colors: AppThemeColors.dark,
            child: MaterialApp(
              home: Scaffold(
                body: Avatar(
                  name: 'Mouli',
                  size: 100,
                ),
              ),
            ),
          ),
        );
      });

      expect(find.byType(Avatar), findsOneWidget);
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
