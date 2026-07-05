import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/app_theme.dart';

/// Choix d'une application de navigation externe (Google Maps ou Waze).
Future<void> showExternalNavigationPicker(
  BuildContext context, {
  required LatLng target,
  LatLng? origin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.grey300,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Autre application',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Ouvrir l\'itinéraire dans Google Maps ou Waze',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.map, color: AppTheme.primaryOrange),
                title: Text(
                  'Google Maps',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Itinéraire détaillé'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _openGoogleMaps(target: target, origin: origin);
                },
              ),
              ListTile(
                leading: const Icon(Icons.navigation, color: AppTheme.accentGold),
                title: Text(
                  'Waze',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Trafic en temps réel'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _openWaze(target: target);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _openGoogleMaps({
  required LatLng target,
  LatLng? origin,
}) async {
  final dest = '${target.latitude},${target.longitude}';
  final url = origin != null
      ? 'https://www.google.com/maps/dir/?api=1&origin=${origin.latitude},${origin.longitude}&destination=$dest&travelmode=driving'
      : 'https://www.google.com/maps/dir/?api=1&destination=$dest&travelmode=driving';
  final uri = Uri.parse(url);
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

Future<void> _openWaze({required LatLng target}) async {
  final uri = Uri.parse(
    'https://waze.com/ul?ll=${target.latitude},${target.longitude}&navigate=yes',
  );
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
