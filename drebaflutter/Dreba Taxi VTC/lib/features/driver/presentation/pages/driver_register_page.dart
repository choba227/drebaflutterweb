import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

class DriverRegisterPage extends StatefulWidget {
  const DriverRegisterPage({super.key});

  @override
  State<DriverRegisterPage> createState() => _DriverRegisterPageState();
}

class _DriverRegisterPageState extends State<DriverRegisterPage> {
  final _firestoreService = FirestoreService();
  final _storageService = StorageService();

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
  bool _isSubmitting = false;

  // Validation states
  bool _licenseChecking = false;
  bool _licenseAvailable = false;
  String? _licenseError;
  bool _plateChecking = false;
  bool _plateAvailable = false;
  String? _plateError;
  bool _phoneError = false;

  // Image upload states
  File? _profilePhoto;
  File? _vehiclePhoto;
  File? _licensePhoto;
  String? _profilePhotoUrl;
  String? _vehiclePhotoUrl;
  String? _licensePhotoUrl;
  bool _uploadingVehicle = false;
  bool _uploadingLicense = false;

  @override
  void dispose() {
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

  String _hashPin(String pin) {
    final bytes = utf8.encode(pin);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 11 && digits.startsWith('227')) {
      return digits.substring(3);
    }
    if (digits.length == 8) {
      return digits;
    }
    return digits.length > 8 ? digits.substring(digits.length - 8) : digits;
  }

  Future<void> _checkLicense(String license) async {
    if (license.length < 6) {
      setState(() {
        _licenseChecking = false;
        _licenseAvailable = false;
        _licenseError = null;
      });
      return;
    }

    setState(() {
      _licenseChecking = true;
      _licenseAvailable = false;
      _licenseError = null;
    });

    try {
      // Simulate check - in real app, query Firestore
      await Future.delayed(const Duration(milliseconds: 500));
      // For now, assume available if length >= 6
      setState(() {
        _licenseChecking = false;
        _licenseAvailable = true;
        _licenseError = null;
      });
    } catch (e) {
      setState(() {
        _licenseChecking = false;
        _licenseAvailable = false;
        _licenseError = 'Erreur de vérification';
      });
    }
  }

