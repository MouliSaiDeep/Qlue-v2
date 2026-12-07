import 'package:flutter/material.dart';
import 'package:feather_icons/feather_icons.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../context/auth_provider.dart';
import '../../core/theme.dart';
import '../../core/responsive.dart';
import '../../components/glass_card.dart';
import '../../components/glass_controls.dart';
import '../../components/spectral_background.dart';
import '../../components/spectral_input.dart';
import 'password_reset_dialog.dart';

class ExactLoginScreen extends StatefulWidget {
  const ExactLoginScreen({super.key});
  @override
  State<ExactLoginScreen> createState() => _ExactLoginScreenState();
}

class _ExactLoginScreenState extends State<ExactLoginScreen> {
  String _email = '';
  String _password = '';
  bool _showPw = false;
  bool _loading = false;
  bool _googleLoading = false;
  String _error = '';

  Future<void> _handleLogin() async {
    if (_loading || _googleLoading) return;
    if (_email.trim().isEmpty || _password.isEmpty) {
      setState(() => _error = "Please fill in all fields");
      return;
    }
    setState(() {
      _error = '';
      _loading = true;
    });
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.login(_email.trim(), _password);

      if (mounted) {
        if (authProvider.error != null) {
          setState(() => _error = authProvider.error!);
        } else if (authProvider.requiresEmailVerification) {
          context.go('/verify-email');
        } else if (authProvider.isAuthenticated) {
          context.go('/dashboard');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              e.toString().contains('user-not-found') ||
                  e.toString().contains('wrong-password')
              ? "Incorrect email or password."
              : "An error occurred. Please try again.";
          _loading = false;
        });
      }
    } finally {
      // Ensure loading is false if we didn't navigate
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_loading || _googleLoading) return;
    setState(() {
      _error = '';
      _googleLoading = true;
    });
    try {
      await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).signInWithGoogle();
      if (mounted) {
        final auth = context.read<AuthProvider>();
        if (auth.error != null) {
          setState(() => _error = auth.error!);
          return;
        }
        if (auth.isAuthenticated) context.go('/dashboard');
      }
    } catch (e) {
      if (mounted) setState(() => _error = "Google Sign-In failed.");
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deletionNotice = context.watch<AuthProvider>().accountDeletionNotice;
    final t = AppThemeColors.of(context);

    return SpectralBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: Responsive.pagePadding(context)),
            child: ResponsiveCenter(
              maxWidth: 480,
              child: Column(
                children: [
                  SizedBox(height: Responsive.vh(context, 0.06, min: 20, max: 72)),
                  // Premium Typography Logo
                  Center(
                    child: Column(
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => LinearGradient(
                            colors: [
                              Colors.white,
                              Colors.white.withValues(alpha: 0.7),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ).createShader(bounds),
                          child: Text(
                            'Qlue',
                            style: TextStyle(
                              fontSize: Responsive.sp(context, 46),
                              fontWeight: FontWeight.w900,
                              letterSpacing: -2,
                              fontFamily: 'Montserrat',
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 1,
                          width: 40,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                t.primary,
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "AI Career Intelligence",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: Responsive.sp(context, 10),
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: Responsive.vh(context, 0.04, min: 18, max: 48)),

                  // Unified Auth Card
                  GlassCard(
                    borderRadius: 32,
                    padding: EdgeInsets.symmetric(
                      horizontal: Responsive.dp(context, 22),
                      vertical: 20,
                    ),
                    hasMetallicBorder: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          "Welcome Back",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: Responsive.sp(context, 20),
                            fontWeight: FontWeight.w800,
                            color: t.text,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        "Sign in to continue your journey",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: t.textSecondary,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                      const SizedBox(height: 24),

                      if (_error.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _error == "EMAIL_NOT_VERIFIED"
                                ? Colors.orange.withValues(alpha: 0.1)
                                : t.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _error == "EMAIL_NOT_VERIFIED"
                                  ? Colors.orange.withValues(alpha: 0.2)
                                  : t.error.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Text(
                            _error == "EMAIL_NOT_VERIFIED"
                                ? "Please verify your email address using the code sent to your inbox."
                                : _error,
                            style: TextStyle(
                              color: _error == "EMAIL_NOT_VERIFIED"
                                  ? Colors.orange
                                  : t.error,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),

                      if (deletionNotice != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            deletionNotice,
                            key: const Key('account-deletion-notice'),
                            style: TextStyle(color: t.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      SpectralInput(
                        label: "EMAIL ADDRESS",
                        hint: "name@example.com",
                        icon: FeatherIcons.mail,
                        onChanged: (v) => _email = v,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 16),
                      SpectralInput(
                        label: "PASSWORD",
                        hint: "••••••••",
                        icon: FeatherIcons.lock,
                        obscureText: !_showPw,
                        onChanged: (v) => _password = v,
                        suffix: IconButton(
                          icon: Icon(
                            _showPw ? FeatherIcons.eye : FeatherIcons.eyeOff,
                            size: 18,
                            color: t.textSecondary,
                          ),
                          onPressed: () => setState(() => _showPw = !_showPw),
                        ),
                      ),

                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading || _googleLoading
                              ? null
                              : () => showPasswordResetDialog(
                                  context,
                                  initialEmail: _email.trim(),
                                ),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            "Forgot Password?",
                            style: TextStyle(
                              color: t.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Metallic Sign In Button
                      AppButton(
                        onTap: _loading ? null : _handleLogin,
                        borderRadius: 18,
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                "Sign In",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                      ),

                      const SizedBox(height: 20),

                      // Divider
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: t.textTertiary.withValues(alpha: 0.1),
                              thickness: 1,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              "OR",
                              style: TextStyle(
                                color: t.textTertiary,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                                fontFamily: 'Montserrat',
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: t.textTertiary.withValues(alpha: 0.1),
                              thickness: 1,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Google Button
                      GlassCard(
                        onTap: _googleLoading ? null : _handleGoogleSignIn,
                        borderRadius: 18,
                        padding: EdgeInsets.zero,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: Responsive.dp(context, 52).clamp(46.0, 56.0),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Center(
                              child: _googleLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SvgPicture.string(
                                          '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/><path fill="none" d="M0 0h48v48H0z"/></svg>',
                                          width: 18,
                                          height: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            "Continue with Google",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: t.textSecondary,
                                              fontSize: Responsive.sp(context, 13),
                                              fontWeight: FontWeight.w600,
                                              fontFamily: 'Montserrat',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Secondary Actions
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      "Don't have an account? ",
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: Responsive.sp(context, 13),
                        fontFamily: 'Montserrat',
                      ),
                    ),
                    GestureDetector(
                      onTap: () => context.push('/register'),
                      child: Text(
                        "Sign Up",
                        style: TextStyle(
                          color: t.primary,
                          fontSize: Responsive.sp(context, 13),
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
