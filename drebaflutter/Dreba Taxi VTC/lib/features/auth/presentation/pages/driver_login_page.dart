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
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/models/driver_model.dart';
import '../widgets/otp_code_dialog.dart';
import '../widgets/auth_option_button.dart';
import '../widgets/connection_status_chip.dart';

/// Page de connexion chauffeur - Connexion par numéro de téléphone + PIN uniquement.
/// Layout rebrandé DREBA: même style que client_login_page (#EDAE10).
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

  void _navigateAfterDriverLogin(Driver? driver) {
    if (driver == null) {
      context.pushReplacement('/driver-dashboard');
      return;
    }
    if (!ProfileCompletionHelper.isDriverProfileComplete(driver)) {
      context.pushReplacement('/driver-profile-edit?required=1');
      return;
    }
    if (driver.status == 'approved') {
      context.pushReplacement('/hello/driver');
    } else {
      context.pushReplacement('/driver-dashboard');
    }
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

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
      if (mounted) {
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

        errorMessage = AuthErrorHelper.userFriendlyAuthError(errorMessage.trim());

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
          final signupData = await _showDriverSmsSignupDialog(phoneInput);
          if (signupData != null && mounted) {
            driver = await _authService.createDriverFromPhoneAuth(
              phone: phoneInput,
              firstName: signupData.firstName,
              lastName: signupData.lastName,
            );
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
          await _authService.signOut();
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
          final signupData = await _showDriverSmsSignupDialog(phoneInput);
          if (signupData != null && mounted) {
            driver = await _authService.createDriverFromPhoneAuth(
              phone: phoneInput,
              firstName: signupData.firstName,
              lastName: signupData.lastName,
            );
            await SessionService.setDriverSession(
              driverId: driver.driverId,
              phoneE164: '+227${driver.phone}',
              name: driver.fullName,
              serviceType: driver.serviceType,
            );
            notifySessionChanged();
            _navigateAfterDriverLogin(driver);
          } else {
            await _authService.signOut();
          }
        } else {
          await SessionService.setDriverSession(
            driverId: driver.driverId,
            phoneE164: '+227${driver.phone}',
            name: driver.fullName,
            serviceType: driver.serviceType,
          );
          notifySessionChanged();
          _navigateAfterDriverLogin(driver);
        }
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

  Future<({String firstName, String lastName})?> _showDriverSmsSignupDialog(String phoneInput) async {
    final fnController = TextEditingController();
    final lnController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<({String firstName, String lastName})>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Créer votre compte chauffeur',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Numéro vérifié : ${_authService.phoneToE164(phoneInput)}',
                  style: GoogleFonts.poppins(fontSize: 13, color: AppTheme.grey600),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: fnController,
                  decoration: const InputDecoration(labelText: 'Prénom'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: lnController,
                  decoration: const InputDecoration(labelText: 'Nom'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text('Annuler', style: GoogleFonts.poppins(color: AppTheme.grey600)),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, (
                  firstName: fnController.text.trim(),
                  lastName: lnController.text.trim(),
                ));
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: _ctaColor,
              foregroundColor: AppTheme.primaryBlack,
            ),
            child: Text('Créer mon compte', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    return result;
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
      final d = await _authService.createDriverFromGoogleUser();
      if (!mounted) return;
      await SessionService.setDriverSession(
        driverId: d.driverId,
        phoneE164: '+227${d.phone}',
        name: d.fullName,
        serviceType: d.serviceType,
      );
      notifySessionChanged();
      _navigateAfterDriverLogin(d);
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
    final onSurface = theme.colorScheme.onSurface;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final fillColor = isDark ? AppTheme.darkCard : null;

    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.arrow_back, color: onSurface, size: 24),
                      onPressed: () => context.go('/welcome-choice'),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                    ),
                    const Spacer(),
                    Image.asset(
                      'assets/icons/icone_dreba.png',
                      height: 36,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Text(
                        'DREBA',
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 32),
                Text(
                  'Connexion Chauffeur',
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Connectez-vous avec votre numéro',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: secondaryColor,
                  ),
                ),
                const SizedBox(height: 16),
                _buildConnectionStatus(),
                if (_isConnected != true) const SizedBox(height: 24) else const SizedBox(height: 8),
                if (_showBiometricButton) ...[
                  AuthOptionButton(
                    onPressed: _isLoading ? null : _handleBiometricLogin,
                    icon: Icons.fingerprint,
                    label: 'Connexion par $_biometricLabel',
                    iconColor: _ctaColor,
                  ),
                  const SizedBox(height: 20),
                ],
                SizedBox(
                  height: MediaQuery.of(context).size.width < 360 ? 52 : 56,
                  child: TextFormField(
                    controller: _phoneController,
                    decoration: InputDecoration(
                      labelText: 'Numéro de téléphone',
                      hintText: '87776776',
                      fillColor: fillColor,
                      filled: fillColor != null,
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
                        borderSide: BorderSide(color: _ctaColor, width: 2),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 18),
                    ),
                    style: GoogleFonts.poppins(fontSize: 16, color: theme.colorScheme.onSurface),
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Entrez votre numéro';
                      final d = v.replaceAll(RegExp(r'\D'), '');
                      if (d.length < 8) return 'Au moins 8 chiffres';
                      if (d.length > 11) return 'Numéro invalide';
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: MediaQuery.of(context).size.width < 360 ? 52 : 56,
                  child: TextFormField(
                    controller: _pinController,
                    decoration: InputDecoration(
                      labelText: 'Code PIN',
                      fillColor: fillColor,
                      filled: fillColor != null,
                      prefixIcon: Icon(Icons.lock_outline,
                          color: secondaryColor, size: 22),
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
                        borderSide: BorderSide(color: _ctaColor, width: 2),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 18),
                    ),
                    style: GoogleFonts.poppins(fontSize: 16, color: theme.colorScheme.onSurface),
                    obscureText: _obscurePin,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    validator: (v) {
                      if (v == null || v.isEmpty)
                        return 'Entrez votre code PIN';
                      if (v.length < 4) return 'Au moins 4 chiffres';
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
                      context.push(phone.isNotEmpty
                          ? '/forgot-pin?type=driver&phone=${Uri.encodeComponent(phone)}'
                          : '/forgot-pin?type=driver');
                    },
                    child: Text(
                      'Code PIN oublié ?',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ctaColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _ctaColor,
                      foregroundColor: isDark ? Colors.white : AppTheme.primaryBlack,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isLoading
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
                if (AuthFeatureFlags.showAlternateAuthMethods) ...[
                  const SizedBox(height: 40),
                  Row(
                    children: [
                      Expanded(child: Divider(color: borderColor)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Ou',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: tertiaryColor,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: borderColor)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  AuthOptionButton(
                    onPressed: _isLoading ? null : _handleLoginWithGoogle,
                    icon: Icons.g_mobiledata_rounded,
                    label: 'Continuer avec Google',
                    iconColor: const Color(0xFF4285F4),
                  ),
                  const SizedBox(height: 12),
                  AuthOptionButton(
                    onPressed: _isLoading ? null : _handleLoginWithSms,
                    icon: Icons.sms_outlined,
                    label: 'Code par SMS',
                  ),
                  const SizedBox(height: 12),
                  AuthOptionButton(
                    onPressed: _isLoading
                        ? null
                        : () => context.push('/email-login?client=false'),
                    icon: Icons.email_outlined,
                    label: 'Se connecter avec email',
                  ),
                ],
                const SizedBox(height: 32),
                Center(
                  child: GestureDetector(
                    onTap: () => context.push('/driver-register'),
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF5A5A5A),
                        ),
                        children: [
                          const TextSpan(text: 'Pas de compte ? '),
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
                const SizedBox(height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
