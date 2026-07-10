import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/wallet_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

/// Dialogue de demande de retrait des gains retirables (crédit client).
Future<bool> showDriverWithdrawRequestDialog({
  required BuildContext context,
  required String driverId,
  String? driverPhoneE164,
  required double maxAmount,
}) async {
  const minAmount = 1000.0;
  const quickAmounts = [2000.0, 5000.0, 10000.0, 20000.0];
  const whatsApp = '22787776776';
  final numberFormat = NumberFormat('#,###', 'fr');
  final controller = TextEditingController();
  String? selectedMethod;

  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setState) {
          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          final onSurface = theme.colorScheme.onSurface;
          final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
          return AlertDialog(
            backgroundColor: isDark
                ? AppTheme.darkSurfaceContainer
                : theme.dialogTheme.backgroundColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              'Retirer mes gains',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Disponible : ${numberFormat.format(maxAmount.round())} FCFA',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: AppTheme.primaryGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Montant (min ${numberFormat.format(minAmount.round())} FCFA)',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final amt in quickAmounts)
                        if (amt <= maxAmount)
                          FilterChip(
                            label: Text(
                              '${numberFormat.format(amt.round())} F',
                            ),
                            selected: controller.text == amt.toStringAsFixed(0),
                            onSelected: (_) {
                              controller.text = amt.toStringAsFixed(0);
                              setState(() {});
                            },
                          ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Montant en FCFA',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Mode de retrait',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('NITA'),
                        selected: selectedMethod == 'nita',
                        onSelected: (_) =>
                            setState(() => selectedMethod = 'nita'),
                      ),
                      ChoiceChip(
                        label: const Text('AMANA'),
                        selected: selectedMethod == 'amana',
                        onSelected: (_) =>
                            setState(() => selectedMethod = 'amana'),
                      ),
                      ChoiceChip(
                        label: const Text('WhatsApp'),
                        selected: selectedMethod == 'whatsapp',
                        onSelected: (_) =>
                            setState(() => selectedMethod = 'whatsapp'),
                      ),
                    ],
                  ),
                  if (selectedMethod == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Choisissez un mode de retrait.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Annuler', style: GoogleFonts.poppins()),
              ),
              ElevatedButton(
                onPressed: selectedMethod == null
                    ? null
                    : () {
                        final v = double.tryParse(
                          controller.text.replaceAll(RegExp(r'[^\d.]'), ''),
                        );
                        if (v == null || v < minAmount) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Minimum : ${minAmount.toStringAsFixed(0)} FCFA',
                              ),
                              backgroundColor: AppTheme.errorRed,
                            ),
                          );
                          return;
                        }
                        if (v > maxAmount) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Maximum : ${maxAmount.toStringAsFixed(0)} FCFA',
                              ),
                              backgroundColor: AppTheme.errorRed,
                            ),
                          );
                          return;
                        }
                        Navigator.pop(ctx, {
                          'amount': v,
                          'method': selectedMethod,
                        });
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryGreen,
                ),
                child: const Text('Demander le retrait'),
              ),
            ],
          );
        },
      );
    },
  );

  if (result == null || !context.mounted) return false;
  final amount = result['amount'] as double? ?? 0;
  final method = result['method'] as String?;
  if (amount < minAmount || method == null) return false;

  final ok = await WalletService.requestDriverWithdrawalForSession(
    driverId: driverId,
    phoneE164: driverPhoneE164,
    amount: amount,
    withdrawalMethod: method,
  );
  if (!context.mounted) return ok;

  if (ok) {
    HapticFeedbackHelper.medium();
    if (method == 'whatsapp') {
      final message =
          'Bonjour, je souhaite faire une demande de retrait *${amount.toStringAsFixed(0)} FCFA* '
          'depuis mes gains retirables.\n'
          'Méthode: ${method.toUpperCase()}\n'
          'ID chauffeur: $driverId\n'
          'Merci de valider côté admin.';
      final uri = Uri.parse(
        'https://wa.me/$whatsApp?text=${Uri.encodeComponent(message)}',
      );
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!context.mounted) return ok;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          method == 'whatsapp'
              ? 'Demande enregistrée en attente d\'approbation admin. Complétez via WhatsApp.'
              : 'Demande de retrait enregistrée en attente d\'approbation admin.',
        ),
        backgroundColor: AppTheme.successGreen,
      ),
    );
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Erreur lors du retrait.'),
        backgroundColor: AppTheme.errorRed,
      ),
    );
  }
  return ok;
}
