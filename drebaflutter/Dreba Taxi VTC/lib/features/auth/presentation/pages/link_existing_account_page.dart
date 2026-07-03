import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/auth_navigation_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../widgets/niger_phone_field.dart';

/// Lie un compte Firebase (Google, Apple, email) à un profil téléphone existant.
class LinkExistingAccountPage extends StatefulWidget {
  const LinkExistingAccountPage({
    super.key,
    required this.isClient,
  });

  final bool isClient;

  @override
  State<LinkExistingAccountPage> createState() => _LinkExistingAccountPageState();
}

class _LinkExistingAccountPageState extends State<LinkExistingAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _loading = false;
  bool _obscurePassword = true;
  static const _ctaColor = Color(0xFFEDAE10);

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final phone = _phoneController.text.trim();
      final password = _passwordController.text;
      if (widget.isClient) {
        final client =
            await _authService.linkFirebaseUserToClient(phone, password);
        if (!mounted) return;
        await SessionService.setClientSession(
          phoneE164: '+227${client.phone}',
          name: client.fullName,
          clientId: client.clientId,
        );
        notifySessionChanged();
        AuthNavigationHelper.navigateAfterClientLogin(context, client);
      } else {
        final driver =
            await _authService.linkFirebaseUserToDriver(phone, password);
        if (!mounted) return;
        await SessionService.setDriverSession(
          driverId: driver.driverId,
          phoneE164: '+227${driver.phone}',
          name: driver.fullName,
          serviceType: driver.serviceType,
        );
        notifySessionChanged();
        AuthNavigationHelper.navigateAfterDriverLogin(context, driver);
      }
    } catch (e) {
      if (!mounted) return;
      var msg = e.toString().replaceFirst('Exception: ', '');
      msg = AuthErrorHelper.userFriendlyAuthError(msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppTheme.errorRed),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel() async {
    await _authService.signOut();
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final fillColor = isDark ? AppTheme.darkCard : null;
    final role = widget.isClient ? 'client' : 'chauffeur';

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _loading ? null : _cancel,
        ),
        title: Text(
          'Lier mon compte',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 18),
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
                Icon(Icons.link_rounded, size: 56, color: _ctaColor),
                const SizedBox(height: 16),
                Text(
                  'Lier à mon numéro existant',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Entrez le numéro et le mot de passe de votre compte $role '
                  'Dreba. Votre connexion Google / email sera associée à ce profil.',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    height: 1.45,
                    color: secondaryColor,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                NigerPhoneField(
                  controller: _phoneController,
                  enabled: !_loading,
                  validator: (v) {
                    final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                    if (d.length < 8) return '8 chiffres requis';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  enabled: !_loading,
                  decoration: InputDecoration(
                    labelText: LocalPasswordHelper.fieldLabel,
                    hintText: LocalPasswordHelper.hintText(),
                    fillColor: fillColor,
                    filled: fillColor != null,
                    prefixIcon:
                        Icon(Icons.lock_outline, color: secondaryColor),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: secondaryColor,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                  validator: (v) => LocalPasswordHelper.validate(v),
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: _loading ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _ctaColor,
                      foregroundColor: AppTheme.primaryBlack,
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            'Lier mon compte',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _loading ? null : _cancel,
                  child: Text(
                    'Annuler et revenir',
                    style: GoogleFonts.poppins(color: secondaryColor),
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
