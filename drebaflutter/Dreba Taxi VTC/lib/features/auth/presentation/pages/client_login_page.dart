import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/settings_preferences_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/auth_error_helper.dart';
import '../../../../core/utils/auth_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/client_session_helper.dart';
import '../../../../core/utils/oauth_account_resolution_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../widgets/niger_phone_field.dart';
import '../widgets/social_auth_button.dart';
import '../widgets/auth_option_button.dart';
import '../widgets/connection_status_chip.dart';

/// Page de connexion client — numéro Niger + mot de passe affichés ensemble.
///
/// Le numéro et le mot de passe sont demandés en une seule étape : on ne
/// dépend plus d'une vérification préalable « ce numéro existe-t-il ? » pour
/// décider d'afficher le mot de passe ou de rediriger vers l'inscription.
/// Cette vérification pouvait échouer silencieusement (réseau, Firestore) et
/// envoyer par erreur vers l'inscription un client qui avait déjà un compte.
/// Désormais, on tente directement la connexion ; seule une réponse explicite
/// « aucun compte pour ce numéro » propose la création de compte.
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
    if (client != null) {
      AuthNavigationHelper.navigateAfterClientLogin(context, client);
      return;
    }
    final complete = phone8.trim().length >= 8 &&
        phone8 != '00000000' &&
        (fullName ?? '').trim().isNotEmpty;
    if (!complete) {
      context.pushReplacement('/client-profile-edit?required=1');
    } else {
      context.go('/client-dashboard');
    }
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
          ? '/client-register?phone=${Uri.encodeComponent(phone)}'
          : '/client-register',
    );
  }

  /// Propose la création de compte lorsque la connexion échoue explicitement
  /// parce qu'aucun compte n'existe pour ce numéro (et non à cause d'une
  /// erreur réseau/technique, qui affiche un message d'erreur classique).
  Future<void> _offerRegistrationForUnknownPhone() async {
    if (!mounted) return;
    final goRegister = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.person_add_alt_1_outlined,
                color: _ctaColor, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Compte introuvable',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        content: Text(
          'Aucun compte client n\'existe pour ce numéro. '
          'Vérifiez le numéro saisi ou créez un compte.',
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Vérifier le numéro', style: GoogleFonts.poppins()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: _ctaColor,
              foregroundColor: Colors.black,
            ),
            child: Text('Créer un compte',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    if (goRegister == true && mounted) {
      _goToRegisterWithCurrentPhone();
    }
  }

  Future<void> _handleLoginWithApple() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithApple();
      if (!mounted) return;
      Client? c = result.client;
      if (c == null && result.driver == null) {
        await OAuthAccountResolutionHelper.handleUnlinkedClientSession(
          context: context,
          auth: _authService,
          providerLabel: 'Apple',
        );
        return;
      }
      if (c != null) {
        await SessionService.setClientSession(
          phoneE164: ClientSessionHelper.phoneE164ForSession(c),
          name: c.fullName,
          clientId: c.clientId,
        );
        notifySessionChanged();
        _navigateAfterClientLogin(c, c.phone, c.fullName);
        return;
      }
      await _authService.signOut();
      _showError(
        'Ce compte Apple est lié à un compte chauffeur. '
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
        throw Exception('Veuillez entrer votre mot de passe.');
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
      if (!mounted) return;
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
      errorMessage = errorMessage.trim();

      // Cas explicite « aucun compte pour ce numéro » : proposer la création
      // de compte plutôt qu'un message d'erreur générique.
      if (errorMessage.toLowerCase().contains('aucun compte client')) {
        await _offerRegistrationForUnknownPhone();
      } else {
        _showError(AuthErrorHelper.userFriendlyAuthError(errorMessage));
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

  void _showError(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.error_outline, color: AppTheme.errorRed, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Erreur',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Text(
            message,
            style: GoogleFonts.poppins(fontSize: 14, color: AppTheme.grey700),
          ),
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

  Future<void> _handleLoginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithGoogle();
      if (!mounted) return;
      Client? c = result.client;
      if (c == null && result.driver == null) {
        await OAuthAccountResolutionHelper.handleUnlinkedClientSession(
          context: context,
          auth: _authService,
          providerLabel: 'Google',
        );
        return;
      }
      if (c != null) {
        await SessionService.setClientSession(
          phoneE164: ClientSessionHelper.phoneE164ForSession(c),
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
                            tooltip: 'Retour',
                          ),
                        ),
                        if (_isConnected == false) ...[
                          _buildConnectionStatus(),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          'Connexion',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.titleFontSize(context) *
                                (ResponsiveHelper.isVerySmallScreen(context)
                                    ? 1.15
                                    : 1.35),
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                            letterSpacing: -0.5,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Entrez votre numéro et votre mot de passe pour continuer',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context),
                            fontWeight: FontWeight.w400,
                            color: secondaryColor,
                            height: 1.45,
                          ),
                        ),
                        SizedBox(height: horizontalPadding * 1.6),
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
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 18,
                            ),
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            color: theme.colorScheme.onSurface,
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
                                          ? '/forgot-password?type=client&phone=${Uri.encodeComponent(phone)}'
                                          : '/forgot-password?type=client',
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
                          height: ResponsiveHelper.isVerySmallScreen(context)
                              ? 48
                              : 52,
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _ctaColor,
                              foregroundColor: AppTheme.primaryBlack,
                              disabledBackgroundColor:
                                  _ctaColor.withValues(alpha: 0.55),
                              disabledForegroundColor:
                                  AppTheme.primaryBlack.withValues(alpha: 0.5),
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
                                    'Se connecter',
                                    style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Row(
                          children: [
                            Expanded(child: Divider(color: borderColor)),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Text(
                                'ou',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: secondaryColor,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: borderColor)),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SocialAuthButton(
                          onPressed: _isLoading ? null : _handleLoginWithGoogle,
                          label: 'Continuer avec Google',
                          leading: GoogleBrandIcon(
                            size: ResponsiveHelper.isVerySmallScreen(context)
                                ? 18
                                : 20,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AuthOptionButton(
                          onPressed: _isLoading
                              ? null
                              : () => context.push('/email-login?client=true'),
                          icon: Icons.email_outlined,
                          label: 'Email et mot de passe',
                          iconColor: _ctaColor,
                        ),
                        const SizedBox(height: 12),
                        SocialAuthButton(
                          onPressed: _isLoading ? null : _handleLoginWithApple,
                          label: 'Continuer avec Apple',
                          leading: Icon(
                            Icons.apple,
                            size: ResponsiveHelper.isVerySmallScreen(context)
                                ? 20
                                : 22,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                        SizedBox(height: horizontalPadding * 2),
                        Center(
                          child: GestureDetector(
                            onTap: _isLoading
                                ? null
                                : _goToRegisterWithCurrentPhone,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 8),
                              child: RichText(
                                textAlign: TextAlign.center,
                                text: TextSpan(
                                  style: GoogleFonts.poppins(
                                    fontSize: ResponsiveHelper.isVerySmallScreen(
                                            context)
                                        ? 14
                                        : 15,
                                    fontWeight: FontWeight.w500,
                                    color: secondaryColor,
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
