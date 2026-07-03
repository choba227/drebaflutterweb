import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/account_identity_service.dart';
import '../../../../core/services/sentry_monitoring_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../domain/driver_register_draft.dart';
import '../widgets/otp_pin_input.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';

/// Étape OTP inscription chauffeur — vérification SMS Firebase (Taxi Dreba).
class DriverOtpVerificationPage extends StatefulWidget {
  const DriverOtpVerificationPage({super.key, required this.args});

  final DriverRegisterOtpArgs args;

  @override
  State<DriverOtpVerificationPage> createState() =>
      _DriverOtpVerificationPageState();
}

class _DriverOtpVerificationPageState extends State<DriverOtpVerificationPage> {
  final _authService = FirebaseAuthService();
  final _firestoreService = FirestoreService();
  final _otpKey = GlobalKey<OtpPinInputState>();

  String? _verificationId;
  int? _resendToken;
  bool _isVerifying = false;
  bool _isResending = false;
  int _resendSeconds = 60;
  Timer? _resendTimer;
  String? _errorText;

  static const Color _ctaColor = Color(0xFFEDAE10);

  DriverRegisterDraft get _draft => widget.args.draft;

  String get _phoneE164 => _authService.phoneToE164(_draft.phone);

  String get _maskedPhone {
    final digits = _authService.normalizePhone(_draft.phone);
    if (digits.length != 8) return _phoneE164;
    return '+227 ${digits.substring(0, 2)} ** ** ${digits.substring(6)}';
  }

