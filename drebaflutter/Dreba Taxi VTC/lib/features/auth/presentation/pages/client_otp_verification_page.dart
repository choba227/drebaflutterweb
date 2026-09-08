import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/sentry_monitoring_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/referral_pending_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/auth_navigation_helper.dart';
import '../../domain/client_register_draft.dart';
import '../widgets/otp_pin_input.dart';
import '../widgets/uber_otp_scaffold.dart';

/// Étape OTP inscription client — vérification SMS Firebase (Taxi Dreba).
class ClientOtpVerificationPage extends StatefulWidget {
  const ClientOtpVerificationPage({super.key, required this.args});

  final ClientRegisterOtpArgs args;

  @override
  State<ClientOtpVerificationPage> createState() =>
      _ClientOtpVerificationPageState();
}

class _ClientOtpVerificationPageState extends State<ClientOtpVerificationPage> {
  final _authService = FirebaseAuthService();
  final _firestore = FirestoreService();
  final _otpKey = GlobalKey<OtpPinInputState>();

  String? _verificationId;
  int? _resendToken;
  bool _isVerifying = false;
  bool _isResending = false;
  int _resendSeconds = 60;
  Timer? _resendTimer;
  String? _errorText;

  ClientRegisterDraft get _draft => widget.args.draft;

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
    if (_isVerifying && !widget.args.autoVerified) {
      // déjà en cours via _verifyCode
    }
    setState(() {
      _isVerifying = true;
      _errorText = null;
    });

    try {
      final firebaseUid = FirebaseAuth.instance.currentUser?.uid;
      final client = await _authService.registerClient(
        phone: _draft.phone,
        pin: _draft.pin,
        firstName: _draft.firstName,
        lastName: _draft.lastName,
        email: _draft.email,
        phoneVerified: true,
        firebaseUid: firebaseUid,
      );

      await _authService.signOut();
      await _authService.loginClient(_draft.phone, _draft.pin);

      if (!mounted) return;
      final phone8 = _authService.normalizePhone(_draft.phone);
      await SessionService.setClientSession(
        phoneE164: '+227$phone8',
        name: client.fullName,
        clientId: client.clientId,
      );
      notifySessionChanged();

      unawaited(SentryMonitoringService.registrationCompleted(
        role: 'client',
        userId: client.clientId,
      ));
      await AppAnalyticsService.logSignUp(method: 'phone_otp');
      await AppAnalyticsService.setUserRole('client');

      await _applyReferralIfNeeded(client.clientId);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bienvenue sur ${OtpSmsConfig.senderDisplayName} !',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppTheme.primaryOrange,
        ),
      );

      if (ProfileCompletionHelper.isClientAccountReady(client)) {
        context.go('/client-dashboard');
      } else {
        AuthNavigationHelper.navigateAfterClientLogin(context, client);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = AppErrorHelper.userMessageFromException(
        e,
        'Erreur lors de la création du compte.',
      );
      if (msg.contains('déjà inscrit')) {
        try {
          final client = await _authService.loginClient(_draft.phone, _draft.pin);
          if (!mounted || client == null) return;
          final phone8 = _authService.normalizePhone(_draft.phone);
          await SessionService.setClientSession(
            phoneE164: '+227$phone8',
            name: client.fullName,
            clientId: client.clientId,
          );
          notifySessionChanged();
          AuthNavigationHelper.navigateAfterClientLogin(context, client);
          return;
        } catch (_) {}
      }
      await _authService.signOut();
      AppErrorHelper.showError(
        context,
        message: AppErrorHelper.userMessageFromException(
          e,
          'Erreur lors de la création du compte.',
        ),
        onRetry: () => _completeRegistrationAfterPhoneProof(),
        showContactSupport: true,
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _applyReferralIfNeeded(String clientId) async {
    final fromDraft = _draft.referralCode?.trim();
    String? code;
    if (fromDraft != null && fromDraft.isNotEmpty) {
      code = fromDraft.toUpperCase();
      await ReferralPendingService.clearPendingCode();
    } else {
      code = await ReferralPendingService.consumePendingCode();
    }
    if (code == null || code.isEmpty) return;
    try {
      await _firestore.applyReferralCodeForClient(
        clientId: clientId,
        code: code,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Code parrain enregistré. Faites votre première course pour activer les bonus.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is Exception
          ? e.toString().replaceFirst('Exception: ', '')
          : '';
      if (msg.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              msg.length > 120 ? 'Code parrain non appliqué.' : msg,
              style: GoogleFonts.poppins(),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    return UberOtpScaffold(
      title: OtpSmsConfig.registrationHeadline,
      maskedPhone: _maskedPhone,
      errorText: _errorText,
      isBusy: _isVerifying,
      busyLabel: 'Création de votre compte…',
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
          'Vous n\'avez rien reçu ? ',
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
