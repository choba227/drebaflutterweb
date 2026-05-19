import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../theme/app_theme.dart';

/// Données pour afficher un reçu de recharge (client ou chauffeur).
class RechargeReceiptData {
  const RechargeReceiptData({
    required this.userName,
    required this.amount,
    required this.balanceBefore,
    required this.balanceAfter,
    required this.paymentMethod,
    required this.dateTime,
    this.deductions = const [],
    this.isDriver = false,
  });

  final String userName;
  final double amount;
  final double balanceBefore;
  final double balanceAfter;
  final String paymentMethod;
  final DateTime dateTime;
  /// Ex: [('Pénalités', -500), ('Commission', -200)]
  final List<({String label, double amount})> deductions;
  final bool isDriver;
}

/// Reçu de recharge élégant avec logo DREBA, téléchargeable en image et PDF.
class RechargeReceiptWidget extends StatelessWidget {
  const RechargeReceiptWidget({
    super.key,
    required this.data,
    this.repaintKey,
  });

  final RechargeReceiptData data;
  final GlobalKey? repaintKey;

  static final _numberFormat = NumberFormat('#,###', 'fr');

  Color get _primaryColor =>
      data.isDriver ? AppTheme.accentGold : AppTheme.primaryGreen;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final bg = isDark ? AppTheme.darkCard : Colors.white;
    final textPrimary = isDark ? Colors.white : Colors.black87;
    final textSecondary = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    Widget content = RepaintBoundary(
      key: repaintKey,
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _primaryColor.withOpacity(0.4),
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
                  color: _primaryColor,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Reçu de recharge',
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _numberFormat.format(data.amount.round()) + ' FCFA',
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: _primaryColor,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _row('Bénéficiaire', data.userName, textPrimary, textSecondary),
            _row('Moyen', data.paymentMethod, textPrimary, textSecondary),
            _row('Date', DateFormat('dd/MM/yyyy HH:mm', 'fr').format(data.dateTime), textPrimary, textSecondary),
            const SizedBox(height: 10),
            _row('Solde avant', _numberFormat.format(data.balanceBefore.round()) + ' FCFA', textPrimary, textSecondary),
            _row('Solde après', _numberFormat.format(data.balanceAfter.round()) + ' FCFA', textPrimary, _primaryColor, bold: true),
            if (data.deductions.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Text(
                'Déductions',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              ...data.deductions.map((d) => Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(d.label, style: GoogleFonts.poppins(fontSize: 12, color: textPrimary)),
                    Text(
                      _numberFormat.format(d.amount.round()) + ' FCFA',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: d.amount < 0 ? AppTheme.errorRed : AppTheme.primaryGreen,
                      ),
                    ),
                  ],
                ),
              )),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    return content;
  }

  Widget _row(String label, String value, Color labelColor, Color valueColor, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.poppins(fontSize: 13, color: labelColor)),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: bold ? 16 : 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  /// Exporte le reçu en image (PNG) et ouvre le partage (enregistrer / partager).
  static Future<void> exportAsImage(GlobalKey repaintKey) async {
    final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('Reçu non prêt pour l\'export');
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw StateError('Impossible de générer l\'image');
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/recu_recharge_dreba_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File(path);
    await file.writeAsBytes(byteData.buffer.asUint8List());
    await Share.shareXFiles([XFile(path)], text: 'Reçu de recharge Dréba');
  }

  /// Génère un PDF et partage.
  static Future<void> exportAsPdf(RechargeReceiptData data) async {
    final pdf = pw.Document();
    final c = data.isDriver ? AppTheme.accentGold : AppTheme.primaryGreen;
    final primary = PdfColor(c.red / 255, c.green / 255, c.blue / 255);
    final numberFormat = NumberFormat('#,###', 'fr');

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(24),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text('DREBA', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: primary)),
              pw.SizedBox(height: 4),
              pw.Text('Reçu de recharge', style: const pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 16),
              pw.Text(
                '${numberFormat.format(data.amount.round())} FCFA',
                style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: primary),
              ),
              pw.SizedBox(height: 16),
              pw.Divider(),
              pw.SizedBox(height: 8),
              _pdfRow(ctx, 'Bénéficiaire', data.userName),
              _pdfRow(ctx, 'Moyen', data.paymentMethod),
              _pdfRow(ctx, 'Date', DateFormat('dd/MM/yyyy HH:mm', 'fr').format(data.dateTime)),
              pw.SizedBox(height: 6),
              _pdfRow(ctx, 'Solde avant', '${numberFormat.format(data.balanceBefore.round())} FCFA'),
              _pdfRow(ctx, 'Solde après', '${numberFormat.format(data.balanceAfter.round())} FCFA'),
              if (data.deductions.isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Divider(),
                pw.Text('Déductions', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                ...data.deductions.map((d) => pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(d.label, style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('${numberFormat.format(d.amount.round())} FCFA', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                )),
              ],
            ],
          );
        },
      ),
    );

    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/recu_recharge_dreba_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File(path);
    await file.writeAsBytes(await pdf.save());
    await Share.shareXFiles([XFile(path)], text: 'Reçu de recharge Dréba');
  }

  /// Affiche un dialogue avec le reçu et les boutons Image / PDF.
  static Future<void> showReceiptDialog(
    BuildContext context, {
    required RechargeReceiptData data,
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
              RechargeReceiptWidget(data: data, repaintKey: repaintKey),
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
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
        pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  );
}
