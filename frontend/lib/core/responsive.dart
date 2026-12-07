import 'package:flutter/material.dart';

/// Responsive sizing and typography scaling utilities grounded in the current
/// viewport size and bounded system text scaling.
abstract final class Responsive {
  static const double referenceWidth = 390.0;
  static const double compactBreakpoint = 360.0;
  static const double tabletBreakpoint = 600.0;
  static const double minTextScale = 0.85;
  static const double maxTextScale = 1.15;

  /// Clamps OS-level font scaling so text boxes, pills, and buttons keep
  /// consistent proportions across devices while honoring moderate preferences.
  static MediaQueryData clampMediaQuery(MediaQueryData data) {
    final current = data.textScaler.scale(1.0);
    final clamped = current.clamp(minTextScale, maxTextScale).toDouble();
    return data.copyWith(textScaler: TextScaler.linear(clamped));
  }

  static Size sizeOf(BuildContext context) => MediaQuery.sizeOf(context);

  static bool isCompact(BuildContext context) =>
      sizeOf(context).width < compactBreakpoint;

  static bool isTablet(BuildContext context) =>
      sizeOf(context).width >= tabletBreakpoint;

  /// Gentle viewport scale factor bounded to [0.85, 1.15] so 320–360dp
  /// phones gain breathing room and wide screens do not over-inflate UI.
  static double scale(BuildContext context) =>
      (sizeOf(context).width / referenceWidth).clamp(0.85, 1.15).toDouble();

  /// Scales a font size proportionally to viewport width.
  static double sp(BuildContext context, double fontSize) =>
      fontSize * scale(context);

  /// Scales a dimension/spacing proportionally to viewport width.
  static double dp(BuildContext context, double value) =>
      value * scale(context);

  /// Adaptive page horizontal margin: 16 on <360dp phones, 24 standard, 32+ wide.
  static double pagePadding(BuildContext context) {
    final w = sizeOf(context).width;
    if (w < compactBreakpoint) return 16;
    if (w >= tabletBreakpoint) return 32;
    return 24;
  }

  /// Vertical spacing derived from viewport height and clamped to [min, max].
  static double vh(
    BuildContext context,
    double fraction, {
    required double min,
    required double max,
  }) => (sizeOf(context).height * fraction).clamp(min, max).toDouble();
}

/// Centers [child] within [maxWidth] on wide phones and tablets while using
/// full available width on ordinary phones.
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 540,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
