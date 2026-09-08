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
import '../../domain/driver_register_draft.dart';
import '../widgets/otp_pin_input.dart';
import '../widgets/uber_otp_scaffold.dart';

/// Ã‰tape OTP inscription chauffeur â€” vÃ©rification SMS Firebase (Taxi Dreba).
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
              'Nouveau code envoyÃ© par ${OtpSmsConfig.senderDisplayName}.',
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
      setState(() => _errorText = 'Session expirÃ©e. Demandez un nouveau code.');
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
          'Code incorrect ou expirÃ©.',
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
          'Erreur lors de la crÃ©ation du compte chauffeur.',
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
                'Inscription rÃ©ussie !',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          'Bienvenue chez ${OtpSmsConfig.senderDisplayName} !\n\n'
          'Votre ID chauffeur : $driverId\n\n'
          'Votre demande est en attente d\'approbation. '
          'Vous serez redirigÃ© vers le tableau de bord.',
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
    final secondary = Theme.of(context).brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    return UberOtpScaffold(
      title: OtpSmsConfig.driverRegistrationHeadline,
      maskedPhone: _maskedPhone,
      errorText: _errorText,
      isBusy: _isVerifying,
      busyLabel: 'CrÃ©ation de votre dossier chauffeurâ€¦',
      onBack: _isVerifying ? null : () => context.pop(),
      otpSlot: OtpPinInput(
        key: _otpKey,
        enabled: !_isVerifying && _verificationId != null,
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        onCompleted: _verifyCode,
      ),
      resendSlot: _buildResendRow(secondary),
    );
  }

  Widget _buildResendRow(Color secondaryColor) {
    final canResend = _resendSeconds <= 0 && !_isResending;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Vous n\'avez rien reÃ§u ? ',
          style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
        ),
        TextButton(
          onPressed: canResend ? _resendCode : null,
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.primaryBlack,
            padding: const EdgeInsets.symmetric(horizontal: 4),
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
                      : 'Renvoyer dans ${_resendSeconds}s',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                  ),
                ),
        ),
      ],
    );
  }
}
