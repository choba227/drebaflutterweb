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
import '../../../../core/widgets/recaptcha_web_hint.dart';

enum _ResetStep { phone, otp, newPassword }

/// Réinitialisation du mot de passe : SMS → OTP → nouveau mot de passe.
class ForgotPinPage extends StatefulWidget {
  final String accountType;
  final String? initialPhone;

  const ForgotPinPage({
    super.key,
    this.accountType = 'client',
    this.initialPhone,
  });

  @override
  State<ForgotPinPage> createState() => _ForgotPinPageState();
}

class _ForgotPinPageState extends State<ForgotPinPage> {
  late final TextEditingController _phoneController;
  final _otpController = TextEditingController();
  final _newPinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final _authService = FirebaseAuthService();

  _ResetStep _step = _ResetStep.phone;
  String? _verificationId;
  bool _autoVerified = false;
  bool _loading = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  static const String _drebaPhone = '+22787776776';
  static const String _drebaWhatsApp = '22787776776';

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.initialPhone ?? '');
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _newPinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  bool get _isClient => widget.accountType == 'client';

  String get _loginRoute => _isClient ? '/client-login' : '/driver-login';

  String get _phoneDigits =>
      _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');

  Future<void> _callDreba() async {
    final uri = Uri.parse('tel:$_drebaPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openWhatsApp() async {
    final phone8 = _phoneDigits.length >= 8
        ? _phoneDigits.substring(_phoneDigits.length - 8)
        : _phoneDigits;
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

  Future<void> _sendSmsCode() async {
    if (_phoneDigits.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrez votre numéro à 8 chiffres.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final result = await _authService.sendPhoneOtp(_phoneController.text);
      if (!mounted) return;

      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        setState(() {
          _autoVerified = true;
          _step = _ResetStep.newPassword;
        });
        return;
      }

      if (result.verificationId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Échec envoi du code. Réessayez.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
        return;
      }

      setState(() {
        _verificationId = result.verificationId;
        _step = _ResetStep.otp;
        _otpController.clear();
      });
    } catch (e) {
      if (mounted) {
        var msg = e.toString().replaceFirst('Exception: ', '');
        msg = AuthErrorHelper.userFriendlyAuthError(msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorRed),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goToNewPasswordStep() {
    final code = _otpController.text.trim();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrez le code reçu par SMS.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    setState(() => _step = _ResetStep.newPassword);
  }

  Future<void> _submitNewPassword() async {
    final newPin = _newPinController.text.trim();
    final confirm = _confirmPinController.text.trim();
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
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      if (_autoVerified) {
        await _authService.updatePinForSignedInPhoneUser(
          newPin: newPin,
          isClient: _isClient,
        );
      } else {
        await _authService.resetPinViaSms(
          verificationId: _verificationId!,
          smsCode: _otpController.text.trim(),
          newPin: newPin,
          isClient: _isClient,
        );
      }

      final phone8 = _authService.normalizePhone(_phoneController.text);
      final bio = BiometricAuthService();
      if (_isClient) {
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

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mot de passe mis à jour. Connectez-vous.'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
      context.go(_loginRoute);
    } catch (e) {
      if (mounted) {
        var msg = e.toString().replaceFirst('Exception: ', '');
        msg = AuthErrorHelper.userFriendlyAuthError(msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorRed),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondary =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final appBarBg =
        theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;
    final horizontalPad = MediaQuery.sizeOf(context).width < 360 ? 16.0 : 24.0;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: onSurface),
          onPressed: () {
            if (_step == _ResetStep.otp) {
              setState(() => _step = _ResetStep.phone);
            } else if (_step == _ResetStep.newPassword && !_autoVerified) {
              setState(() => _step = _ResetStep.otp);
            } else {
              context.go(_loginRoute);
            }
          },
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
          padding: EdgeInsets.all(horizontalPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Icon(Icons.lock_reset, size: 56, color: AppTheme.primaryOrange),
              const SizedBox(height: 20),
              Text(
                _stepTitle,
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _stepSubtitle,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: secondary,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              if (_step == _ResetStep.phone) ...[
                _buildPhoneField(theme, secondary, borderColor, isDark),
                const SizedBox(height: 16),
                const RecaptchaWebHint(),
                const SizedBox(height: 12),
                _primaryButton(
                  label: _loading ? 'Envoi...' : 'Continuer',
                  onPressed: _loading ? null : _sendSmsCode,
                  loading: _loading,
                ),
                const SizedBox(height: 32),
                _customerServiceSection(secondary, borderColor, onSurface),
              ],
              if (_step == _ResetStep.otp) ...[
                _buildOtpField(theme, secondary, borderColor, isDark),
                const SizedBox(height: 20),
                _primaryButton(
                  label: 'Vérifier le code',
                  onPressed: _goToNewPasswordStep,
                ),
              ],
              if (_step == _ResetStep.newPassword) ...[
                _buildPasswordFields(theme, secondary, borderColor, isDark),
                const SizedBox(height: 20),
                _primaryButton(
                  label: _loading ? 'Enregistrement...' : 'Enregistrer',
                  onPressed: _loading ? null : _submitNewPassword,
                  loading: _loading,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String get _stepTitle {
    switch (_step) {
      case _ResetStep.phone:
        return 'Réinitialiser par SMS';
      case _ResetStep.otp:
        return 'Code de vérification';
      case _ResetStep.newPassword:
        return 'Nouveau mot de passe';
    }
  }

  String get _stepSubtitle {
    switch (_step) {
      case _ResetStep.phone:
        return 'Entrez votre numéro. Vous recevrez un code par SMS.';
      case _ResetStep.otp:
        final masked = _phoneDigits.length >= 4
            ? '••${_phoneDigits.substring(_phoneDigits.length - 4)}'
            : '';
        return 'Saisissez le code envoyé au +227 $masked';
      case _ResetStep.newPassword:
        return 'Choisissez un nouveau mot de passe pour votre compte.';
    }
  }

  Widget _buildPhoneField(
    ThemeData theme,
    Color secondary,
    Color borderColor,
    bool isDark,
  ) {
    return TextField(
      controller: _phoneController,
      enabled: !_loading,
      decoration: InputDecoration(
        labelText: 'Numéro de téléphone',
        hintText: '87776776',
        fillColor: isDark ? AppTheme.darkCard : null,
        filled: isDark,
        prefixIcon: Icon(Icons.phone_outlined, color: secondary, size: 22),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primaryOrange, width: 2),
        ),
      ),
      style: GoogleFonts.poppins(color: theme.colorScheme.onSurface),
      keyboardType: TextInputType.phone,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    );
  }

  Widget _buildOtpField(
    ThemeData theme,
    Color secondary,
    Color borderColor,
    bool isDark,
  ) {
    return TextField(
      controller: _otpController,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      style: GoogleFonts.poppins(
        fontSize: 22,
        letterSpacing: 8,
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSurface,
      ),
      decoration: InputDecoration(
        labelText: 'Code SMS',
        hintText: '000000',
        fillColor: isDark ? AppTheme.darkCard : null,
        filled: isDark,
        prefixIcon: Icon(Icons.sms_outlined, color: secondary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primaryOrange, width: 2),
        ),
      ),
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      onSubmitted: (_) => _goToNewPasswordStep(),
    );
  }

  Widget _buildPasswordFields(
    ThemeData theme,
    Color secondary,
    Color borderColor,
    bool isDark,
  ) {
    return Column(
      children: [
        TextField(
          controller: _newPinController,
          obscureText: _obscureNew,
          keyboardType: TextInputType.visiblePassword,
          decoration: InputDecoration(
            labelText: 'Nouveau mot de passe',
            fillColor: isDark ? AppTheme.darkCard : null,
            filled: isDark,
            prefixIcon: Icon(Icons.lock_outline, color: secondary),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureNew
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: secondary,
              ),
              onPressed: () => setState(() => _obscureNew = !_obscureNew),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
          ),
          inputFormatters: LocalPasswordHelper.inputFormatters(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmPinController,
          obscureText: _obscureConfirm,
          keyboardType: TextInputType.visiblePassword,
          decoration: InputDecoration(
            labelText: 'Confirmer',
            fillColor: isDark ? AppTheme.darkCard : null,
            filled: isDark,
            prefixIcon: Icon(Icons.lock_outline, color: secondary),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: secondary,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
          ),
          inputFormatters: LocalPasswordHelper.inputFormatters(),
          onSubmitted: (_) => _submitNewPassword(),
        ),
        const SizedBox(height: 8),
        Text(
          LocalPasswordHelper.hintText(),
          style: GoogleFonts.poppins(fontSize: 12, color: secondary),
        ),
      ],
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback? onPressed,
    bool loading = false,
  }) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.primaryOrange,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
      ),
    );
  }

  Widget _customerServiceSection(
    Color secondary,
    Color borderColor,
    Color onSurface,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: borderColor)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Services clients',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                ),
              ),
            ),
            Expanded(child: Divider(color: borderColor)),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _callDreba,
            icon: const Icon(Icons.phone, size: 20),
            label: const Text('Appeler'),
            style: OutlinedButton.styleFrom(
              foregroundColor: onSurface,
              side: BorderSide(color: borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _openWhatsApp,
            icon: const Icon(Icons.chat, size: 20),
            label: const Text('WhatsApp'),
            style: OutlinedButton.styleFrom(
              foregroundColor: onSurface,
              side: BorderSide(color: borderColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Message prérempli avec votre numéro et la raison de la demande.',
          style: GoogleFonts.poppins(fontSize: 11, color: secondary),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
