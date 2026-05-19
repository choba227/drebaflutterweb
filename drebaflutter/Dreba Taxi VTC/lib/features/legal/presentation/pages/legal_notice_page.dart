import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page Mentions légales (éditeur, hébergeur, contact).
class LegalNoticePage extends StatelessWidget {
  const LegalNoticePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Mentions légales',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(ResponsiveHelper.horizontalPadding(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title('Éditeur'),
            _paragraph('Application Dréba Taxi VTC. Pour toute précision sur l\'éditeur et l\'hébergeur, contactez-nous via l\'onglet Contact / Support.'),
            _title('Hébergement'),
            _paragraph('Les données et services sont hébergés sur des infrastructures sécurisées (Google Firebase / Google Cloud).'),
            _title('Contact'),
            _paragraph('Support et demandes (dont données personnelles) : utilisez la section Contact ou Support dans l\'application.'),
            _title('Propriété intellectuelle'),
            _paragraph('L\'application et son contenu sont protégés. Toute reproduction non autorisée est interdite.'),
          ],
        ),
      ),
    );
  }

  Widget _title(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppTheme.primaryBlack,
        ),
      ),
    );
  }

  Widget _paragraph(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        text,
        style: GoogleFonts.poppins(fontSize: 15, color: AppTheme.grey700),
      ),
    );
  }
}
