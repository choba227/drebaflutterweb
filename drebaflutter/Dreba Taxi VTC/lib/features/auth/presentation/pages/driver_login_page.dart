import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/auth_feature_flags.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/settings_preferences_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/auth_navigation_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/models/driver_model.dart';
import '../widgets/otp_code_dialog.dart';
import '../widgets/auth_option_button.dart';
import '../widgets/niger_phone_field.dart';
import '../../../../core/utils/oauth_account_resolution_helper.dart';
import '../widgets/social_auth_button.dart';
import '../widgets/connection_status_chip.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';

/// Page de connexion chauffeur — numéro Niger + mot de passe affichés ensemble.
///
/// Le numéro et le mot de passe sont demandés en une seule étape : on ne
/// dépend plus d'une vérification préalable « ce numéro existe-t-il ? » pour
/// décider d'afficher le mot de passe ou de rediriger vers l'inscription.
/// Cette vérification pouvait échouer silencieusement (réseau, Firestore) et
/// envoyer par erreur vers l'inscription un chauffeur qui avait déjà un compte.
/// Désormais, on tente directement la connexion ; seule une réponse explicite
/// « aucun compte pour ce numéro » propose l'inscription.
class DriverLoginPage extends StatefulWidget {
  const DriverLoginPage({super.key});

  @override
  State<DriverLoginPage> createState() => _DriverLoginPageState();
}

