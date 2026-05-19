import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page Conditions générales d'utilisation (CGU).
class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Conditions générales d\'utilisation',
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
            _paragraph(
              'En utilisant l\'application Dréba Taxi VTC, vous acceptez les présentes conditions. Le service permet de réserver des courses auprès de chauffeurs partenaires.',
            ),
            _paragraph(
              'Vous vous engagez à fournir des informations exactes, à ne pas utiliser le service à des fins illégales et à respecter les chauffeurs et les autres utilisateurs.',
            ),
            _paragraph(
              'Les tarifs sont affichés avant confirmation. Le paiement est dû selon les modalités choisies (portefeuille ou autre). Les litiges peuvent être signalés via le support.',
            ),
            _paragraph(
              'Dréba se réserve le droit de suspendre ou résilier un compte en cas de non-respect des présentes conditions ou de comportement frauduleux.',
            ),
            _paragraph(
              'Dernière mise à jour : 2025.',
            ),
          ],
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
