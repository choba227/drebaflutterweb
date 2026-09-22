import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/referral_pending_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../domain/client_register_draft.dart';
import '../widgets/niger_phone_field.dart';

class ClientRegisterPage extends StatefulWidget {
  const ClientRegisterPage({super.key, this.initialPhone});

  /// Numéro prérempli depuis l'écran de connexion (8 chiffres).
  final String? initialPhone;

  @override
  State<ClientRegisterPage> createState() => _ClientRegisterPageState();
}

class _ClientRegisterPageState extends State<ClientRegisterPage> {
  static const Color _ctaColor = Color(0xFFEDAE10);

  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _referralCodeController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _isLoading = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  bool _showEmailField = false;
  bool _showReferralField = false;
  bool _acceptTerms = false;

  @override
  void initState() {
    super.initState();
    final phone = widget.initialPhone?.replaceAll(RegExp(r'\D'), '');
    if (phone != null && phone.length == 8) {
      _phoneController.text = _formatLocalPhone(phone);
    }
    _loadPendingReferralCode();
  }

  Future<void> _loadPendingReferralCode() async {
    final pending = await ReferralPendingService.peekPendingCode();
    if (!mounted || pending == null) return;
    setState(() {
      _referralCodeController.text = pending;
      _showReferralField = true;
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _referralCodeController.dispose();
    super.dispose();
  }

  String _phoneDigits() =>
      _phoneController.text.replaceAll(RegExp(r'\D'), '');

  String _formatLocalPhone(String raw) {
    final d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length != 8) return d;
    return '${d.substring(0, 2)} ${d.substring(2, 4)} '
        '${d.substring(4, 6)} ${d.substring(6, 8)}';
  }

  String? _validatePhone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return 'Entrez votre numéro';
    if (digits.length < 8) return '8 chiffres requis';
    return null;
  }

  ClientRegisterDraft _buildDraft() {
    return ClientRegisterDraft(
      phone: _phoneDigits(),
      pin: _pinController.text.trim(),
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      email: _showEmailField && _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim().toLowerCase()
          : null,
      referralCode: _referralCodeController.text.trim().isNotEmpty
          ? _referralCodeController.text.trim().toUpperCase()
          : null,
    );
  }

