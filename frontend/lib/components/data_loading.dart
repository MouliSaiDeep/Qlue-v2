import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../context/appearance_provider.dart';
import '../core/network/connection_failure.dart';
import '../core/theme.dart';
import 'illustrated_state.dart';

/// Reserves the shape of content while it loads, with one sweep per region.
class LoadingShimmer extends StatefulWidget {
  const LoadingShimmer({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  State<LoadingShimmer> createState() => _LoadingShimmerState();
}

class _LoadingShimmerState extends State<LoadingShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        (context.watch<AppearanceProvider?>()?.reduceMotion ?? false);
    if (_reduceMotion) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final base = colors.isDark ? const Color(0xFF24332D) : AppColors.primary100;
    final highlight = colors.isDark
        ? const Color(0xFF496D5D)
        : AppColors.primary200;
    final direction = Directionality.of(context);
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: _reduceMotion
            ? ColorFiltered(
                colorFilter: ColorFilter.mode(base, BlendMode.srcIn),
                child: widget.child,
              )
            : AnimatedBuilder(
                animation: _sweep,
                child: widget.child,
                builder: (context, child) {
                  final center = _sweep.value * 3 - 1.5;
                  return ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (bounds) => LinearGradient(
                      begin: AlignmentDirectional(center - 0.55, 0),
                      end: AlignmentDirectional(center + 0.55, 0),
                      colors: [base, highlight, base],
                    ).createShader(bounds, textDirection: direction),
                    child: child,
                  );
                },
              ),
      ),
    );
  }
}

class LoadingShape extends StatelessWidget {
  const LoadingShape({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    ),
  );
}

class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key, required this.label, this.count = 2});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    const gap = 8.0;
    final colors = AppThemeColors.of(context);
    final surface = BoxDecoration(
      color: colors.bgSecondary,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: colors.border),
    );
    final placeholders = LoadingShimmer(
      label: label,
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Container(
              height: 62,
              margin: EdgeInsets.only(bottom: i + 1 < count ? gap : 0),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const LoadingShape(width: 34, height: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        FractionallySizedBox(
                          widthFactor: 0.73,
                          child: LoadingShape(height: 8),
                        ),
                        SizedBox(height: 7),
                        FractionallySizedBox(
                          widthFactor: 0.42,
                          child: LoadingShape(height: 6),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const LoadingShape(width: 33, height: 17),
                  const SizedBox(width: 12),
                ],
              ),
            ),
        ],
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(height: gap),
                Expanded(child: DecoratedBox(decoration: surface)),
              ],
            ],
          ),
        ),
        placeholders,
      ],
    );
  }
}

/// Static placeholders reserve the dashboard and list layouts while data loads.
class DataLoadingSkeleton extends StatelessWidget {
  const DataLoadingSkeleton({
    super.key,
    required this.label,
    this.dashboard = false,
    this.rowHeight = 180,
  });

  final String label;
  final bool dashboard;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    Widget block(double height) => Container(
      height: height,
      decoration: BoxDecoration(
        color: t.bgSecondary,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.border.withValues(alpha: 0.3)),
      ),
    );
    Widget pair(double height) => Row(
      children: [
        Expanded(child: block(height)),
        const SizedBox(width: 12),
        Expanded(child: block(height)),
      ],
    );

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 120),
      child: Column(
        children: dashboard
            ? [
                pair(125),
                const SizedBox(height: 28),
                LayoutBuilder(
                  builder: (_, constraints) {
                    final height = (constraints.maxWidth - 12) / 2 / 1.6;
                    return Column(
                      children: [
                        pair(height),
                        const SizedBox(height: 12),
                        pair(height),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 28),
                block(220),
              ]
            : [
                for (var i = 0; i < 3; i++) ...[
                  block(rowHeight),
                  const SizedBox(height: 24),
                ],
              ],
      ),
    );
    return Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(child: content),
    );
  }
}

class DataLoadError extends StatelessWidget {
  const DataLoadError({
    super.key,
    required this.message,
    required this.onRetry,
  });
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (message == noConnectionMessage) {
      return IllustratedState(
        asset: 'assets/images/offline_mascot.webp',
        title: noConnectionMessage,
        description: 'Check your Wi-Fi or mobile data and try again.',
        actionLabel: 'Try again',
        actionIcon: Icons.refresh,
        onAction: onRetry,
      );
    }
    final t = AppThemeColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.textSecondary),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