  Future<void> _pickAndUploadImage(ImageSource source, String type) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null) return;

      final file = File(image.path);

      // Générer un ID temporaire pour le chemin
      final tempId = DateTime.now().millisecondsSinceEpoch.toString();
      String path;
      String? url;

      setState(() {
        if (type == 'profile') {
          _profilePhoto = file;
        } else if (type == 'vehicle') {
          _vehiclePhoto = file;
          _uploadingVehicle = true;
        } else if (type == 'license') {
          _licensePhoto = file;
          _uploadingLicense = true;
        }
      });

      if (type == 'profile') {
        path = 'drivers/temp/$tempId/profile.jpg';
      } else if (type == 'vehicle') {
        path = 'drivers/temp/$tempId/vehicle.jpg';
      } else {
        path = 'drivers/temp/$tempId/license.jpg';
      }

      url = await _storageService.uploadImage(file, path);

      if (mounted) {
        setState(() {
          if (type == 'profile') {
            _profilePhotoUrl = url;
          } else if (type == 'vehicle') {
            _vehiclePhotoUrl = url;
            _uploadingVehicle = false;
          } else if (type == 'license') {
            _licensePhotoUrl = url;
            _uploadingLicense = false;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image uploadée avec succès'),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (type == 'profile') {
            _profilePhoto = null;
          } else if (type == 'vehicle') {
            _uploadingVehicle = false;
            _vehiclePhoto = null;
          } else if (type == 'license') {
            _uploadingLicense = false;
            _licensePhoto = null;
          }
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
      String type, String label, File? file, String? url, bool uploading) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (file != null || url != null)
          Container(
            height: 150,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: file != null
                  ? Image.file(file, fit: BoxFit.cover)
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
                onPressed: uploading
                    ? null
                    : () => _pickAndUploadImage(ImageSource.gallery, type),
                icon: uploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_library),
                label: Text(uploading ? 'Upload...' : 'Galerie'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: uploading
                    ? null
                    : () => _pickAndUploadImage(ImageSource.camera, type),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Caméra'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _checkPlate(String plate) async {
    if (plate.length < 5) {
      setState(() {
        _plateChecking = false;
        _plateAvailable = false;
        _plateError = null;
      });
      return;
    }

    setState(() {
      _plateChecking = true;
      _plateAvailable = false;
      _plateError = null;
    });

    try {
      await Future.delayed(const Duration(milliseconds: 500));
      setState(() {
        _plateChecking = false;
        _plateAvailable = true;
        _plateError = null;
      });
    } catch (e) {
      setState(() {
        _plateChecking = false;
        _plateAvailable = false;
        _plateError = 'Erreur de vérification';
      });
    }
  }

  bool _validateStep(int step) {
    switch (step) {
      case 0:
        if (_firstNameController.text.trim().isEmpty ||
            _lastNameController.text.trim().isEmpty) {
          return false;
        }
        final phone = _normalizePhone(_phoneController.text);
        if (phone.length != 8) {
          setState(() => _phoneError = true);
          return false;
        }
        setState(() => _phoneError = false);
        return true;
      case 1:
        return _licenseController.text.trim().length >= 6 && _licenseAvailable;
      case 2:
        return _plateController.text.trim().length >= 5 &&
            _plateAvailable &&
            _serviceType != null &&
            _vehicleBrandController.text.trim().isNotEmpty;
      case 3:
        final pin = _pinController.text;
        final confirmPin = _confirmPinController.text;
        return pin.length >= 4 &&
            pin.length <= 6 &&
            pin == confirmPin &&
            RegExp(r'^[0-9]+$').hasMatch(pin);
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
      // Connexion anonyme Firebase pour que Storage (photos) et Firestore acceptent les requêtes
      await _firestoreService.ensureAnonymousAuth();

      final normalizedPhone = _normalizePhone(_phoneController.text);
      final pinHash = _hashPin(_pinController.text);

      // Générer l'ID du driver d'abord pour le chemin final
      final tempDriverId =
          'DR${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}${normalizedPhone.substring(0, 3)}';

      // Uploader les images vers le dossier final du driver si elles existent
      String? finalProfileUrl = _profilePhotoUrl;
      String? finalVehicleUrl = _vehiclePhotoUrl;
      String? finalLicenseUrl = _licensePhotoUrl;

      if (_profilePhoto != null && _profilePhotoUrl == null) {
        try {
          finalProfileUrl = await _storageService.uploadImage(
              _profilePhoto!, 'drivers/$tempDriverId/profile.jpg');
        } catch (e) {
          debugPrint('Erreur upload photo profil: $e');
        }
      }
      if (_vehiclePhoto != null && _vehiclePhotoUrl == null) {
        try {
          finalVehicleUrl = await _storageService.uploadImage(
              _vehiclePhoto!, 'drivers/$tempDriverId/vehicle.jpg');
        } catch (e) {
          debugPrint('Erreur upload photo véhicule: $e');
        }
      }
      if (_licensePhoto != null && _licensePhotoUrl == null) {
        try {
          finalLicenseUrl = await _storageService.uploadImage(
              _licensePhoto!, 'drivers/$tempDriverId/license.jpg');
        } catch (e) {
          debugPrint('Erreur upload photo permis: $e');
        }
      }

      final driverId = await _firestoreService.registerDriver(
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        phone: normalizedPhone,
        license: _licenseController.text.trim().toUpperCase(),
        plate: _plateController.text.trim().toUpperCase(),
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
        profilePhotoUrl: finalProfileUrl,
        vehiclePhotoUrl: finalVehicleUrl,
        licensePhotoUrl: finalLicenseUrl,
      );

      if (!mounted) return;

      // Sauvegarder la session du chauffeur
      final driverName =
          '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}';
      await SessionService.setDriverSession(
        driverId: driverId,
        phoneE164: normalizedPhone,
        name: driverName,
        serviceType: _serviceType!,
      );

      if (mounted) {
        await AppAnalyticsService.logSignUp(method: 'phone');
        await AppAnalyticsService.setUserRole('driver');
      }

      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Inscription réussie !'),
            content: Text(
              'Bienvenue chez Taxi DREBA !\n\nVotre ID chauffeur : $driverId\n\nVotre demande est en attente d\'approbation. Vous serez redirigé vers le tableau de bord.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.go('/driver-dashboard');
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppErrorHelper.showError(
        context,
        message: AppErrorHelper.userMessageFromException(e, 'Erreur lors de l\'inscription'),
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
                onPressed: () => context.go('/driver-login'),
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
                TextFormField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                    labelText: 'Adresse email (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  decoration: InputDecoration(
                    labelText: 'Numéro de téléphone Niger *',
                    border: const OutlineInputBorder(),
                    prefixText: '+227 ',
                    errorText: _phoneError ? '8 chiffres requis' : null,
                  ),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '8 chiffres requis',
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
                  decoration: InputDecoration(
                    labelText: 'Numéro de permis nigérien *',
                    border: const OutlineInputBorder(),
                    suffixIcon: _licenseChecking
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : _licenseAvailable
                            ? const Icon(Icons.check_circle,
                                color: AppTheme.primaryOrange)
                            : null,
                    errorText: _licenseError,
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (value) {
                    if (value.length >= 6) {
                      _checkLicense(value);
                    } else {
                      setState(() {
                        _licenseChecking = false;
                        _licenseAvailable = false;
                        _licenseError = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Minimum 6 caractères',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                if (_licenseAvailable && !_licenseChecking)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle,
                            color: AppTheme.primaryOrange, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'Ce numéro de permis est disponible',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.primaryOrange),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),
                _buildImageUploadWidget(
                  'license',
                  'Scan du permis de conduire (optionnel)',
                  _licensePhoto,
                  _licensePhotoUrl,
                  _uploadingLicense,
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
                  decoration: InputDecoration(
                    labelText: 'Plaque d\'immatriculation *',
                    border: const OutlineInputBorder(),
                    suffixIcon: _plateChecking
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : _plateAvailable
                            ? const Icon(Icons.check_circle,
                                color: AppTheme.primaryOrange)
                            : null,
                    errorText: _plateError,
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (value) {
                    if (value.length >= 5) {
                      _checkPlate(value);
                    } else {
                      setState(() {
                        _plateChecking = false;
                        _plateAvailable = false;
                        _plateError = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Format: 43A 36A.82',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                if (_plateAvailable && !_plateChecking)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle,
                            color: AppTheme.primaryOrange, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'Cette plaque est disponible',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.primaryOrange),
                        ),
                      ],
                    ),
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
                  'Photo du véhicule (optionnel)',
                  _vehiclePhoto,
                  _vehiclePhotoUrl,
                  _uploadingVehicle,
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
                            'Créez votre code PIN',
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
                    labelText: 'Code PIN (4-6 chiffres) *',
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
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Entre 4 et 6 chiffres',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmPinController,
                  decoration: InputDecoration(
                    labelText: 'Confirmez le code PIN *',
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
                        ? 'Les codes PIN ne correspondent pas'
                        : null,
                  ),
                  obscureText: _obscureConfirmPin,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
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
                          'Les codes PIN correspondent',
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
                            'Dernière étape avant l\'inscription',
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
                child: ElevatedButton(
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
                              : 'S\'inscrire',
                          style: GoogleFonts.poppins(
                            fontSize: bodySize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
