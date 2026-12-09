import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:frontend/components/glass_card.dart';
import 'package:frontend/components/glass_controls.dart';
import 'package:frontend/components/premium_flip_card.dart';
import 'package:frontend/components/spectral_background.dart';
import 'package:frontend/components/spider_chart.dart';
import 'package:frontend/core/models/dashboard_model.dart';
import 'package:provider/provider.dart';
import 'package:feather_icons/feather_icons.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/responsive.dart';
import '../../components/avatar.dart';
import '../../context/auth_provider.dart';
import '../../context/appearance_provider.dart';
import '../../context/dashboard_provider.dart';
import '../../context/notification_inbox_provider.dart';
import '../../components/data_loading.dart';
import '../../features/interview/providers/interview_provider.dart';
import '../../core/models/session_model.dart';
import 'dashboard_update_notice.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  String _selectedRadar = "overall";
  late AnimationController _flipEffectController;

  @override
  void initState() {
    super.initState();
    _flipEffectController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DashboardProvider>().fetchDashboardData();

      // Fix #28: Ensure any hanging interview sessions are terminated on dashboard entry
      final interviewProvider = context.read<InterviewProvider>();
      if (interviewProvider.sessionId != null &&
          !interviewProvider.isSessionEnded) {
        debugPrint(
          'Dashboard: Terminating active session ${interviewProvider.sessionId}',
        );
        interviewProvider.endSession();
      }
    });
  }

  @override
  void dispose() {
    _flipEffectController.dispose();
    super.dispose();
  }

  String _getGreetingText() {
    final hour = DateTime.now().hour;
    if (hour < 12) return "Good Morning";
    if (hour < 17) return "Good Afternoon";
    return "Good Evening";
  }

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final hPad = Responsive.pagePadding(context);

    context.select<DashboardProvider, Object>(
      (p) =>
          (p.summary, p.radarData, p.recentHistory, p.hasLoadedOnce, p.error),
    );
    final dashboard = context.read<DashboardProvider>();
    final summary = dashboard.summary;
    final sessions = dashboard.recentHistory;

    final avgScore = summary.averageScore;
    final total = summary.totalSessions;
    final byModule = summary.moduleBreakdown;

    context.select<AuthProvider, Object>(
      (p) => (p.displayName, p.profileImageUrl),
    );
    final auth = context.read<AuthProvider>();

    return SpectralBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          slivers: [
            _buildHeader(t, topPadding, auth),
            const SliverToBoxAdapter(child: DashboardUpdateNotice()),

            // EMPTY STATE: new users see a prompt instead of blank stats.
            // Once at least one interview exists, the original design renders.
            if (!dashboard.hasLoadedOnce && dashboard.error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: DataLoadError(
                  message: dashboard.error!,
                  onRetry: () => dashboard.fetchDashboardData(),
                ),
              )
            else if (!dashboard.hasLoadedOnce)
              const SliverToBoxAdapter(
                child: DataLoadingSkeleton(
                  label: 'Loading dashboard',
                  dashboard: true,
                ),
              )
            else if (total == 0)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(t, bottomPadding),
              )
            else ...[
              // OVERALL PERFORMANCE & MINI STATS
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildScoreDisplay(t, avgScore)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildMiniStatCard(
                            t,
                            _bestScoreLabel(summary),
                            summary.bestScore > 0
                                ? "${summary.bestScore}%"
                                : "—",
                            FeatherIcons.target,
                            t.accentGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 2x2 MODULE GRID
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 14, left: hPad, right: hPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle(t, "Modules Overview"),
                      const SizedBox(height: 0),
                      GridView(
                        padding: const EdgeInsets.only(top: 14, bottom: 14),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent:
                              Responsive.dp(context, 96).clamp(88.0, 118.0),
                        ),
                        children: [
                          PremiumFlipCard(
                            onFlip: (isFront) => isFront
                                ? _flipEffectController.reverse()
                                : _flipEffectController.forward(),
                            front: _buildModuleTile(
                              t,
                              "Resume",
                              "${byModule['RESUME'] ?? 0} Sessions",
                              FeatherIcons.fileText,
                              t.moduleResume,
                            ),
                            back: _buildModuleStats(
                              t,
                              "Resume",
                              "High: ${summary.bestScoreByModule['RESUME'] ?? 0}%",
                            ),
                          ),
                          PremiumFlipCard(
                            onFlip: (isFront) => isFront
                                ? _flipEffectController.reverse()
                                : _flipEffectController.forward(),
                            front: _buildModuleTile(
                              t,
                              "HR",
                              "${byModule['HR'] ?? 0} Sessions",
                              FeatherIcons.users,
                              t.moduleHR,
                            ),
                            back: _buildModuleStats(
                              t,
                              "HR",
                              "High: ${summary.bestScoreByModule['HR'] ?? 0}%",
                            ),
                          ),
                          PremiumFlipCard(
                            onFlip: (isFront) => isFront
                                ? _flipEffectController.reverse()
                                : _flipEffectController.forward(),
                            front: _buildModuleTile(
                              t,
                              "Website",
                              "${byModule['WEBSITE'] ?? 0} Sessions",
                              FeatherIcons.globe,
                              t.moduleWeb,
                            ),
                            back: _buildModuleStats(
                              t,
                              "Website",
                              "High: ${summary.bestScoreByModule['WEBSITE'] ?? 0}%",
                            ),
                          ),
                          PremiumFlipCard(
                            onFlip: (isFront) => isFront
                                ? _flipEffectController.reverse()
                                : _flipEffectController.forward(),
                            front: _buildModuleTile(
                              t,
                              "Intro",
                              "${byModule['INTRO'] ?? 0} Sessions",
                              FeatherIcons.mic,
                              t.moduleIntro,
                            ),
                            back: _buildModuleStats(
                              t,
                              "Intro",
                              "High: ${summary.bestScoreByModule['INTRO'] ?? 0}%",
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // PERFORMANCE RADAR WITH DROPDOWN
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 4, left: hPad, right: hPad),
                  child: GlassCard(
                    hasMetallicBorder: true,
                    padding: EdgeInsets.all(Responsive.dp(context, 20)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: _buildSectionTitle(t, "Performance Radar"),
                            ),
                            const SizedBox(width: 8),
                            _buildRadarDropdown(t),
                          ],
                        ),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final chartSize = (constraints.maxWidth * 0.62)
                                .clamp(150.0, 240.0);
                            bool reduceMotion = false;
                            try {
                              reduceMotion = context
                                  .watch<AppearanceProvider>()
                                  .reduceMotion;
                            } catch (_) {}
                            return Center(
                              child: SpiderChart(
                                data: dashboard.radarData.getDimensionsForModule(
                                  _selectedRadar,
                                ),
                                maxValue: 1.0,
                                size: chartSize,
                                reduceMotion: reduceMotion,
                              ),
                            );
                          },
                        ),
                        if (!dashboard.radarData.hasDataForModule(_selectedRadar))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Center(
                              child: Text(
                                "Complete an interview with feedback to plot scores here.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: Responsive.sp(context, 11),
                                  color: t.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              ),

              // STRENGTHS & IMPROVEMENTS
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 32, left: hPad, right: hPad),
                  child: Responsive.isCompact(context)
                      ? Column(
                          children: [
                            _buildKeyAreaCard(
                              t,
                              "Strengths",
                              summary.strengths.isNotEmpty
                                  ? summary.strengths.toList()
                                  : [
                                      "Complete an interview",
                                      "to see your strengths",
                                    ],
                              FeatherIcons.zap,
                              t.accentGreen,
                            ),
                            const SizedBox(height: 12),
                            _buildKeyAreaCard(
                              t,
                              "To Improve",
                              summary.improvements.isNotEmpty
                                  ? summary.improvements.toList()
                                  : ["Complete an interview", "to see insights"],
                              FeatherIcons.trendingUp,
                              t.warning,
                            ),
                          ],
                        )
                      : IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _buildKeyAreaCard(
                                  t,
                                  "Strengths",
                                  summary.strengths.isNotEmpty
                                      ? summary.strengths.toList()
                                      : [
                                          "Complete an interview",
                                          "to see your strengths",
                                        ],
                                  FeatherIcons.zap,
                                  t.accentGreen,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildKeyAreaCard(
                                  t,
                                  "To Improve",
                                  summary.improvements.isNotEmpty
                                      ? summary.improvements.toList()
                                      : ["Complete an interview", "to see insights"],
                                  FeatherIcons.trendingUp,
                                  t.warning,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),

              // TIPS SECTION
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 32, left: hPad, right: hPad),
                  child: GlassCard(
                    hasMetallicBorder: true,
                    tintColor: t.primary,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              FeatherIcons.helpCircle,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              "Improvement Tip",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          summary.tip.isNotEmpty
                              ? summary.tip
                              : "Complete your first interview session to get personalized AI-powered coaching tips.",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.8),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // RECENT ACTIVITY
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: 32,
                    left: 24,
                    right: 24,
                    bottom: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSectionTitle(t, "Recent Activity"),
                      GestureDetector(
                        onTap: () => context.go('/history'),
                        child: Text(
                          "See All",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: t.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(
                  left: 24,
                  right: 24,
                  bottom: bottomPadding + 100,
                ),
                sliver: sessions.isEmpty
                    // Diagnosable fallback instead of a silent blank: if this
                    // shows while sessions exist, the history fetch is the
                    // problem, not the rendering.
                    ? SliverToBoxAdapter(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: t.bgSecondary,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: t.metallicBorder.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Text(
                            "Your recent sessions will appear here.",
                            style: TextStyle(
                              fontSize: 13,
                              color: t.textTertiary,
                            ),
                          ),
                        ),
                      )
                    : SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final s = sessions[index];
                          return _buildActivityItem(t, s);
                        }, childCount: math.min(sessions.length, 3)),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppThemeColors t, double topPadding, AuthProvider auth) {
    final hasUnread = context.select<NotificationInboxProvider?, bool>(
      (inbox) => inbox?.hasUnread ?? false,
    );
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(
          top: topPadding + 16,
          bottom: 24,
          left: 24,
          right: 24,
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => context.push('/profile'),
              child: Avatar(
                imageUrl: auth.profileImageUrl,
                size: 44,
                isCircle: true,
                border: Border.all(
                  color: t.metallicBorder.withValues(alpha: 0.5),
                  width: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _getGreetingText(),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: t.textTertiary,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Text(
                    auth.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      color: t.text,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: hasUnread
                  ? 'Notifications, unread activity'
                  : 'Notifications',
              onPressed: () => context.push('/notifications'),
              icon: Badge(
                isLabelVisible: hasUnread,
                backgroundColor: AppColors.moduleResume,
                child: Icon(FeatherIcons.bell, color: t.text, size: 21),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeColors t, double bottomPadding) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        bottom: bottomPadding + 100,
      ),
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
                child: Center(
                  child: Icon(
                    FeatherIcons.barChart2,
                    size: 30,
                    color: t.primary,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                "No Stats Yet",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: t.text,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                "Attend an interview to view your\nperformance stats here.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: t.textSecondary,
                  height: 1.5,
                ),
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
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(AppThemeColors t, String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: t.text,
        letterSpacing: -0.5,
      ),
    );
  }

  Widget _buildScoreDisplay(AppThemeColors t, int score) {
    return GlassCard(
      hasMetallicBorder: true,
      hasGlow: true,
      padding: EdgeInsets.all(Responsive.dp(context, 18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  "Avg Score",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Responsive.sp(context, 12),
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
              ),
              Icon(FeatherIcons.trendingUp, size: 14, color: t.accentGreen),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  "$score",
                  style: TextStyle(
                    fontSize: Responsive.sp(context, 44),
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.0,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, left: 4),
                  child: Text(
                    "/100",
                    style: TextStyle(
                      fontSize: Responsive.sp(context, 15),
                      fontWeight: FontWeight.bold,
                      color: Colors.white38,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Best Score" plus the module it was earned in, e.g. "Best Score - Website".
  String _bestScoreLabel(DashboardSummary summary) {
    if (summary.bestScore <= 0) return "Best Score";
    String? bestModule;
    int best = 0;
    const names = {
      'RESUME': 'Resume',
      'HR': 'HR',
      'WEBSITE': 'Website',
      'INTRO': 'Intro',
      'JD': 'Job Match',
    };
    summary.bestScoreByModule.forEach((k, v) {
      if (v > best) {
        best = v;
        bestModule = names[k] ?? k;
      }
    });
    return bestModule == null ? "Best Score" : "Best Score - $bestModule";
  }

  Widget _buildMiniStatCard(
    AppThemeColors t,
    String label,
    String val,
    IconData icon,
    Color color,
  ) {
    return GlassCard(
      hasMetallicBorder: true,
      padding: EdgeInsets.all(Responsive.dp(context, 16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              val,
              style: TextStyle(
                // Matches the Avg Score display weight/scale so the two cards
                // no longer look mismatched.
                fontSize: Responsive.sp(context, 30),
                fontWeight: FontWeight.w900,
                color: t.text,
                letterSpacing: -1,
                height: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Responsive.sp(context, 11),
              color: t.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModuleTile(
    AppThemeColors t,
    String title,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    final iconBoxSize = Responsive.dp(context, 48).clamp(40.0, 56.0);
    return GlassCard(
      hasMetallicBorder: true,
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          // Background Glow (Localized)
          Positioned(
            left: -20,
            top: -20,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.12),
                    blurRadius: 40,
                    spreadRadius: 10,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: Responsive.dp(context, 12),
              vertical: 10,
            ),
            child: Row(
              children: [
                // Left: Icon in square
                Container(
                  width: iconBoxSize,
                  height: iconBoxSize,
                  decoration: BoxDecoration(
                    color: t.bgSecondary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: t.border.withValues(alpha: 0.5),
                      width: 0.8,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      icon,
                      size: Responsive.dp(context, 22).clamp(18.0, 26.0),
                      color: color,
                    ),
                  ),
                ),
                SizedBox(width: Responsive.dp(context, 12)),
                // Right: Text stack
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Responsive.sp(context, 15.5),
                          fontWeight: FontWeight.w900,
                          color: t.text,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Responsive.sp(context, 11),
                          color: t.textTertiary,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModuleStats(AppThemeColors t, String title, String high) {
    return AnimatedBuilder(
      animation: _flipEffectController,
      builder: (context, child) {
        return GlassCard(
          hasMetallicBorder: true,
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              // Circular Expanding Color Leak
              Center(
                child: Container(
                  width: 200 * _flipEffectController.value,
                  height: 200 * _flipEffectController.value,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        t.primary.withValues(alpha: 0.15),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      high,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      "Keep going!",
                      style: TextStyle(fontSize: 9, color: Colors.white38),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRadarDropdown(AppThemeColors t) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      height: 40,
      decoration: BoxDecoration(
        color: t.bgSecondary.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: t.metallicBorder.withValues(alpha: 0.3),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: t.primary.withValues(alpha: 0.12),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedRadar,
          icon: Icon(FeatherIcons.chevronDown, size: 14, color: t.primary),
          dropdownColor: t.cardElevated.withValues(alpha: 0.98),
          elevation: 12,
          borderRadius: BorderRadius.circular(14),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: t.text,
            letterSpacing: -0.2,
          ),
          items: const [
            DropdownMenuItem(value: "overall", child: Text("Overall")),
            DropdownMenuItem(value: "resume", child: Text("Resume")),
            DropdownMenuItem(value: "hr", child: Text("HR")),
            DropdownMenuItem(value: "website", child: Text("Website")),
            DropdownMenuItem(value: "intro", child: Text("Intro")),
            // Backend key is "JD"; getDimensionsForModule upper-cases the value.
            DropdownMenuItem(value: "jd", child: Text("Job Match")),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _selectedRadar = v);
          },
        ),
      ),
    );
  }

  Widget _buildKeyAreaCard(
    AppThemeColors t,
    String title,
    List<String> items,
    IconData icon,
    Color color,
  ) {
    return GlassCard(
      onTap: () => _showKeyAreaPopup(t, title, items, icon, color),
      hasMetallicBorder: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: t.text,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...items
              .take(3)
              .map(
                (it) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: t.textTertiary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          it,
                          style: TextStyle(
                            fontSize: 11,
                            color: t.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  /// Glass pop-up sheet for a dashboard key-area (Strengths / To Improve).
  /// Replaces the old hero-flight expansion into DetailFlashCard, which
  /// animated in a jarring way; a bottom-sheet reads as an intentional pop-up
  /// and can show the full list (the card itself previews the first three).
  void _showKeyAreaPopup(
    AppThemeColors t,
    String title,
    List<String> items,
    IconData icon,
    Color color,
  ) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => AppThemeColorsProvider(
        colors: t,
        child: Padding(
          padding: EdgeInsets.only(
            left: 12,
            right: 12,
            bottom: 12 + MediaQuery.of(ctx).padding.bottom,
          ),
          child: GlassCard(
            hasMetallicBorder: true,
            hasGlow: true,
            glowColor: color,
            borderRadius: 32,
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.border.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 22, color: color),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: t.text,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    AppIconButton(
                      icon: FeatherIcons.x,
                      onTap: () => Navigator.pop(ctx),
                      color: t.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.55,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final it in items) _buildPopupBullet(t, it, color),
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

  Widget _buildPopupBullet(AppThemeColors t, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 7),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.8),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                color: t.textSecondary,
                height: 1.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityItem(AppThemeColors t, SessionModel s) {
    return GestureDetector(
      onTap: () => context.push('/feedback/${s.sessionId}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.bgSecondary,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.metallicBorder.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: t.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(FeatherIcons.zap, size: 18, color: t.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.topic,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Responsive.sp(context, 16),
                      fontWeight: FontWeight.bold,
                      color: t.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.dateText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Responsive.sp(context, 12),
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: t.accentGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "${s.score}%",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: t.accentGreen,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