  @override
  void initState() {
    super.initState();
    _verificationId = widget.args.verificationId;
    _resendToken = widget.args.resendToken;
    _startResendCountdown();
    if (widget.args.autoVerified) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _completeRegistrationAfterPhoneProof();
      });
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _resendCode() async {
    if (_isResending || _resendSeconds > 0) return;
    setState(() {
      _isResending = true;
      _errorText = null;
    });
    try {
      final result = await _authService.sendPhoneOtp(
        _draft.phone,
        forceResendingToken: _resendToken,
      );
      if (!mounted) return;
      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        await _completeRegistrationAfterPhoneProof();
        return;
      }
      setState(() {
        _verificationId = result.verificationId;
        _resendToken = result.resendToken;
      });
      _otpKey.currentState?.clear();
      _otpKey.currentState?.requestFocus();
      _startResendCountdown();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Nouveau code envoyé par ${OtpSmsConfig.senderDisplayName}.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = AppErrorHelper.userMessageFromException(
            e,
            'Impossible de renvoyer le code.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _verifyCode(String code) async {
    if (_isVerifying) return;
    final verificationId = _verificationId;
    if (verificationId == null || verificationId.isEmpty) {
      setState(() => _errorText = 'Session expirée. Demandez un nouveau code.');
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorText = null;
    });

    try {
      await _authService.signInWithPhoneSms(verificationId, code);
      await _completeRegistrationAfterPhoneProof();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = AppErrorHelper.userMessageFromException(
          e,
          'Code incorrect ou expiré.',
        );
      });
      _otpKey.currentState?.clear();
      _otpKey.currentState?.requestFocus();
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _completeRegistrationAfterPhoneProof() async {
    setState(() {
      _isVerifying = true;
      _errorText = null;
    });

    try {
      final driverId = await _firestoreService.registerDriver(
        firstName: _draft.firstName,
        lastName: _draft.lastName,
        phone: _draft.phone,
        license: _draft.license,
        plate: _draft.plate,
        serviceType: _draft.serviceType,
        vehicleBrand: _draft.vehicleBrand,
        pinHash: _draft.pinHash,
        locationSharingAccepted: _draft.locationSharingAccepted,
        email: _draft.email ??
            (_draft.pendingFirebaseEmail?.trim().isNotEmpty == true
                ? _draft.pendingFirebaseEmail!.trim()
                : null),
        vehicleColor: _draft.vehicleColor,
        profilePhotoUrl: _draft.profilePhotoUrl,
        identityCardPhotoUrl: _draft.identityCardPhotoUrl,
        vehiclePhotoUrl: _draft.vehiclePhotoUrl,
        licensePhotoUrl: _draft.licensePhotoUrl,
        photoAnalysisReport: _draft.photoAnalysisReport,
        smsOtpVerified: true,
        firebaseUid: _draft.pendingFirebaseUid,
      );

      final pendingUid = _draft.pendingFirebaseUid;
      if (pendingUid != null && pendingUid.isNotEmpty) {
        await AccountIdentityService()
            .cleanupAbandonedPlaceholderClientsForUid(pendingUid);
      }

      await _authService.signOut();

      if (!mounted) return;
      await SessionService.setDriverSession(
        driverId: driverId,
        phoneE164: _phoneE164,
        name: _draft.fullName,
        serviceType: _draft.serviceType,
      );
      notifySessionChanged();

      unawaited(SentryMonitoringService.registrationCompleted(
        role: 'driver',
        userId: driverId,
      ));
      await AppAnalyticsService.logSignUp(method: 'phone_otp');
      await AppAnalyticsService.setUserRole('driver');

      if (!mounted) return;
      await _showSuccessDialog(driverId);
    } catch (e) {
      if (!mounted) return;
      await _authService.signOut();
      AppErrorHelper.showError(
        context,
        message: AppErrorHelper.userMessageFromException(
          e,
          'Erreur lors de la création du compte chauffeur.',
        ),
        onRetry: () => _completeRegistrationAfterPhoneProof(),
        showContactSupport: true,
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _showSuccessDialog(String driverId) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.primaryOrange, AppTheme.accentGold],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Inscription réussie !',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Bienvenue chez ${OtpSmsConfig.senderDisplayName} !\n\n'
          'Votre ID chauffeur : $driverId\n\n'
          'Votre demande est en attente d\'approbation. '
          'Vous serez redirigé vers le tableau de bord.',
          style: GoogleFonts.poppins(height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.go('/driver-dashboard');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'OK',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final hp = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(hp),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStepBadge(isDark),
                    SizedBox(height: hp * 1.2),
                    Text(
                      OtpSmsConfig.driverRegistrationHeadline,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: ResponsiveHelper.titleFontSize(context),
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                        letterSpacing: -0.3,
                      ),
                    ),
                    SizedBox(height: hp * 0.5),
                    Text(
                      OtpSmsConfig.driverRegistrationSubtitle,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: ResponsiveHelper.bodyFontSize(context),
                        color: secondaryColor,
                        height: 1.45,
                      ),
                    ),
                    SizedBox(height: hp * 1.5),
                    const RecaptchaWebHint(),
                    _buildSmsCard(isDark, onSurface, secondaryColor),
                    SizedBox(height: hp * 1.8),
                    OtpPinInput(
                      key: _otpKey,
                      enabled: !_isVerifying && _verificationId != null,
                      onChanged: (_) {
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                      onCompleted: _verifyCode,
                    ),
                    if (_errorText != null) ...[
                      SizedBox(height: hp * 0.8),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: AppTheme.errorRed,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    SizedBox(height: hp * 1.2),
                    if (_isVerifying)
                      Center(
                        child: Column(
                          children: [
                            const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Création de votre dossier chauffeur…',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: secondaryColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      _buildResendRow(secondaryColor),
                    SizedBox(height: hp * 2),
                    Text(
                      OtpSmsConfig.driverMarketingTagline,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.primaryOrange.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepBadge(bool isDark) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.primaryOrange.withValues(alpha: isDark ? 0.18 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppTheme.primaryOrange.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          'Étape finale — Vérification SMS',
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppTheme.primaryOrange,
          ),
        ),
      ),
    );
  }

  Widget _buildSmsCard(bool isDark, Color onSurface, Color secondaryColor) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  AppTheme.primaryOrange.withValues(alpha: 0.22),
                  AppTheme.accentGold.withValues(alpha: 0.12),
                ]
              : [
                  AppTheme.primaryOrange.withValues(alpha: 0.14),
                  AppTheme.accentGold.withValues(alpha: 0.08),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppTheme.accentGold.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryOrange, AppTheme.accentGold],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.sms_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  OtpSmsConfig.senderDisplayName,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Code envoyé au $_maskedPhone',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: secondaryColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  OtpSmsConfig.smsPreviewHint,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: secondaryColor,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResendRow(Color secondaryColor) {
    final canResend = _resendSeconds <= 0 && !_isResending;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Vous n\'avez rien reçu ? ',
          style: GoogleFonts.poppins(fontSize: 13, color: secondaryColor),
        ),
        TextButton(
          onPressed: canResend ? _resendCode : null,
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.primaryOrange,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: _isResending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  canResend
                      ? 'Renvoyer le code'
                      : 'Renvoyer (${_resendSeconds}s)',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final hp = ResponsiveHelper.horizontalPadding(context);
    final vp = ResponsiveHelper.verticalPadding(context);
    return Container(
      padding: EdgeInsets.fromLTRB(hp, vp * 1.2, hp, vp * 0.8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        boxShadow: ResponsiveHelper.cardShadows(context),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _isVerifying ? null : () => context.pop(),
            icon: Icon(
              Icons.arrow_back,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          Expanded(
            child: Text(
              OtpSmsConfig.senderDisplayName,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: ResponsiveHelper.titleFontSize(context) * 1.05,
                fontWeight: FontWeight.w700,
                color: _ctaColor,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}
