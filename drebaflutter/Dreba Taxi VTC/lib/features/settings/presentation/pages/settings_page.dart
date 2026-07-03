import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/local_password_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/providers/session_provider.dart';
import '../../../../core/providers/theme_provider.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/settings_preferences_service.dart';
import '../../../../core/services/biometric_auth_service.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../../core/services/account_identity_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';
import '../../../auth/presentation/widgets/otp_code_dialog.dart';
import 'package:dreba_taxi_vtc/core/l10n/safe_app_localizations.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _authService = FirebaseAuthService();
  bool _emailNotifications = true;
  bool _smsNotifications = true;
  bool _pushNotifications = true;
  String _theme = 'system';
  bool _isDriver = false;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkUserType();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SettingsPreferencesService.loadAll();
    if (mounted) {
      final bioAvailable = await BiometricAuthService.isBiometricAvailable();
      setState(() {
        _emailNotifications = prefs.emailNotifications;
        _smsNotifications = prefs.smsNotifications;
        _pushNotifications = prefs.pushNotifications;
        _theme = prefs.theme;
        _biometricEnabled = prefs.biometricEnabled;
        _biometricAvailable = bioAvailable;
      });
    }
  }

  Future<void> _checkUserType() async {
    final driverId = await SessionService.getDriverId();
    if (mounted) {
      setState(() => _isDriver = driverId != null && driverId.isNotEmpty);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = safeAppLocalizations(context);
    final themeLabel = _theme == 'system'
        ? l10n.themeSystem
        : _theme == 'light'
            ? l10n.themeLight
            : l10n.themeDark;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.settingsTitle,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
        actions: const [ThemeShortcutButton()],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Section Notifications
            _buildSection(
              context,
              title: l10n.notifications,
              icon: Icons.notifications_outlined,
              children: [
                _buildSwitchTile(
                  context,
                  title: l10n.settingsEmailNotificationsTitle,
                  subtitle: l10n.settingsEmailNotificationsSubtitle,
                  value: _emailNotifications,
                  onChanged: (value) {
                    setState(() => _emailNotifications = value);
                    SettingsPreferencesService.setEmailNotifications(value);
                  },
                ),
                _buildSwitchTile(
                  context,
                  title: l10n.settingsSmsNotificationsTitle,
                  subtitle: l10n.settingsSmsNotificationsSubtitle,
                  value: _smsNotifications,
                  onChanged: (value) {
                    setState(() => _smsNotifications = value);
                    SettingsPreferencesService.setSmsNotifications(value);
                  },
                ),
                _buildSwitchTile(
                  context,
                  title: l10n.settingsPushNotificationsTitle,
                  subtitle: l10n.settingsPushNotificationsSubtitle,
                  value: _pushNotifications,
                  onChanged: (value) {
                    setState(() => _pushNotifications = value);
                    SettingsPreferencesService.setPushNotifications(value);
                  },
                  showNotificationOnEnable: true,
                  notificationTitle: l10n.notificationsEnabledTitle,
                  notificationBody: l10n.notificationsEnabledBody,
                ),
              ],
            ),

            // Section Préférences
            _buildSection(
              context,
              title: l10n.settingsSectionPreferences,
              icon: Icons.settings_outlined,
              children: [
                _buildListTile(
                  context,
                  title: l10n.theme,
                  subtitle: themeLabel,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(
                          l10n.settingsChooseTheme,
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.w700),
                        ),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _themeTile(context, l10n.themeSystem, 'system'),
                            _themeTile(context, l10n.themeLight, 'light'),
                            _themeTile(context, l10n.themeDark, 'dark'),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),

            // Section Paramètres chauffeur (visible uniquement pour les chauffeurs)
            if (_isDriver)
              _buildSection(
                context,
                title: l10n.settingsSectionRides,
                icon: Icons.directions_car_outlined,
                children: [
                  _buildListTile(
                    context,
                    title: l10n.settingsRideSettings,
                    subtitle: l10n.settingsRideSettingsSubtitle,
                    trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    onTap: () => context.push('/driver-settings'),
                  ),
                ],
              ),

            // Section Compte
            _buildSection(
              context,
              title: l10n.settingsSectionAccount,
              icon: Icons.person_outline,
              children: [
                _buildListTile(
                  context,
                  title: l10n.settingsEditProfile,
                  subtitle: l10n.settingsEditProfileSubtitle,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () async {
                    if (_isDriver) {
                      context.go('/driver-dashboard?tab=5');
                    } else {
                      await context.push('/client-profile-edit');
                      if (mounted) _loadPreferences();
                    }
                  },
                ),
                _buildListTile(
                  context,
                  title: l10n.settingsChangePin,
                  subtitle: l10n.settingsChangePinSubtitle,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => _showChangePasswordDialog(context),
                ),
                if (_authService.isEmailUser)
                  _buildListTile(
                    context,
                    title: l10n.settingsChangePassword,
                    subtitle: l10n.settingsChangePasswordSubtitle,
                    trailing: Icon(Icons.chevron_right,
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                    onTap: () => _showChangeFirebasePasswordDialog(context),
                  ),
              ],
            ),

            // Section Sécurité (MFA + Biométrie)
            _buildSection(
              context,
              title: l10n.settingsSectionSecurity,
              icon: Icons.security_outlined,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    'Deux mots de passe possibles : local (numéro, 4–32 caractères) '
                    'et email Firebase (min. 6 caractères) si vous utilisez les deux méthodes.',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      height: 1.4,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (_biometricAvailable)
                  _buildSwitchTile(
                    context,
                    title: 'Connexion par empreinte / Face ID',
                    subtitle: 'Connexion rapide par empreinte ou Face ID (après déconnexion manuelle)',
                    value: _biometricEnabled,
                    onChanged: (value) async {
                      setState(() => _biometricEnabled = value);
                      await SettingsPreferencesService.setBiometricEnabled(value);
                      if (!value) {
                        final bio = BiometricAuthService();
                        await bio.clearClientCredentials();
                        await bio.clearDriverCredentials();
                      }
                    },
                  ),
                _buildListTile(
                  context,
                  title: l10n.settingsMfaTitle,
                  subtitle: l10n.settingsMfaSubtitle,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => _showMfaEnrollmentFlow(context),
                ),
              ],
            ),

            // Section Aide
            _buildSection(
              context,
              title: l10n.settingsSectionHelp,
              icon: Icons.help_outline,
              children: [
                _buildListTile(
                  context,
                  title: l10n.settingsChatSupport,
                  subtitle: l10n.settingsChatSupportSubtitle,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => context.push('/support'),
                ),
                _buildListTile(
                  context,
                  title: l10n.settingsContactUs,
                  subtitle: l10n.settingsContactUsSubtitle,
                  trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => context.push('/contact'),
                ),
              ],
            ),

            // Section Mentions légales
            _buildSection(
              context,
              title: 'Mentions légales',
              icon: Icons.gavel_outlined,
              children: [
                _buildListTile(
                  context,
                  title: 'Politique de confidentialité',
                  subtitle: 'Données personnelles et RGPD',
                  trailing: Icon(Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => context.push('/privacy-policy'),
                ),
                _buildListTile(
                  context,
                  title: 'Conditions générales d\'utilisation',
                  subtitle: 'CGU',
                  trailing: Icon(Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => context.push('/terms'),
                ),
                _buildListTile(
                  context,
                  title: 'Mentions légales',
                  subtitle: 'Éditeur, hébergeur, contact',
                  trailing: Icon(Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onTap: () => context.push('/legal-notice'),
                ),
              ],
            ),

            // Bouton de déconnexion
            Padding(
              padding:
                  EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(
                          l10n.logoutConfirmTitle,
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.w700),
                        ),
                        content: Text(l10n.logoutConfirmMessage),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: Text(l10n.cancel),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(l10n.logoutConfirmTitle,
                                style: const TextStyle(color: AppTheme.errorRed)),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      // Vérifier si c'est un client ou un chauffeur
                      final clientPhone =
                          await SessionService.getClientPhoneE164();
                      if (clientPhone != null) {
                        await SessionService.clearClientSession();
                      } else {
                        await SessionService.clearDriverSession();
                      }
                      notifySessionChanged();
                      if (mounted) {
                        context.go('/welcome');
                      }
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: AppTheme.errorRed),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(ResponsiveHelper.borderRadius(context)),
                    ),
                  ),
                  child: Text(
                    l10n.logoutButton,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.errorRed,
                    ),
                  ),
                ),
              ),
            ),

            SizedBox(height: ResponsiveHelper.verticalPadding(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final verticalPadding = ResponsiveHelper.verticalPadding(context);
    final isDark = theme.brightness == Brightness.dark;
    final sectionColor = theme.cardTheme.color ?? theme.colorScheme.surface;
    final titleColor = theme.colorScheme.onSurface;
    final iconColor = isDark ? AppTheme.darkAccentYellow : AppTheme.primaryGreen;

    return Container(
      margin: EdgeInsets.only(
        top: verticalPadding,
        left: horizontalPadding,
        right: horizontalPadding,
      ),
      decoration: BoxDecoration(
        color: sectionColor,
        borderRadius:
            BorderRadius.circular(ResponsiveHelper.borderRadius(context) * 1.2),
        boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
        border: isDark ? Border.all(color: AppTheme.darkBorder, width: 1) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(horizontalPadding * 1.2),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 24),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: ResponsiveHelper.subtitleFontSize(context),
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor),
          ...children,
        ],
      ),
    )
        .animate()
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.1, end: 0, duration: 300.ms);
  }

  Widget _buildSwitchTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool showNotificationOnEnable = false,
    String? notificationTitle,
    String? notificationBody,
  }) {
    final theme = Theme.of(context);
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;

    return ListTile(
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.poppins(
          fontSize: 13,
          color: onSurfaceVariant,
        ),
      ),
      trailing: Switch(
        value: value,
        onChanged: (newValue) async {
          HapticFeedbackHelper.selection();
          onChanged(newValue);

          if (showNotificationOnEnable && newValue &&
              notificationTitle != null && notificationBody != null) {
            await NotificationService.showLocalNotification(
              title: notificationTitle,
              body: notificationBody,
            );
          }
        },
        activeThumbColor: isDark ? AppTheme.darkAccentYellow : AppTheme.primaryGreen,
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: horizontalPadding * 1.2,
        vertical: 8,
      ),
    );
  }

  Widget _themeTile(BuildContext context, String title, String value) {
    final selected = _theme == value;
    return ListTile(
      title: Text(title, style: GoogleFonts.poppins(fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
      leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant),
      onTap: () async {
        HapticFeedbackHelper.light();
        await applyTheme(value);
        if (context.mounted) {
          Navigator.pop(context);
          setState(() => _theme = value);
        }
      },
    );
  }

  Widget _buildListTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;

    return ListTile(
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.poppins(
          fontSize: 13,
          color: onSurfaceVariant,
        ),
      ),
      trailing: trailing,
      onTap: () {
        HapticFeedbackHelper.light();
        onTap();
      },
      contentPadding: EdgeInsets.symmetric(
        horizontal: horizontalPadding * 1.2,
        vertical: 8,
      ),
    );
  }

  Future<void> _showMfaEnrollmentFlow(BuildContext context) async {
    final l10n = safeAppLocalizations(context);
    final auth = FirebaseAuthService();
    final user = auth.getCurrentUser();
    if (user == null || user.isAnonymous) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.mfaLoginRequired),
            backgroundColor: AppTheme.grey700,
          ),
        );
      }
      return;
    }
    final enrolled = await auth.hasMfaEnrolled();
    if (context.mounted && enrolled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.mfaAlreadyEnabled),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
      return;
    }
    final phoneController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.mfaDialogTitle,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.mfaPhoneHint,
              style: GoogleFonts.poppins(fontSize: 14, color: AppTheme.grey600),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: l10n.phoneNumber,
                hintText: '87776776',
                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
              maxLength: 11,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.mfaSendCode),
          ),
        ],
      ),
    );
    if (submitted != true || !context.mounted) return;
    final phone = phoneController.text.trim();
    phoneController.dispose();
    if (phone.replaceAll(RegExp(r'\D'), '').length < 8) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.mfaInvalidPhone),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    try {
      final verificationId = await auth.sendMfaEnrollmentOtp(phone);
      if (!context.mounted) return;
      final codeSubmitted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => OtpCodeDialog(
          phoneNumber: auth.phoneToE164(phone),
          onSubmit: (code) async {
            await auth.enrollMfaSmsWithCode(verificationId, code);
          },
        ),
      );
      if (context.mounted && codeSubmitted == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.mfaEnabledSuccess),
            backgroundColor: AppTheme.primaryGreen,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${l10n.errorLabel}: ${e.toString().replaceFirst('Exception: ', '')}'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _showChangeFirebasePasswordDialog(BuildContext context) async {
    final l10n = safeAppLocalizations(context);
    final currentController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(
            l10n.changePasswordTitle,
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.changePasswordHint,
                  style: GoogleFonts.poppins(fontSize: 14, color: AppTheme.grey600),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: currentController,
                  obscureText: obscureCurrent,
                  decoration: InputDecoration(
                    labelText: l10n.currentPassword,
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(obscureCurrent ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => obscureCurrent = !obscureCurrent),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: newController,
                  obscureText: obscureNew,
                  decoration: InputDecoration(
                    labelText: l10n.newPassword,
                    prefixIcon: const Icon(Icons.lock),
                    suffixIcon: IconButton(
                      icon: Icon(obscureNew ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => obscureNew = !obscureNew),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: confirmController,
                  obscureText: obscureConfirm,
                  decoration: InputDecoration(
                    labelText: l10n.confirmPassword,
                    prefixIcon: const Icon(Icons.lock),
                    suffixIcon: IconButton(
                      icon: Icon(obscureConfirm ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => obscureConfirm = !obscureConfirm),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                currentController.dispose();
                newController.dispose();
                confirmController.dispose();
                Navigator.pop(ctx);
              },
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () async {
                final current = currentController.text;
                final newPass = newController.text;
                final confirm = confirmController.text;
                if (newPass.length < 6) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.passwordMinLength)),
                  );
                  return;
                }
                if (newPass != confirm) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.passwordMismatch)),
                  );
                  return;
                }
                try {
                  await _authService.changeFirebasePassword(
                    currentPassword: current,
                    newPassword: newPass,
                  );
                  currentController.dispose();
                  newController.dispose();
                  confirmController.dispose();
                  Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.passwordChangeSuccess),
                        backgroundColor: AppTheme.primaryGreen,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(e.toString().replaceFirst('Exception: ', '')),
                        backgroundColor: AppTheme.errorRed,
                      ),
                    );
                  }
                }
              },
              child: Text(l10n.change),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog(BuildContext context) async {
    final l10n = safeAppLocalizations(context);
    final oldPinController = TextEditingController();
    final newPinController = TextEditingController();
    final confirmPinController = TextEditingController();
    bool obscureOldPin = true;
    bool obscureNewPin = true;
    bool obscureConfirmPin = true;

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(
            l10n.settingsChangePin,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: oldPinController,
                  decoration: InputDecoration(
                    labelText: l10n.oldPin,
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureOldPin
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => obscureOldPin = !obscureOldPin);
                      },
                    ),
                  ),
                  obscureText: obscureOldPin,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: newPinController,
                  decoration: InputDecoration(
                    labelText: l10n.newPin,
                    prefixIcon: const Icon(Icons.lock),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNewPin
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => obscureNewPin = !obscureNewPin);
                      },
                    ),
                  ),
                  obscureText: obscureNewPin,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: confirmPinController,
                  decoration: InputDecoration(
                    labelText: l10n.confirmPin,
                    prefixIcon: const Icon(Icons.lock),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureConfirmPin
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => obscureConfirmPin = !obscureConfirmPin);
                      },
                    ),
                  ),
                  obscureText: obscureConfirmPin,
                  keyboardType: TextInputType.visiblePassword,
                  inputFormatters: LocalPasswordHelper.inputFormatters(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                oldPinController.dispose();
                newPinController.dispose();
                confirmPinController.dispose();
                Navigator.pop(context);
              },
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () async {
                final oldPin = oldPinController.text.trim();
                final newPin = newPinController.text.trim();
                final confirmPin = confirmPinController.text.trim();

                if (newPin != confirmPin) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.pinMismatch),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  return;
                }
                final passwordError = LocalPasswordHelper.validate(newPin);
                if (passwordError != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(passwordError),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  return;
                }

                try {
                  final auth = FirebaseAuthService();
                  final identity = AccountIdentityService();
                  final bio = BiometricAuthService();
                  final oldHash = auth.hashPin(oldPin);
                  final newHash = auth.hashPin(newPin);

                  if (_isDriver) {
                    final driverPhone = await SessionService.getDriverPhoneE164();
                    if (driverPhone == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.sessionNotFound),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }
                    final driverId = await SessionService.getDriverId();
                    final doc = await identity.findDriverDoc(
                      driverId: driverId,
                      phone: driverPhone,
                    );
                    if (doc == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.accountNotFound),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }
                    final storedPinHash = doc.data()?['pinHash'] as String?;
                    if (storedPinHash == null || storedPinHash != oldHash) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.oldPinIncorrect),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }
                    await doc.reference.update({
                      'pinHash': newHash,
                      'updatedAt': FieldValue.serverTimestamp(),
                    });
                    await bio.refreshDriverPasswordIfStored(
                      phone: auth.normalizePhone(driverPhone),
                      password: newPin,
                    );
                  } else {
                    final clientPhone = await SessionService.getClientPhoneE164();
                    if (clientPhone == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.sessionNotFound),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }

                    final sessionClientId = await SessionService.getClientId();
                    final doc = await identity.findClientDoc(
                      clientId: sessionClientId,
                      phone: clientPhone,
                    );

                    if (doc == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.accountNotFound),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }

                    final storedPinHash = doc.data()?['pinHash'] as String?;
                    if (storedPinHash == null || storedPinHash != oldHash) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.oldPinIncorrect),
                          backgroundColor: AppTheme.errorRed,
                        ),
                      );
                      return;
                    }

                    await doc.reference.update({
                      'pinHash': newHash,
                      'updatedAt': FieldValue.serverTimestamp(),
                    });
                    await bio.refreshClientPasswordIfStored(
                      phone: auth.normalizePhone(clientPhone),
                      password: newPin,
                    );
                  }

                  oldPinController.dispose();
                  newPinController.dispose();
                  confirmPinController.dispose();
                  Navigator.pop(context);

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.pinChangeSuccess),
                      backgroundColor: AppTheme.accentGold,
                    ),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${l10n.errorLabel}: $e'),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryGreen,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              child: Text(l10n.change),
            ),
          ],
        ),
      ),
    );
  }
}
