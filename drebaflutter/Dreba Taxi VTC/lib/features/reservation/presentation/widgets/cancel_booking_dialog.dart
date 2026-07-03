import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

/// Numéro DREBA pour réserver ou se plaindre
const String kDrebaPhone = '+22787776776';

/// Raisons prédéfinies d'annulation (cliquables)
const List<String> kCancelReasons = [
  'Changement de plan',
  'Trop long d\'attente',
  'Prix trop élevé',
  'Erreur de réservation',
  'J\'ai trouvé un autre moyen',
  'Autre',
  'La raison ne figure pas dans la liste',
];

/// Résultat du dialogue d'annulation
class CancelBookingResult {
  final bool confirmed;
  final String? reason;
  final String? reasonCustom;

  const CancelBookingResult({
    required this.confirmed,
    this.reason,
    this.reasonCustom,
  });
}

/// Dialogue d'annulation avec raisons cliquables, champ personnalisé et appel DREBA.
/// [warningMessage] : message d'avertissement affiché (ex. pénalité possible pour le chauffeur).
Future<CancelBookingResult> showCancelBookingDialog(
  BuildContext context, {
  String? warningMessage,
}) async {
  String? selectedReason;
  final customController = TextEditingController();
  bool showCustomField = false;

  final result = await showModalBottomSheet<CancelBookingResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Annuler la réservation',
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryBlack,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Indiquez la raison de l\'annulation (optionnel)',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: AppTheme.grey600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.primaryOrange.withOpacity(0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: AppTheme.primaryOrange,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Après 5 annulations de courses déjà acceptées par un chauffeur, votre compte peut être suspendu. '
                                'Une fois débloqué par Dréba, vous disposez à nouveau de 5 annulations avant blocage.',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppTheme.grey700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (warningMessage != null && warningMessage.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.errorRed.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.errorRed.withOpacity(0.3)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.warning_amber_rounded, color: AppTheme.errorRed, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  warningMessage,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    color: AppTheme.errorRed,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: kCancelReasons.map((reason) {
                          final isSelected = selectedReason == reason;
                          final isOther = reason == 'Autre' ||
                              reason == 'La raison ne figure pas dans la liste';
                          return InkWell(
                            onTap: () {
                              HapticFeedbackHelper.selection();
                              setModalState(() {
                                selectedReason = reason;
                                showCustomField = isOther;
                                if (!isOther) customController.clear();
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.primaryOrange.withOpacity(0.15)
                                    : AppTheme.grey100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.primaryOrange
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                reason,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: isSelected
                                      ? AppTheme.primaryOrange
                                      : AppTheme.primaryBlack,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      if (showCustomField) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Précisez votre raison (si elle ne figure pas dans la liste)',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: AppTheme.grey600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: customController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: 'Décrivez votre raison...',
                            hintStyle: GoogleFonts.poppins(
                              fontSize: 14,
                              color: AppTheme.grey500,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: AppTheme.grey300),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: AppTheme.grey300),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppTheme.primaryOrange,
                                width: 2,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: AppTheme.primaryBlack,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrange.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.primaryOrange.withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.phone_in_talk,
                                  color: AppTheme.primaryOrange,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Besoin d\'aide ? Appelez DREBA pour réserver un autre chauffeur ou vous plaindre.',
                                    style: GoogleFonts.poppins(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.primaryBlack,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  HapticFeedbackHelper.medium();
                                  final uri = Uri.parse('tel:$kDrebaPhone');
                                  if (await canLaunchUrl(uri)) {
                                    await launchUrl(uri);
                                  } else {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Impossible d\'appeler $kDrebaPhone',
                                          ),
                                          backgroundColor: AppTheme.errorRed,
                                        ),
                                      );
                                    }
                                  }
                                },
                                icon: const Icon(Icons.phone, size: 20),
                                label: Text(
                                  'Appeler DREBA ($kDrebaPhone)',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.primaryOrange,
                                  side: const BorderSide(
                                      color: AppTheme.primaryOrange),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(ctx,
                                  const CancelBookingResult(confirmed: false)),
                              child: Text(
                                'Ne pas annuler',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.grey600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                HapticFeedbackHelper.heavy();
                                Navigator.pop(
                                    ctx,
                                    CancelBookingResult(
                                      confirmed: true,
                                      reason: selectedReason,
                                      reasonCustom: customController.text
                                              .trim()
                                              .isNotEmpty
                                          ? customController.text.trim()
                                          : null,
                                    ));
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.errorRed,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                'Confirmer l\'annulation',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  customController.dispose();
  return result ?? const CancelBookingResult(confirmed: false);
}
