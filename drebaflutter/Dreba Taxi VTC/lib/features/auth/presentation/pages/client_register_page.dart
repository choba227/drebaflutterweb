import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/constants/app_animations.dart';
import '../../../../core/services/client_register_pending_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/referral_pending_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';
import '../../domain/client_register_draft.dart';
import '../widgets/auth_step_indicator.dart';
import '../widgets/niger_phone_field.dart';

/// Étape 1 — infos client. L'OTP (étape 2) reste [ClientOtpVerificationPage].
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
  final _authService = FirebaseAuthService();

  bool _isLoading = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  bool _showEmailField = false;
  String? _referralCode;

  @override
  void initState() {
    super.initState();
    _prefillPhone(widget.initialPhone);
    _loadPendingReferralCode();
  }

  void _prefillPhone(String? raw) {
    final digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return;
    final phone8 = digits.substring(digits.length - 8);
    _phoneController.value = NigerPhoneLocalFormatter().formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(text: phone8),
    );
  }

  Future<void> _loadPendingReferralCode() async {
    final pending = await ReferralPendingService.peekPendingCode();
    if (!mounted || pending == null) return;
    setState(() => _referralCode = pending);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Duration _motion(Duration d) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return reduce ? Duration.zero : d;
  }

  String? _validatePhoneDigits(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return 'Entrez votre numéro';
    if (digits.length < 8) return '8 chiffres requis';
    return null;
  }

  ClientRegisterDraft _buildDraft() {
    return ClientRegisterDraft(
      phone: _phoneController.text.trim(),
      pin: _pinController.text.trim(),
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      email: _showEmailField && _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim().toLowerCase()
          : null,
      referralCode: (_referralCode ?? '').trim().isNotEmpty
          ? _referralCode!.trim().toUpperCase()
          : null,
    );
  }

  Future<void> _handleContinue() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    HapticFeedbackHelper.medium();

    try {
      final draft = _buildDraft();
      final result = await _authService.sendPhoneOtp(draft.phone);
      if (!mounted) return;

      await ClientRegisterPendingService.markPending(draft.phone);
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
        await ClientRegisterPendingService.clearPending();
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
      await ClientRegisterPendingService.clearPending();
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(
            e,
            'Erreur lors de l\'envoi du code SMS',
          ),
          onRetry: () => _handleContinue(),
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
    required Color borderColor,
    Color? fillColor,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      fillColor: fillColor,
      filled: fillColor != null,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _ctaColor, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final fillColor = isDark ? AppTheme.darkCard : null;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final fieldStyle = GoogleFonts.poppins(
      fontSize: 16,
      color: theme.colorScheme.onSurface,
    );

    return Scaffold(
      key: const ValueKey('client_register_page'),
      resizeToAvoidBottomInset: true,
      backgroundColor:
          isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    ResponsiveHelper.verticalPadding(context),
                    horizontalPadding,
                    horizontalPadding + bottomInset + 24,
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              color: theme.colorScheme.onSurface,
                            ),
                            onPressed: _isLoading
                                ? null
                                : () => AppNavigationHelper.backFromAuthScreen(
                                      context,
                                    ),
                            tooltip: 'Retour',
                          ),
                        ),
                        const AuthStepIndicator(currentStep: 0),
                        const SizedBox(height: 20),
                        Text(
                          'Vos infos',
                          style: GoogleFonts.poppins(
                            fontSize:
                                ResponsiveHelper.titleFontSize(context) *
                                    (ResponsiveHelper.isVerySmallScreen(context)
                                        ? 1.15
                                        : 1.35),
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                            letterSpacing: -0.5,
                            height: 1.15,
                          ),
                        ),
                        SizedBox(height: horizontalPadding * 1.4),
                        TextFormField(
                          controller: _firstNameController,
                          enabled: !_isLoading,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          style: fieldStyle,
                          decoration: _fieldDecoration(
                            label: 'Prénom',
                            borderColor: borderColor,
                            fillColor: fillColor,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Prénom requis';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _lastNameController,
                          enabled: !_isLoading,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          style: fieldStyle,
                          decoration: _fieldDecoration(
                            label: 'Nom',
                            borderColor: borderColor,
                            fillColor: fillColor,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Nom requis';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        NigerPhoneField(
                          controller: _phoneController,
                          enabled: !_isLoading,
                          validator: _validatePhoneDigits,
                        ),
                        AnimatedSize(
                          duration: _motion(AppAnimations.modalForward),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _showEmailField
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: TextFormField(
                                    controller: _emailController,
                                    enabled: !_isLoading,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    style: fieldStyle,
                                    decoration: _fieldDecoration(
                                      label: 'Email',
                                      borderColor: borderColor,
                                      fillColor: fillColor,
                                      prefixIcon: Icon(
                                        Icons.email_outlined,
                                        color: secondaryColor,
                                        size: 22,
                                      ),
                                      suffixIcon: IconButton(
                                        tooltip: 'Retirer',
                                        onPressed: _isLoading
                                            ? null
                                            : () => setState(() {
                                                  _showEmailField = false;
                                                  _emailController.clear();
                                                }),
                                        icon: Icon(
                                          Icons.close,
                                          color: secondaryColor,
                                          size: 20,
                                        ),
                                      ),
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
                                )
                              : Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: _isLoading
                                        ? null
                                        : () => setState(
                                              () => _showEmailField = true,
                                            ),
                                    icon: const Icon(
                                      Icons.add,
                                      size: 18,
                                      color: _ctaColor,
                                    ),
                                    label: Text(
                                      'Ajouter un email',
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _ctaColor,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _pinController,
                          enabled: !_isLoading,
                          obscureText: _obscurePin,
                          keyboardType: TextInputType.visiblePassword,
                          textInputAction: TextInputAction.next,
                          style: fieldStyle,
                          inputFormatters: LocalPasswordHelper.inputFormatters(),
                          decoration: _fieldDecoration(
                            label: 'Mot de passe',
                            borderColor: borderColor,
                            fillColor: fillColor,
                            prefixIcon: Icon(
                              Icons.lock_outline,
                              color: secondaryColor,
                              size: 22,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePin
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: secondaryColor,
                                size: 22,
                              ),
                              onPressed: () =>
                                  setState(() => _obscurePin = !_obscurePin),
                            ),
                          ),
                          validator: (v) => LocalPasswordHelper.validate(v),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _confirmPinController,
                          enabled: !_isLoading,
                          obscureText: _obscureConfirmPin,
                          keyboardType: TextInputType.visiblePassword,
                          textInputAction: TextInputAction.done,
                          style: fieldStyle,
                          onFieldSubmitted: (_) {
                            if (!_isLoading) _handleContinue();
                          },
                          inputFormatters: LocalPasswordHelper.inputFormatters(),
                          decoration: _fieldDecoration(
                            label: 'Confirmer',
                            borderColor: borderColor,
                            fillColor: fillColor,
                            prefixIcon: Icon(
                              Icons.lock_outline,
                              color: secondaryColor,
                              size: 22,
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirmPin
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: secondaryColor,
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
                        const SizedBox(height: 16),
                        const RecaptchaWebHint(),
                        SizedBox(
                          height: ResponsiveHelper.isVerySmallScreen(context)
                              ? 48
                              : 52,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleContinue,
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
                        SizedBox(height: horizontalPadding * 1.4),
                        Center(
                          child: GestureDetector(
                            onTap: _isLoading
                                ? null
                                : () => AppNavigationHelper.backFromAuthScreen(
                                      context,
                                    ),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 8),
                              child: RichText(
                                textAlign: TextAlign.center,
                                text: TextSpan(
                                  style: GoogleFonts.poppins(
                                    fontSize: ResponsiveHelper
                                            .isVerySmallScreen(context)
                                        ? 14
                                        : 15,
                                    fontWeight: FontWeight.w500,
                                    color: secondaryColor,
                                  ),
                                  children: [
                                    const TextSpan(text: 'Déjà un compte ? '),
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
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'En continuant, vous acceptez nos ',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: secondaryColor,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/terms'),
                              child: Text(
                                'CGU',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _ctaColor,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              ' et notre ',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: secondaryColor,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/privacy-policy'),
                              child: Text(
                                'politique de confidentialité',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _ctaColor,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              '.',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: secondaryColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
