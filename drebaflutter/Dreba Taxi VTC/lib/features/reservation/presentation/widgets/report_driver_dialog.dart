import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

class ReportDriverResult {
  final String reason;
  final String? comment;

  const ReportDriverResult({required this.reason, this.comment});
}

Future<ReportDriverResult?> showReportDriverDialog(BuildContext context) async {
  String selectedReason = 'comportement';
  final commentController = TextEditingController();

  final reasons = <String, String>{
    'comportement': 'Comportement inapproprié',
    'retard': 'Retard important',
    'itineraire': 'Itinéraire incorrect',
    'vehicule': 'Véhicule non conforme',
    'paiement': 'Problème de paiement',
    'autre': 'Autre',
  };

  final result = await showModalBottomSheet<ReportDriverResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final theme = Theme.of(ctx);
        return Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Signaler ce chauffeur',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Votre signalement est confidentiel. Après 5 signalements, le compte du chauffeur est suspendu.',
                  style: GoogleFonts.poppins(fontSize: 13, height: 1.4),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ...reasons.entries.map((e) => RadioListTile<String>(
                      value: e.key,
                      groupValue: selectedReason,
                      title: Text(e.value, style: GoogleFonts.poppins()),
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedReason = v);
                      },
                    )),
                TextField(
                  controller: commentController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Détails (optionnel)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    HapticFeedbackHelper.medium();
                    Navigator.pop(
                      ctx,
                      ReportDriverResult(
                        reason: selectedReason,
                        comment: commentController.text.trim().isEmpty
                            ? null
                            : commentController.text.trim(),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.errorRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    'Envoyer le signalement',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  commentController.dispose();
  return result;
}
