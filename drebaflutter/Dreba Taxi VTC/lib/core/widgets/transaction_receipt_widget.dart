import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/app_theme.dart';
import '../utils/share_export_helper.dart';

/// Données pour un reçu d'opération (retrait, pénalité, gain course, etc.).
class TransactionReceiptData {
  const TransactionReceiptData({
    required this.receiptTitle,
    required this.amount,
    required this.dateTime,
    required this.statusLabel,
    this.operationType,
    this.paymentMethod,
    this.reference,
    this.beneficiaryName,
    this.bookingId,
    this.isDebit = false,
    this.balanceBefore,
    this.balanceAfter,
    this.withdrawableBefore,
    this.withdrawableAfter,
  });

  /// Titre affiché sous le logo (ex. "Reçu de retrait", "Reçu de pénalité").
  final String receiptTitle;
  /// Libellé métier (ex. "Crédit course", "Commission").
  final String? operationType;
  /// Montant (négatif pour déductions).
  final double amount;
  final DateTime dateTime;
  final String statusLabel;
  final String? paymentMethod;
  /// Référence (ex. n° transaction, n° course).
  final String? reference;
  final String? bookingId;
  final String? beneficiaryName;
  /// Si true, montant affiché en rouge (sortie d'argent).
  final bool isDebit;
  /// Solde avant l'opération (affiché en bas des détails si présent avec [balanceAfter]).
  final double? balanceBefore;
  /// Solde après l'opération (affiché en bas des détails si présent avec [balanceBefore]).
  final double? balanceAfter;
  final double? withdrawableBefore;
  final double? withdrawableAfter;
}

/// Reçu d'opération élégant avec logo DREBA, export image et PDF.
class TransactionReceiptWidget extends StatelessWidget {
  const TransactionReceiptWidget({
    super.key,
    required this.data,
    this.repaintKey,
  });

  final TransactionReceiptData data;
  final GlobalKey? repaintKey;

  static final _numberFormat = NumberFormat('#,###', 'fr');

  Color get _amountColor =>
      data.isDebit ? AppTheme.errorRed : AppTheme.accentGold;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final bg = isDark ? AppTheme.darkCard : Colors.white;
    final textPrimary = isDark ? Colors.white : Colors.black87;
    final textSecondary = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final sign = data.amount < 0 ? '' : '+';
    final displayAmount = data.amount.abs();

