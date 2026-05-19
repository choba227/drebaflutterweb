import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/profile_completion_helper.dart';

/// Inscription par email + mot de passe (Firebase Auth). Crée automatiquement le compte client.
class EmailRegisterPage extends StatefulWidget {
  const EmailRegisterPage({
    super.key,
    this.isClient = true,
  });

  final bool isClient;

  @override
  State<EmailRegisterPage> createState() => _EmailRegisterPageState();
}

class _EmailRegisterPageState extends State<EmailRegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  static const _ctaColor = Color(0xFFEDAE10);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await _authService.registerWithEmailPassword(
        _emailController.text.trim(),
        _passwordController.text,
        '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}',
      );
      if (widget.isClient) {
        final client = await _authService.createClientFromEmailUser(
          email: _emailController.text.trim(),
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
        );
        if (!mounted) return;
        await SessionService.setClientSession(
          phoneE164: '+227${client.phone}',
          name: client.fullName,
          clientId: client.clientId,
        );
        notifySessionChanged();
        if (mounted) {
          await AppAnalyticsService.logSignUp(method: 'email');
          await AppAnalyticsService.setUserRole('client');
        }
        if (mounted) {
          if (!ProfileCompletionHelper.isClientProfileComplete(client)) {
            context.pushReplacement('/client-profile-edit?required=1');
          } else {
            context.pushReplacement('/hello/client');
          }
        }
      } else {
        final driver = await _authService.createDriverFromEmailUser(
          email: _emailController.text.trim(),
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
        );
        if (!mounted) return;
        await SessionService.setDriverSession(
          driverId: driver.driverId,
          phoneE164: '+227${driver.phone}',
          name: driver.fullName,
          serviceType: driver.serviceType,
        );
        notifySessionChanged();
        if (mounted) {
          await AppAnalyticsService.logSignUp(method: 'email');
          await AppAnalyticsService.setUserRole('driver');
        }
        if (mounted) {
          if (!ProfileCompletionHelper.isDriverProfileComplete(driver)) {
            context.pushReplacement('/driver-profile-edit?required=1');
          } else if (driver.status == 'approved') {
            context.pushReplacement('/hello/driver');
          } else {
            context.pushReplacement('/driver-dashboard');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        if (msg.contains('email-already-in-use')) msg = 'Cet email est déjà utilisé. Connectez-vous.';
        _showError(msg);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.errorRed),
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
          'Créer un compte',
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
                const SizedBox(height: 16),
                Text(
                  'Inscrivez-vous avec votre email',
                  style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _firstNameController,
                  decoration: InputDecoration(
                    labelText: 'Prénom',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.person_outline, color: secondaryColor, size: 22),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _lastNameController,
                  decoration: InputDecoration(
                    labelText: 'Nom',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.person_outline, color: secondaryColor, size: 22),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Email',
                    hintText: 'exemple@email.com',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.email_outlined, color: secondaryColor, size: 22),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Requis';
                    if (!v.contains('@')) return 'Email invalide';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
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
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Requis';
                    if (v.length < 6) return 'Min. 6 caractères';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmController,
                  obscureText: _obscureConfirm,
                  decoration: InputDecoration(
                    labelText: 'Confirmer le mot de passe',
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon: Icon(Icons.lock_outline, color: secondaryColor, size: 22),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirm ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: secondaryColor,
                      ),
                      onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _ctaColor, width: 2),
                    ),
                  ),
                  style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                  validator: (v) {
                    if (v != _passwordController.text) return 'Les mots de passe ne correspondent pas';
                    return null;
                  },
                ),
                const SizedBox(height: 28),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _ctaColor,
                      foregroundColor: isDark ? Colors.white : AppTheme.primaryBlack,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                            'Créer mon compte',
                            style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: GestureDetector(
                    onTap: () => context.pop(),
                    child: RichText(
                      text: TextSpan(
                        style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
                        children: [
                          const TextSpan(text: 'Déjà un compte ? '),
                          TextSpan(
                            text: 'Se connecter',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: _ctaColor),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