class _DriverLoginPageState extends State<DriverLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _authService = FirebaseAuthService();
  final _biometricService = BiometricAuthService();
  bool _isLoading = false;
  bool _obscurePin = true;
  bool _showBiometricButton = false;
  String _biometricLabel = 'Empreinte';
  /// État de connexion affiché à l'utilisateur (aucun effet sur la logique ou le mode offline).
  bool? _isConnected;

  @override
  void initState() {
    super.initState();
    _checkConnection();
    _checkBiometricAvailability();
  }

  Future<void> _checkBiometricAvailability() async {
    try {
      final available = await _biometricService.isAvailable();
      final hasStored = await _biometricService.hasStoredDriverCredentials();
      if (!mounted) return;
      if (available && hasStored) {
        final label = await BiometricAuthService.getBiometricTypeLabel();
        setState(() {
          _showBiometricButton = true;
          _biometricLabel = label;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleBiometricLogin() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final creds = await _biometricService.authenticateAndGetDriverCredentials();
      if (!mounted) return;
      if (creds == null) {
        setState(() => _isLoading = false);
        return;
      }
      final driver = await _authService.loginDriver(creds.phone, creds.pin);
      if (!mounted) return;
      final phone8 = _authService.normalizePhone(creds.phone);
      await SessionService.setDriverSession(
        driverId: driver?.driverId ?? phone8,
        phoneE164: '+227$phone8',
        name: driver?.fullName,
        serviceType: driver?.serviceType,
      );
      notifySessionChanged();
      _navigateAfterDriverLogin(driver);
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        _showError(AuthErrorHelper.userFriendlyAuthError(msg));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _offerSaveBiometric(String phone, String pin) async {
    final available = await _biometricService.isAvailable();
    if (!available || !mounted) return;
    final label = await BiometricAuthService.getBiometricTypeLabel();
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.fingerprint, color: _ctaColor, size: 28),
            const SizedBox(width: 12),
            Expanded(child: Text('Connexion rapide', style: GoogleFonts.poppins(fontWeight: FontWeight.w600))),
          ],
        ),
        content: Text(
          'Activer la connexion par $label pour vous reconnecter plus vite ?',
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Plus tard', style: GoogleFonts.poppins())),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _ctaColor, foregroundColor: Colors.black),
            child: Text('Activer', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (save == true && mounted) {
      await _biometricService.saveDriverCredentials(phone: phone, pin: pin);
      await SettingsPreferencesService.setBiometricEnabled(true);
      setState(() {
        _showBiometricButton = true;
        _biometricLabel = label;
      });
    }
  }

  Future<void> _checkConnection() async {
    setState(() => _isConnected = null);
    final result = await Connectivity().checkConnectivity();
    if (!mounted) return;
    setState(() {
      _isConnected = result.any((r) => r != ConnectivityResult.none);
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String? _validatePhoneDigits(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return 'Entrez votre numéro';
    if (digits.length < 8) return '8 chiffres requis';
    return null;
  }

  String _phoneDigits() =>
      _phoneController.text.replaceAll(RegExp(r'\D'), '');

  void _goToRegisterWithCurrentPhone() {
    final phone = _phoneDigits();
    context.push(
      phone.length == 8
          ? '/driver-register?phone=${Uri.encodeComponent(phone)}'
          : '/driver-register',
    );
  }

  /// Propose l'inscription lorsque la connexion échoue explicitement parce
  /// qu'aucun compte n'existe pour ce numéro (et non à cause d'une erreur
  /// réseau/technique, qui affiche un message d'erreur classique).
  Future<void> _offerRegistrationForUnknownPhone() async {
    if (!mounted) return;
    final goRegister = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compte chauffeur introuvable'),
        content: const Text(
          'Aucun compte chauffeur n\'existe pour ce numéro. '
          'Vérifiez le numéro saisi ou inscrivez-vous via « Devenir chauffeur ».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vérifier le numéro'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Devenir chauffeur'),
          ),
        ],
      ),
    );
    if (goRegister == true && mounted) {
      _goToRegisterWithCurrentPhone();
    }
  }

  void _navigateAfterDriverLogin(Driver? driver) {
    AuthNavigationHelper.navigateAfterDriverLogin(context, driver);
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;
    HapticFeedbackHelper.medium();

    setState(() => _isLoading = true);

    try {
      final driver = await _authService.loginDriver(
        _phoneController.text.trim(),
        _pinController.text.trim(),
      );

      if (mounted) {
        final phone8 =
            _authService.normalizePhone(_phoneController.text.trim());
        await SessionService.setDriverSession(
          driverId: driver?.driverId ?? phone8,
          phoneE164: '+227$phone8',
          name: driver?.fullName,
          serviceType: driver?.serviceType,
        );
        notifySessionChanged();
        await _offerSaveBiometric(
          _authService.normalizePhone(_phoneController.text.trim()),
          _pinController.text.trim(),
        );
        if (!mounted) return;
        _navigateAfterDriverLogin(driver);
      }
    } catch (e) {
      if (!mounted) return;
      String errorMessage = 'Erreur de connexion';

      try {
        // Extraire le message d'erreur de manière plus propre
        if (e is Exception) {
          final message = e.toString();
          if (message.contains('Exception: ')) {
            errorMessage = message.replaceFirst('Exception: ', '');
          } else if (message.contains(':')) {
            final parts = message.split(':');
            if (parts.length > 1) {
              errorMessage = parts.sublist(1).join(':').trim();
            } else {
              errorMessage = message;
            }
          } else {
            errorMessage = message;
          }
        } else {
          // Sur web, les erreurs peuvent être des objets JavaScript
          final errorStr = e.toString();
          if (errorStr.contains('FirebaseException') ||
              errorStr.contains('JavaScriptObject')) {
            errorMessage =
                'Erreur de connexion Firebase. Vérifiez votre connexion internet.';
          } else {
            errorMessage = errorStr;
          }
        }
      } catch (_) {
        // Si la vérification échoue, utiliser toString()
        final errorStr = e.toString();
        errorMessage = errorStr.contains('FirebaseException') ||
                errorStr.contains('JavaScriptObject')
            ? 'Erreur de connexion Firebase. Vérifiez votre connexion internet.'
            : 'Erreur de connexion: $errorStr';
      }

      errorMessage = errorMessage.trim();

      // Cas explicite « aucun compte pour ce numéro » : proposer l'inscription
      // plutôt qu'un message d'erreur générique.
      if (errorMessage.toLowerCase().contains('aucun compte chauffeur')) {
        await _offerRegistrationForUnknownPhone();
      } else {
        errorMessage = AuthErrorHelper.userFriendlyAuthError(errorMessage);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  static const Color _ctaColor = Color(0xFFEDAE10);

  Widget _buildConnectionStatus() {
    return ConnectionStatusChip(
      isConnected: _isConnected,
      onRetry: _checkConnection,
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorRed,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _handleLoginWithSms() async {
    final phoneInput = _phoneController.text.trim();
    final digits = phoneInput.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) {
      _showError('Entrez votre numéro (8 chiffres) pour recevoir le code.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final result = await _authService.sendPhoneOtp(phoneInput);
      if (!mounted) return;
      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        Driver? driver = await _authService.getDriverAfterPhoneAuth();
        if (!mounted) return;
        if (driver == null) {
          await _authService.signOut();
          if (!mounted) return;
          await _promptDriverFullRegistration();
          return;
        }
        await SessionService.setDriverSession(
          driverId: driver.driverId,
          phoneE164: '+227${driver.phone}',
          name: driver.fullName,
          serviceType: driver.serviceType,
        );
        notifySessionChanged();
        _navigateAfterDriverLogin(driver);
        return;
      }
      final verificationId = result.verificationId;
      if (verificationId == null) {
        _showError('Échec envoi du code. Réessayez.');
        return;
      }
      final submitted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => OtpCodeDialog(
          phoneNumber: _authService.phoneToE164(phoneInput),
          onSubmit: (code) async {
            await _authService.signInWithPhoneSms(verificationId, code);
          },
        ),
      );
      if (submitted == true && mounted) {
        Driver? driver = await _authService.getDriverAfterPhoneAuth();
        if (driver == null) {
          await _authService.signOut();
          if (!mounted) return;
          await _promptDriverFullRegistration();
          return;
        }
        await SessionService.setDriverSession(
          driverId: driver.driverId,
          phoneE164: '+227${driver.phone}',
          name: driver.fullName,
          serviceType: driver.serviceType,
        );
        notifySessionChanged();
        _navigateAfterDriverLogin(driver);
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        _showError(msg);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _promptDriverFullRegistration() async {
    final goRegister = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compte chauffeur introuvable'),
        content: const Text(
          'Ce numéro n\'est pas encore inscrit comme chauffeur. '
          'Complétez l\'inscription (permis, véhicule, documents) pour accéder à l\'app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Devenir chauffeur'),
          ),
        ],
      ),
    );
    if (goRegister == true && mounted) {
      context.push('/driver-register');
    }
  }

  Future<void> _handleLoginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithGoogle();
      if (!mounted) return;
      if (result.driver != null) {
        final d = result.driver!;
        await SessionService.setDriverSession(
          driverId: d.driverId,
          phoneE164: '+227${d.phone}',
          name: d.fullName,
          serviceType: d.serviceType,
        );
        notifySessionChanged();
        _navigateAfterDriverLogin(d);
        return;
      }
      if (result.client != null) {
        await _authService.signOut();
        _showError(
          'Ce compte Google est lié à un compte client. '
          'Utilisez l\'application client ou connectez-vous avec un autre compte.',
        );
        return;
      }
      await OAuthAccountResolutionHelper.handleUnlinkedDriverSession(
        context: context,
        auth: _authService,
        providerLabel: 'Google',
      );
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        _showError(AuthErrorHelper.userFriendlyAuthError(msg));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleLoginWithApple() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithApple();
      if (!mounted) return;
      if (result.driver != null) {
        final d = result.driver!;
        await SessionService.setDriverSession(
          driverId: d.driverId,
          phoneE164: '+227${d.phone}',
          name: d.fullName,
          serviceType: d.serviceType,
        );
        notifySessionChanged();
        _navigateAfterDriverLogin(d);
        return;
      }
      if (result.client != null) {
        await _authService.signOut();
        _showError(
          'Ce compte Apple est lié à un compte client. '
          'Utilisez l\'application client ou connectez-vous avec un autre compte.',
        );
        return;
      }
      await OAuthAccountResolutionHelper.handleUnlinkedDriverSession(
        context: context,
        auth: _authService,
        providerLabel: 'Apple',
      );
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception: ')) msg = msg.replaceFirst('Exception: ', '');
        _showError(AuthErrorHelper.userFriendlyAuthError(msg));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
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
                                : () => AppNavigationHelper.backFromAuthScreen(context),
                          ),
                        ),
                        if (_isConnected == false) ...[
                          _buildConnectionStatus(),
                          const SizedBox(height: 16),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _ctaColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _ctaColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.local_taxi_rounded,
                                  color: _ctaColor, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                'Espace Chauffeur VTC',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _ctaColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Connexion',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.titleFontSize(context) *
                                1.25,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Entrez votre numéro et votre mot de passe pour accéder à votre espace',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context),
                            color: secondaryColor,
                            height: 1.45,
                          ),
                        ),
                        SizedBox(height: horizontalPadding * 1.4),
                        if (_showBiometricButton) ...[
                          AuthOptionButton(
                            onPressed:
                                _isLoading ? null : _handleBiometricLogin,
                            icon: Icons.fingerprint,
                            label: 'Connexion par $_biometricLabel',
                            iconColor: _ctaColor,
                          ),
                          const SizedBox(height: 16),
                        ],
                        NigerPhoneField(
                          controller: _phoneController,
                          enabled: !_isLoading,
                          validator: _validatePhoneDigits,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _pinController,
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            fillColor: fillColor,
                            filled: fillColor != null,
                            prefixIcon: Icon(Icons.lock_outline,
                                color: secondaryColor),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePin
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: secondaryColor,
                              ),
                              onPressed: () => setState(
                                () => _obscurePin = !_obscurePin,
                              ),
                            ),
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
                                color: _ctaColor,
                                width: 2,
                              ),
                            ),
                          ),
                          obscureText: _obscurePin,
                          keyboardType: TextInputType.visiblePassword,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) {
                            if (!_isLoading) _handleLogin();
                          },
                          inputFormatters: LocalPasswordHelper.inputFormatters(),
                          validator: LocalPasswordHelper.validate,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isLoading
                                ? null
                                : () {
                                    final phone = _phoneDigits();
                                    context.push(
                                      phone.isNotEmpty
                                          ? '/forgot-password?type=driver&phone=${Uri.encodeComponent(phone)}'
                                          : '/forgot-password?type=driver',
                                    );
                                  },
                            child: Text(
                              'Mot de passe oublié ?',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _ctaColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _ctaColor,
                              foregroundColor: AppTheme.primaryBlack,
                              elevation: 0,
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
                                    'Se connecter',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                          ),
                        ),
                        if (AuthFeatureFlags.showAlternateAuthMethods) ...[
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              Expanded(child: Divider(color: borderColor)),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16),
                                child: Text('ou',
                                    style: GoogleFonts.poppins(
                                        color: secondaryColor)),
                              ),
                              Expanded(child: Divider(color: borderColor)),
                            ],
                          ),
                          const SizedBox(height: 20),
                          AuthOptionButton(
                            onPressed: _isLoading
                                ? null
                                : () =>
                                    context.push('/email-login?client=false'),
                            icon: Icons.email_outlined,
                            label: 'Email et mot de passe',
                            iconColor: _ctaColor,
                          ),
                          const SizedBox(height: 12),
                          SocialAuthButton(
                            onPressed:
                                _isLoading ? null : _handleLoginWithGoogle,
                            label: 'Continuer avec Google',
                            leading: const Icon(Icons.g_mobiledata_rounded,
                                size: 22, color: Color(0xFF4285F4)),
                          ),
                          const SizedBox(height: 12),
                          SocialAuthButton(
                            onPressed:
                                _isLoading ? null : _handleLoginWithApple,
                            label: 'Continuer avec Apple',
                            leading: const Icon(Icons.apple,
                                size: 22, color: Color(0xFF1A1A1A)),
                          ),
                          const SizedBox(height: 12),
                          const RecaptchaWebHint(),
                          AuthOptionButton(
                            onPressed:
                                _isLoading ? null : _handleLoginWithSms,
                            icon: Icons.sms_outlined,
                            label: 'Code par SMS',
                            iconColor: _ctaColor,
                          ),
                        ],
                        SizedBox(height: horizontalPadding * 2),
                        Center(
                          child: GestureDetector(
                            onTap: _isLoading
                                ? null
                                : _goToRegisterWithCurrentPhone,
                            child: RichText(
                              text: TextSpan(
                                style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  color: secondaryColor,
                                ),
                                children: [
                                  const TextSpan(
                                      text: 'Pas encore inscrit ? '),
                                  TextSpan(
                                    text: 'Devenir chauffeur',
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
