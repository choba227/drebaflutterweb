import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../widgets/otp_code_dialog.dart';

/// Page d'aide à la réinitialisation du mot de passe local.
/// Permet de contacter Dréba ou de réinitialiser via SMS.
class ForgotPinPage extends StatefulWidget {
  final String accountType;
  final String? initialPhone;

  const ForgotPinPage({super.key, this.accountType = 'client', this.initialPhone});

  @override
  State<ForgotPinPage> createState() => _ForgotPinPageState();
}

class _ForgotPinPageState extends State<ForgotPinPage> {
  late final TextEditingController _phoneController;
  final _authService = FirebaseAuthService();
  bool _loadingSms = false;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.initialPhone ?? '');
  }
  static const String _drebaPhone = '+22787776776';
  static const String _drebaWhatsApp = '22787776776';

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _callDreba() async {
    final uri = Uri.parse('tel:$_drebaPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _resetViaSms() async {
    final phoneInput = _phoneController.text.trim();
    final digits = phoneInput.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrez votre numéro (8 chiffres) pour recevoir le code.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    setState(() => _loadingSms = true);
    try {
      final result = await _authService.sendPhoneOtp(phoneInput);
      if (!mounted) return;
      String? verificationId;
      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        verificationId = null;
      } else {
        verificationId = result.verificationId;
      }
      if (verificationId == null && result.autoCredential == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Échec envoi du code. Réessayez ou contactez Dréba.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        return;
      }
      if (verificationId != null) {
        final codeSubmitted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => OtpCodeDialog(
            phoneNumber: _authService.phoneToE164(phoneInput),
            onSubmit: (code) async {
              await _showNewPinDialogWithUpdate(
                phoneForBiometric: phoneInput,
                isClientAccount: widget.accountType == 'client',
                onConfirm: (newPin) => _authService.resetPinViaSms(
                  verificationId: verificationId!,
                  smsCode: code,
                  newPin: newPin,
                  isClient: widget.accountType == 'client',
                ),
              );
            },
          ),
        );
        if (codeSubmitted == true && mounted) {
          context.go(widget.accountType == 'driver' ? '/driver-login' : '/client-login');
        }
      } else {
        await _showNewPinDialogForAutoVerify(phoneInput);
      }
    } catch (e) {
      if (mounted) {
        var msg = e.toString().replaceFirst('Exception: ', '');
        msg = AuthErrorHelper.userFriendlyAuthError(msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingSms = false);
    }
  }

  Future<void> _showNewPinDialogForAutoVerify(String phoneInput) async {
    final ok = await _showNewPinDialogWithUpdate(
      phoneForBiometric: phoneInput,
      isClientAccount: widget.accountType == 'client',
      onConfirm: (newPin) => _authService.updatePinForSignedInPhoneUser(
        newPin: newPin,
        isClient: widget.accountType == 'client',
      ),
    );
    if (ok == true && mounted) {
      context.go(widget.accountType == 'driver' ? '/driver-login' : '/client-login');
    }
  }

  Future<bool?> _showNewPinDialogWithUpdate({
    required Future<void> Function(String newPin) onConfirm,
    String? phoneForBiometric,
    bool? isClientAccount,
  }) async {
    final newPinController = TextEditingController();
    final confirmPinController = TextEditingController();
    return showDialog<bool?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
        return AlertDialog(
        title: Text(
          'Nouveau mot de passe',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              LocalPasswordHelper.hintText(),
              style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: newPinController,
              obscureText: true,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: 'Nouveau mot de passe',
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              inputFormatters: LocalPasswordHelper.inputFormatters(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmPinController,
              obscureText: true,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: 'Confirmer',
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              inputFormatters: LocalPasswordHelper.inputFormatters(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () async {
              final newPin = newPinController.text.trim();
              final confirm = confirmPinController.text.trim();
              final validation = LocalPasswordHelper.validate(newPin);
              if (validation != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(validation)),
                );
                return;
              }
              if (newPin != confirm) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Les mots de passe ne correspondent pas.'),
                  ),
                );
                return;
              }
              try {
                await onConfirm(newPin);
                if (phoneForBiometric != null &&
                    phoneForBiometric.trim().isNotEmpty &&
                    isClientAccount != null) {
                  final bio = BiometricAuthService();
                  final phone8 =
                      _authService.normalizePhone(phoneForBiometric);
                  if (isClientAccount) {
                    await bio.refreshClientPasswordIfStored(
                      phone: phone8,
                      password: newPin,
                    );
                  } else {
                    await bio.refreshDriverPasswordIfStored(
                      phone: phone8,
                      password: newPin,
                    );
                  }
                }
                if (!context.mounted) return;
                Navigator.pop(ctx, true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Mot de passe réinitialisé. Connectez-vous avec le nouveau mot de passe.',
                    ),
                    backgroundColor: AppTheme.primaryGreen,
                  ),
                );
              } catch (e) {
                if (context.mounted) {
                  var msg = e.toString().replaceFirst('Exception: ', '');
                  msg = AuthErrorHelper.userFriendlyAuthError(msg);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(msg),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                }
              }
            },
            child: const Text('Valider'),
          ),
        ],
      );
    }
    );
  }

  Future<void> _openWhatsApp() async {
    final phone = _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');
    final phone8 = phone.length >= 8 ? phone.substring(phone.length - 8) : phone;
    final msg = phone8.isNotEmpty
        ? Uri.encodeComponent(
            'Bonjour, j\'ai oublié mon mot de passe Dréba. Mon numéro: $phone8')
        : Uri.encodeComponent(
            'Bonjour, j\'ai oublié le mot de passe de mon compte Dréba.');
    final uri = Uri.parse('https://wa.me/$_drebaWhatsApp?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final appBarBg = theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey700;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey50;

    final isDriver = widget.accountType == 'driver';
    final backRoute = isDriver ? '/driver-login' : '/client-login';

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: onSurface),
          onPressed: () => context.go(backRoute),
        ),
        title: Text(
          'Mot de passe oublié',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 360 ? 16 : 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Icon(
                Icons.lock_reset,
                size: 64,
                color: AppTheme.primaryOrange,
              ),
              const SizedBox(height: 24),
              Text(
                'Réinitialiser votre mot de passe',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Pour des raisons de sécurité, notre équipe doit vérifier votre identité avant de réinitialiser votre mot de passe.',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  color: secondaryColor,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Contactez Dréba pour obtenir de l\'aide :',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tertiaryColor,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Text(
                'Votre numéro (optionnel)',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phoneController,
                decoration: InputDecoration(
                  hintText: '87776776',
                  fillColor: isDark ? AppTheme.darkCard : null,
                  filled: isDark,
                  prefixIcon: Icon(Icons.phone_outlined,
                      color: secondaryColor, size: 22),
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
                    borderSide: const BorderSide(
                      color: AppTheme.primaryOrange,
                      width: 2,
                    ),
                  ),
                ),
                style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              const SizedBox(height: 8),
              Text(
                'Indiquez votre numéro pour faciliter le traitement de votre demande.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: _loadingSms ? null : _resetViaSms,
                  icon: _loadingSms
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sms_outlined, size: 22),
                  label: Text(_loadingSms ? 'Envoi...' : 'Réinitialiser par SMS'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryOrange,
                    side: const BorderSide(color: AppTheme.primaryOrange),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Optionnel : recevez un code par SMS pour définir un nouveau mot de passe.',
                style: GoogleFonts.poppins(fontSize: 12, color: secondaryColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _callDreba,
                  icon: const Icon(Icons.phone, size: 22),
                  label: const Text('Appeler Dréba pour réinitialiser'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark ? theme.colorScheme.primary : AppTheme.primaryBlack,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: _openWhatsApp,
                  icon: const Icon(Icons.chat, size: 22),
                  label: const Text('Envoyer un message WhatsApp'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: onSurface,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 20, color: secondaryColor),
                        const SizedBox(width: 8),
                        Text(
                          'Ce que fait Dréba pour vous',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildStep('1', 'Vérifie votre identité via votre numéro'),
                    _buildStep('2', 'Vous guide pour définir un nouveau mot de passe'),
                    _buildStep('3', 'Active le nouveau code sur votre compte'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(String num, String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey700;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppTheme.primaryOrange.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              num,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryOrange,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: tertiaryColor,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
