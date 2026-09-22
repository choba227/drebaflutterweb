import 'dart:async';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/session_logout_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/universal_media_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/profile_phone_link_helper.dart';
import '../../../auth/presentation/widgets/profile_password_setup_card.dart';
import '../../../../core/utils/responsive_helper.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class DriverProfileEditPage extends StatefulWidget {
  const DriverProfileEditPage({
    super.key,
    this.requiredCompletion = false,
    this.setupPassword = false,
  });

  /// Ouverture depuis la connexion : le chauffeur doit compléter tél, nom, permis, plaque.
  final bool requiredCompletion;
  final bool setupPassword;

  @override
  State<DriverProfileEditPage> createState() => _DriverProfileEditPageState();
}

class _DriverProfileEditPageState extends State<DriverProfileEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _firestoreService = FirestoreService();
  final _storageService = StorageService();
  final _mediaPicker = UniversalMediaPicker();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _licenseController = TextEditingController();
  final _plateController = TextEditingController();
  final _vehicleBrandController = TextEditingController();
  final _vehicleColorController = TextEditingController();
  final _nitaQrCodeController = TextEditingController();
  final _amanaQrCodeController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final _authService = FirebaseAuthService();

  String? _driverId;
  bool _hasPassword = true;
  bool _obscureSetupPin = true;
  bool _obscureSetupConfirm = true;
  XFile? _profileImage;
  Uint8List? _profileImageBytes;
  XFile? _vehicleImage;
  Uint8List? _vehicleImageBytes;
  String? _profilePhotoUrl;
  String? _vehiclePhotoUrl;
  String? _selectedServiceType = 'simple';
  bool _isLoading = false;
  bool _isSaving = false;
  bool _profileLoadReady = false;
  Timer? _autoSaveDebounce;

  final List<String> _serviceTypes = ['simple', 'standard', 'vip'];

  @override
  void initState() {
    super.initState();
    _loadDriverData();
    _firstNameController.addListener(_scheduleAutoSave);
    _lastNameController.addListener(_scheduleAutoSave);
    _phoneController.addListener(_scheduleAutoSave);
    _licenseController.addListener(_scheduleAutoSave);
    _plateController.addListener(_scheduleAutoSave);
  }

  void _scheduleAutoSave() {
    if (!_profileLoadReady || widget.requiredCompletion || _isSaving) return;
    _autoSaveDebounce?.cancel();
    _autoSaveDebounce = Timer(const Duration(milliseconds: 1500), () {
      if (mounted && _driverId != null) _saveProfile(silent: true);
    });
  }

  @override
  void dispose() {
    _autoSaveDebounce?.cancel();
    _firstNameController.removeListener(_scheduleAutoSave);
    _lastNameController.removeListener(_scheduleAutoSave);
    _phoneController.removeListener(_scheduleAutoSave);
    _licenseController.removeListener(_scheduleAutoSave);
    _plateController.removeListener(_scheduleAutoSave);
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _licenseController.dispose();
    _plateController.dispose();
    _vehicleBrandController.dispose();
    _vehicleColorController.dispose();
    _nitaQrCodeController.dispose();
    _amanaQrCodeController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  Future<void> _loadDriverData() async {
    if (_isLoading) return; // Éviter les chargements multiples
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      // S'assurer d'être authentifié (anonyme) pour que Firestore accepte lecture/écriture
      await _firestoreService.ensureAnonymousAuth();

      // Récupérer l'ID du chauffeur depuis la session
      final driverId = await SessionService.getDriverId();

      if (driverId == null || driverId.isEmpty) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Session introuvable. Redirection vers la connexion...'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
          await Future.delayed(const Duration(milliseconds: 500));
          if (mounted) {
            AppNavigationHelper.openDriverLogin(context);
          }
        }
        return;
      }

      _driverId = driverId;

      // Charger les données du chauffeur avec timeout réduit
      final driver = await _firestoreService.getDriver(driverId).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          // En cas de timeout, utiliser les données de session
          return null;
        },
      );

      if (mounted) {
        setState(() {
          if (driver != null) {
            _firstNameController.text = driver.firstName;
            _lastNameController.text = driver.lastName;
            _emailController.text = driver.email ?? '';
            _phoneController.text =
                ProfileCompletionHelper.editableLocalPhone(driver.phone);
            _licenseController.text = driver.license ?? '';
            _plateController.text = driver.plate ?? '';
            _vehicleBrandController.text = driver.vehicleBrand ?? '';
            _vehicleColorController.text = driver.vehicleColor ?? '';
            _nitaQrCodeController.text = driver.nitaQrCode ?? '';
            _amanaQrCodeController.text = driver.amanaQrCode ?? '';
            final raw = (driver.serviceType ?? 'simple').toString().toLowerCase();
            _selectedServiceType = _serviceTypes.contains(raw) ? raw : 'simple';
            _profilePhotoUrl = driver.profilePhotoUrl;
            _vehiclePhotoUrl = driver.vehiclePhotoUrl;
            _hasPassword = ProfileCompletionHelper.hasDriverPassword(driver);
          } else {
            // Utiliser les infos de session si le chauffeur n'existe pas dans Firestore ou en cas de timeout
            _loadSessionData();
          }
          _isLoading = false;
          _profileLoadReady = true;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement données chauffeur: $e');
      if (mounted) {
        // En cas d'erreur, utiliser les données de session
        _loadSessionData();
        setState(() {
          _isLoading = false;
          _profileLoadReady = true;
        });

        // Afficher un avertissement mais permettre l'édition
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Données chargées depuis la session. Certaines informations peuvent être incomplètes.'),
            backgroundColor: AppTheme.primaryBlack,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _loadSessionData() async {
    try {
      final name = await SessionService.getDriverName();
      final phone = await SessionService.getDriverPhoneE164();
      final serviceType = await SessionService.getDriverServiceType();
      final fbEmail = FirebaseAuth.instance.currentUser?.email;

      if (name != null && name.trim().isNotEmpty) {
        final parts = name.trim().split(' ');
        if (parts.isNotEmpty) {
          _firstNameController.text = parts[0];
          if (parts.length > 1) {
            _lastNameController.text = parts.sublist(1).join(' ');
          }
        }
      }
      if (phone != null && phone.trim().isNotEmpty) {
        _phoneController.text =
            ProfileCompletionHelper.editableLocalPhone(phone);
      }
      if (serviceType != null && serviceType.trim().isNotEmpty) {
        final raw = serviceType.trim().toLowerCase();
        _selectedServiceType = _serviceTypes.contains(raw) ? raw : 'simple';
      }
      if (fbEmail != null && fbEmail.isNotEmpty && _emailController.text.isEmpty) {
        _emailController.text = fbEmail;
      }
    } catch (e) {
      debugPrint('Erreur chargement données de session: $e');
    }
  }

  Future<void> _pickImage({required bool isProfile}) async {
    try {
      final picked = await _mediaPicker.pick(ImageSource.gallery);
      if (picked != null) {
        if (!mounted) return;
        setState(() {
          if (isProfile) {
            _profileImage = picked.uploadFile;
            _profileImageBytes = picked.bytes;
          } else {
            _vehicleImage = picked.uploadFile;
            _vehicleImageBytes = picked.bytes;
          }
        });
        _scheduleAutoSave();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur sélection photo: $e')),
        );
      }
    }
  }

  /// Importe une image (galerie) et décode le QR code NITA ou AMANA pour remplir le champ.
  /// Le chauffeur enregistre son propre QR pour que le client le scanne en fin de course.
  Future<void> _pickAndDecodeQrImage(String paymentMethod) async {
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (picked == null || !mounted) return;
    final path = picked.path;
    if (path.isEmpty) return;
    try {
      final controller = MobileScannerController();
      final capture = await controller.analyzeImage(path);
      await controller.dispose();
      if (!mounted) return;
      String? qrValue;
      if (capture != null && capture.barcodes.isNotEmpty) {
        qrValue = capture.barcodes.first.rawValue;
      }
      if (qrValue != null && qrValue.isNotEmpty) {
        if (paymentMethod == 'nita') {
          _nitaQrCodeController.text = qrValue;
        } else {
          _amanaQrCodeController.text = qrValue;
        }
        HapticFeedbackHelper.success();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR code ${paymentMethod.toUpperCase()} importé.'),
            backgroundColor: AppTheme.successGreen,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aucun QR code détecté dans l\'image.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Impossible de lire le QR: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _saveProfile({bool silent = false}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_driverId == null) return;

    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');
    final license = _licenseController.text.trim();
    final plate = _plateController.text.trim();
    final vehicleBrand = _vehicleBrandController.text.trim();
    final vehicleColor = _vehicleColorController.text.trim();

    if (firstName.isEmpty || lastName.isEmpty) {
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Nom et prénom sont obligatoires pour compléter votre profil.')),
        );
      }
      return;
    }

    if (phone.length != 8 || ProfileCompletionHelper.isPlaceholderPhone(phone)) {
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Saisissez votre vrai numéro (8 chiffres).')),
        );
      }
      return;
    }

    if (widget.requiredCompletion) {
      if (license.isEmpty) {
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Veuillez renseigner votre numéro de permis de conduire')),
          );
        }
        return;
      }
      if (plate.isEmpty) {
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Veuillez renseigner votre plaque d\'immatriculation')),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    if (!silent) setState(() => _isSaving = true);

    try {
      final serviceType = _selectedServiceType ?? 'simple';
      final updateData = <String, dynamic>{
        'firstName': firstName,
        'lastName': lastName,
        'serviceType': serviceType,
        'updatedAt': DateTime.now().toIso8601String(),
      };

      if (email.isNotEmpty && email.contains('@')) {
        updateData['email'] = email;
      }

      if (phone != _driverId) {
        final existingDriver = await _firestoreService.getDriver(phone);
        if (existingDriver != null && existingDriver.driverId != _driverId) {
          final linkOutcome =
              await ProfilePhoneLinkHelper.resolveDriverPhoneConflict(
            context: context,
            currentDriverId: _driverId!,
            existingDriver: existingDriver,
            phone8: phone,
            onLinked: (linkedDriverId) async {
              _driverId = linkedDriverId;
              final refreshed = await _firestoreService.getDriver(linkedDriverId);
              if (refreshed != null) {
                _hasPassword =
                    ProfileCompletionHelper.hasDriverPassword(refreshed);
              }
            },
          );
          if (linkOutcome == ProfilePhoneLinkOutcome.linked) {
            updateData['phone'] = phone;
          } else if (linkOutcome != ProfilePhoneLinkOutcome.notNeeded) {
            return;
          } else {
            throw Exception('Ce numéro de téléphone est déjà utilisé');
          }
        } else {
          updateData['phone'] = phone;
        }
      }

      String? newProfilePhotoUrl = _profilePhotoUrl;
      String? newVehiclePhotoUrl = _vehiclePhotoUrl;

      if (_profileImage != null) {
        newProfilePhotoUrl = await _storageService.uploadDriverProfilePhoto(
          _driverId!,
          _profileImage!,
        );
      }

      if (_vehicleImage != null) {
        newVehiclePhotoUrl = await _storageService.uploadDriverVehiclePhoto(
          _driverId!,
          _vehicleImage!,
        );
      }

      if (license.isNotEmpty) {
        updateData['license'] = license;
      }

      if (plate.isNotEmpty) {
        updateData['plate'] = plate;
      }

      if (vehicleBrand.isNotEmpty) {
        updateData['vehicleBrand'] = vehicleBrand;
      }

      if (vehicleColor.isNotEmpty) {
        updateData['vehicleColor'] = vehicleColor;
      }

      if (newProfilePhotoUrl != null) {
        updateData['profilePhotoUrl'] = newProfilePhotoUrl;
      }

      if (newVehiclePhotoUrl != null) {
        updateData['vehiclePhotoUrl'] = newVehiclePhotoUrl;
      }

      // QR codes NITA et AMANA
      final nitaQrCode = _nitaQrCodeController.text.trim();
      final amanaQrCode = _amanaQrCodeController.text.trim();
      if (nitaQrCode.isNotEmpty) {
        updateData['nitaQrCode'] = nitaQrCode;
      }
      if (amanaQrCode.isNotEmpty) {
        updateData['amanaQrCode'] = amanaQrCode;
      }

      if (!_hasPassword) {
        final pin = _pinController.text.trim();
        final confirm = _confirmPinController.text.trim();
        if (pin.length < 4) {
          if (!silent) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Le mot de passe doit contenir au moins 4 caractères'),
              ),
            );
          }
          return;
        }
        if (pin != confirm) {
          if (!silent) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Les mots de passe ne correspondent pas')),
            );
          }
          return;
        }
        updateData['pinHash'] = _authService.hashPin(pin);
        updateData['pin'] = null;
      }

      final firebaseUser = FirebaseAuth.instance.currentUser;
      final uid = firebaseUser?.uid;
      var migrated = false;
      if (uid != null && phone.length == 8 && phone != _driverId) {
        final isOAuthPlaceholder = _driverId == uid;
        if (isOAuthPlaceholder) {
          final phoneTaken = await _firestoreService.getDriver(phone);
          if (phoneTaken == null) {
            _driverId = await _authService.finalizeOAuthDriverWithPhone(
              currentDriverId: _driverId!,
              phone8: phone,
              profileFields: updateData,
            );
            migrated = true;
          }
        }
      }

      if (!migrated) {
        await _firestoreService.updateDriver(_driverId!, updateData);
      }

      // Mettre à jour la session
      await SessionService.setDriverSession(
        driverId: _driverId!,
        phoneE164: '+227$phone',
        name: '$firstName $lastName'.trim(),
        serviceType: serviceType,
      );
      if (!silent) notifySessionChanged();

      if (mounted) {
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profil mis à jour avec succès !')),
          );
          if (widget.requiredCompletion) {
            context.go('/driver-dashboard');
          } else {
            context.pop();
          }
        }
      }
    } catch (e) {
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted && !silent) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Modifier mon profil'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            if (widget.requiredCompletion)
              Container(
                width: double.infinity,
                margin: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkCard
                      : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppTheme.darkBorder
                        : AppTheme.grey200,
                  ),
                  boxShadow: Theme.of(context).brightness == Brightness.dark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: AppTheme.primaryBlack,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.badge_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Complétez votre profil',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Téléphone, nom, permis et plaque.'
                            '${!_hasPassword || widget.setupPassword ? ' Créez aussi un mot de passe.' : ''}',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              height: 1.35,
                              color: Theme.of(context).brightness == Brightness.dark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.grey600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (!_hasPassword || widget.setupPassword)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: ResponsiveHelper.horizontalPadding(context),
                ),
                child: ProfilePasswordSetupCard(
                  pinController: _pinController,
                  confirmPinController: _confirmPinController,
                  isDriver: true,
                  obscurePin: _obscureSetupPin,
                  obscureConfirm: _obscureSetupConfirm,
                  onTogglePin: () =>
                      setState(() => _obscureSetupPin = !_obscureSetupPin),
                  onToggleConfirm: () => setState(
                      () => _obscureSetupConfirm = !_obscureSetupConfirm),
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      // Photo de profil
                      Center(
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 60,
                              backgroundColor: AppTheme.grey200,
                              backgroundImage: _profileImageBytes != null
                                  ? MemoryImage(_profileImageBytes!)
                                  : (_profilePhotoUrl != null &&
                                          _profilePhotoUrl!.isNotEmpty
                                      ? CachedNetworkImageProvider(
                                          _profilePhotoUrl!)
                                      : null),
                              child: _profileImageBytes == null &&
                                      _profilePhotoUrl == null
                                  ? Icon(Icons.person,
                                      size: 60, color: AppTheme.grey500)
                                  : null,
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryGreen,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 3),
                                ),
                                child: IconButton(
                                  icon: const Icon(Icons.camera_alt,
                                      color: Colors.white, size: 20),
                                  onPressed: () => _pickImage(isProfile: true),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      // Prénom
                      Text(
                        'Prénom',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _firstNameController,
                        decoration: InputDecoration(
                          hintText: 'Votre prénom',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Nom
                      Text(
                        'Nom',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _lastNameController,
                        decoration: InputDecoration(
                          hintText: 'Votre nom',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Email
                      Text(
                        'Email',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          hintText: 'votre@email.com',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                        validator: (value) {
                          if (value != null &&
                              value.isNotEmpty &&
                              !value.contains('@')) {
                            return 'Email invalide';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      // Téléphone
                      Text(
                        'Téléphone',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          hintText: '8 chiffres',
                          prefixText: '+227 ',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                        validator: (value) {
                          final digits =
                              value?.replaceAll(RegExp(r'\D'), '') ?? '';
                          if (digits.length != 8) {
                            return 'Le numéro doit contenir 8 chiffres';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      // Type de service
                      Text(
                        'Type de service',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: (_selectedServiceType != null && _serviceTypes.contains(_selectedServiceType))
                            ? _selectedServiceType!
                            : _serviceTypes.first,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        items: _serviceTypes.map((type) {
                          String label;
                          switch (type) {
                            case 'simple':
                              label = 'Taxi Simple';
                              break;
                            case 'standard':
                              label = 'Taxi Standard';
                              break;
                            case 'vip':
                              label = 'Taxi VIP';
                              break;
                            default:
                              label = type;
                          }
                          return DropdownMenuItem<String>(
                            value: type,
                            child: Text(label, style: GoogleFonts.poppins()),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _selectedServiceType = value);
                          }
                        },
                      ),
                      const SizedBox(height: 20),
                      // Permis
                      Text(
                        'Numéro de permis',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _licenseController,
                        decoration: InputDecoration(
                          hintText: 'Numéro de permis',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Plaque d'immatriculation
                      Text(
                        'Plaque d\'immatriculation',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _plateController,
                        decoration: InputDecoration(
                          hintText: 'Plaque d\'immatriculation',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Marque du véhicule
                      Text(
                        'Marque du véhicule',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _vehicleBrandController,
                        decoration: InputDecoration(
                          hintText: 'Ex: Toyota, Peugeot...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Couleur du véhicule
                      Text(
                        'Couleur du véhicule',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _vehicleColorController,
                        decoration: InputDecoration(
                          hintText: 'Ex: Blanc, Noir...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: AppTheme.grey300),
                          ),
                          filled: true,
                          fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                        ),
                        style: GoogleFonts.poppins(),
                      ),
                      const SizedBox(height: 20),
                      // Photo du véhicule
                      Text(
                        'Photo du véhicule',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _pickImage(isProfile: false),
                        child: Container(
                          height: 150,
                          decoration: BoxDecoration(
                            color: AppTheme.grey100,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.grey300),
                          ),
                          child: _vehicleImageBytes != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.memory(_vehicleImageBytes!,
                                      fit: BoxFit.cover),
                                )
                              : _vehiclePhotoUrl != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: CachedNetworkImage(
                                        imageUrl: _vehiclePhotoUrl!,
                                        fit: BoxFit.cover,
                                        memCacheWidth: 400,
                                        memCacheHeight: 400,
                                        placeholder: (_, __) => const Center(
                                            child: Icon(Icons.directions_car,
                                                color: AppTheme.grey400)),
                                        errorWidget: (_, __, ___) =>
                                            const Center(
                                                child: Icon(
                                                    Icons.directions_car,
                                                    color: AppTheme.grey400)),
                                      ),
                                    )
                                  : Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.directions_car,
                                            size: 48, color: AppTheme.grey500),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Ajouter une photo',
                                          style: GoogleFonts.poppins(
                                            color: AppTheme.grey600,
                                          ),
                                        ),
                                      ],
                                    ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Material(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppTheme.darkCard
                            : AppTheme.grey50,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            HapticFeedbackHelper.selection();
                            context.push('/driver-documents');
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.folder_outlined,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Mes documents',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                        ),
                                      ),
                                      Text(
                                        'Consulter ou remplacer permis, CNI, véhicule',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      // QR Code NITA — le client scannera ce QR pour payer le chauffeur
                      Text(
                        'Votre code QR NITA (optionnel)',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'Le client scannera ce QR en fin de course pour vous payer.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: AppTheme.grey500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _nitaQrCodeController,
                              decoration: InputDecoration(
                                hintText: 'Lien ou code NITA, ou importer une image',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: AppTheme.grey300),
                                ),
                                filled: true,
                                fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                              ),
                              style: GoogleFonts.poppins(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.image),
                            onPressed: () => _pickAndDecodeQrImage('nita'),
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.accentGold,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.all(16),
                            ),
                            tooltip: 'Importer une image du QR NITA',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      // QR Code AMANA
                      Text(
                        'Votre code QR AMANA (optionnel)',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'Le client scannera ce QR en fin de course pour vous payer.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: AppTheme.grey500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _amanaQrCodeController,
                              decoration: InputDecoration(
                                hintText: 'Lien ou code AMANA, ou importer une image',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: AppTheme.grey300),
                                ),
                                filled: true,
                                fillColor: Theme.of(context).inputDecorationTheme.fillColor ?? Theme.of(context).colorScheme.surface,
                              ),
                              style: GoogleFonts.poppins(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.image),
                            onPressed: () => _pickAndDecodeQrImage('amana'),
                            style: IconButton.styleFrom(
                              backgroundColor: AppTheme.accentGold,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.all(16),
                            ),
                            tooltip: 'Importer une image du QR AMANA',
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      // Bouton Enregistrer
                      SizedBox(
                        width: double.infinity,
                        child:                       ElevatedButton(
                          onPressed: _isSaving ? null : _saveProfile,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryBlack,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white),
                                  ),
                                )
                              : Text(
                                  'Enregistrer',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await SessionLogoutService.logout();
    if (mounted) {
      AppNavigationHelper.logout(context);
    }
  }

  void _showNotifications(BuildContext context) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Text(
                    'Notifications',
                    style: GoogleFonts.poppins(
                      fontSize: ResponsiveHelper.titleFontSize(context),
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => context.push('/settings'),
                    child: Text(
                      'Paramètres',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: Text(
                      'Aucune notification',
                      style: GoogleFonts.poppins(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final titleSize = ResponsiveHelper.titleFontSize(context);
        final iconSize = ResponsiveHelper.iconSize(context);

        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding * 1.2,
            horizontalPadding,
            verticalPadding * 0.8,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
            border: isDark ? Border(bottom: BorderSide(color: AppTheme.darkBorder, width: 1)) : null,
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back,
                    color: theme.colorScheme.onSurface, size: iconSize),
                onPressed: () {
                  HapticFeedbackHelper.light();
                  context.pop();
                },
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              Flexible(
                child: Text(
                  'Modifier mon profil',
                  style: GoogleFonts.poppins(
                    fontSize: titleSize * 1.1,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                    letterSpacing: -1,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(
                  Icons.notifications_outlined,
                  color: isDark ? AppTheme.darkAccentYellow : theme.colorScheme.onSurface,
                  size: iconSize,
                ),
                onPressed: () => _showNotifications(context),
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.logout,
                  color: isDark ? AppTheme.darkAccentYellow : theme.colorScheme.onSurface,
                  size: iconSize,
                ),
                onPressed: _logout,
                tooltip: 'Déconnexion',
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
