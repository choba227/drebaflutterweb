import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/referral_pending_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';
import '../../domain/client_register_draft.dart';

class ClientRegisterPage extends StatefulWidget {
  const ClientRegisterPage({super.key, this.initialPhone});

  /// Numéro prérempli depuis l'écran de connexion (8 chiffres).
  final String? initialPhone;

  @override
  State<ClientRegisterPage> createState() => _ClientRegisterPageState();
}

class _ClientRegisterPageState extends State<ClientRegisterPage> {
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
  bool _acceptTerms = false;

  @override
  void initState() {
    super.initState();
    final phone = widget.initialPhone?.replaceAll(RegExp(r'\D'), '');
    if (phone != null && phone.length == 8) {
      _phoneController.text = phone;
    }
    _loadPendingReferralCode();
  }

  Future<void> _loadPendingReferralCode() async {
    final pending = await ReferralPendingService.peekPendingCode();
    if (!mounted || pending == null) return;
    setState(() => _referralCodeController.text = pending);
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

  ClientRegisterDraft _buildDraft() {
    return ClientRegisterDraft(
      phone: _phoneController.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkCard : null;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withValues(
                              alpha: isDark ? 0.18 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppTheme.primaryOrange.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            'Étape 1 sur 2 — Vos informations',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      Text(
                        'Créer un compte',
                        style: GoogleFonts.poppins(
                          fontSize: ResponsiveHelper.titleFontSize(context),
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 0.5),
                      Text(
                        'Inscrivez-vous pour réserver vos courses',
                        style: GoogleFonts.poppins(
                          fontSize: ResponsiveHelper.bodyFontSize(context),
                          fontWeight: FontWeight.w400,
                          color: secondaryColor,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      TextFormField(
                        controller: _firstNameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Prénom',
                          hintText: 'Jean',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.person_outline, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Prénom requis';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _lastNameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Nom',
                          hintText: 'Dupont',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.person_outline, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Nom requis';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _phoneController,
                        decoration: InputDecoration(
                          labelText: 'Numéro de téléphone',
                          hintText: '87776776',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.phone_outlined, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Numéro requis';
                          final d = v.replaceAll(RegExp(r'\D'), '');
                          if (d.length < 8) return 'Numéro invalide (8 chiffres)';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 0.4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange.withValues(
                            alpha: isDark ? 0.12 : 0.08,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.primaryOrange.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.sms_outlined,
                              size: 18,
                              color: AppTheme.primaryOrange,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Un code ${OtpSmsConfig.senderDisplayName} '
                                'sera envoyé par SMS pour vérifier votre numéro.',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: secondaryColor,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_showEmailField) ...[
                        SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                        TextFormField(
                          controller: _emailController,
                          decoration: InputDecoration(
                            labelText: 'Adresse email (optionnel)',
                            hintText: 'exemple@email.com',
                            fillColor: fillColor,
                            filled: fillColor != null,
                            prefixIcon: Icon(Icons.email_outlined, color: secondaryColor),
                            border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) {
                            final value = v?.trim() ?? '';
                            if (value.isEmpty) return null;
                            if (!value.contains('@') || !value.contains('.')) {
                              return 'Email invalide';
                            }
                            return null;
                          },
                        ),
                      ] else ...[
                        SizedBox(height: ResponsiveHelper.verticalPadding(context) * 0.5),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => _showEmailField = true),
                            icon: Icon(Icons.add, size: 18, color: AppTheme.primaryOrange),
                            label: Text(
                              'Ajouter un email (optionnel)',
                              style: GoogleFonts.poppins(
                                fontSize: ResponsiveHelper.bodyFontSize(context),
                                fontWeight: FontWeight.w500,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _pinController,
                        decoration: InputDecoration(
                          labelText: 'Créer un mot de passe',
                          hintText: LocalPasswordHelper.hintText(),
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: secondaryColor,
                            ),
                            onPressed: () => setState(() => _obscurePin = !_obscurePin),
                          ),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.visiblePassword,
                        inputFormatters: LocalPasswordHelper.inputFormatters(),
                        validator: (v) => LocalPasswordHelper.validate(v),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _confirmPinController,
                        decoration: InputDecoration(
                          labelText: 'Confirmer votre mot de passe',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: secondaryColor,
                            ),
                            onPressed: () => setState(() => _obscureConfirmPin = !_obscureConfirmPin),
                          ),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        obscureText: _obscureConfirmPin,
                        keyboardType: TextInputType.visiblePassword,
                        inputFormatters: LocalPasswordHelper.inputFormatters(),
                        validator: (v) => LocalPasswordHelper.validateConfirmation(
                          v,
                          _pinController.text,
                        ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _referralCodeController,
                        decoration: InputDecoration(
                          labelText: 'Code parrain (optionnel)',
                          hintText: 'Ex: DRE123456',
                          border: OutlineInputBorder(
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 20,
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      CheckboxListTile(
                        value: _acceptTerms,
                        onChanged: (v) => setState(() => _acceptTerms = v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'J\'accepte les ',
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/terms'),
                              child: Text(
                                'CGU',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryOrange,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              ' et la ',
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/privacy-policy'),
                              child: Text(
                                'politique de confidentialité',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryOrange,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            Text(
                              '.',
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      const RecaptchaWebHint(),
                      ElevatedButton(
                        onPressed: _isLoading ? null : _handleRegister,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: theme.colorScheme.onPrimary,
                          padding: EdgeInsets.symmetric(
                            vertical: ResponsiveHelper.verticalPadding(context),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              ResponsiveHelper.borderRadius(context) * 0.75,
                            ),
                          ),
                        ),
                        child: _isLoading
                            ? SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.onPrimary),
                                ),
                              )
                            : Text(
                                'Continuer — vérifier mon numéro',
                                style: GoogleFonts.poppins(
                                  fontSize: ResponsiveHelper.bodyFontSize(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextButton(
                        onPressed: () => context.pop(),
                        child: Text(
                          'Déjà un compte ? Se connecter',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context),
                            fontWeight: FontWeight.w500,
                            color: onSurface,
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
    );
  }

  Widget _buildHeader(BuildContext context) {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final titleSize = ResponsiveHelper.titleFontSize(context);
        final iconSize = ResponsiveHelper.iconSize(context);

        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding * 1.2,
            horizontalPadding,
            verticalPadding * 0.8,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface, size: iconSize),
                onPressed: () => context.pop(),
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              const Spacer(),
              Text(
                'Inscription',
                style: GoogleFonts.poppins(
                  fontSize: titleSize * 1.1,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                  letterSpacing: -0.5,
                  height: 1.2,
                ),
              ),
              const Spacer(),
              SizedBox(width: iconSize + horizontalPadding * 0.6),
            ],
          ),
        );
      },
    );
  }
}
