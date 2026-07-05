import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/driver_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page dédiée aux paramètres de prise de course pour les chauffeurs.
/// Accessible depuis le menu chauffeur et la page Paramètres.
class DriverSettingsPage extends StatefulWidget {
  const DriverSettingsPage({super.key});

  @override
  State<DriverSettingsPage> createState() => _DriverSettingsPageState();
}

class _DriverSettingsPageState extends State<DriverSettingsPage> {
  double _radiusKm = DriverSettingsService.defaultRadiusKm;
  bool _notificationSounds = DriverSettingsService.defaultNotificationSounds;
  bool _autoNavigate = DriverSettingsService.defaultAutoNavigate;
  bool _vibration = DriverSettingsService.defaultVibration;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final radius = await DriverSettingsService.getRadiusKm();
    final sounds = await DriverSettingsService.getNotificationSoundsEnabled();
    final autoNav = await DriverSettingsService.getAutoNavigateEnabled();
    final vibration = await DriverSettingsService.getVibrationEnabled();
    if (mounted) {
      setState(() {
        _radiusKm = radius;
        _notificationSounds = sounds;
        _autoNavigate = autoNav;
        _vibration = vibration;
        _isLoading = false;
      });
    }
  }

  Future<void> _resetToDefaults() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Réinitialiser',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Réinitialiser tous les paramètres de prise de course aux valeurs par défaut ?',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Annuler', style: GoogleFonts.poppins()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryBlack,
              foregroundColor: Colors.white,
            ),
            child: Text('Réinitialiser', style: GoogleFonts.poppins()),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await DriverSettingsService.resetToDefaults();
      await _loadSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paramètres réinitialisés'),
            backgroundColor: AppTheme.primaryBlack,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = ResponsiveHelper.spacing(context);
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      backgroundColor: AppTheme.grey50,
      appBar: AppBar(
        title: Text(
          'Paramètres de prise de course',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryBlack,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.primaryBlack),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.all(horizontalPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  _buildSection(
                    title: 'Zone de réception',
                    icon: Icons.radar,
                    children: [
                      Text(
                        'Rayon de réception des demandes',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryBlack,
                        ),
                      ),
                      Text(
                        'Les demandes dans un rayon de ${_radiusKm.toStringAsFixed(0)} km autour de vous seront visibles.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: AppTheme.grey600,
                        ),
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: AppTheme.primaryOrange,
                          inactiveTrackColor: AppTheme.grey300,
                          thumbColor: AppTheme.primaryOrange,
                          overlayColor: AppTheme.primaryOrange.withOpacity(0.2),
                        ),
                        child: Slider(
                          value: _radiusKm,
                          min: 2.0,
                          max: 25.0,
                          divisions: 23,
                          label: '${_radiusKm.toStringAsFixed(0)} km',
                          onChanged: (v) async {
                            await DriverSettingsService.setRadiusKm(v);
                            if (mounted) setState(() => _radiusKm = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: 'Notifications',
                    icon: Icons.notifications_active_outlined,
                    children: [
                      SwitchListTile(
                        title: Text(
                          'Sons de notification',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Jouer un son pour les nouvelles demandes',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppTheme.grey600,
                          ),
                        ),
                        value: _notificationSounds,
                        onChanged: (v) async {
                          await DriverSettingsService
                              .setNotificationSoundsEnabled(v);
                          if (mounted) setState(() => _notificationSounds = v);
                        },
                        activeThumbColor: AppTheme.primaryOrange,
                      ),
                      SwitchListTile(
                        title: Text(
                          'Vibration',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Vibrer à l\'arrivée d\'une nouvelle demande',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppTheme.grey600,
                          ),
                        ),
                        value: _vibration,
                        onChanged: (v) async {
                          await DriverSettingsService.setVibrationEnabled(v);
                          if (mounted) setState(() => _vibration = v);
                          if (v) HapticFeedback.mediumImpact();
                        },
                        activeThumbColor: AppTheme.primaryOrange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildSection(
                    title: 'Navigation',
                    icon: Icons.navigation_outlined,
                    children: [
                      SwitchListTile(
                        title: Text(
                          'Navigation automatique',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Ouvrir la navigation 3D après acceptation d\'une course',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppTheme.grey600,
                          ),
                        ),
                        value: _autoNavigate,
                        onChanged: (v) async {
                          await DriverSettingsService.setAutoNavigateEnabled(v);
                          if (mounted) setState(() => _autoNavigate = v);
                        },
                        activeThumbColor: AppTheme.primaryOrange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _resetToDefaults,
                      icon: const Icon(Icons.restore, size: 20),
                      label: Text(
                        'Réinitialiser aux valeurs par défaut',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.grey600,
                        side: BorderSide(color: AppTheme.grey400),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: padding * 2),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/driver-training'),
                      icon: const Icon(Icons.school_outlined),
                      label: Text(
                        'Formation chauffeur',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryOrange,
                        side: const BorderSide(color: AppTheme.primaryOrange),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  SizedBox(height: padding * 2),
                ],
              ),
            ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final borderRadius = ResponsiveHelper.borderRadius(context);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        boxShadow: ResponsiveHelper.cardShadows(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(horizontalPadding * 1.2),
            child: Row(
              children: [
                Icon(icon, color: AppTheme.primaryOrange, size: 24),
                SizedBox(width: horizontalPadding * 0.8),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding * 1.2,
              vertical: horizontalPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
