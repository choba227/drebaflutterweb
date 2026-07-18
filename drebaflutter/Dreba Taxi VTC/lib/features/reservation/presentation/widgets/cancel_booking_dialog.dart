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

/// Feuille d'annulation — design aligné sur le panneau « Votre chauffeur arrive ».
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
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final sheetBg = isDark ? AppTheme.darkSurface : Colors.white;
      final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
      final titleColor = isDark ? Colors.white : AppTheme.primaryBlack;
      final secondaryColor =
          isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
      final chipIdle = isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey100;
      final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
      final safeBottom = MediaQuery.paddingOf(ctx).bottom;

      return StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
                  maxWidth: 560,
                ),
                child: Material(
                  color: sheetBg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(30),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    decoration: BoxDecoration(
                      color: sheetBg,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.28 : 0.14,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, -6),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: Container(
                                    width: 46,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: borderColor,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'Annuler la réservation',
                                  style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: titleColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Indiquez la raison de l\'annulation (optionnel)',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: secondaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Flexible(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(
                                18,
                                14,
                                18,
                                12 + safeBottom * 0.2,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryOrange
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppTheme.primaryOrange
                                            .withValues(alpha: 0.22),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline_rounded,
                                          color: AppTheme.primaryOrange,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Après 5 annulations de courses déjà acceptées par un chauffeur, votre compte peut être suspendu. '
                                            'Une fois débloqué par Dréba, vous disposez à nouveau de 5 annulations avant blocage.',
                                            style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              height: 1.4,
                                              fontWeight: FontWeight.w500,
                                              color: secondaryColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (warningMessage != null &&
                                      warningMessage.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: AppTheme.errorRed
                                            .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: AppTheme.errorRed
                                              .withValues(alpha: 0.28),
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                            Icons.warning_amber_rounded,
                                            color: AppTheme.errorRed,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              warningMessage,
                                              style: GoogleFonts.poppins(
                                                fontSize: 13,
                                                color: AppTheme.errorRed,
                                                fontWeight: FontWeight.w600,
                                                height: 1.35,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: kCancelReasons.map((reason) {
                                      final isSelected =
                                          selectedReason == reason;
                                      final isOther = reason == 'Autre' ||
                                          reason ==
                                              'La raison ne figure pas dans la liste';
                                      return InkWell(
                                        onTap: () {
                                          HapticFeedbackHelper.selection();
                                          setModalState(() {
                                            selectedReason = reason;
                                            showCustomField = isOther;
                                            if (!isOther) {
                                              customController.clear();
                                            }
                                          });
                                        },
                                        borderRadius: BorderRadius.circular(12),
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 11,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? AppTheme.primaryOrange
                                                    .withValues(alpha: 0.14)
                                                : chipIdle,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: isSelected
                                                  ? AppTheme.primaryOrange
                                                  : borderColor,
                                              width: isSelected ? 1.5 : 1,
                                            ),
                                          ),
                                          child: Text(
                                            reason,
                                            style: GoogleFonts.poppins(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: isSelected
                                                  ? AppTheme.primaryOrange
                                                  : titleColor,
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                  if (showCustomField) ...[
                                    const SizedBox(height: 14),
                                    Text(
                                      'Précisez votre raison',
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: secondaryColor,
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
                                        filled: true,
                                        fillColor: chipIdle,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide:
                                              BorderSide(color: borderColor),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide:
                                              BorderSide(color: borderColor),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: const BorderSide(
                                            color: AppTheme.primaryOrange,
                                            width: 2,
                                          ),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                      ),
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        color: titleColor,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryOrange
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppTheme.primaryOrange
                                            .withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.phone_in_talk_rounded,
                                              color: AppTheme.primaryOrange,
                                              size: 22,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                'Besoin d\'aide ? Appelez Dréba pour un autre chauffeur ou une réclamation.',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: titleColor,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 48,
                                          child: OutlinedButton.icon(
                                            onPressed: () async {
                                              HapticFeedbackHelper.medium();
                                              final uri =
                                                  Uri.parse('tel:$kDrebaPhone');
                                              if (await canLaunchUrl(uri)) {
                                                await launchUrl(uri);
                                              } else if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Impossible d\'appeler $kDrebaPhone',
                                                    ),
                                                    backgroundColor:
                                                        AppTheme.errorRed,
                                                  ),
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.phone_rounded,
                                              size: 20,
                                            ),
                                            label: Text(
                                              'Appeler Dréba',
                                              style: GoogleFonts.poppins(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  AppTheme.primaryOrange,
                                              side: const BorderSide(
                                                color: AppTheme.primaryOrange,
                                                width: 1.5,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: SizedBox(
                                          height: 52,
                                          child: ElevatedButton(
                                            onPressed: () => Navigator.pop(
                                              ctx,
                                              const CancelBookingResult(
                                                confirmed: false,
                                              ),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              elevation: 0,
                                              backgroundColor: chipIdle,
                                              foregroundColor: titleColor,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Text(
                                              'Ne pas annuler',
                                              style: GoogleFonts.poppins(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: SizedBox(
                                          height: 52,
                                          child: FilledButton(
                                            onPressed: () {
                                              HapticFeedbackHelper.heavy();
                                              Navigator.pop(
                                                ctx,
                                                CancelBookingResult(
                                                  confirmed: true,
                                                  reason: selectedReason,
                                                  reasonCustom: customController
                                                          .text
                                                          .trim()
                                                          .isNotEmpty
                                                      ? customController.text
                                                          .trim()
                                                      : null,
                                                ),
                                              );
                                            },
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  AppTheme.errorRed,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Text(
                                              'Confirmer',
                                              style: GoogleFonts.poppins(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  customController.dispose();
  return result ?? const CancelBookingResult(confirmed: false);
}
