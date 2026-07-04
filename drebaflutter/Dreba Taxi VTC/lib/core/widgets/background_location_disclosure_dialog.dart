import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// Texte du communiqué exigé par Google Play avant la demande de localisation en arrière-plan.
const String kBackgroundLocationDisclosureMessage = 
    'Taxi DREBA utilise votre localisation en arrière-plan uniquement pour les fonctionnalités '
    'essentielles du service chauffeur : partage de votre position en temps réel avec le client '
    'et l\'administration pendant que vous êtes en ligne et/ou sur une course active, y compris '
    'si l\'application est minimisée. Cette donnée n\'est pas utilisée pour la publicité.';

/// Affiche le communiqué (disclosure) puis demande la permission de localisation en arrière-plan.
/// À appeler avant d'activer le partage de position en arrière-plan (ex. mode en ligne chauffeur).
/// Retourne true si l'utilisateur a vu le communiqué et a accepté la demande (ou si déjà accordé).
Future<bool> requestBackgroundLocationWithDisclosure(BuildContext context) async {
  // Web : pas de locationAlways — Geolocator utilise l'API navigateur.
  if (kIsWeb) return true;

  try {
    final isAlways = await Permission.locationAlways.isGranted;
    final isWhenInUse = await Permission.locationWhenInUse.isGranted;
    if (isAlways) return true;

  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => const _BackgroundLocationDisclosureDialog(),
  );
  if (accepted != true || !context.mounted) return false;

  HapticFeedbackHelper.light();
  if (!isWhenInUse) {
    final whenInUse = await Permission.locationWhenInUse.request();
    if (!whenInUse.isGranted && !whenInUse.isPermanentlyDenied && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La localisation est nécessaire pour partager votre position.'),
          backgroundColor: AppTheme.primaryOrange,
        ),
      );
      return false;
    }
  }
  final always = await Permission.locationAlways.request();
  return always.isGranted;
  } catch (e) {
    return false;
  }
}

/// Dialog affichant le communiqué exigé par Google Play (visible avant l'invite système).
class _BackgroundLocationDisclosureDialog extends StatelessWidget {
  const _BackgroundLocationDisclosureDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(Icons.location_on_outlined, color: AppTheme.primaryGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Position en arrière-plan',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Text(
          kBackgroundLocationDisclosureMessage,
          style: GoogleFonts.poppins(fontSize: 15, height: 1.4, color: AppTheme.grey700),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            HapticFeedbackHelper.light();
            Navigator.of(context).pop(false);
          },
          child: Text('Plus tard', style: GoogleFonts.poppins(color: AppTheme.grey600)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.primaryGreen,
            foregroundColor: Colors.white,
          ),
          child: Text('Autoriser', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}
