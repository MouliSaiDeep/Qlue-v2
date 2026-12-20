import 'dart:math' as math;

import 'package:feather_icons/feather_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../components/data_loading.dart';
import '../../components/glass_card.dart';
import '../../components/glass_controls.dart';
import '../../context/appearance_provider.dart';
import '../../context/job_match_provider.dart';
import '../../core/responsive.dart';
import '../../core/services/job_match_service.dart';
import '../../core/theme.dart';

class JobMatchTabBar extends StatelessWidget {
  const JobMatchTabBar({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final inset = Responsive.pagePadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 8, inset, 4),
      child: ResponsiveCenter(
        maxWidth: 580,
        child: TabBar(
          dividerColor: colors.border,
          indicatorColor: colors.isDark
              ? colors.accentGreen
              : AppColors.primary600,
          indicatorWeight: 2,
          indicatorSize: TabBarIndicatorSize.tab,
          labelColor: colors.text,
          unselectedLabelColor: colors.textSecondary,
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          labelPadding: const EdgeInsets.symmetric(horizontal: 6),
          tabs: const [
            Tab(
              height: 44,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Analysis')),
            ),
            Tab(
              height: 44,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Expected Questions'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ExpectedQuestionsShimmer extends StatelessWidget {
  const ExpectedQuestionsShimmer({super.key});

  @override
  Widget build(BuildContext context) => const GlassCard(
    hasMetallicBorder: true,
    child: LoadingShimmer(
      label: 'Loading expected questions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LoadingShape(width: 72, height: 8),
          SizedBox(height: 15),
          FractionallySizedBox(
            widthFactor: 0.92,
            child: LoadingShape(height: 10),
          ),
          SizedBox(height: 8),
          FractionallySizedBox(
            widthFactor: 0.65,
            child: LoadingShape(height: 10),
          ),
        ],
      ),
    ),
  );
}

class JobMatchResults extends StatelessWidget {
  const JobMatchResults({super.key, required this.result, required this.match});

  final JobMatchResult result;
  final JobMatchProvider match;

  bool get _busy => match.submitting || match.state?.pending != null;

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final pending = match.state?.pending;
    final problem = match.error ?? match.state?.problem;
    final inset = Responsive.pagePadding(context);
    return Column(
      children: [
        const JobMatchTabBar(),
        if (_busy || problem != null)
          Padding(
            padding: EdgeInsets.fromLTRB(inset, 8, inset, 4),
            child: ResponsiveCenter(
              maxWidth: 580,
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_busy) ...[
                      Text(
                        pending == 'initial'
                            ? 'Analyzing the new job…'
                            : 'Regenerating analysis and questions…',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (problem != null)
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            problem,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          if (match.error != null)
                            TextButton(
                              onPressed: match.refresh,
                              style: TextButton.styleFrom(
                                foregroundColor: _accent(colors),
                              ),
                              child: const Text('Check status'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: TabBarView(
            children: [
              _analysis(context, colors),
              _scrollTab(
                context,
                'questions',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _brief(context, colors, showScore: false),
                    const SizedBox(height: 20),
                    if (result.questions.isEmpty && _busy)
                      const ExpectedQuestionsShimmer()
                    else if (result.questions.isEmpty)
                      Text(
                        'Regenerate the match to add expected questions.',
                        style: TextStyle(color: colors.textSecondary),
                      )
                    else
                      _QuestionDeck(
                        key: ValueKey(Object.hashAll(result.questions)),
                        questions: result.questions,
                        suggestedAnswers: result.suggestedAnswers,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _analysis(BuildContext context, AppThemeColors colors) {
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _brief(context, colors),
        if (result.verdict.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 16, bottom: 14),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: _accent(colors), width: 2),
              ),
            ),
            child: Text(
              result.verdict,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          )
        else
          const SizedBox(height: 16),
        _findings(context, colors),
      ],
    );
    final actions = _analysisActions(context, colors);
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxHeight < 360
          ? _scrollTab(
              context,
              'analysis',
              Column(children: [summary, const SizedBox(height: 12), actions]),
            )
          : Column(
              children: [
                Expanded(child: _scrollTab(context, 'analysis', summary)),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.bg,
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: SafeArea(
                    top: false,
                    minimum: EdgeInsets.fromLTRB(
                      Responsive.pagePadding(context),
                      4,
                      Responsive.pagePadding(context),
                      12,
                    ),
                    child: ResponsiveCenter(maxWidth: 580, child: actions),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _brief(
    BuildContext context,
    AppThemeColors colors, {
    bool showScore = true,
  }) {
    final score = result.score.clamp(0, 100);
    final accent = score >= 75
        ? _accent(colors)
        : score >= 50
        ? (colors.isDark ? AppColors.tertiary400 : const Color(0xFF8A4C09))
        : (colors.isDark ? colors.error : const Color(0xFFAB2929));
    final lead = colors.isDark ? const Color(0xFF091410) : AppColors.primary50;
    final far = colors.isDark ? const Color(0xFF183C2F) : AppColors.primary200;
    return GlassCard(
      borderRadius: 24,
      padding: EdgeInsets.zero,
      hasMetallicBorder: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final artWidth = (constraints.maxWidth * 0.54).clamp(114.0, 240.0);
          final artHeight = artWidth.clamp(0.0, showScore ? 210.0 : 150.0);
          return Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.75, -0.15),
                radius: 0.9,
                colors: [
                  far.withValues(alpha: 0.64),
                  lead.withValues(alpha: 0.24),
                ],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -4,
                  bottom: -5,
                  width: artWidth,
                  height: artHeight,
                  child: Image.asset(
                    'assets/images/job_match_mascot.webp',
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomRight,
                    excludeFromSemantics: true,
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          lead.withValues(alpha: 0.82),
                          lead.withValues(alpha: 0),
                        ],
                        stops: const [0.3, 0.68],
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: showScore
                        ? (artHeight + 5).clamp(190.0, 215.0)
                        : 152,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, artWidth * 0.81, 15),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            result.roleTitle,
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              height: 1.07,
                              letterSpacing: -0.7,
                            ),
                          ),
                        ),
                        if (showScore) ...[
                          const SizedBox(height: 11),
                          Semantics(
                            label: 'Match score $score percent',
                            excludeSemantics: true,
                            child: Wrap(
                              spacing: 7,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '$score%',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 30,
                                    height: 1,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  'match',
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (result.resumeName.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  FeatherIcons.fileText,
                                  size: 12,
                                  color: colors.textSecondary,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    result.resumeName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.textSecondary,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _findings(BuildContext context, AppThemeColors colors) {
    final sections = [
      if (result.matched.isNotEmpty)
        _evidence(
          colors,
          'Matched skills',
          FeatherIcons.check,
          _accent(colors),
          result.matched,
        ),
      if (result.gaps.isNotEmpty)
        _evidence(
          colors,
          'Preparation gaps',
          FeatherIcons.target,
          colors.isDark ? AppColors.tertiary400 : const Color(0xFF8A4C09),
          result.gaps,
        ),
    ];
    if (sections.length < 2) {
      return sections.firstOrNull ?? const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (_, constraints) =>
          constraints.maxWidth < 310 ||
              MediaQuery.textScalerOf(context).scale(13) > 16
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sections.first,
                const SizedBox(height: 12),
                sections.last,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: sections.first),
                const SizedBox(width: 18),
                Expanded(child: sections.last),
              ],
            ),
    );
  }

  Widget _evidence(
    AppThemeColors colors,
    String label,
    IconData icon,
    Color tone,
    List<String> rows,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: tone),
                const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            for (final entry in rows)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Icon(Icons.circle, size: 5, color: tone),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        entry,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12.5,
                          height: 1.38,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _analysisActions(BuildContext context, AppThemeColors colors) {
    final remaining = result.regenerationsRemaining;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: _accent(colors),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(FeatherIcons.refreshCw, size: 15),
              label: const Text('Regenerate'),
              onPressed: _busy || remaining == 0
                  ? null
                  : () => match.regenerate(result),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '$remaining of 3 regenerations left',
                style: TextStyle(color: colors.textSecondary, fontSize: 11),
              ),
            ),
          ],
        ),
        AppButton(
          icon: FeatherIcons.mic,
          label: 'Start Practice Interview',
          height: 50,
          onTap: !result.eligible || _busy
              ? null
              : () => context.push(
                  Uri(
                    path: '/interview/session/new',
                    queryParameters: {
                      'moduleType': 'JD',
                      'resumeId': result.resumeId,
                      'analysisId': result.id,
                    },
                  ).toString(),
                ),
        ),
        if (!result.eligible) ...[
          const SizedBox(height: 8),
          Text(
            'A match of ${result.threshold}% or higher unlocks a tailored practice interview.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textSecondary, fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _scrollTab(BuildContext context, String name, Widget child) =>
      SingleChildScrollView(
        key: PageStorageKey(name),
        padding: EdgeInsets.fromLTRB(
          Responsive.pagePadding(context),
          14,
          Responsive.pagePadding(context),
          18,
        ),
        child: ResponsiveCenter(maxWidth: 580, child: child),
      );

  static Color _accent(AppThemeColors colors) =>
      colors.isDark ? colors.accentGreen : AppColors.primary500;
}

class _QuestionDeck extends StatefulWidget {
  const _QuestionDeck({
    super.key,
    required this.questions,
    required this.suggestedAnswers,
  });

  final List<String> questions;
  final List<List<String>> suggestedAnswers;

  @override
  State<_QuestionDeck> createState() => _QuestionDeckState();
}

class _QuestionDeckState extends State<_QuestionDeck> {
  int _index = 0;
  bool _showAnswer = false;

  void _select(int index) => setState(() {
    _index = index;
    _showAnswer = false;
  });

  Widget _flashcard(BuildContext context, AppThemeColors colors, Color accent) {
    final points = widget.suggestedAnswers.elementAtOrNull(_index) ?? const [];
    final canReveal = points.isNotEmpty;
    final reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        (context.watch<AppearanceProvider?>()?.reduceMotion ?? false);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 360);
    return AnimatedSize(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_index),
        tween: Tween(begin: 0, end: _showAnswer && canReveal ? 1 : 0),
        duration: duration,
        curve: Curves.easeInOut,
        builder: (context, turn, _) {
          final answerSide = canReveal && turn >= 0.5;
          final hint = !canReveal
              ? 'Suggested answer unavailable for this saved question.'
              : answerSide
              ? 'Tap to return to the question'
              : 'Tap to reveal suggested answer';
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(math.pi * (answerSide ? turn - 1 : turn)),
            child: GlassCard(
              borderRadius: 16,
              hasMetallicBorder: true,
              padding: EdgeInsets.zero,
              child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  button: canReveal,
                  liveRegion: true,
                  child: InkWell(
                    onTap: canReveal
                        ? () => setState(() => _showAnswer = !_showAnswer)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (answerSide) ...[
                            Text(
                              'Suggested answer',
                              style: TextStyle(
                                color: accent,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final point in points)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('•', style: TextStyle(color: accent)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        point,
                                        style: TextStyle(
                                          color: colors.text,
                                          fontSize: 13,
                                          height: 1.42,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ] else ...[
                            Icon(
                              Icons.format_quote_rounded,
                              size: 30,
                              color: accent,
                            ),
                            const SizedBox(height: 7),
                            Text(
                              widget.questions[_index],
                              style: TextStyle(
                                color: colors.text,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                height: 1.28,
                                letterSpacing: -0.25,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                hint,
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              if (canReveal)
                                Icon(
                                  Icons.sync_rounded,
                                  size: 13,
                                  color: colors.textSecondary,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showQuestions(AppThemeColors colors, Color accent) async {
    final index = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colors.bgSecondary,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.74,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Expected Questions',
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: widget.questions.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: colors.border,
                  ),
                  itemBuilder: (context, index) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    leading: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    title: Text(
                      widget.questions[index],
                      style: TextStyle(color: colors.text, height: 1.35),
                    ),
                    selected: index == _index,
                    selectedTileColor: accent.withValues(alpha: 0.08),
                    onTap: () => Navigator.pop(sheetContext, index),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && index != null) _select(index);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final accent = colors.isDark ? colors.accentGreen : AppColors.primary500;
    final total = widget.questions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Question ${_index + 1} of $total',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (total > 1)
              TextButton(
                onPressed: () => _showQuestions(colors, accent),
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text(
                  'View all questions',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        _flashcard(context, colors, accent),
        if (total > 1) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 3,
            runSpacing: 5,
            children: [
              for (var index = 0; index < total; index++)
                Semantics(
                  selected: index == _index,
                  label: 'Question ${index + 1}',
                  child: OutlinedButton(
                    onPressed: () => _select(index),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: index == _index
                          ? accent
                          : colors.textSecondary,
                      backgroundColor: index == _index
                          ? accent.withValues(alpha: 0.10)
                          : null,
                      side: BorderSide(
                        color: index == _index
                            ? accent.withValues(alpha: 0.55)
                            : colors.border,
                      ),
                      minimumSize: const Size(44, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    child: ExcludeSemantics(child: Text('${index + 1}')),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                ),
                onPressed: _index == 0 ? null : () => _select(_index - 1),
                icon: const Icon(FeatherIcons.arrowLeft, size: 15),
                label: const Text('Previous'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: _index == total - 1
                    ? null
                    : () => _select(_index + 1),
                icon: const Icon(FeatherIcons.arrowRight, size: 15),
                iconAlignment: IconAlignment.end,
                label: const Text('Next question'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
