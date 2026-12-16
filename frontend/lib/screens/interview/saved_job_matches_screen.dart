import 'dart:async';

import 'package:feather_icons/feather_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../components/data_loading.dart';
import '../../components/spectral_background.dart';
import '../../context/job_match_provider.dart';
import '../../core/responsive.dart';
import '../../core/services/job_match_service.dart';
import '../../core/theme.dart';
import 'job_match_form.dart';
import 'job_match_screen.dart';

class SavedJobMatchesScreen extends StatefulWidget {
  const SavedJobMatchesScreen({super.key, this.usePaste = false});

  final bool usePaste;

  @override
  State<SavedJobMatchesScreen> createState() => _SavedJobMatchesScreenState();
}

class _SavedJobMatchesScreenState extends State<SavedJobMatchesScreen> {
  List<SavedJobMatch>? _sessions;
  String? _nextCursor, _pendingId, _problem, _error;
  DateTime? _pollUntil;
  Timer? _poll;
  bool _loading = false;
  late int _pasteRequest = widget.usePaste ? 1 : 0;
  bool _loadedMore = false;
  bool _failedPage = false;
  bool _covered = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load({
    bool more = false,
    bool polling = false,
    bool preservePages = false,
  }) async {
    if (_covered || ((more || polling) && _loading)) return;
    final request = ++_request;
    final cursor = more ? _nextCursor : null;
    _poll?.cancel();
    setState(() {
      _loading = true;
      if (!polling) _error = null;
    });
    try {
      final page = await context.read<JobMatchProvider>().list(cursor: cursor);
      if (!mounted || request != _request) return;
      final incomingIds = page.sessions.map((session) => session.id).toSet();
      setState(() {
        if (more) {
          _loadedMore = true;
          final currentIds = _sessions!.map((session) => session.id).toSet();
          _sessions = [
            ..._sessions!,
            ...page.sessions.where(
              (session) => !currentIds.contains(session.id),
            ),
          ];
          _nextCursor = page.nextCursor == cursor ? null : page.nextCursor;
        } else if ((polling || preservePages) && _loadedMore) {
          _sessions = [
            ...page.sessions,
            ..._sessions!.where((session) => !incomingIds.contains(session.id)),
          ];
        } else {
          _sessions = page.sessions;
          _nextCursor = page.nextCursor;
          _loadedMore = false;
        }
        _pendingId = page.pendingAnalysisId;
        _problem = page.problem;
        _error = null;
      });
      if (_pendingId == null) _pollUntil = null;
      if (_pendingId != null && !_covered) {
        final until = _pollUntil ??= DateTime.now().add(
          const Duration(minutes: 3),
        );
        if (DateTime.now().isBefore(until)) {
          _poll = Timer(const Duration(seconds: 4), () => _load(polling: true));
        }
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _failedPage = more;
          _error = JobMatchProvider.messageFor(error, savedList: true);
        });
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _open(String location) async {
    if (_covered) return;
    _covered = true;
    _poll?.cancel();
    final usePaste = await context.push<bool>(location);
    if (!mounted) return;
    _covered = false;
    if (usePaste == true) setState(() => _pasteRequest++);
    _pollUntil = null;
    await _load(preservePages: true);
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);
    final inset = Responsive.pagePadding(context);
    final sessions = _sessions ?? const <SavedJobMatch>[];
    final pending = _pendingId;
    final unmatchedPending =
        pending != null && !sessions.any((session) => session.id == pending);
    final accent = colors.isDark ? colors.accentGreen : AppColors.primary600;
    return SpectralBackground(
      child: Scaffold(
        backgroundColor: colors.isDark ? Colors.transparent : colors.bg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leadingWidth: 58,
          centerTitle: true,
          leading: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: IconButton.outlined(
              tooltip: 'Back',
              style: IconButton.styleFrom(
                backgroundColor: colors.bgSecondary,
                foregroundColor: colors.text,
                side: BorderSide(color: colors.border),
              ),
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/practice'),
              icon: const Icon(FeatherIcons.arrowLeft, size: 19),
            ),
          ),
          title: Text(
            'Job Match',
            style: TextStyle(
              color: colors.text,
              fontSize: 19,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: () {
            _pollUntil = null;
            return _load();
          },
          child: ResponsiveCenter(
            maxWidth: 580 + 2 * inset,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 7, inset, 22),
                  sliver: SliverToBoxAdapter(
                    child: JobMatchForm(
                      pasteRequest: _pasteRequest,
                      onAnalysis: (id) => _open(JobMatchScreen.savedPath(id)),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 0, inset, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Saved analyses',
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (_problem != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _problem!,
                            style: TextStyle(
                              color: colors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (unmatchedPending)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: inset),
                    sliver: SliverToBoxAdapter(
                      child: _tile(
                        colors,
                        title: 'Analysis in progress',
                        caption: 'Tap to check progress',
                        leading: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            color: accent,
                            strokeWidth: 2,
                          ),
                        ),
                        onTap: () => _open(JobMatchScreen.savedPath(pending)),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  sliver: SliverList.builder(
                    itemCount: sessions.length,
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      final date = session.date;
                      return _tile(
                        colors,
                        title: session.title,
                        caption: date == null
                            ? 'Date unavailable'
                            : DateFormat.yMMMd().format(date.toLocal()),
                        score: session.score,
                        leading: session.id == pending
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  color: accent,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                FeatherIcons.briefcase,
                                size: 17,
                                color: accent,
                              ),
                        onTap: () =>
                            _open(JobMatchScreen.savedPath(session.id)),
                      );
                    },
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 0, inset, 28),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_sessions != null &&
                            sessions.isEmpty &&
                            !unmatchedPending &&
                            _error == null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              'Analyze a job description to save your first match.',
                              style: TextStyle(
                                color: colors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          ),
                        if (_error != null) ...[
                          DataLoadError(
                            message: _error!,
                            onRetry: () => _load(more: _failedPage),
                          ),
                        ] else if (_nextCursor != null)
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => _load(more: true),
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                            ),
                            child: const Text('Load more'),
                          ),
                        if (_loading &&
                            (_sessions == null || _nextCursor != null))
                          LinearProgressIndicator(
                            color: accent,
                            semanticsLabel: 'Loading saved analyses',
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(
    AppThemeColors colors, {
    required String title,
    required String caption,
    required Widget leading,
    required VoidCallback onTap,
    int? score,
  }) {
    final accent = colors.isDark ? colors.accentGreen : AppColors.primary600;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: colors.border),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.bgSecondary,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: leading,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.23,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        caption,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (score != null) ...[
                  const SizedBox(width: 7),
                  Semantics(
                    label: '$score percent match',
                    excludeSemantics: true,
                    child: SizedBox(
                      width: 50,
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$score%',
                              style: TextStyle(
                                color: accent,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Match',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 5),
                Icon(
                  FeatherIcons.chevronRight,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
