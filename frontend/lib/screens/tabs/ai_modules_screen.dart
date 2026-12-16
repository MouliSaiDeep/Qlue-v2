import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:feather_icons/feather_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;
import '../../core/theme.dart';
import '../../core/responsive.dart';
import '../../core/models/resume_model.dart';
import '../../context/resume_provider.dart';
import '../../components/glass_card.dart';
import '../../components/glass_controls.dart';
import '../../components/avatar.dart';
import '../../components/spectral_background.dart';
import '../../context/auth_provider.dart';
import '../../core/network/dio_client.dart';
import '../../core/notifications.dart';
import '../../core/constants/api_constants.dart';

class AIModulesScreen extends StatefulWidget {
  const AIModulesScreen({super.key});

  @override
  State<AIModulesScreen> createState() => _AIModulesScreenState();
}

class _AIModulesScreenState extends State<AIModulesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  ResumeModel? _selectedResume;
  final TextEditingController _urlController = TextEditingController();
  bool _isValidatingUrl = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // Trigger initial data fetch
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ResumeProvider>().fetchResumes();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _showResumePopup() {
    final t = AppThemeColors.of(context);
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
            child: GlassCard(
              margin: const EdgeInsets.only(top: 80),
              padding: EdgeInsets.all(Responsive.pagePadding(ctx)),
              borderRadius: 32,
              hasMetallicBorder: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.border.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          "Select Resume",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Responsive.sp(ctx, 20),
                            fontWeight: FontWeight.bold,
                            color: t.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppIconButton(
                        icon: FeatherIcons.x,
                        onTap: () => Navigator.pop(ctx),
                        color: t.textSecondary,
                      ),
                    ],
                  ),
              const SizedBox(height: 16),
              Flexible(
                child: Consumer<ResumeProvider>(
                  builder: (context, provider, child) {
                    final resumes = provider.resumes;
                    if (resumes.isEmpty) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Text("No resumes available. Please upload one."),
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: resumes.length,
                      itemBuilder: (context, index) {
                        final r = resumes[index];
                        final isSelected = _selectedResume?.resumeId == r.resumeId;
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedResume = r);
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? t.primary.withValues(alpha: 0.15)
                                  : t.bgSecondary,
                              border: Border.all(
                                color: isSelected
                                    ? t.primary
                                    : t.border.withValues(alpha: 0.5),
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  FeatherIcons.fileText,
                                  color: isSelected ? t.primary : t.textSecondary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    r.fileName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: t.text,
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  Icon(FeatherIcons.checkCircle, color: t.primary),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final hPad = Responsive.pagePadding(context);

    final auth = Provider.of<AuthProvider>(context);

    return SpectralBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // HEADER
            Padding(
              padding: EdgeInsets.only(
                top: topPadding + 16,
                left: hPad,
                right: hPad,
                bottom: 20,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.push('/profile'),
                    child: Avatar(
                      imageUrl: auth.profileImageUrl,
                      name: auth.displayName,
                      size: 44,
                      isCircle: true,
                      border: Border.all(
                        color: t.metallicBorder.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                  ),
                  SizedBox(width: Responsive.dp(context, 14)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Practice",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Responsive.sp(context, 20),
                            fontWeight: FontWeight.w900,
                            color: t.text,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          "AI Learning Modules",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Responsive.sp(context, 11),
                            color: t.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: AppButton(
                      onTap: () => context.push('/resume/upload'),
                      expand: false,
                      height: 34,
                      borderRadius: 10,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: Responsive.dp(context, 10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              FeatherIcons.fileText,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                Responsive.isCompact(context)
                                    ? "Resume"
                                    : "Upload Resume",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: Responsive.sp(context, 12),
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // GLASS TAB BAR — inline liquid-glass segmented switcher (same
            // engine as the bottom nav). It renders its own refracting glass
            // track with a jelly indicator, so it sits directly in the column
            // (no GlassCard wrapper, which would be glass-on-glass).
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: lg.GlassTabBar.inline(
                tabs: const [
                  lg.GlassTab(label: "AI Interview"),
                  lg.GlassTab(label: "AI Tutor"),
                ],
                selectedIndex: _tabController.index,
                onTabSelected: (index) =>
                    setState(() => _tabController.index = index),
                barHeight: 48,
                indicatorColor: t.primary.withValues(alpha: 0.85),
                selectedLabelColor: Colors.white,
                unselectedLabelColor: t.textTertiary,
                selectedLabelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

            // TAB CONTENT
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [_buildInterviewList(t), _buildTutorList(t)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInterviewList(AppThemeColors t) {
    final hPad = Responsive.pagePadding(context);
    return ListView(
      // Bottom inset clears the floating nav bar so the last module's
      // Start Practice button is always tappable.
      padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 140),
      children: [
        _buildModuleCard(
          t,
          "Resume",
          "Analyze key skills and work history.",
          _selectedResume != null
              ? "Selected: ${_selectedResume!.fileName}"
              : "No resume selected",
          "Resume",
          "assets/images/Resume.png",
          onFeatureTap: _showResumePopup,
          onStartTap: () {
            final resumes = context.read<ResumeProvider>().resumes;
            if (resumes.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Please upload a resume first")),
              );
              context.push('/resume/upload');
            } else if (_selectedResume == null) {
              _showResumePopup();
            } else {
              context.push('/interview/session/new?moduleType=RESUME&resumeId=${_selectedResume!.resumeId}');
            }
          },
        ),
        const SizedBox(height: 24),
        _buildModuleCard(
          t,
          "HR",
          "Practice behavioral and situational questions.",
          "Analyze your culture fit.",
          "HR",
          "assets/images/hr.png",
          onStartTap: () => context.push('/interview/session/new?moduleType=HR'),
        ),
        const SizedBox(height: 24),
        _buildModuleCard(
          t,
          "Job Match",
          "Get a profile match score for any job posting, then practice an interview tailored to that exact role.",
          "Link or pasted JD + your resume",
          "JD",
          "assets/images/Resume.png",
          onStartTap: () => context.push('/job-match'),
        ),
      ],
    );
  }

  Widget _buildTutorList(AppThemeColors t) {
    final hPad = Responsive.pagePadding(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 140),
      children: [
        _buildModuleCard(
          t,
          "Website",
          "Learn from educational URL content.",
          "Enter link below",
          "Website",
          "assets/images/website.png",
          featureWidget: Container(
            constraints: const BoxConstraints(minHeight: 46),
            margin: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _urlController,
              style: TextStyle(color: t.text, fontSize: Responsive.sp(context, 13)),
              decoration: InputDecoration(
                hintText: "https://example.com/topic",
                hintStyle: TextStyle(
                  color: t.textTertiary,
                  fontSize: Responsive.sp(context, 13),
                ),
                filled: true,
                fillColor: t.bgSecondary.withValues(alpha: 0.4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                prefixIcon: Icon(FeatherIcons.link, size: 14, color: t.primary),
              ),
            ),
          ),
          onFeatureTap: () {}, // Handled by text field
          isLoading: _isValidatingUrl,
          onStartTap: _isValidatingUrl ? null : () async {
            final url = _urlController.text.trim();
            if (url.isEmpty) {
              Notify.error(context, "Please enter a website URL first");
              return;
            }

            final uri = Uri.tryParse(url);
            if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
              Notify.error(context, "Invalid URL format.");
              return;
            }

            setState(() => _isValidatingUrl = true);
            try {
              final response = await DioClient().dio.post(
                ApiConstants.websiteValidate,
                data: {'websiteUrl': url},
              );

              // Backend wraps payloads as { success, data: {...} }
              final result = (response.data is Map && response.data['data'] is Map)
                  ? response.data['data']
                  : response.data;

              if (result['isEducational'] == true) {
                if (mounted) {
                  context.push('/interview/session/new?moduleType=WEBSITE&websiteUrl=${Uri.encodeComponent(url)}');
                }
              } else {
                if (mounted) {
                  Notify.error(context, result['reason'] ?? "This website does not contain educational content.");
                }
              }
            } catch (e) {
              if (mounted) Notify.error(context, "Network error during URL validation.");
            } finally {
              if (mounted) setState(() => _isValidatingUrl = false);
            }
          },
        ),
        const SizedBox(height: 24),
        _buildModuleCard(
          t,
          "Self-Intro",
          "Record your professional introduction.",
          "Evaluate clarity and delivery.",
          "Intro",
          "assets/images/SelfIntro.png",
          onStartTap: () => context.push('/interview/session/new?moduleType=INTRO'),
        ),
      ],
    );
  }

  Widget _buildModuleCard(
    AppThemeColors t,
    String title,
    String desc,
    String featureText,
    String tag,
    String imagePath, {
    VoidCallback? onFeatureTap,
    VoidCallback? onStartTap,
    Widget? featureWidget,
    bool isLoading = false,
    double height = 220,
  }) {
    Color glowColor;
    switch (tag.toLowerCase()) {
      case 'resume':
        glowColor = t.moduleResume;
        break;
      case 'hr':
        glowColor = t.moduleHR;
        break;
      case 'website':
        glowColor = t.moduleWeb;
        break;
      case 'intro':
        glowColor = t.moduleIntro;
        break;
      case 'jd':
        glowColor = t.moduleJobMatch;
        break;
      default:
        glowColor = t.primary;
    }

    return ResponsiveCenter(
      maxWidth: 580,
      child: GlassCard(
        hasMetallicBorder: true,
        glowColor: glowColor,
        glowRadius: 50,
        padding: EdgeInsets.all(Responsive.dp(context, 20)),
        margin: const EdgeInsets.only(bottom: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: Responsive.dp(context, height).clamp(180.0, 240.0),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 230;
              final mascotHeight = Responsive.dp(context, 225).clamp(175.0, 250.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Responsive.sp(context, 24),
                            fontWeight: FontWeight.bold,
                            color: t.text,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          desc,
                          style: TextStyle(
                            fontSize: Responsive.sp(context, 13),
                            color: t.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (featureWidget != null)
                          featureWidget
                        else
                          GestureDetector(
                            onTap: onFeatureTap,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: Responsive.dp(context, 12),
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: t.bgSecondary.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ShaderMask(
                                    shaderCallback: (bounds) => LinearGradient(
                                      colors: t.chromeGradient,
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ).createShader(bounds),
                                    child: Icon(
                                      onFeatureTap != null
                                          ? FeatherIcons.fileText
                                          : FeatherIcons.info,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      featureText,
                                      style: TextStyle(
                                        fontSize: Responsive.sp(context, 12),
                                        fontWeight: FontWeight.bold,
                                        color: t.text,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        AppButton(
                          onTap: onStartTap,
                          expand: false,
                          height: 46,
                          borderRadius: 14,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.dp(context, 16),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    "Start Practice",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: Responsive.sp(context, 14.5),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: mascotHeight,
                        child: Hero(
                          tag: "knight_$title",
                          child: Image.asset(
                            imagePath,
                            height: mascotHeight,
                            cacheWidth: (constraints.maxWidth *
                                    0.45 *
                                    MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                            fit: BoxFit.contain,
                            alignment: Alignment.centerRight,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              FeatherIcons.image,
                              size: mascotHeight * 0.45,
                              color: t.border.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
