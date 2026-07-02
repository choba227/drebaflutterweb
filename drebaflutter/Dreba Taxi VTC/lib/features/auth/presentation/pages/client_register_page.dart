import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/services/sentry_monitoring_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/utils/profile_completion_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

class ClientRegisterPage extends StatefulWidget {
  const ClientRegisterPage({super.key});

  @override
  State<ClientRegisterPage> createState() => _ClientRegisterPageState();
}

class _ClientRegisterPageState extends State<ClientRegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _authService = FirebaseAuthService();
  bool _isLoading = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  bool _showEmailField = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final client = await _authService.registerClient(
        phone: _phoneController.text.trim(),
        pin: _pinController.text.trim(),
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        email: _showEmailField && _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim().toLowerCase()
            : null,
      );

      if (mounted) {
        final phone8 = _authService.normalizePhone(_phoneController.text.trim());
        await SessionService.setClientSession(
          phoneE164: '+227$phone8',
          name: client.fullName,
          clientId: client.clientId,
        );
        notifySessionChanged();
        if (mounted) {
          unawaited(SentryMonitoringService.registrationCompleted(
            role: 'client',
            userId: client.clientId,
          ));
          await AppAnalyticsService.logSignUp(method: 'phone');
          await AppAnalyticsService.setUserRole('client');
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Compte créé avec succès !'),
              backgroundColor: AppTheme.primaryOrange,
            ),
          );
          if (ProfileCompletionHelper.isClientProfileComplete(client)) {
            if (kIsWeb) {
              context.go('/client-dashboard');
            } else {
              context.pushReplacement('/hello/client');
            }
          } else {
            context.pushReplacement('/client-profile-edit?required=1');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(e, 'Erreur lors de l\'inscription'),
          onRetry: () => _handleRegister(),
          showContactSupport: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkCard : null;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      Text(
                        'Créer un compte',
                        style: GoogleFonts.poppins(
                          fontSize: ResponsiveHelper.titleFontSize(context),
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 0.5),
                      Text(
                        'Inscrivez-vous pour réserver vos courses',
                        style: GoogleFonts.poppins(
                          fontSize: ResponsiveHelper.bodyFontSize(context),
                          fontWeight: FontWeight.w400,
                          color: secondaryColor,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      TextFormField(
                        controller: _firstNameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Prénom',
                          hintText: 'Jean',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.person_outline, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Prénom requis';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _lastNameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Nom',
                          hintText: 'Dupont',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.person_outline, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Nom requis';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _phoneController,
                        decoration: InputDecoration(
                          labelText: 'Numéro de téléphone',
                          hintText: '87776776',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.phone_outlined, color: secondaryColor),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(11),
                        ],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Numéro requis';
                          final d = v.replaceAll(RegExp(r'\D'), '');
                          if (d.length < 8) return 'Numéro invalide (8 chiffres)';
                          return null;
                        },
                      ),
                      if (_showEmailField) ...[
                        SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                        TextFormField(
                          controller: _emailController,
                          decoration: InputDecoration(
                            labelText: 'Adresse email (optionnel)',
                            hintText: 'exemple@email.com',
                            fillColor: fillColor,
                            filled: fillColor != null,
                            prefixIcon: Icon(Icons.email_outlined, color: secondaryColor),
                            border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) {
                            final value = v?.trim() ?? '';
                            if (value.isEmpty) return null;
                            if (!value.contains('@') || !value.contains('.')) {
                              return 'Email invalide';
                            }
                            return null;
                          },
                        ),
                      ] else ...[
                        SizedBox(height: ResponsiveHelper.verticalPadding(context) * 0.5),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => _showEmailField = true),
                            icon: Icon(Icons.add, size: 18, color: AppTheme.primaryOrange),
                            label: Text(
                              'Ajouter un email (optionnel)',
                              style: GoogleFonts.poppins(
                                fontSize: ResponsiveHelper.bodyFontSize(context),
                                fontWeight: FontWeight.w500,
                                color: AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _pinController,
                        decoration: InputDecoration(
                          labelText: 'Créer un mot de passe',
                          hintText: '4 à 6 chiffres',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: secondaryColor,
                            ),
                            onPressed: () => setState(() => _obscurePin = !_obscurePin),
                          ),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Mot de passe requis';
                          if (v.length < 4) return 'Le mot de passe doit avoir 4 à 6 chiffres';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextFormField(
                        controller: _confirmPinController,
                        decoration: InputDecoration(
                          labelText: 'Confirmer votre mot de passe',
                          fillColor: fillColor,
                          filled: fillColor != null,
                          prefixIcon: Icon(Icons.lock_outline, color: secondaryColor),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: secondaryColor,
                            ),
                            onPressed: () => setState(() => _obscureConfirmPin = !_obscureConfirmPin),
                          ),
                          border: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderColor)),
                        ),
                        obscureText: _obscureConfirmPin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Veuillez confirmer le mot de passe';
                          if (v != _pinController.text) return 'Les mots de passe ne correspondent pas';
                          return null;
                        },
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      ElevatedButton(
                        onPressed: _isLoading ? null : _handleRegister,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: theme.colorScheme.onPrimary,
                          padding: EdgeInsets.symmetric(
                            vertical: ResponsiveHelper.verticalPadding(context),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              ResponsiveHelper.borderRadius(context) * 0.75,
                            ),
                          ),
                        ),
                        child: _isLoading
                            ? SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.onPrimary),
                                ),
                              )
                            : Text(
                                'Créer mon compte',
                                style: GoogleFonts.poppins(
                                  fontSize: ResponsiveHelper.bodyFontSize(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context)),
                      TextButton(
                        onPressed: () => context.pop(),
                        child: Text(
                          'Déjà un compte ? Se connecter',
                          style: GoogleFonts.poppins(
                            fontSize: ResponsiveHelper.bodyFontSize(context),
                            fontWeight: FontWeight.w500,
                            color: onSurface,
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
                icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface, size: iconSize),
                onPressed: () => context.pop(),
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              const Spacer(),
              Text(
                'Inscription',
                style: GoogleFonts.poppins(
                  fontSize: titleSize * 1.1,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                  letterSpacing: -0.5,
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
}