  Future<void> _handleRegister() async {
    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Veuillez accepter les conditions d\'utilisation et la politique de confidentialité.',
          ),
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final draft = _buildDraft();
      final result = await _authService.sendPhoneOtp(draft.phone);
      if (!mounted) return;

      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        if (!mounted) return;
        context.push(
          '/client-register-otp',
          extra: ClientRegisterOtpArgs(
            draft: draft,
            autoVerified: true,
          ),
        );
        return;
      }

      final verificationId = result.verificationId;
      if (verificationId == null || verificationId.isEmpty) {
        throw Exception(
          'Impossible d\'envoyer le SMS. Vérifiez votre numéro et réessayez.',
        );
      }

      context.push(
        '/client-register-otp',
        extra: ClientRegisterOtpArgs(
          draft: draft,
          verificationId: verificationId,
          resendToken: result.resendToken,
        ),
      );
    } catch (e) {
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(
            e,
            'Erreur lors de l\'envoi du code SMS',
          ),
          onRetry: () => _handleRegister(),
          showContactSupport: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
    String? counterText,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondary =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkCard : Colors.white;

    OutlineInputBorder border(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      fillColor: fillColor,
      filled: true,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      counterText: counterText,
      labelStyle: GoogleFonts.poppins(fontSize: 14, color: secondary),
      hintStyle: GoogleFonts.poppins(
        fontSize: 15,
        color: isDark ? AppTheme.darkTextTertiary : AppTheme.grey400,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border(borderColor),
      enabledBorder: border(borderColor),
      focusedBorder: border(_ctaColor, width: 2),
      errorBorder: border(AppTheme.errorRed),
      focusedErrorBorder: border(AppTheme.errorRed, width: 2),
    );
  }

  Widget _optionalToggle({
    required String label,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: _isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondary = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final compact = ResponsiveHelper.isVerySmallScreen(context);
    final hp = ResponsiveHelper.horizontalPadding(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(8, 4, hp, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: Icon(Icons.arrow_back_rounded, color: onSurface),
                      tooltip: 'Retour',
                      onPressed: _isLoading
                          ? null
                          : () => AppNavigationHelper.backFromAuthScreen(
                                context,
                              ),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      hp,
                      8,
                      hp,
                      28 + bottomInset,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '1 / 2',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.4,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Créer un compte',
                            style: GoogleFonts.poppins(
                              fontSize: compact ? 26 : 30,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.6,
                              height: 1.15,
                              color: onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Vos informations pour réserver vos courses.',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              height: 1.45,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(height: 28),
                          if (compact) ...[
                            TextFormField(
                              controller: _firstNameController,
                              enabled: !_isLoading,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(label: 'Prénom'),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Prénom requis';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _lastNameController,
                              enabled: !_isLoading,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(label: 'Nom'),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Nom requis';
                                }
                                return null;
                              },
                            ),
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _firstNameController,
                                    enabled: !_isLoading,
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    decoration:
                                        _fieldDecoration(label: 'Prénom'),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) {
                                        return 'Prénom requis';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lastNameController,
                                    enabled: !_isLoading,
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    decoration: _fieldDecoration(label: 'Nom'),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) {
                                        return 'Nom requis';
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                          const SizedBox(height: 12),
                          NigerPhoneField(
                            controller: _phoneController,
                            enabled: !_isLoading,
                            validator: _validatePhone,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Un code SMS confirmera ce numéro.',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              height: 1.4,
                              color: secondary,
                            ),
                          ),
                          if (_showEmailField) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _emailController,
                              enabled: !_isLoading,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                label: 'Email (optionnel)',
                                hint: 'exemple@email.com',
                              ),
                              validator: (v) {
                                final value = v?.trim() ?? '';
                                if (value.isEmpty) return null;
                                if (!value.contains('@') ||
                                    !value.contains('.')) {
                                  return 'Email invalide';
                                }
                                return null;
                              },
                            ),
                          ] else
                            _optionalToggle(
                              label: 'Ajouter un email',
                              onTap: () =>
                                  setState(() => _showEmailField = true),
                            ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _pinController,
                            enabled: !_isLoading,
                            obscureText: _obscurePin,
                            keyboardType: TextInputType.visiblePassword,
                            textInputAction: TextInputAction.next,
                            inputFormatters: LocalPasswordHelper.inputFormatters(),
                            decoration: _fieldDecoration(
                              label: 'Mot de passe',
                              hint: LocalPasswordHelper.hintText(),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePin
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: secondary,
                                  size: 22,
                                ),
                                onPressed: () =>
                                    setState(() => _obscurePin = !_obscurePin),
                              ),
                            ),
                            validator: (v) => LocalPasswordHelper.validate(v),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirmPinController,
                            enabled: !_isLoading,
                            obscureText: _obscureConfirmPin,
                            keyboardType: TextInputType.visiblePassword,
                            textInputAction: TextInputAction.done,
                            inputFormatters: LocalPasswordHelper.inputFormatters(),
                            onFieldSubmitted: (_) {
                              if (!_isLoading) _handleRegister();
                            },
                            decoration: _fieldDecoration(
                              label: 'Confirmer le mot de passe',
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureConfirmPin
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: secondary,
                                  size: 22,
                                ),
                                onPressed: () => setState(
                                  () =>
                                      _obscureConfirmPin = !_obscureConfirmPin,
                                ),
                              ),
                            ),
                            validator: (v) =>
                                LocalPasswordHelper.validateConfirmation(
                              v,
                              _pinController.text,
                            ),
                          ),
                          if (_showReferralField) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _referralCodeController,
                              enabled: !_isLoading,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 20,
                              decoration: _fieldDecoration(
                                label: 'Code parrain (optionnel)',
                                hint: 'DRE123456',
                                counterText: '',
                              ),
                            ),
                          ] else
                            _optionalToggle(
                              label: 'Ajouter un code parrain',
                              onTap: () =>
                                  setState(() => _showReferralField = true),
                            ),
                          const SizedBox(height: 16),
                          _buildTermsRow(onSurface, secondary),
                          const SizedBox(height: 24),
                          SizedBox(
                            height: compact ? 48 : 52,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handleRegister,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _ctaColor,
                                foregroundColor: AppTheme.primaryBlack,
                                disabledBackgroundColor:
                                    _ctaColor.withValues(alpha: 0.55),
                                disabledForegroundColor: AppTheme.primaryBlack
                                    .withValues(alpha: 0.5),
                                elevation: 0,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppTheme.primaryBlack,
                                      ),
                                    )
                                  : Text(
                                      'Continuer',
                                      style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Center(
                            child: GestureDetector(
                              onTap: _isLoading
                                  ? null
                                  : () {
                                      if (context.canPop()) {
                                        context.pop();
                                      } else {
                                        context.go('/client-login');
                                      }
                                    },
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: RichText(
                                  textAlign: TextAlign.center,
                                  text: TextSpan(
                                    style: GoogleFonts.poppins(
                                      fontSize: compact ? 14 : 15,
                                      fontWeight: FontWeight.w500,
                                      color: secondary,
                                    ),
                                    children: [
                                      const TextSpan(
                                        text: 'Déjà un compte ? ',
                                      ),
                                      TextSpan(
                                        text: 'Se connecter',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                          color: _ctaColor,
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
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTermsRow(Color onSurface, Color secondary) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: _acceptTerms,
            onChanged: _isLoading
                ? null
                : (v) => setState(() => _acceptTerms = v ?? false),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            side: BorderSide(color: secondary, width: 1.4),
            activeColor: onSurface,
            checkColor: Theme.of(context).colorScheme.surface,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'J’accepte les ',
                style: GoogleFonts.poppins(fontSize: 13, color: secondary),
              ),
              GestureDetector(
                onTap: () => context.push('/terms'),
                child: Text(
                  'CGU',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              Text(
                ' et la ',
                style: GoogleFonts.poppins(fontSize: 13, color: secondary),
              ),
              GestureDetector(
                onTap: () => context.push('/privacy-policy'),
                child: Text(
                  'politique de confidentialité',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              Text(
                '.',
                style: GoogleFonts.poppins(fontSize: 13, color: secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