    return RepaintBoundary(
      key: repaintKey,
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _amountColor.withOpacity(0.4),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Image.asset(
              'assets/icons/icone_logo_dreba.png',
              height: 60,
              width: 60,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Text(
                'DREBA',
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.accentGold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              data.receiptTitle,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '$sign${_numberFormat.format(displayAmount.round())} FCFA',
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: _amountColor,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            if (data.operationType != null && data.operationType!.isNotEmpty)
              _row('Opération', data.operationType!, textPrimary, textSecondary),
            _row('Date', DateFormat('dd/MM/yyyy à HH:mm', 'fr').format(data.dateTime), textPrimary, textSecondary),
            _row('Statut', data.statusLabel, textPrimary, textSecondary),
            if (data.paymentMethod != null && data.paymentMethod!.isNotEmpty)
              _row('Moyen', data.paymentMethod!, textPrimary, textSecondary),
            if (data.bookingId != null && data.bookingId!.isNotEmpty)
              _row('Course', data.bookingId!, textPrimary, textSecondary),
            if (data.reference != null && data.reference!.isNotEmpty)
              _row('Référence', data.reference!, textPrimary, textSecondary),
            if (data.beneficiaryName != null && data.beneficiaryName!.isNotEmpty)
              _row('Bénéficiaire', data.beneficiaryName!, textPrimary, textSecondary),
            if (data.balanceBefore != null && data.balanceAfter != null) ...[
              const SizedBox(height: 8),
              _row('Solde op. avant', '${_numberFormat.format(data.balanceBefore!.round())} FCFA', textPrimary, textSecondary),
              _row('Solde op. après', '${_numberFormat.format(data.balanceAfter!.round())} FCFA', textPrimary, _amountColor, bold: true),
            ],
            if (data.withdrawableBefore != null && data.withdrawableAfter != null) ...[
              _row('Gains retirables avant', '${_numberFormat.format(data.withdrawableBefore!.round())} FCFA', textPrimary, textSecondary),
              _row('Gains retirables après', '${_numberFormat.format(data.withdrawableAfter!.round())} FCFA', textPrimary, _amountColor, bold: true),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, Color labelColor, Color valueColor, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(fontSize: 13, color: labelColor)),
          Flexible(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: bold ? 14 : 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: valueColor,
              ),
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// Exporte le reçu en PNG et ouvre le partage (enregistrer / partager).
  static Future<void> exportAsImage(GlobalKey repaintKey) async {
    final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('Reçu non prêt pour l\'export');
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw StateError('Impossible de générer l\'image');
    await shareExportBytes(
      bytes: byteData.buffer.asUint8List(),
      filename: 'recu_dreba_${DateTime.now().millisecondsSinceEpoch}.png',
      mimeType: 'image/png',
      text: 'Reçu Dréba',
    );
  }

  static Future<void> exportAsPdf(TransactionReceiptData data) async {
    final pdf = pw.Document();
    final c = data.isDebit ? AppTheme.errorRed : AppTheme.accentGold;
    final primary = PdfColor(c.red / 255, c.green / 255, c.blue / 255);
    final numberFormat = NumberFormat('#,###', 'fr');
    final sign = data.amount < 0 ? '' : '+';
    final displayAmount = data.amount.abs();

    final rows = <List<String>>[
      if (data.operationType != null && data.operationType!.isNotEmpty)
        ['Opération', data.operationType!],
      ['Date', DateFormat('dd/MM/yyyy à HH:mm', 'fr').format(data.dateTime)],
      ['Statut', data.statusLabel],
      if (data.paymentMethod != null && data.paymentMethod!.isNotEmpty)
        ['Moyen', data.paymentMethod!],
      if (data.bookingId != null && data.bookingId!.isNotEmpty)
        ['Course', data.bookingId!],
      if (data.reference != null && data.reference!.isNotEmpty)
        ['Référence', data.reference!],
      if (data.beneficiaryName != null && data.beneficiaryName!.isNotEmpty)
        ['Bénéficiaire', data.beneficiaryName!],
      if (data.balanceBefore != null && data.balanceAfter != null) ...[
        ['Solde op. avant', '${numberFormat.format(data.balanceBefore!.round())} FCFA'],
        ['Solde op. après', '${numberFormat.format(data.balanceAfter!.round())} FCFA'],
      ],
      if (data.withdrawableBefore != null && data.withdrawableAfter != null) ...[
        [
          'Gains retirables avant',
          '${numberFormat.format(data.withdrawableBefore!.round())} FCFA',
        ],
        [
          'Gains retirables après',
          '${numberFormat.format(data.withdrawableAfter!.round())} FCFA',
        ],
      ],
    ];

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context ctx) => [
          pw.Center(
            child: pw.Text(
              'DREBA TAXI VTC',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor(
                  AppTheme.accentGold.red / 255,
                  AppTheme.accentGold.green / 255,
                  AppTheme.accentGold.blue / 255,
                ),
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              data.receiptTitle,
              style: const pw.TextStyle(fontSize: 12),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Center(
            child: pw.Text(
              '$sign${numberFormat.format(displayAmount.round())} FCFA',
              style: pw.TextStyle(
                fontSize: 26,
                fontWeight: pw.FontWeight.bold,
                color: primary,
              ),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Divider(),
          pw.SizedBox(height: 10),
          for (final row in rows) _pdfRow(ctx, row[0], row[1]),
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.Text(
              'Merci de votre confiance — Dréba VTC',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
        ],
      ),
    );

    await shareExportBytes(
      bytes: await pdf.save(),
      filename: 'recu_dreba_${DateTime.now().millisecondsSinceEpoch}.pdf',
      mimeType: 'application/pdf',
      text: 'Reçu Dréba',
    );
  }

  /// Affiche le reçu avec boutons Image et PDF (partage / enregistrement).
  static Future<void> showReceiptDialog(
    BuildContext context, {
    required TransactionReceiptData data,
  }) async {
    final repaintKey = GlobalKey();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TransactionReceiptWidget(data: data, repaintKey: repaintKey),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await exportAsImage(repaintKey);
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Export image impossible: ${e.toString().replaceFirst(RegExp(r'^[^:]+: '), '')}'),
                              backgroundColor: AppTheme.errorRed,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.image_outlined, size: 20),
                    label: const Text('Image'),
                  ),
                  const SizedBox(width: 12),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await exportAsPdf(data);
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Export PDF impossible: ${e.toString().replaceFirst(RegExp(r'^[^:]+: '), '')}'),
                              backgroundColor: AppTheme.errorRed,
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                    label: const Text('PDF'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}

pw.Widget _pdfRow(pw.Context ctx, String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  );
}
