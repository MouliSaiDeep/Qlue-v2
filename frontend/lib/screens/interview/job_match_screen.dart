import 'package:feather_icons/feather_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../components/data_loading.dart';
import '../../components/illustrated_state.dart';
import '../../components/spectral_background.dart';
import '../../context/job_match_provider.dart';
import '../../core/responsive.dart';
import '../../core/theme.dart';
import 'job_match_results.dart';

/// Displays one saved or in-progress analysis.
class JobMatchScreen extends StatefulWidget {
  const JobMatchScreen({super.key});

  static String savedPath(String id) =>
      '/job-match/session/${Uri.encodeComponent(id)}';

  @override
  State<JobMatchScreen> createState() => _JobMatchScreenState();
}

class _JobMatchScreenState extends State<JobMatchScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<JobMatchProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    final match = context.watch<JobMatchProvider>();
    final state = match.state;
    final result = state?.result;
    final error = match.error ?? state?.problem;

    return SpectralBackground(
      child: Scaffold(
        backgroundColor: t.isDark ? Colors.transparent : t.bg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leadingWidth: 52,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/job-match'),
            icon: Icon(FeatherIcons.arrowLeft, color: t.text, size: 20),
          ),
          title: Text(
            'Job Match',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: t.text,
            ),
          ),
          centerTitle: false,
        ),
        body: result != null
            ? JobMatchResults(result: result, match: match)
            : state?.pending != null
            ? _progress(t, match)
            : state == null && error == null
            ? const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading Job Match',
                ),
              )
            : CustomScrollView(
                slivers: [
                  CenteredStateSliver(
                    bottomPadding: 0,
                    child: state?.canPasteText == true
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DataLoadError(
                                message:
                                    error ?? 'Saved analysis is unavailable.',
                                onRetry: match.refresh,
                              ),
                              TextButton(
                                onPressed: () => context.canPop()
                                    ? context.pop(true)
                                    : context.go('/job-match?source=paste'),
                                child: const Text('Paste description'),
                              ),
                            ],
                          )
                        : DataLoadError(
                            message: error ?? 'Saved analysis is unavailable.',
                            onRetry: match.refresh,
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _tabBody(String key, Widget child) => SingleChildScrollView(
    key: PageStorageKey(key),
    padding: EdgeInsets.fromLTRB(
      Responsive.pagePadding(context),
      18,
      Responsive.pagePadding(context),
      40,
    ),
    child: ResponsiveCenter(maxWidth: 580, child: child),
  );

  Widget _progress(AppThemeColors t, JobMatchProvider match) => _tabBody(
    'progress',
    Column(
      children: [
        const SizedBox(height: 48),
        const CircularProgressIndicator(semanticsLabel: 'Analyzing Job Match'),
        const SizedBox(height: 20),
        Text(
          'Analyzing your match',
          style: TextStyle(
            color: t.text,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'You can leave and return to Job Match while your analysis and questions are prepared.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t.textSecondary),
        ),
        if (match.error != null) ...[
          const SizedBox(height: 20),
          _notice(
            t,
            match.error!,
            action: TextButton(
              onPressed: match.refresh,
              child: const Text('Check status'),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _notice(
    AppThemeColors t,
    String message, {
    Widget? action,
  }) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.orangeAccent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.35)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: TextStyle(fontSize: 13, color: t.textSecondary, height: 1.4),
        ),
        ?action,
      ],
    ),
  );
}
