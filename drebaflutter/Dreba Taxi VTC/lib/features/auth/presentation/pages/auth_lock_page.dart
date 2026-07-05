import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/session_logout_service.dart';
import '../../../../core/services/settings_preferences_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';

/// Écran de verrouillage biométrique affiché au démarrage quand une session existe
/// et que la biométrie est activée. Permet déverrouillage par empreinte / Face ID
/// ou fallback vers le code PIN.
class AuthLockPage extends StatefulWidget {
  const AuthLockPage({super.key});

  @override
  State<AuthLockPage> createState() => _AuthLockPageState();
}

class _AuthLockPageState extends State<AuthLockPage> {
  bool _isLoading = false;
  bool _usePinFallback = false;
  final _pinController = TextEditingController();
  String _biometricLabel = 'Empreinte';
  bool _biometricAvailable = false;
  bool? _isClient; // true=client, false=driver

  @override
  void initState() {
    super.initState();
    _loadBiometricAndSession();
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _loadBiometricAndSession() async {
    final label = await BiometricAuthService.getBiometricTypeLabel();
    final available = await BiometricAuthService.isBiometricAvailable();
    final clientPhone = await SessionService.getClientPhoneE164();
    final driverId = await SessionService.getDriverId();

    if (mounted) {
      setState(() {
        _biometricLabel = label;
        _biometricAvailable = available;
        _isClient = clientPhone != null ? true : (driverId != null ? false : null);
      });
      if (available && !_usePinFallback) _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    HapticFeedbackHelper.medium();

    final ok = await BiometricAuthService.authenticate(
      reason: 'Déverrouiller Taxi DREBA',
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (ok) {
      HapticFeedbackHelper.success();
      _navigateToDashboard();
    }
  }

  void _navigateToDashboard() {
    if (_isClient == true) {
      context.go('/client-dashboard');
    } else if (_isClient == false) {
      context.go('/driver-dashboard');
    } else {
      AppNavigationHelper.logout(context);
    }
  }

  Future<void> _handlePinSubmit() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;

    setState(() => _isLoading = true);

    try {
      final authService = FirebaseAuthService();
      final clientPhone = await SessionService.getClientPhoneE164();
      final driverPhone = await SessionService.getDriverPhoneE164();

      if (clientPhone != null) {
        final phone8 = clientPhone.replaceAll(RegExp(r'\D'), '').replaceFirst('227', '');
        final client = await authService.loginClient(phone8, pin);
        if (client != null && mounted) {
          await SessionService.setClientSession(
            phoneE164: clientPhone,
            name: client.fullName,
            clientId: client.clientId,
          );
          _navigateToDashboard();
          return;
        }
      } else if (driverPhone != null) {
        final phone8 = driverPhone.replaceAll(RegExp(r'\D'), '').replaceFirst('227', '');
        final driver = await authService.loginDriver(phone8, pin);
        if (driver != null && mounted) {
          await SessionService.setDriverSession(
            driverId: driver.driverId,
            phoneE164: driverPhone,
            name: driver.fullName,
            serviceType: driver.serviceType,
          );
          _navigateToDashboard();
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoading = false);
      HapticFeedbackHelper.error();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mot de passe incorrect. Réessayez.')),
      );
    }
  }

  Future<void> _handleLogout() async {
    await SessionLogoutService.logout();
    await SettingsPreferencesService.setBiometricEnabled(false);
    if (mounted) AppNavigationHelper.logout(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.grey50,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/icons/icone_logo_dreba.png',
                    width: 80,
                    height: 80,
                    errorBuilder: (_, __, ___) => const Icon(Icons.directions_car, size: 80),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Taxi DREBA',
                    style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.grey900,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _usePinFallback
                        ? 'Entrez votre mot de passe'
                        : 'Appuyez sur le bouton puis utilisez le capteur biométrique de votre appareil (écran, bord ou arrière)',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      color: AppTheme.grey600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
              if (_usePinFallback) ...[
                TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: true,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, letterSpacing: 2),
                  decoration: InputDecoration(
                    hintText: '••••',
                    counterText: '',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onSubmitted: (_) => _handlePinSubmit(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isLoading ? null : _handlePinSubmit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryYellow,
                      foregroundColor: AppTheme.grey900,
                    ),
                    child: Text(_isLoading ? 'Vérification...' : 'Déverrouiller'),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => setState(() {
                    _usePinFallback = false;
                    _pinController.clear();
                    if (_biometricAvailable) _tryBiometric();
                  }),
                  child: Text('Utiliser $_biometricLabel'),
                ),
              ] else ...[
                if (_biometricAvailable)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isLoading ? null : _tryBiometric,
                      icon: Icon(
                        _biometricLabel.contains('Face') ? Icons.face : Icons.fingerprint,
                        size: 28,
                      ),
                      label: Text(
                        'Authentifier avec $_biometricLabel',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentGold,
                        foregroundColor: AppTheme.grey900,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: () => setState(() => _usePinFallback = true),
                  child: const Text('Utiliser le mot de passe'),
                ),
              ],
              const SizedBox(height: 24),
              TextButton(
                onPressed: _handleLogout,
                child: Text(
                  'Se déconnecter',
                  style: TextStyle(color: AppTheme.grey600, fontSize: 14),
                ),
              ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
