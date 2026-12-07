import 'package:flutter/material.dart';
import 'package:feather_icons/feather_icons.dart';
import 'package:frontend/components/avatar.dart';
import 'package:frontend/components/glass_card.dart';
import 'package:frontend/components/glass_controls.dart';
import 'package:frontend/components/spectral_background.dart';
import 'package:frontend/components/staggered_fade_in.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/responsive.dart';
import '../../context/auth_provider.dart';
import '../../context/appearance_provider.dart';
import '../../context/dashboard_provider.dart';
import '../../components/data_loading.dart';
import '../../core/models/session_model.dart';

class TimelineSessionCard extends StatelessWidget {
  final SessionModel s;
  final bool isLast;
  
  const TimelineSessionCard({super.key, required this.s, this.isLast = false});

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    final gradientColors = t.primaryGradient;
    
    // Icon mapping
    IconData moduleIcon;
    switch (s.moduleType.toLowerCase()) {
      case 'resume': moduleIcon = FeatherIcons.fileText; break;
      case 'hr': moduleIcon = FeatherIcons.users; break;
      case 'website': moduleIcon = FeatherIcons.globe; break;
      case 'intro': moduleIcon = FeatherIcons.mic; break;
      default: moduleIcon = FeatherIcons.zap;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Timeline Indicator Column (Top-aligned)
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 38, height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [gradientColors[0].withValues(alpha: 0.7), gradientColors[1]],
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                    ),
                    border: Border.all(color: Colors.white10, width: 1),
                    boxShadow: [
                      BoxShadow(color: gradientColors[1].withValues(alpha: 0.35), blurRadius: 15, offset: const Offset(0, 4)),
                      // Outer Light Leak
                      BoxShadow(color: gradientColors[1].withValues(alpha: 0.2), blurRadius: 25, spreadRadius: 2),
                    ],
                  ),
                  child: Center(child: Icon(moduleIcon, size: 16, color: Colors.white)),
                ),
                if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [gradientColors[1].withValues(alpha: 0.8), t.border.withValues(alpha: 0.05)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Content Card
          Expanded(
          child: GestureDetector(
          onTap: () => context.push('/feedback/${s.sessionId}', extra: s),
          child: Container(
            margin: const EdgeInsets.only(bottom: 24),
            child: GlassCard(
              hasMetallicBorder: true,
              borderRadius: 20,
              padding: const EdgeInsets.all(20),
              // Grey hardware gradient
              fillAlpha: 0.08,
              tintColor: Colors.grey,
              child: Stack(
                children: [
                  // Hardware Texture Emulation
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.03,
                      child: Image.network(
                        "https://www.transparenttextures.com/patterns/carbon-fibre.png",
                        repeat: ImageRepeat.repeat,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              s.dateText.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: Responsive.sp(context, 10),
                                fontWeight: FontWeight.bold,
                                color: t.textTertiary,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: t.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: t.primary.withValues(alpha: 0.2)),
                            ),
                            child: Text("${s.score}%", style: TextStyle(fontSize: Responsive.sp(context, 16), fontWeight: FontWeight.bold, color: t.primary)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(s.topic, style: TextStyle(fontSize: Responsive.sp(context, 21), fontWeight: FontWeight.bold, color: t.text, letterSpacing: -0.8)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(FeatherIcons.zap, size: 12, color: t.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "${s.moduleType[0].toUpperCase()}${s.moduleType.substring(1).toLowerCase()} • Practice Session",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Responsive.sp(context, 12), color: t.textSecondary, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                       const SizedBox(height: 8),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
          ),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _selectedFilter = 'Date'; // 'Date', 'Module', 'Score'
  List<SessionModel>? _sessionsSource;
  String? _sessionsFilter;
  List<SessionModel> _sortedSessions = [];
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DashboardProvider>().fetchHistory();
    });
  }

  List<SessionModel> _getFilteredSessions(List<SessionModel> allSessions) {
    if (identical(_sessionsSource, allSessions) && _sessionsFilter == _selectedFilter) {
      return _sortedSessions;
    }
    _sessionsSource = allSessions;
    _sessionsFilter = _selectedFilter;
    List<SessionModel> sessions = List.from(allSessions);
    
    if (_selectedFilter == 'Score') {
      sessions.sort((a, b) => b.score.compareTo(a.score));
    } else if (_selectedFilter == 'Module') {
      sessions.sort((a, b) => a.moduleType.compareTo(b.moduleType));
    } else {
      // Date based (chrono) - already sorted by backend
    }
    return _sortedSessions = sessions;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    context.select<DashboardProvider, Object>((p) => (
      p.history, p.hasLoadedHistory, p.historyError,
    ));
    final dashboard = context.read<DashboardProvider>();
    final reduceMotion = MediaQuery.disableAnimationsOf(context) ||
        (context.watch<AppearanceProvider?>()?.reduceMotion ?? false);
    final sessions = _getFilteredSessions(dashboard.history);
    
    final topPadding = MediaQuery.of(context).padding.top;
    final hPad = Responsive.pagePadding(context);
    final total = sessions.length;
    final avgScore = total > 0 ? (sessions.fold(0, (sum, s) => sum + s.score).toDouble() / total).round() : 0;

    final profileImageUrl = context.select<AuthProvider, String>((p) => p.profileImageUrl);

    return SpectralBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          slivers: [
            // HEADER WITH AVATAR
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: topPadding + 16, left: hPad, right: hPad, bottom: 20),
                child: Row(
                  children: [
                     GestureDetector(
                      onTap: () => context.push('/profile'),
                      child: Avatar(
                        imageUrl: profileImageUrl,
                        size: 44,
                        isCircle: true,
                        border: Border.all(color: t.metallicBorder.withValues(alpha: 0.5), width: 1),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Previous", maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Responsive.sp(context, 20), fontWeight: FontWeight.bold, color: t.text, letterSpacing: -0.5)),
                          Text("Practice History", maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Responsive.sp(context, 11), color: t.textSecondary, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Stylized Trail Icon (Functional Filter)
                    PopupMenuButton<String>(
                      initialValue: _selectedFilter,
                      onSelected: (val) => setState(() => _selectedFilter = val),
                      color: t.cardElevated.withValues(alpha: 0.95),
                      elevation: 10,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: t.border.withValues(alpha: 0.3))),
                      offset: const Offset(0, 50),
                      itemBuilder: (context) => [
                        _buildPopupItem(t, 'Date', FeatherIcons.calendar),
                        _buildPopupItem(t, 'Score', FeatherIcons.award),
                        _buildPopupItem(t, 'Module', FeatherIcons.box),
                      ],
                      child: Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: t.metallicBorder.withValues(alpha: 0.4), width: 1.2),
                          color: t.bgSecondary.withValues(alpha: 0.5),
                        ),
                        child: Center(child: Icon(FeatherIcons.sliders, size: 20, color: t.text)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // EMPTY STATE: new users see a prompt instead of a blank
            // timeline. With interview data, the original design renders.
            if (!dashboard.hasLoadedHistory && dashboard.historyError != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: DataLoadError(
                  message: dashboard.historyError!,
                  onRetry: () => dashboard.fetchHistory(),
                ),
              )
            else if (!dashboard.hasLoadedHistory)
              const SliverToBoxAdapter(
                child: DataLoadingSkeleton(label: 'Loading interview history'),
              )
            else if (dashboard.history.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(t),
              )
            else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                     Text("Showing by $_selectedFilter", style: TextStyle(fontSize: Responsive.sp(context, 14), color: t.primary, fontWeight: FontWeight.bold)),
                     const SizedBox(height: 20),
                     Wrap(
                       spacing: 8,
                       runSpacing: 8,
                       children: [
                         _buildBadge(t, "Total", "$total"),
                         _buildBadge(t, "Avg", "$avgScore%"),
                         _buildBadge(t, "Streak", "${_calculateStreak(sessions)}d"),
                       ],
                     ),
                     const SizedBox(height: 32),
                     Text("Timeline", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: t.textTertiary)),
                     const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.only(left: hPad, right: hPad, bottom: 120),
              sliver: SliverList(delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final card = TimelineSessionCard(
                    key: ValueKey(sessions[index].sessionId),
                    s: sessions[index],
                    isLast: index == sessions.length - 1,
                  );
                  if (reduceMotion) return card;
                  // Later cards must not wait seconds just because of their index.
                  return StaggeredFadeIn(
                    key: ValueKey("${sessions[index].sessionId}_$_selectedFilter"),
                    delay: Duration(milliseconds: index.clamp(0, 4) * 30),
                    duration: const Duration(milliseconds: 250),
                    translationY: 12,
                    child: card,
                  );
                },
                childCount: sessions.length,
              )),
            ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeColors t) {
    return Padding(
      padding: const EdgeInsets.only(left: 24, right: 24, bottom: 120),
      child: Center(
        child: GlassCard(
          hasMetallicBorder: true,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.primary.withValues(alpha: 0.1),
                  border: Border.all(color: t.primary.withValues(alpha: 0.25)),
                ),
                child: Center(child: Icon(FeatherIcons.clock, size: 30, color: t.primary)),
              ),
              const SizedBox(height: 24),
              Text(
                "No Interviews Yet",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: t.text,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                "Attend an interview to view your\npractice history here.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: t.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 28),
              AppButton(
                onTap: () => context.go('/practice'),
                expand: false,
                height: 48,
                borderRadius: 16,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    "Start an Interview",
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _calculateStreak(List<SessionModel> sessions) {
    if (sessions.isEmpty) return 0;
    
    // Sort sessions by date (most recent first)
    final sorted = List<SessionModel>.from(sessions)
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    
    int streak = 0;
    DateTime? expectedDate = DateTime.now();
    
    for (final session in sorted) {
      final sessionDate = DateTime(
        session.startedAt.year,
        session.startedAt.month,
        session.startedAt.day,
      );
      final currentExpected = DateTime(
        expectedDate!.year,
        expectedDate.month,
        expectedDate.day,
      );
      
      if (sessionDate.isAtSameMomentAs(currentExpected)) {
        streak++;
        expectedDate = expectedDate.subtract(const Duration(days: 1));
      } else if (sessionDate.isBefore(currentExpected)) {
        // Gap in streak
        break;
      }
      // If sessionDate is after expectedDate, skip (shouldn't happen with proper sorting)
    }
    
    return streak;
  }

  PopupMenuItem<String> _buildPopupItem(AppThemeColors t, String val, IconData icon) {
    final isSel = _selectedFilter == val;
    return PopupMenuItem(
      value: val,
      child: Row(
        children: [
          Icon(icon, size: 16, color: isSel ? t.primary : t.textTertiary),
          const SizedBox(width: 12),
          Text(val, style: TextStyle(color: isSel ? t.text : t.textSecondary, fontWeight: isSel ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }

  Widget _buildBadge(AppThemeColors t, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: t.bgSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.metallicBorder.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("$label: ", style: TextStyle(fontSize: Responsive.sp(context, 12), color: t.textTertiary)),
          Text(value, style: TextStyle(fontSize: Responsive.sp(context, 12), fontWeight: FontWeight.bold, color: t.text)),
        ],
      ),
    );
  }
}
