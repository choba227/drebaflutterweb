import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/auth_navigation_helper.dart';
import '../../../../core/utils/client_session_helper.dart';
import '../../../../core/utils/mfa_sign_in_helper.dart';
import '../../../../core/utils/oauth_account_resolution_helper.dart';

/// Connexion par email + mot de passe (Firebase Auth). Lie au compte client ou chauffeur si firebaseUid/email en base.
class EmailLoginPage extends StatefulWidget {
  const EmailLoginPage({
    super.key,
    required this.isClient,
  });

  final bool isClient;

  @override
  State<EmailLoginPage> createState() => _EmailLoginPageState();
}

class _EmailLoginPageState extends State<EmailLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _loading = false;
  bool _obscurePassword = true;
  static const _ctaColor = Color(0xFFEDAE10);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final result = await MfaSignInHelper.email(
        context,
        _authService,
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (result == null) return;
      if (widget.isClient && result.client != null) {
        final c = result.client!;
        await SessionService.setClientSession(
          phoneE164: ClientSessionHelper.phoneE164ForSession(c),
          name: c.fullName,
          clientId: c.clientId,
        );
        notifySessionChanged();
        AuthNavigationHelper.navigateAfterClientLogin(context, c);
        return;
      }
      if (!widget.isClient && result.driver != null) {
        final d = result.driver!;
        await SessionService.setDriverSession(
          driverId: d.driverId,
          phoneE164: '+227${d.phone}',
          name: d.fullName,
          serviceType: d.serviceType,
        );
        notifySessionChanged();
        AuthNavigationHelper.navigateAfterDriverLogin(context, d);
        return;
      }
      if (widget.isClient && result.driver != null) {
        await _authService.signOut();
        if (mounted) {
          _showError(
            'Cet email est lié à un compte chauffeur. Utilisez l\'app chauffeur.',
          );
        }
        return;
      }
      if (!widget.isClient && result.client != null) {
        await _authService.signOut();
        if (mounted) {
          _showError(
            'Cet email est lié à un compte client. Utilisez l\'app client.',
          );
        }
        return;
      }
      if (widget.isClient) {
        await OAuthAccountResolutionHelper.handleUnlinkedClientSession(
          context: context,
          auth: _authService,
          providerLabel: 'email',
        );
      } else {
        await OAuthAccountResolutionHelper.handleUnlinkedDriverSession(
          context: context,
          auth: _authService,
          providerLabel: 'email',
        );
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        if (msg.contains('user-not-found') || msg.contains('wrong-password')) {
          msg = 'Email ou mot de passe incorrect.';
        }
        _showError(AuthErrorHelper.userFriendlyAuthError(msg));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showError('Entrez votre email pour recevoir le lien de réinitialisation.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _authService.sendPasswordResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Un email de réinitialisation a été envoyé à $email. '
            'Vérifiez votre boîte de réception.',
          ),
          backgroundColor: AppTheme.primaryGreen,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        if (msg.contains('user-not-found')) msg = 'Aucun compte avec cet email.';
        _showError(msg);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorRed,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final appBarBg = theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final fillColor = isDark ? AppTheme.darkCard : null;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.isClient ? 'Connexion client' : 'Connexion chauffeur',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Text(
                  widget.isClient
                      ? 'Connectez-vous ou liez votre compte téléphone existant après validation.'
                      : 'Connectez-vous ou liez votre profil chauffeur existant.',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: secondaryColor,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Email',
                    hintText: 'exemple@email.com',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.email_outlined, color: secondaryColor, size: 22),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Entrez votre email';
                    if (!v.contains('@')) return 'Email invalide';
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Mot de passe',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.lock_outline, color: secondaryColor, size: 22),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: secondaryColor,
                      ),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Entrez votre mot de passe';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _loading ? null : _handleForgotPassword,
                      child: Text(
                        'Mot de passe oublié ?',
                        style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: _ctaColor),
                      ),
                    ),
                    TextButton(
                      onPressed: _loading ? null : () => context.push('/email-register?client=${widget.isClient}'),
                      child: Text(
                        'Créer un compte',
                        style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: _ctaColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _ctaColor,
                      foregroundColor: isDark ? Colors.white : AppTheme.primaryBlack,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _loading
                        ? SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                isDark ? Colors.white : Colors.black54,
                              ),
                            ),
                          )
                        : Text(
                            'Se connecter',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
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
}
