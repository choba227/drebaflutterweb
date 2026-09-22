import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/config/otp_sms_config.dart';
import '../../../../core/services/driver_document_photo_analysis_service.dart';
import '../../../../core/services/driver_registration_verification_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/universal_media_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/recaptcha_web_hint.dart';
import '../../../auth/domain/driver_register_draft.dart';
import '../widgets/driver_verification_indicator.dart';

class DriverRegisterPage extends StatefulWidget {
  const DriverRegisterPage({super.key});

  @override
  State<DriverRegisterPage> createState() => _DriverRegisterPageState();
}

class _DriverRegisterPageState extends State<DriverRegisterPage> {
  final _firestoreService = FirestoreService();
  final _authService = FirebaseAuthService();
  final _storageService = StorageService();
  final _mediaPicker = UniversalMediaPicker();
  final _verificationService = DriverRegistrationVerificationService();
  final _photoAnalysisService = DriverDocumentPhotoAnalysisService();

  int _currentStep = 0;
  final int _totalSteps = 5;

  // Form controllers
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _licenseController = TextEditingController();
  final _plateController = TextEditingController();
  final _vehicleBrandController = TextEditingController();
  final _vehicleColorController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  String? _serviceType;
  bool _acceptTerms = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  bool _showEmailField = false;
  bool _isSubmitting = false;

  // Vérifications réelles (voyants)
  DriverVerificationState _phoneVerification = DriverVerificationState.idle;
  String? _phoneVerificationMessage;
  DriverVerificationState _nameVerification = DriverVerificationState.idle;
  String? _nameVerificationMessage;
  DriverVerificationState _licenseVerification = DriverVerificationState.idle;
  String? _licenseVerificationMessage;
  DriverVerificationState _plateVerification = DriverVerificationState.idle;
  String? _plateVerificationMessage;

  Timer? _phoneDebounce;
  Timer? _licenseDebounce;
  Timer? _plateDebounce;

  // Image upload states
  XFile? _profilePhoto;
  Uint8List? _profilePhotoBytes;
  XFile? _identityCardPhoto;
  Uint8List? _identityCardPhotoBytes;
  XFile? _vehiclePhoto;
  Uint8List? _vehiclePhotoBytes;
  XFile? _licensePhoto;
  Uint8List? _licensePhotoBytes;
  String? _profilePhotoUrl;
  String? _identityCardPhotoUrl;
  String? _vehiclePhotoUrl;
  String? _licensePhotoUrl;
  bool _uploadingProfile = false;
  bool _uploadingIdentity = false;
  bool _uploadingVehicle = false;
  bool _uploadingLicense = false;

  final Map<String, DriverDocumentPhotoAnalysisResult?> _photoAnalysis = {};
  final Map<String, bool> _photoAnalyzing = {
    'profile': false,
    'identity': false,
    'license': false,
    'vehicle': false,
  };

  @override
  void initState() {
    super.initState();
    _firstNameController.addListener(_updateNameVerification);
    _lastNameController.addListener(_updateNameVerification);
    final oauthUser = _authService.getCurrentUser();
    final oauthEmail = oauthUser?.email?.trim();
    if (oauthUser != null &&
        !oauthUser.isAnonymous &&
        oauthEmail != null &&
        oauthEmail.isNotEmpty) {
      _emailController.text = oauthEmail;
    }
  }

