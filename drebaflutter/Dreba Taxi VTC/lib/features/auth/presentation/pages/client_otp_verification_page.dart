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
import '../../../../core/utils/responsive_helper.dart';
import '../../domain/client_register_draft.dart';
import '../widgets/otp_pin_input.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';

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

  static const Color _ctaColor = Color(0xFFEDAE10);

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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final hp = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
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
                      OtpSmsConfig.registrationHeadline,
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
                      OtpSmsConfig.registrationSubtitle,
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
                              'Création de votre compte…',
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
                      OtpSmsConfig.marketingTagline,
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
          'Étape 2 sur 2 — Vérification SMS',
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
