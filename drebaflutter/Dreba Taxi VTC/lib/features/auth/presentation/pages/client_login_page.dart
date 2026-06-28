import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/auth_feature_flags.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/settings_preferences_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../widgets/otp_code_dialog.dart';
import '../widgets/auth_option_button.dart';
import '../widgets/connection_status_chip.dart';

/// Page de connexion client - Connexion par numéro de téléphone + PIN uniquement.
/// Layout selon specs: text 364x30, inputs 362x60, cta 362x54 #EDAE10.
class ClientLoginPage extends StatefulWidget {
  const ClientLoginPage({super.key});

  @override
  State<ClientLoginPage> createState() => _ClientLoginPageState();
}

class _ClientLoginPageState extends State<ClientLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _isLoading = false;
  bool _obscurePin = true;
  /// État de connexion affiché à l'utilisateur (aucun effet sur la logique ou le mode offline).
  bool? _isConnected;

  static const Color _ctaColor = Color(0xFFEDAE10);

  @override
  void initState() {
    super.initState();
    _checkConnection();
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

  /// Profil client complet = téléphone + nom complet.
  Future<void> _offerBiometricIfAvailable(String phone, String pin) async {
    final available = await BiometricAuthService.isBiometricAvailable();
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
    if (save == true) {
      await SettingsPreferencesService.setBiometricEnabled(true);
      final bioService = BiometricAuthService();
      await bioService.saveClientCredentials(phone: phone, pin: pin);
    }
  }

  void _navigateAfterClientLogin(Client? client, String phone8, String? fullName) {
    final complete = client != null
        ? ProfileCompletionHelper.isClientProfileComplete(client)
        : (phone8.trim().length >= 8 &&
            phone8 != '00000000' &&
            (fullName ?? '').trim().isNotEmpty);
    if (!complete) {
      context.pushReplacement('/client-profile-edit?required=1');
    } else {
      context.pushReplacement('/hello/client');
    }
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;
    HapticFeedbackHelper.medium();

    setState(() => _isLoading = true);

    try {
      final phoneInput = _phoneController.text.trim();
      final pinInput = _pinController.text.trim();

      if (phoneInput.isEmpty) {
        throw Exception('Veuillez entrer votre numéro de téléphone.');
      }
      if (pinInput.isEmpty) {
        throw Exception('Veuillez entrer votre code PIN.');
      }

      final client = await _authService.loginClient(phoneInput, pinInput);

      if (!mounted) return;

      final phone8 = _authService.normalizePhone(phoneInput);
      await SessionService.setClientSession(
        phoneE164: '+227$phone8',
        name: client?.fullName,
        clientId: client?.clientId,
      );
      notifySessionChanged();
      await _offerBiometricIfAvailable(phoneInput, pinInput);
      if (!mounted) return;
      _navigateAfterClientLogin(client, phone8, client?.fullName);
    } catch (e) {
      if (mounted) {
        String errorMessage = 'Erreur de connexion';
        try {
          if (e is Exception) {
            final message = e.toString();
            if (message.contains('Exception: ')) {
              errorMessage = message.replaceFirst('Exception: ', '');
            } else if (message.contains(':')) {
              final parts = message.split(':');
              if (parts.length > 1) {
                errorMessage = parts.sublist(1).join(':').trim();
              }
            }
          }
        } catch (_) {}
        errorMessage = AuthErrorHelper.userFriendlyAuthError(errorMessage.trim());
        _showError(errorMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildConnectionStatus() {
    return ConnectionStatusChip(
      isConnected: _isConnected,
      onRetry: _checkConnection,
    );
  }

  Future<(String, String, String)?> _showSmsSignupDialog(String phoneInput) async {
    final fnController = TextEditingController();
    final lnController = TextEditingController();
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<(String, String, String)?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Complétez votre inscription',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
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
                const SizedBox(height: 12),
                TextFormField(
                  controller: pinController,
                  decoration: const InputDecoration(labelText: 'Code PIN (4-6 chiffres)'),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Requis';
                    if (v.length < 4) return 'Min. 4 chiffres';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmController,
                  decoration: const InputDecoration(labelText: 'Confirmer le PIN'),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  validator: (v) {
                    if (v != pinController.text) return 'Les PIN ne correspondent pas';
                    return null;
                  },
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
                  fnController.text.trim(),
                  lnController.text.trim(),
                  pinController.text,
                ));
              }
            },
            style: FilledButton.styleFrom(backgroundColor: _ctaColor, foregroundColor: AppTheme.primaryBlack),
            child: Text('Créer mon compte', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    return result;
  }

  void _showError(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.error_outline, color: AppTheme.errorRed, size: 24),
            const SizedBox(width: 8),
            Text(
              'Erreur de connexion',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: GoogleFonts.poppins(fontSize: 14, color: AppTheme.grey700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('OK', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _handleLoginWithSms() async {
    final phoneInput = _phoneController.text.trim();
    final digits = phoneInput.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) {
      _showError('Entrez votre numéro de téléphone (8 chiffres) pour recevoir le code.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final result = await _authService.sendPhoneOtp(phoneInput);
      if (!mounted) return;
      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        final client = await _authService.getClientAfterPhoneAuth();
        if (!mounted) return;
        if (client == null) {
          await _authService.signOut();
          _showError('Aucun compte client avec ce numéro. Inscrivez-vous d\'abord.');
          return;
        }
        final phone8 = _authService.normalizePhone(phoneInput);
        await SessionService.setClientSession(
          phoneE164: '+227$phone8',
          name: client.fullName,
          clientId: client.clientId,
        );
        notifySessionChanged();
        _navigateAfterClientLogin(client, phone8, client.fullName);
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
        Client? client = await _authService.getClientAfterPhoneAuth();
        if (client == null) {
          final signupData = await _showSmsSignupDialog(phoneInput);
          if (signupData != null && mounted) {
            client = await _authService.createClientFromPhoneAuth(
              phone: phoneInput,
              firstName: signupData.$1,
              lastName: signupData.$2,
              pin: signupData.$3,
            );
            final phone8 = _authService.normalizePhone(phoneInput);
            await SessionService.setClientSession(
              phoneE164: '+227$phone8',
              name: client.fullName,
              clientId: client.clientId,
            );
            notifySessionChanged();
            _navigateAfterClientLogin(client, phone8, client.fullName);
          } else {
            await _authService.signOut();
          }
        } else {
          final phone8 = _authService.normalizePhone(phoneInput);
          await SessionService.setClientSession(
            phoneE164: '+227$phone8',
            name: client.fullName,
            clientId: client.clientId,
          );
          notifySessionChanged();
          _navigateAfterClientLogin(client, phone8, client.fullName);
        }
      } else if (mounted && submitted != true) {
        _showError('Code non validé.');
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

  Future<void> _handleLoginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithGoogle();
      if (!mounted) return;
      Client? c = result.client;
      if (c == null && result.driver == null) {
        c = await _authService.createClientFromGoogleUser();
      }
      if (c != null) {
        await SessionService.setClientSession(
          phoneE164: c.phone == '00000000' ? '+22700000000' : '+227${c.phone}',
          name: c.fullName,
          clientId: c.clientId, // Toujours transmettre pour lookup Firestore (doc à clients/uid pour Google)
        );
        notifySessionChanged();
        _navigateAfterClientLogin(c, c.phone, c.fullName);
        return;
      }
      await _authService.signOut();
      _showError(
        'Ce compte Google est lié à un compte chauffeur. '
        'Utilisez l\'application chauffeur ou connectez-vous avec un autre compte.',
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
                // Header avec retour
                Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface, size: 24),
                      onPressed: () => context.go('/welcome-choice'),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 32),
                // text: 364x30 - Titre
                Text(
                  'Connexion',
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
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
                // input 1: Numéro de téléphone (hauteur adaptative)
                SizedBox(
                  height: MediaQuery.of(context).size.width < 360 ? 52 : 56,
                  child: TextFormField(
                    controller: _phoneController,
                    decoration: InputDecoration(
                      labelText: 'Numéro de téléphone',
                      hintText: '87776776',
                      fillColor: fillColor,
                      filled: fillColor != null,
                      prefixIcon: Icon(Icons.phone_outlined, color: secondaryColor, size: 22),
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
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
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
                // input 2: Code PIN (hauteur adaptative)
                SizedBox(
                  height: MediaQuery.of(context).size.width < 360 ? 52 : 56,
                  child: TextFormField(
                    controller: _pinController,
                    decoration: InputDecoration(
                      labelText: 'Code PIN',
                      fillColor: fillColor,
                      filled: fillColor != null,
                      prefixIcon: Icon(Icons.lock_outline, color: secondaryColor, size: 22),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          color: secondaryColor,
                          size: 22,
                        ),
                        onPressed: () => setState(() => _obscurePin = !_obscurePin),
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
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                    ),
                    style: GoogleFonts.poppins(fontSize: 16, color: theme.colorScheme.onSurface),
                    obscureText: _obscurePin,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Entrez votre code PIN';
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
                          ? '/forgot-pin?type=client&phone=${Uri.encodeComponent(phone)}'
                          : '/forgot-pin?type=client');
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
                  child: Semantics(
                    button: true,
                    label: 'Se connecter avec numéro et code PIN',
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
                        : () => context.push('/email-login?client=true'),
                    icon: Icons.email_outlined,
                    label: 'Se connecter avec email',
                  ),
                ],
                const SizedBox(height: 32),
                // Pas de compte ? S'inscrire
                Center(
                  child: GestureDetector(
                    onTap: () => context.push('/client-register'),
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
                            text: 'S\'inscrire',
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