  @override
  void dispose() {
    _phoneDebounce?.cancel();
    _licenseDebounce?.cancel();
    _plateDebounce?.cancel();
    _firstNameController.removeListener(_updateNameVerification);
    _lastNameController.removeListener(_updateNameVerification);
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _licenseController.dispose();
    _plateController.dispose();
    _vehicleBrandController.dispose();
    _vehicleColorController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  String _normalizePhone(String phone) =>
      _verificationService.normalizePhone(phone);

  void _updateNameVerification() {
    final first = _firstNameController.text.trim();
    final last = _lastNameController.text.trim();
    if (first.isEmpty && last.isEmpty) {
      setState(() {
        _nameVerification = DriverVerificationState.idle;
        _nameVerificationMessage = null;
      });
      return;
    }
    final valid = _verificationService.verifyIdentityNames(first, last);
    setState(() {
      _nameVerification = valid
          ? DriverVerificationState.valid
          : DriverVerificationState.invalid;
      _nameVerificationMessage = valid
          ? 'Identité conforme (prénom et nom renseignés).'
          : 'Prénom et nom requis (minimum 2 caractères chacun).';
    });
  }

  void _schedulePhoneCheck(String phone) {
    _phoneDebounce?.cancel();
    final normalized = _normalizePhone(phone);
    if (normalized.length < 8) {
      setState(() {
        _phoneVerification = DriverVerificationState.idle;
        _phoneVerificationMessage = null;
      });
      return;
    }
    setState(() {
      _phoneVerification = DriverVerificationState.checking;
      _phoneVerificationMessage = 'Contrôle du numéro sur la plateforme…';
    });
    _phoneDebounce = Timer(const Duration(milliseconds: 450), () {
      _checkPhone(normalized);
    });
  }

  Future<void> _checkPhone(String phone) async {
    final result = await _verificationService.verifyPhone(phone);
    if (!mounted) return;
    setState(() {
      if (result.isValid) {
        _phoneVerification = DriverVerificationState.valid;
      } else if (result.message.contains('connexion') ||
          result.message.contains('impossible')) {
        _phoneVerification = DriverVerificationState.error;
      } else {
        _phoneVerification = DriverVerificationState.invalid;
      }
      _phoneVerificationMessage = result.message;
    });
  }

  void _scheduleLicenseCheck(String license) {
    _licenseDebounce?.cancel();
    final normalized = _verificationService.normalizeLicense(license);
    if (normalized.length < 6) {
      setState(() {
        _licenseVerification = DriverVerificationState.idle;
        _licenseVerificationMessage = null;
      });
      return;
    }
    setState(() {
      _licenseVerification = DriverVerificationState.checking;
      _licenseVerificationMessage = 'Vérification du permis sur la plateforme…';
    });
    _licenseDebounce = Timer(const Duration(milliseconds: 450), () {
      _checkLicense(normalized);
    });
  }

  Future<void> _checkLicense(String license) async {
    final result = await _verificationService.verifyLicense(license);
    if (!mounted) return;
    setState(() {
      if (result.isValid) {
        _licenseVerification = DriverVerificationState.valid;
      } else if (result.message.contains('impossible')) {
        _licenseVerification = DriverVerificationState.error;
      } else {
        _licenseVerification = DriverVerificationState.invalid;
      }
      _licenseVerificationMessage = result.message;
    });
  }

  void _schedulePlateCheck(String plate) {
    _plateDebounce?.cancel();
    final normalized = _verificationService.normalizePlate(plate);
    if (normalized.length < 5) {
      setState(() {
        _plateVerification = DriverVerificationState.idle;
        _plateVerificationMessage = null;
      });
      return;
    }
    setState(() {
      _plateVerification = DriverVerificationState.checking;
      _plateVerificationMessage = 'Vérification de la plaque sur la plateforme…';
    });
    _plateDebounce = Timer(const Duration(milliseconds: 450), () {
      _checkPlate(normalized);
    });
  }

  Future<void> _checkPlate(String plate) async {
    final result = await _verificationService.verifyPlate(plate);
    if (!mounted) return;
    setState(() {
      if (result.isValid) {
        _plateVerification = DriverVerificationState.valid;
      } else if (result.message.contains('impossible')) {
        _plateVerification = DriverVerificationState.error;
      } else {
        _plateVerification = DriverVerificationState.invalid;
      }
      _plateVerificationMessage = result.message;
    });
  }

  bool get _hasProfilePhoto =>
      _profilePhoto != null || (_profilePhotoUrl?.isNotEmpty ?? false);

  bool get _hasIdentityPhoto =>
      _identityCardPhoto != null ||
      (_identityCardPhotoUrl?.isNotEmpty ?? false);

  bool get _hasLicensePhoto =>
      _licensePhoto != null || (_licensePhotoUrl?.isNotEmpty ?? false);

  bool get _hasVehiclePhoto =>
      _vehiclePhoto != null || (_vehiclePhotoUrl?.isNotEmpty ?? false);

  get file => null;

  DriverDocumentPhotoType _photoTypeFromKey(String type) {
    switch (type) {
      case 'profile':
        return DriverDocumentPhotoType.profile;
      case 'identity':
        return DriverDocumentPhotoType.identityCard;
      case 'license':
        return DriverDocumentPhotoType.license;
      default:
        return DriverDocumentPhotoType.vehicle;
    }
  }

  Future<void> _analyzePhoto(
    Uint8List bytes,
    String type, {
    String? nativeFilePath,
  }) async {
    setState(() => _photoAnalyzing[type] = true);
    try {
      final result = await _photoAnalysisService.analyze(
        bytes,
        _photoTypeFromKey(type),
        nativeFilePath: nativeFilePath,
      );
      if (mounted) {
        setState(() {
          _photoAnalysis[type] = result;
          _photoAnalyzing[type] = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _photoAnalysis[type] =
              DriverDocumentPhotoAnalysisResult.unavailable(
            _photoTypeFromKey(type),
            'Analyse indisponible — validation manuelle admin.',
          );
          _photoAnalyzing[type] = false;
        });
      }
    }
  }

  DriverVerificationState _photoAnalysisState(String type) {
    if (_photoAnalyzing[type] == true) {
      return DriverVerificationState.checking;
    }
    final result = _photoAnalysis[type];
    if (result == null) {
      return DriverVerificationState.idle;
    }
    if (result.level == DriverPhotoAnalysisLevel.unavailable) {
      return DriverVerificationState.error;
    }
    if (result.looksValid) {
      return DriverVerificationState.valid;
    }
    return DriverVerificationState.invalid;
  }

  String _photoAnalysisHint(String type) {
    if (_photoAnalyzing[type] == true) {
      return 'Analyse qualité et lisibilité en cours…';
    }
    final result = _photoAnalysis[type];
    if (result == null) {
      return 'Galerie ou caméra — la photo sera analysée puis envoyée sur ImgBB.';
    }
    final scorePart = result.score > 0 ? ' Score ${result.score}/100.' : '';
    if (result.warnings.isNotEmpty) {
      return '${result.summary}$scorePart ${result.warnings.first}';
    }
    return '${result.summary}$scorePart';
  }

  Future<void> _pickAndUploadImage(ImageSource source, String type) async {
    try {
      final picked = await _mediaPicker.pick(source);
      if (picked == null) return;

      final image = picked.uploadFile;
      final bytes = picked.bytes;

      setState(() {
        _photoAnalysis.remove(type);
        _photoAnalyzing[type] = true;
        if (type == 'profile') {
          _profilePhoto = image;
          _profilePhotoBytes = bytes;
          _uploadingProfile = true;
        } else if (type == 'identity') {
          _identityCardPhoto = image;
          _identityCardPhotoBytes = bytes;
          _uploadingIdentity = true;
        } else if (type == 'vehicle') {
          _vehiclePhoto = image;
          _vehiclePhotoBytes = bytes;
          _uploadingVehicle = true;
        } else if (type == 'license') {
          _licensePhoto = image;
          _licensePhotoBytes = bytes;
          _uploadingLicense = true;
        }
      });

      final tempId = DateTime.now().millisecondsSinceEpoch.toString();
      late final String path;
      if (type == 'profile') {
        path = 'drivers/temp/$tempId/profile.jpg';
      } else if (type == 'identity') {
        path = 'drivers/temp/$tempId/identity_card.jpg';
      } else if (type == 'vehicle') {
        path = 'drivers/temp/$tempId/vehicle.jpg';
      } else {
        path = 'drivers/temp/$tempId/license.jpg';
      }

      final analysisFuture = _analyzePhoto(
        bytes,
        type,
        nativeFilePath: kIsWeb ? null : picked.nativeFilePath,
      );
      final uploadFuture = _storageService.uploadXFile(image, path);
      final results = await Future.wait([analysisFuture, uploadFuture]);
      final url = results[1] as String;

      if (mounted) {
        setState(() {
          if (type == 'profile') {
            _profilePhotoUrl = url;
            _uploadingProfile = false;
          } else if (type == 'identity') {
            _identityCardPhotoUrl = url;
            _uploadingIdentity = false;
          } else if (type == 'vehicle') {
            _vehiclePhotoUrl = url;
            _uploadingVehicle = false;
          } else if (type == 'license') {
            _licensePhotoUrl = url;
            _uploadingLicense = false;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _photoAnalysis[type]?.looksValid == false
                  ? 'Photo enregistrée — qualité à améliorer si possible (validation admin).'
                  : 'Photo analysée et enregistrée avec succès',
            ),
            backgroundColor: _photoAnalysis[type]?.looksValid == false
                ? AppTheme.primaryOrange
                : AppTheme.primaryGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (type == 'profile') {
            _profilePhoto = null;
            _profilePhotoBytes = null;
            _uploadingProfile = false;
            _photoAnalyzing[type] = false;
          } else if (type == 'identity') {
            _identityCardPhoto = null;
            _identityCardPhotoBytes = null;
            _uploadingIdentity = false;
            _photoAnalyzing[type] = false;
          } else if (type == 'vehicle') {
            _uploadingVehicle = false;
            _vehiclePhoto = null;
            _vehiclePhotoBytes = null;
            _photoAnalyzing[type] = false;
          } else if (type == 'license') {
            _uploadingLicense = false;
            _licensePhoto = null;
            _licensePhotoBytes = null;
            _photoAnalyzing[type] = false;
          }
          _photoAnalysis.remove(type);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur upload: ${e.toString()}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Widget _buildImageUploadWidget(
    String type,
    String label, {
    required Uint8List? bytes,
    required String? url,
    required bool uploading,
    bool required = false,
  }) {
    final displayLabel = required ? '$label *' : label;
    final isBusy = uploading || (_photoAnalyzing[type] ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayLabel,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (bytes != null || url != null)
          Container(
            height: 150,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: bytes != null
                  ? Image.memory(bytes, fit: BoxFit.cover)
                  : url != null
                      ? CachedNetworkImage(
                          imageUrl: url,
                          fit: BoxFit.cover,
                          memCacheWidth: 400,
                          memCacheHeight: 300,
                          placeholder: (_, __) => const Center(
                              child: Icon(Icons.image, color: Colors.grey)),
                          errorWidget: (_, __, ___) => const Center(
                              child:
                                  Icon(Icons.broken_image, color: Colors.grey)),
                        )
                      : const SizedBox(),
            ),
          )
        else
          Container(
            height: 150,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(
                  color: Colors.grey.shade300, style: BorderStyle.solid),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Icon(Icons.image, size: 48, color: Colors.grey),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: isBusy
                    ? null
                    : () => _pickAndUploadImage(ImageSource.gallery, type),
                icon: isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_library),
                label: Text(isBusy ? 'Traitement…' : 'Galerie'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: isBusy
                    ? null
                    : () => _pickAndUploadImage(ImageSource.camera, type),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Caméra'),
              ),
            ),
          ],
        ),
        if (file != null || url != null) ...[
          const SizedBox(height: 10),
          DriverVerificationIndicator(
            state: _photoAnalysisState(type),
            message: _photoAnalysisHint(type),
            idleHint:
                'Analyse qualité en cours ou en attente après capture.',
          ),
          if (_photoAnalysis[type]?.looksValid == false)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Vous pouvez continuer : l\'équipe admin validera manuellement.',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: AppTheme.grey600,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ],
    );
  }

  bool _validateStep(int step) {
    switch (step) {
      case 0:
        if (_nameVerification != DriverVerificationState.valid) {
          _updateNameVerification();
          return false;
        }
        final phone = _normalizePhone(_phoneController.text);
        if (phone.length != 8 ||
            _phoneVerification != DriverVerificationState.valid) {
          if (phone.length == 8 &&
              _phoneVerification != DriverVerificationState.checking) {
            _checkPhone(phone);
          }
          return false;
        }
        if (!_hasProfilePhoto || !_hasIdentityPhoto) {
          return false;
        }
        if (_uploadingProfile || _uploadingIdentity) {
          return false;
        }
        return true;
      case 1:
        return _licenseController.text.trim().length >= 6 &&
            _licenseVerification == DriverVerificationState.valid &&
            _hasLicensePhoto &&
            !_uploadingLicense;
      case 2:
        return _plateController.text.trim().length >= 5 &&
            _plateVerification == DriverVerificationState.valid &&
            _serviceType != null &&
            _vehicleBrandController.text.trim().isNotEmpty &&
            _hasVehiclePhoto &&
            !_uploadingVehicle;
      case 3:
        final pin = _pinController.text.trim();
        final confirmPin = _confirmPinController.text.trim();
        return LocalPasswordHelper.validate(pin) == null &&
            pin == confirmPin;
      case 4:
        return _acceptTerms;
      default:
        return false;
    }
  }

  Future<void> _submitForm() async {
    if (!_validateStep(4)) {
      setState(() => _currentStep = 4);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await _firestoreService.ensureAnonymousAuth();

      final normalizedPhone = _normalizePhone(_phoneController.text);
      final pinHash = _authService.hashPin(_pinController.text);

      String? pendingFirebaseUid;
      String? pendingFirebaseEmail;
      final oauthUser = _authService.getCurrentUser();
      if (oauthUser != null && !oauthUser.isAnonymous) {
        pendingFirebaseUid = oauthUser.uid;
        pendingFirebaseEmail = oauthUser.email;
      }

      final tempDriverId =
          'DR${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}${normalizedPhone.substring(0, 3)}';

      String? finalProfileUrl = _profilePhotoUrl;
      String? finalIdentityUrl = _identityCardPhotoUrl;
      String? finalVehicleUrl = _vehiclePhotoUrl;
      String? finalLicenseUrl = _licensePhotoUrl;

      if (_profilePhoto != null && _profilePhotoUrl == null) {
        finalProfileUrl = await _storageService.uploadXFile(
            _profilePhoto!, 'drivers/$tempDriverId/profile.jpg');
      }
      if (_identityCardPhoto != null && _identityCardPhotoUrl == null) {
        finalIdentityUrl = await _storageService.uploadXFile(
            _identityCardPhoto!, 'drivers/$tempDriverId/identity_card.jpg');
      }
      if (_vehiclePhoto != null && _vehiclePhotoUrl == null) {
        finalVehicleUrl = await _storageService.uploadXFile(
            _vehiclePhoto!, 'drivers/$tempDriverId/vehicle.jpg');
      }
      if (_licensePhoto != null && _licensePhotoUrl == null) {
        finalLicenseUrl = await _storageService.uploadXFile(
            _licensePhoto!, 'drivers/$tempDriverId/license.jpg');
      }

      final photoAnalysisReport =
          DriverDocumentPhotoAnalysisService.buildReport({
        DriverDocumentPhotoType.profile: _photoAnalysis['profile'],
        DriverDocumentPhotoType.identityCard: _photoAnalysis['identity'],
        DriverDocumentPhotoType.license: _photoAnalysis['license'],
        DriverDocumentPhotoType.vehicle: _photoAnalysis['vehicle'],
      });

      final draft = DriverRegisterDraft(
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        phone: normalizedPhone,
        license: _licenseController.text.trim(),
        plate: _plateController.text.trim(),
        serviceType: _serviceType!,
        vehicleBrand: _vehicleBrandController.text.trim(),
        pinHash: pinHash,
        locationSharingAccepted: _acceptTerms,
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim().toLowerCase(),
        vehicleColor: _vehicleColorController.text.trim().isEmpty
            ? null
            : _vehicleColorController.text.trim(),
        profilePhotoUrl: finalProfileUrl!,
        identityCardPhotoUrl: finalIdentityUrl!,
        vehiclePhotoUrl: finalVehicleUrl!,
        licensePhotoUrl: finalLicenseUrl!,
        photoAnalysisReport: photoAnalysisReport,
        pendingFirebaseUid: pendingFirebaseUid,
        pendingFirebaseEmail: pendingFirebaseEmail,
      );

      final result = await _authService.sendPhoneOtp(draft.phone);
      if (!mounted) return;

      if (result.autoCredential != null) {
        await _authService.signInWithPhoneCredential(result.autoCredential!);
        if (!mounted) return;
        context.push(
          '/driver-register-otp',
          extra: DriverRegisterOtpArgs(
            draft: draft,
            autoVerified: true,
          ),
        );
        return;
      }

      final verificationId = result.verificationId;
      if (verificationId == null || verificationId.isEmpty) {
        throw Exception(
          'Impossible d\'envoyer le SMS. Vérifiez votre numéro et réessayez.',
        );
      }

      context.push(
        '/driver-register-otp',
        extra: DriverRegisterOtpArgs(
          draft: draft,
          verificationId: verificationId,
          resendToken: result.resendToken,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppErrorHelper.showError(
        context,
        message: AppErrorHelper.userMessageFromException(
          e,
          'Erreur lors de l\'envoi du code SMS',
        ),
        onRetry: () => _submitForm(),
        showContactSupport: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Header avec logo
            _buildHeader(context),

            // Contenu
            Expanded(
              child: LayoutBuilder(
                builder: (context, _) {
                  final horizontalPadding =
                      ResponsiveHelper.horizontalPadding(context);
                  final verticalPadding =
                      ResponsiveHelper.verticalPadding(context);
                  final safeAreaBottom = MediaQuery.of(context).padding.bottom;
                  final extraBottomPadding =
                      ResponsiveHelper.isVerySmallScreen(context)
                          ? 48.0
                          : ResponsiveHelper.isSmallScreen(context)
                              ? 56.0
                              : 64.0;

                  return SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      left: horizontalPadding,
                      right: horizontalPadding,
                      top: verticalPadding * 1.2,
                      bottom: safeAreaBottom + extraBottomPadding,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Progress indicator
                        _buildProgressIndicator(),
                        SizedBox(height: verticalPadding * 1.5),

                        // Step content
                        _buildStepContent(),
                        SizedBox(height: verticalPadding * 1.5),

                        // Navigation buttons
                        _buildNavigationButtons(),
                        SizedBox(height: extraBottomPadding * 0.5),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final titleSize = ResponsiveHelper.titleFontSize(context);
        final iconSize = ResponsiveHelper.iconSize(context);

        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding * 1.2,
            horizontalPadding,
            verticalPadding * 0.8,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back,
                    color: Theme.of(context).colorScheme.onSurface, size: iconSize),
                onPressed: () => AppNavigationHelper.openDriverLogin(context),
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              const Spacer(),
              Text(
                'DREBA',
                style: GoogleFonts.poppins(
                  fontSize: titleSize * 1.1,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                  letterSpacing: -1,
                  height: 1.2,
                ),
              ),
              const Spacer(),
              SizedBox(width: iconSize + horizontalPadding * 0.6),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProgressIndicator() {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final subtitleSize = ResponsiveHelper.subtitleFontSize(context);
        final bodySize = ResponsiveHelper.bodyFontSize(context);

        return Container(
          padding: EdgeInsets.all(horizontalPadding * 1.2),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Progression de l\'inscription',
                    style: GoogleFonts.poppins(
                      fontSize: subtitleSize,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    'Étape ${_currentStep + 1}/$_totalSteps',
                    style: GoogleFonts.poppins(
                      fontSize: bodySize * 1.05,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryGreen,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              SizedBox(height: verticalPadding * 0.75),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (_currentStep + 1) / _totalSteps,
                  backgroundColor: AppTheme.grey200,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(AppTheme.primaryOrange),
                  minHeight:
                      ResponsiveHelper.isVerySmallScreen(context) ? 6 : 8,
                ),
              ),
              SizedBox(height: verticalPadding),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(_totalSteps, (index) {
                  return _buildStepIndicator(index);
                }),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStepIndicator(int index) {
    final isActive = index == _currentStep;
    final isCompleted = index < _currentStep;

    return Expanded(
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 2,
              color: isCompleted || isActive
                  ? AppTheme.primaryOrange
                  : AppTheme.grey300,
            ),
          ),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCompleted || isActive
                  ? AppTheme.primaryOrange
                  : AppTheme.grey300,
            ),
            child: Center(
              child: isCompleted
                  ? Icon(Icons.check, color: Theme.of(context).colorScheme.onPrimary, size: 20)
                  : Text(
                      '${index + 1}',
                      style: GoogleFonts.poppins(
                        color: isActive ? Theme.of(context).colorScheme.onPrimary : AppTheme.grey600,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
          if (index < _totalSteps - 1)
            Expanded(
              child: Container(
                height: 2,
                color: isCompleted ? AppTheme.primaryGreen : AppTheme.grey300,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildStep1();
      case 1:
        return _buildStep2();
      case 2:
        return _buildStep3();
      case 3:
        return _buildStep4();
      case 4:
        return _buildStep5();
      default:
        return const SizedBox();
    }
  }

  Widget _buildStep1() {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Padding(
            padding: EdgeInsets.all(padding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            AppTheme.primaryOrange,
                            AppTheme.primaryGreenDark,
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '1',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Informations personnelles',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Vos coordonnées de base',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _firstNameController,
                        decoration: const InputDecoration(
                          labelText: 'Prénom *',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _lastNameController,
                        decoration: const InputDecoration(
                          labelText: 'Nom *',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_showEmailField)
                  TextFormField(
                    controller: _emailController,
                    decoration: const InputDecoration(
                      labelText: 'Adresse email (optionnel)',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _showEmailField = true),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Ajouter un email (optionnel)'),
                    ),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Numéro de téléphone Niger *',
                    border: OutlineInputBorder(),
                    prefixText: '+227 ',
                  ),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                  onChanged: _schedulePhoneCheck,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.primaryOrange.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.sms_outlined,
                        size: 18,
                        color: AppTheme.primaryOrange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          OtpSmsConfig.smsPreviewHint,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: AppTheme.grey600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                DriverVerificationIndicator(
                  state: _nameVerification,
                  message: _nameVerificationMessage,
                  idleHint:
                      'Saisissez prénom et nom pour vérifier votre identité.',
                ),
                const SizedBox(height: 8),
                DriverVerificationIndicator(
                  state: _phoneVerification,
                  message: _phoneVerificationMessage,
                  idleHint:
                      'Saisissez 8 chiffres pour vérifier la disponibilité du numéro.',
                ),
                const SizedBox(height: 24),
                _buildImageUploadWidget(
                  'profile',
                  'Photo du chauffeur (visage visible)',
                  bytes: _profilePhotoBytes,
                  url: _profilePhotoUrl,
                  uploading: _uploadingProfile,
                  required: true,
                ),
                const SizedBox(height: 20),
                _buildImageUploadWidget(
                  'identity',
                  'Photo de la carte d\'identité nationale',
                  bytes: _identityCardPhotoBytes,
                  url: _identityCardPhotoUrl,
                  uploading: _uploadingIdentity,
                  required: true,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Photos obligatoires pour la sécurité des passagers.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStep2() {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Padding(
            padding: EdgeInsets.all(padding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppTheme.accentGold, AppTheme.primaryGreenDark],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '2',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Permis de conduire',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Votre numéro de permis nigérien',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _licenseController,
                  decoration: const InputDecoration(
                    labelText: 'Numéro de permis nigérien *',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onChanged: _scheduleLicenseCheck,
                ),
                const SizedBox(height: 8),
                DriverVerificationIndicator(
                  state: _licenseVerification,
                  message: _licenseVerificationMessage,
                  idleHint:
                      'Saisissez le numéro de permis pour vérifier son unicité.',
                ),
                const SizedBox(height: 24),
                _buildImageUploadWidget(
                  'license',
                  'Scan du permis de conduire',
                  bytes: _licensePhotoBytes,
                  url: _licensePhotoUrl,
                  uploading: _uploadingLicense,
                  required: true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStep3() {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Padding(
            padding: EdgeInsets.all(padding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.accentGold,
                            AppTheme.primaryYellow
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '3',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Informations véhicule',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Détails de votre véhicule',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _plateController,
                  decoration: const InputDecoration(
                    labelText: 'Plaque d\'immatriculation *',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onChanged: _schedulePlateCheck,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Format: 43A 36A.82',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                DriverVerificationIndicator(
                  state: _plateVerification,
                  message: _plateVerificationMessage,
                  idleHint:
                      'Saisissez la plaque pour vérifier sa disponibilité.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _serviceType,
                  decoration: const InputDecoration(
                    labelText: 'Type de service *',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'SIMPLE', child: Text('Taxi Simple')),
                    DropdownMenuItem(
                        value: 'STANDARD', child: Text('Taxi Standard')),
                    DropdownMenuItem(value: 'VIP', child: Text('Taxi VIP')),
                  ],
                  onChanged: (value) {
                    setState(() => _serviceType = value);
                  },
                ),
                if (_serviceType != null && _serviceType != 'SIMPLE') ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _vehicleColorController,
                    decoration: const InputDecoration(
                      labelText: 'Couleur (optionnel)',
                      border: OutlineInputBorder(),
                      hintText: 'Ex: Noir',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  controller: _vehicleBrandController,
                  decoration: const InputDecoration(
                    labelText: 'Marque et modèle *',
                    border: OutlineInputBorder(),
                    hintText: 'Ex: Toyota Corolla',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 24),
                _buildImageUploadWidget(
                  'vehicle',
                  'Photo du véhicule (plaque visible si possible)',
                  bytes: _vehiclePhotoBytes,
                  url: _vehiclePhotoUrl,
                  uploading: _uploadingVehicle,
                  required: true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStep4() {
    final pinMatch = _pinController.text.isNotEmpty &&
        _confirmPinController.text.isNotEmpty &&
        _pinController.text == _confirmPinController.text;

    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Padding(
            padding: EdgeInsets.all(padding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            AppTheme.accentGold,
                            AppTheme.primaryGreenDark,
                          ],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '4',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sécurité du compte',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Créez votre mot de passe',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _pinController,
                  decoration: InputDecoration(
                    labelText: 'Créer un mot de passe',
                    hintText: LocalPasswordHelper.hintText(),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePin ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() => _obscurePin = !_obscurePin);
                      },
                    ),
                  ),
                  obscureText: _obscurePin,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmPinController,
                  decoration: InputDecoration(
                    labelText: 'Confirmer votre mot de passe',
                    hintText: LocalPasswordHelper.hintText(),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPin
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(
                            () => _obscureConfirmPin = !_obscureConfirmPin);
                      },
                    ),
                    errorText: _confirmPinController.text.isNotEmpty &&
                            _pinController.text != _confirmPinController.text
                        ? 'Les mots de passe ne correspondent pas'
                        : null,
                  ),
                  obscureText: _obscureConfirmPin,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                  onChanged: (_) => setState(() {}),
                ),
                if (pinMatch && _pinController.text.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle,
                            color: AppTheme.primaryOrange, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'Les mots de passe correspondent',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.primaryOrange),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStep5() {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Padding(
            padding: EdgeInsets.all(padding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppTheme.accentGold, AppTheme.primaryGreenDark],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '5',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Conditions d\'utilisation',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Dernière étape avant la vérification SMS',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                        left:
                            BorderSide(color: AppTheme.accentGold, width: 4)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Important',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.accentGold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Pour devenir chauffeur Taxi DREBA, vous devez accepter nos conditions d\'utilisation, notamment le partage de votre localisation en temps réel pour la gestion de la flotte.',
                        style: TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  title: const Text(
                    'J\'accepte les conditions d\'utilisation et autorise Taxi DREBA à suivre ma localisation en temps réel. *',
                    style: TextStyle(fontSize: 14),
                  ),
                  value: _acceptTerms,
                  onChanged: (value) {
                    setState(() => _acceptTerms = value ?? false);
                  },
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavigationButtons() {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final bodySize = ResponsiveHelper.bodyFontSize(context);

        return SafeArea(
          top: false,
          child: Row(
            children: [
              if (_currentStep > 0)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() => _currentStep--);
                    },
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppTheme.grey300, width: 1.5),
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      padding: EdgeInsets.symmetric(vertical: verticalPadding),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(borderRadius * 0.75),
                      ),
                    ),
                    child: Text(
                      'Précédent',
                      style: GoogleFonts.poppins(
                        fontSize: bodySize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (_currentStep > 0) SizedBox(width: horizontalPadding * 0.75),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_currentStep >= _totalSteps - 1) ...[
                      const RecaptchaWebHint(),
                      const SizedBox(height: 8),
                    ],
                    ElevatedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () {
                          if (_currentStep < _totalSteps - 1) {
                            if (_validateStep(_currentStep)) {
                              setState(() => _currentStep++);
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Veuillez compléter tous les champs requis',
                                    style: GoogleFonts.poppins(),
                                  ),
                                  backgroundColor: AppTheme.errorRed,
                                ),
                              );
                            }
                          } else {
                            _submitForm();
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    padding: EdgeInsets.symmetric(vertical: verticalPadding),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(borderRadius * 0.75),
                    ),
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Theme.of(context).colorScheme.onPrimary),
                          ),
                        )
                      : Text(
                          _currentStep < _totalSteps - 1
                              ? 'Suivant'
                              : 'Continuer — vérifier mon numéro',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
