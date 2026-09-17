import 'dart:async';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/models/client_model.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/account_identity_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/profile_phone_link_helper.dart';
import '../../../../core/utils/client_session_helper.dart';
import '../../../auth/presentation/widgets/profile_password_setup_card.dart';
import '../../../auth/presentation/widgets/otp_code_dialog.dart';
import '../../../auth/presentation/widgets/niger_phone_field.dart';
import '../widgets/emergency_contacts_section.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

class ClientProfileEditPage extends StatefulWidget {
  const ClientProfileEditPage({
    super.key,
    this.requiredCompletion = false,
    this.setupPassword = false,
  });

  final bool requiredCompletion;
  final bool setupPassword;

  @override
  State<ClientProfileEditPage> createState() => _ClientProfileEditPageState();
}

class _ClientProfileEditPageState extends State<ClientProfileEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _firestoreService = FirestoreService();
  final _storageService = StorageService();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final _emergency1NameController = TextEditingController();
  final _emergency1PhoneController = TextEditingController();
  final _emergency2NameController = TextEditingController();
  final _emergency2PhoneController = TextEditingController();
  final _authService = FirebaseAuthService();

  String? _clientId;
  bool _hasPassword = true;
  bool _obscureSetupPin = true;
  bool _obscureSetupConfirm = true;
  XFile? _profileImage;
  Uint8List? _profileImageBytes;
  String? _profilePhotoUrl;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _namesAlreadyComplete = false;
  bool _profileLoadReady = false;
  bool _phoneOwnershipVerified = false;
  Timer? _autoSaveDebounce;

  @override
  void initState() {
    super.initState();
    _loadClientData();
    _firstNameController.addListener(_scheduleAutoSave);
    _lastNameController.addListener(_scheduleAutoSave);
    _emailController.addListener(_scheduleAutoSave);
    _phoneController.addListener(_onPhoneChanged);
  }

  void _onPhoneChanged() {
    _phoneOwnershipVerified = false;
    _scheduleAutoSave();
  }

  void _scheduleAutoSave() {
    if (!_profileLoadReady || widget.requiredCompletion || _isSaving) return;
    _autoSaveDebounce?.cancel();
    _autoSaveDebounce = Timer(const Duration(milliseconds: 1500), () {
      if (mounted && _clientId != null) _saveProfile(silent: true);
    });
  }

  Future<void> _cleanupAbandonedOAuthSignupIfNeeded() async {
    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final phone8 =
        digits.length >= 8 ? digits.substring(digits.length - 8) : digits;
    if (phone8.length == 8 && phone8 != '00000000') return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;

    final identity = AccountIdentityService();
    await identity.abandonPlaceholderOAuthSignupIfNeeded(
      firebaseUid: uid,
      phone8: phone8.length == 8 ? phone8 : null,
    );
    await _authService.signOut();
    await SessionService.clearClientSession();
    notifySessionChanged();
  }

  Future<void> _handleBack() async {
    HapticFeedbackHelper.light();
    if (widget.requiredCompletion &&
        !ProfileCompletionHelper.isClientProfileComplete(
          Client(
            clientId: _clientId ?? '',
            phone: _authService.normalizePhone(_phoneController.text),
            firstName: _firstNameController.text,
            lastName: _lastNameController.text,
            email: _emailController.text.trim().isEmpty
                ? null
                : _emailController.text.trim(),
            pinHash: '',
          ),
        )) {
      await _cleanupAbandonedOAuthSignupIfNeeded();
    }
    if (mounted) context.pop();
  }

  @override
  void dispose() {
    _autoSaveDebounce?.cancel();
    _firstNameController.removeListener(_scheduleAutoSave);
    _lastNameController.removeListener(_scheduleAutoSave);
    _emailController.removeListener(_scheduleAutoSave);
    _phoneController.removeListener(_onPhoneChanged);
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    _emergency1NameController.dispose();
    _emergency1PhoneController.dispose();
    _emergency2NameController.dispose();
    _emergency2PhoneController.dispose();
    super.dispose();
  }

  Future<void> _loadClientData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final phoneE164 = await SessionService.getClientPhoneE164();
      final explicitClientId = await SessionService.getClientId();
      if (phoneE164 == null && (explicitClientId == null || explicitClientId.isEmpty)) {
        if (mounted) {
          AppNavigationHelper.openClientLogin(context);
        }
        return;
      }

      final phone8 = phoneE164
              ?.replaceAll('+227', '')
              .replaceAll(RegExp(r'\D'), '') ??
          '';
      _clientId = explicitClientId ?? (phone8.length >= 8 ? phone8 : null);
      if (_clientId == null || _clientId!.isEmpty) {
        if (mounted) AppNavigationHelper.openClientLogin(context);
        return;
      }
      Client? client = await _firestoreService.getClient(_clientId!);
      if (client == null && explicitClientId != null) {
        client = await _firestoreService.getClient(phone8);
        if (client != null) _clientId = phone8;
      }

      if (mounted) {
        String? sessionName;
        String? sessionEmail;
        if (client == null) {
          sessionName = await SessionService.getClientName();
          sessionEmail = FirebaseAuth.instance.currentUser?.email;
        }

        setState(() {
          if (client != null) {
            _firstNameController.text = client.firstName;
            _lastNameController.text = client.lastName;
            _emailController.text = client.email ?? '';
            _phoneController.text =
                ProfileCompletionHelper.editableLocalPhone(client.phone);
            _profilePhotoUrl = client.profilePhotoUrl;
            _hasPassword = ProfileCompletionHelper.hasClientPassword(client);
          } else {
            if (sessionName != null) {
              final parts = sessionName.trim().split(RegExp(r'\s+'));
              _firstNameController.text = parts.isNotEmpty ? parts[0] : '';
              _lastNameController.text =
                  parts.length > 1 ? parts.sublist(1).join(' ') : '';
            }
            if (sessionEmail != null && sessionEmail.isNotEmpty) {
              _emailController.text = sessionEmail;
            }
            _phoneController.text =
                ProfileCompletionHelper.editableLocalPhone(phone8);
          }
        });

        _namesAlreadyComplete = _firstNameController.text.trim().isNotEmpty &&
            _lastNameController.text.trim().isNotEmpty;

        try {
          final rawDoc = await FirebaseFirestore.instance
              .collection('clients')
              .doc(_clientId!)
              .get();
          final contacts =
              (rawDoc.data()?['emergencyContacts'] as List?) ?? [];
          if (contacts.isNotEmpty && contacts[0] is Map) {
            final c0 = Map<String, dynamic>.from(contacts[0] as Map);
            _emergency1NameController.text = (c0['name'] ?? '').toString();
            _emergency1PhoneController.text = (c0['phone'] ?? '')
                .toString()
                .replaceAll('+227', '')
                .replaceAll(RegExp(r'\D'), '');
          }
          if (contacts.length > 1 && contacts[1] is Map) {
            final c1 = Map<String, dynamic>.from(contacts[1] as Map);
            _emergency2NameController.text = (c1['name'] ?? '').toString();
            _emergency2PhoneController.text = (c1['phone'] ?? '')
                .toString()
                .replaceAll('+227', '')
                .replaceAll(RegExp(r'\D'), '');
          }
        } catch (_) {}

        final loaded = client ??
            Client(
              clientId: _clientId!,
              phone: phone8,
              firstName: _firstNameController.text.trim(),
              lastName: _lastNameController.text.trim(),
              pinHash: '',
            );
        if (widget.requiredCompletion &&
            ProfileCompletionHelper.isClientAccountReady(loaded) &&
            !ProfileCompletionHelper.isPlaceholderPhone(loaded.phone)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.go('/hello/client');
          });
        }
        _profileLoadReady = true;
      }
    } catch (e) {
      debugPrint('Erreur chargement données client: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  ImageProvider? _getProfileImageProvider() {
    if (_profileImageBytes != null) {
      return MemoryImage(_profileImageBytes!);
    } else if (_profilePhotoUrl != null) {
      return CachedNetworkImageProvider(_profilePhotoUrl!);
    }
    return null;
  }

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        if (bytes.isEmpty) {
          throw Exception('Image vide ou illisible.');
        }
        if (!mounted) return;
        setState(() {
          _profileImage = pickedFile;
          _profileImageBytes = bytes;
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

  Future<void> _saveProfile({bool silent = false}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_clientId == null) return;

    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim().replaceAll(RegExp(r'\D'), '');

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
              content: Text('Saisissez votre vrai numéro (8 chiffres), pas un numéro fictif.')),
        );
      }
      return;
    }

    if (!silent &&
        widget.requiredCompletion &&
        !_phoneOwnershipVerified) {
      final proved = await _confirmPrimaryPhoneOwnership(phone);
      if (!proved) return;
    }

    if (!mounted) return;
    if (!silent) setState(() => _isSaving = true);

    try {
      final updateData = <String, dynamic>{
        'clientId': _clientId!,
        'phone': phone,
        'firstName': firstName,
        'lastName': lastName,
        'updatedAt': DateTime.now().toIso8601String(),
      };

      if (email.isNotEmpty && email.contains('@')) {
        updateData['email'] = email;
        updateData['emailLower'] = email.toLowerCase();
      }

      final emergencyContacts = <Map<String, String>>[];
      void addEmergency(String name, String phoneRaw) {
        final n = name.trim();
        final digits = phoneRaw.replaceAll(RegExp(r'\D'), '');
        final phone8 =
            digits.length >= 8 ? digits.substring(digits.length - 8) : digits;
        if (n.isNotEmpty && phone8.length == 8) {
          emergencyContacts.add({'name': n, 'phone': '+227$phone8'});
        }
      }

      addEmergency(
        _emergency1NameController.text,
        _emergency1PhoneController.text,
      );
      addEmergency(
        _emergency2NameController.text,
        _emergency2PhoneController.text,
      );
      updateData['emergencyContacts'] = emergencyContacts;

      if (phone != _clientId) {
        final existingClient = await _firestoreService.getClient(phone);
        if (existingClient != null && existingClient.clientId != _clientId) {
          final linkOutcome =
              await ProfilePhoneLinkHelper.resolveClientPhoneConflict(
            context: context,
            currentClientId: _clientId!,
            existingClient: existingClient,
            phone8: phone,
            onLinked: (linkedClientId) async {
              _clientId = linkedClientId;
              final refreshed = await _firestoreService.getClient(linkedClientId);
              if (refreshed != null) {
                _hasPassword =
                    ProfileCompletionHelper.hasClientPassword(refreshed);
              }
            },
          );
          if (linkOutcome == ProfilePhoneLinkOutcome.linked) {
            updateData['clientId'] = _clientId!;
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

      if (_profileImage != null) {
        newProfilePhotoUrl = await _storageService.uploadClientProfilePhoto(
          _clientId!,
          _profileImage!,
        );
      }

      if (newProfilePhotoUrl != null) {
        updateData['profilePhotoUrl'] = newProfilePhotoUrl;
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
        updateData['pin'] = FieldValue.delete();
      }

      final firebaseUser = FirebaseAuth.instance.currentUser;
      final uid = firebaseUser?.uid;
      var migratedToPhone = false;
      if (uid != null &&
          phone.length == 8 &&
          phone != '00000000' &&
          _clientId != phone) {
        final currentDoc = await _firestoreService.getClient(_clientId!);
        final isOAuthPlaceholder = _clientId == uid ||
            currentDoc == null ||
            currentDoc.phone == '00000000';
        if (isOAuthPlaceholder) {
          final phoneTaken = await _firestoreService.getClient(phone);
          if (phoneTaken == null) {
            _clientId = await _authService.finalizeOAuthClientWithPhone(
              placeholderClientId: _clientId!,
              phone8: phone,
              profileFields: updateData,
            );
            migratedToPhone = true;
          }
        }
      }

      if (!migratedToPhone) {
        await _firestoreService.updateClient(_clientId!, updateData);
      }

      // Mettre à jour la session — clientId = numéro quand valide (connexion téléphone + OAuth)
      await SessionService.setClientSession(
        phoneE164: ClientSessionHelper.phoneE164ForSession(
          Client(
            clientId: phone,
            phone: phone,
            firstName: firstName,
            lastName: lastName,
            pinHash: '',
          ),
        ),
        name: '$firstName $lastName'.trim(),
        clientId: phone,
      );
      if (!silent) notifySessionChanged();

      if (mounted) {
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profil mis à jour avec succès !')),
          );
          if (widget.requiredCompletion) {
            final refreshed = await _firestoreService.getClient(_clientId!);
            if (!mounted) return;
            if (ProfileCompletionHelper.isClientAccountReady(refreshed)) {
              context.go('/hello/client');
            } else if (refreshed != null &&
                !ProfileCompletionHelper.hasClientPassword(refreshed)) {
              context.pushReplacement(
                '/client-profile-edit?required=1&setupPassword=1',
              );
            }
          } else {
            context.pop();
          }
        }
      }
    } catch (e) {
      if (mounted) {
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

  Future<bool> _confirmPrimaryPhoneOwnership(String phone8) async {
    final currentPhone = FirebaseAuth.instance.currentUser?.phoneNumber;
    if (currentPhone != null &&
        _authService.normalizePhone(currentPhone) == phone8) {
      _phoneOwnershipVerified = true;
      if (!await _authService.hasMfaEnrolled()) {
        try {
          final vid = await _authService.sendMfaEnrollmentOtp(phone8);
          if (!mounted) return false;
          final ok = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => OtpCodeDialog(
              phoneNumber: _authService.phoneToE164(phone8),
              title: 'Activez la vérification SMS',
              onSubmit: (code) async {
                await _authService.enrollMfaSmsWithCode(vid, code);
              },
            ),
          );
          return ok == true;
        } catch (e) {
          debugPrint('MFA enroll (phone already linked): $e');
        }
      }
      return true;
    }

    try {
      final vid = await _authService.sendMfaEnrollmentOtp(phone8);
      if (!mounted) return false;
      final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => OtpCodeDialog(
          phoneNumber: _authService.phoneToE164(phone8),
          title: 'Confirmez votre numéro',
          onSubmit: (code) async {
            await _authService.enrollMfaSmsWithCode(vid, code);
          },
        ),
      );
      if (ok == true) {
        _phoneOwnershipVerified = true;
        return true;
      }
      return false;
    } catch (e) {
      if (!mounted) return false;
      final msg = e.toString().toLowerCase();
      if (msg.contains('already-exists') ||
          msg.contains('second-factor-already-in-use') ||
          msg.contains('already enrolled')) {
        _phoneOwnershipVerified = true;
        return true;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Vérifiez ce numéro par SMS avant d\'enregistrer. '
            '${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
      return false;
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

    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.requiredCompletion && _namesAlreadyComplete
              ? 'Confirmez votre numéro'
              : 'Modifier mon profil',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        backgroundColor: theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.colorScheme.onSurface),
          onPressed: _isSaving ? null : _handleBack,
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.requiredCompletion) ...[
                Builder(
                  builder: (context) {
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return Container(
                      width: double.infinity,
                      margin: EdgeInsets.only(
                        bottom: ResponsiveHelper.spacing(context),
                      ),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? AppTheme.darkCard : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
                        ),
                        boxShadow: isDark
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
                              Icons.person_outline_rounded,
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
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.setupPassword || !_hasPassword
                                      ? 'Créez un mot de passe, puis renseignez vos informations.'
                                      : 'Prénom, nom et numéro (8 chiffres) pour utiliser Dréba.',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: isDark
                                        ? AppTheme.darkTextSecondary
                                        : AppTheme.grey600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              if (!_hasPassword || widget.setupPassword)
                ProfilePasswordSetupCard(
                  pinController: _pinController,
                  confirmPinController: _confirmPinController,
                  isDriver: false,
                  obscurePin: _obscureSetupPin,
                  obscureConfirm: _obscureSetupConfirm,
                  onTogglePin: () =>
                      setState(() => _obscureSetupPin = !_obscureSetupPin),
                  onToggleConfirm: () => setState(
                      () => _obscureSetupConfirm = !_obscureSetupConfirm),
                ),
              const SizedBox(height: 20),
              // Photo de profil
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 60,
                      backgroundColor: AppTheme.grey200,
                      backgroundImage: _getProfileImageProvider(),
                      child: _profileImage == null && _profilePhotoUrl == null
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
border: Border.all(color: theme.colorScheme.surface, width: 3),
                                        ),
                                        child: IconButton(
                                          icon: Icon(Icons.camera_alt,
                                              color: theme.colorScheme.onPrimary, size: 20),
                          onPressed: _pickImage,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              if (!widget.requiredCompletion || !_namesAlreadyComplete) ...[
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
                  fillColor: theme.colorScheme.surface,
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
                  fillColor: theme.colorScheme.surface,
                ),
                style: GoogleFonts.poppins(),
              ),
              const SizedBox(height: 20),
              ],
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
                  fillColor: theme.colorScheme.surface,
                ),
                style: GoogleFonts.poppins(),
                validator: (value) {
                  final v = value?.trim() ?? '';
                  if (v.isNotEmpty && !v.contains('@')) {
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
              NigerPhoneField(
                controller: _phoneController,
                enabled: !_isSaving,
                validator: (value) {
                  final digits = value?.replaceAll(RegExp(r'\D'), '') ?? '';
                  if (digits.length != 8 || digits == '00000000') {
                    return 'Saisissez votre numéro (8 chiffres)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              EmergencyContactsSection(
                name1: _emergency1NameController,
                phone1: _emergency1PhoneController,
                name2: _emergency2NameController,
                phone2: _emergency2PhoneController,
              ),
              const SizedBox(height: 32),
              // Bouton Enregistrer
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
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
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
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
    );
  }
}
