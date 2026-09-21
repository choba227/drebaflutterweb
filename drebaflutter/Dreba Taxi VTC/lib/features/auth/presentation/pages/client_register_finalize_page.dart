import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/client_register_pending_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/universal_media_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../widgets/auth_step_indicator.dart';
import '../widgets/profile_photo_holder.dart';

/// Étape 3 — photo de profil optionnelle, puis dashboard.
class ClientRegisterFinalizePage extends StatefulWidget {
  const ClientRegisterFinalizePage({super.key});

  @override
  State<ClientRegisterFinalizePage> createState() =>
      _ClientRegisterFinalizePageState();
}

class _ClientRegisterFinalizePageState
    extends State<ClientRegisterFinalizePage> {
  static const Color _ctaColor = Color(0xFFEDAE10);

  StorageService? _storage;
  FirestoreService? _firestore;
  final _mediaPicker = UniversalMediaPicker();

  XFile? _profileImage;
  Uint8List? _profileImageBytes;
  bool _isSaving = false;
  bool _isPicking = false;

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

  Future<void> _finish({required bool savePhoto}) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    HapticFeedbackHelper.medium();

    try {
      if (savePhoto && _profileImage != null) {
        final clientId = await _resolveClientId();
        if (clientId == null || clientId.isEmpty) {
          throw Exception('Session expirée. Reconnectez-vous.');
        }
        final url = await (_storage ??= StorageService()).uploadClientProfilePhoto(
          clientId,
          _profileImage!,
        );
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
            'Impossible d\'enregistrer la photo.',
          ),
          onRetry: () => _finish(savePhoto: savePhoto),
          showContactSupport: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _skip() => _finish(savePhoto: false);

  Future<void> _continue() =>
      _finish(savePhoto: _profileImage != null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondary =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final busy = _isSaving || _isPicking;

    return Scaffold(
      key: const ValueKey('client_register_finalize_page'),
      backgroundColor:
          isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                ResponsiveHelper.verticalPadding(context),
                horizontalPadding,
                horizontalPadding + 24,
              ),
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
                      onPressed: busy ? null : _skip,
                      tooltip: 'Passer',
                    ),
                  ),
                  const AuthStepIndicator(currentStep: 2),
                  const SizedBox(height: 24),
                  Text(
                    'Votre photo',
                    textAlign: TextAlign.center,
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
                  const SizedBox(height: 8),
                  Text(
                    'Optionnel — vous pourrez la changer plus tard.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: ResponsiveHelper.bodyFontSize(context),
                      color: secondary,
                      height: 1.4,
                    ),
                  ),
                  const Spacer(),
                  Center(
                    child: ProfilePhotoHolder(
                      bytes: _profileImageBytes,
                      loading: _isPicking,
                      onTap: _pickPhoto,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _profileImageBytes == null
                        ? 'Galerie ou appareil photo'
                        : 'Photo ajoutée',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: secondary,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: ResponsiveHelper.isVerySmallScreen(context)
                        ? 48
                        : 52,
                    child: ElevatedButton(
                      onPressed: busy ? null : _continue,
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
                              _profileImage != null
                                  ? 'Terminer'
                                  : 'Continuer',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: busy ? null : _skip,
                    child: Text(
                      'Passer',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: secondary,
                      ),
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
