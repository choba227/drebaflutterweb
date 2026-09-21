import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/client_register_pending_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/universal_media_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../widgets/auth_step_indicator.dart';
import '../widgets/profile_photo_holder.dart';

/// Étape 3 — mot de passe + confirmation, photo de profil optionnelle, puis dashboard.
class ClientRegisterFinalizePage extends StatefulWidget {
  const ClientRegisterFinalizePage({super.key});

  @override
  State<ClientRegisterFinalizePage> createState() =>
      _ClientRegisterFinalizePageState();
}

class _ClientRegisterFinalizePageState
    extends State<ClientRegisterFinalizePage> {
  static const Color _ctaColor = Color(0xFFEDAE10);

  final _formKey = GlobalKey<FormState>();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  FirebaseAuthService? _auth;
  StorageService? _storage;
  FirestoreService? _firestore;
  final _mediaPicker = UniversalMediaPicker();

  XFile? _profileImage;
  Uint8List? _profileImageBytes;
  bool _isSaving = false;
  bool _isPicking = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_isSaving || _isPicking) return;
    HapticFeedbackHelper.light();
    final choice = await showProfilePhotoSourceSheet(
      context,
      canRemove: _profileImageBytes != null,
    );
    if (!mounted || choice == null) return;
    if (choice == ProfilePhotoSourceChoice.remove) {
      setState(() {
        _profileImage = null;
        _profileImageBytes = null;
      });
      return;
    }
    final source = imageSourceForPhotoChoice(choice);
    if (source == null) return;

    setState(() => _isPicking = true);
    try {
      final picked = await _mediaPicker.pick(source);
      if (!mounted || picked == null) return;
      setState(() {
        _profileImage = picked.uploadFile;
        _profileImageBytes = picked.bytes;
      });
    } catch (e) {
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(
            e,
            'Impossible de charger cette image.',
          ),
          showContactSupport: false,
        );
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<String?> _resolveClientId() async {
    final id = await SessionService.getClientId();
    if (id != null && id.trim().isNotEmpty) return id.trim();
    final phone = await SessionService.getClientPhoneE164();
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return null;
    return digits.substring(digits.length - 8);
  }

  Future<void> _finish() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    HapticFeedbackHelper.medium();

    try {
      final clientId = await _resolveClientId();
      if (clientId == null || clientId.isEmpty) {
        throw Exception('Session expirée. Reconnectez-vous.');
      }

      final pin = _pinController.text.trim();
      final pinHash = (_auth ??= FirebaseAuthService()).hashPin(pin);
      await (_firestore ??= FirestoreService()).updateClient(clientId, {
        'pinHash': pinHash,
        'pin': FieldValue.delete(),
      });

      if (_profileImage != null) {
        final url = await (_storage ??= StorageService())
            .uploadClientProfilePhoto(clientId, _profileImage!);
        await (_firestore ??= FirestoreService()).updateClient(clientId, {
          'profilePhotoUrl': url,
        });
      }

      await ClientRegisterPendingService.clearPending();
      if (!mounted) return;
      context.go('/hello/client');
    } catch (e) {
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(
            e,
            'Impossible de finaliser le compte.',
          ),
          onRetry: _finish,
          showContactSupport: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required Color borderColor,
    Color? fillColor,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      fillColor: fillColor,
      filled: fillColor != null,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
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
        borderSide: const BorderSide(color: _ctaColor, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondary = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final fillColor = isDark ? AppTheme.darkCard : null;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final fieldStyle = GoogleFonts.poppins(
      fontSize: 16,
      color: theme.colorScheme.onSurface,
    );
    final busy = _isSaving || _isPicking;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const ValueKey('client_register_finalize_page'),
        resizeToAvoidBottomInset: true,
        backgroundColor:
            isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
        body: SafeArea(
          child: Align(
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
                      const SizedBox(height: 8),
                      const AuthStepIndicator(currentStep: 2),
                      const SizedBox(height: 24),
                      Text(
                        'Finaliser',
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
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: _pinController,
                        enabled: !busy,
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.visiblePassword,
                        textInputAction: TextInputAction.next,
                        style: fieldStyle,
                        inputFormatters: LocalPasswordHelper.inputFormatters(),
                        decoration: _fieldDecoration(
                          label: LocalPasswordHelper.fieldLabel,
                          borderColor: borderColor,
                          fillColor: fillColor,
                          prefixIcon: Icon(
                            Icons.lock_outline,
                            color: secondary,
                            size: 22,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: secondary,
                              size: 22,
                            ),
                            onPressed: () =>
                                setState(() => _obscurePin = !_obscurePin),
                          ),
                        ),
                        validator: (v) => LocalPasswordHelper.validate(v),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmPinController,
                        enabled: !busy,
                        obscureText: _obscureConfirmPin,
                        keyboardType: TextInputType.visiblePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (!busy) _finish();
                        },
                        style: fieldStyle,
                        inputFormatters: LocalPasswordHelper.inputFormatters(),
                        decoration: _fieldDecoration(
                          label: 'Confirmer le mot de passe',
                          borderColor: borderColor,
                          fillColor: fillColor,
                          prefixIcon: Icon(
                            Icons.lock_outline,
                            color: secondary,
                            size: 22,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: secondary,
                              size: 22,
                            ),
                            onPressed: () => setState(
                              () => _obscureConfirmPin = !_obscureConfirmPin,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            LocalPasswordHelper.validateConfirmation(
                          v,
                          _pinController.text,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        'Photo de profil',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Optionnel',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: secondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: ProfilePhotoHolder(
                          bytes: _profileImageBytes,
                          loading: _isPicking,
                          onTap: _pickPhoto,
                        ),
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        height: ResponsiveHelper.isVerySmallScreen(context)
                            ? 48
                            : 52,
                        child: ElevatedButton(
                          onPressed: busy ? null : _finish,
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
                          child: _isSaving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.primaryBlack,
                                  ),
                                )
                              : Text(
                                  'Terminer',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
