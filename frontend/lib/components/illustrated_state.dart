import 'package:flutter/material.dart';

import '../core/theme.dart';

const _contentWidth = 300.0;
const _contentPadding = 20.0;

class CenteredStateSliver extends StatelessWidget {
  const CenteredStateSliver({
    super.key,
    required this.child,
    required this.bottomPadding,
  });

  final Widget child;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (_, constraints) {
        // Use the same width to measure text height and to lay it out.
        const maxWidth = _contentWidth + 2 * _contentPadding;
        final inset = ((constraints.crossAxisExtent - maxWidth) / 2).clamp(
          0.0,
          double.infinity,
        );
        return SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class IllustratedState extends StatelessWidget {
  const IllustratedState({
    super.key,
    required this.asset,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
  });

  final String asset;
  final String title;
  final String description;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(_contentPadding),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _contentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 0.5,
                    colors: [
                      colors.emeraldPrimary.withValues(
                        alpha: colors.isDark ? 0.16 : 0.12,
                      ),
                      colors.emeraldPrimary.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: Image.asset(
                  asset,
                  width: 200,
                  height: 200,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(
                    color: colors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: AppColors.white,
                  minimumSize: const Size(0, 48),
                ),
                icon: Icon(actionIcon, size: 18),
                label: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
