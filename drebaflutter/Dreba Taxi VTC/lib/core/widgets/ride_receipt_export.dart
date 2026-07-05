import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/ride_invoice_model.dart';
import '../theme/app_theme.dart';
import '../utils/share_export_helper.dart';

/// Export PDF du reçu de course client.
class RideReceiptExport {
  RideReceiptExport._();

  static final _numberFormat = NumberFormat('#,###', 'fr');

  static Future<void> exportPdf({
    required RideInvoice invoice,
    required String pickupAddress,
    required String destinationAddress,
    String? driverName,
    String? clientName,
  }) async {
    final pdf = pw.Document();
    final total = invoice.clientTotalCharged ?? invoice.finalPrice;
    final gold = PdfColor(
      AppTheme.accentGold.red / 255,
      AppTheme.accentGold.green / 255,
      AppTheme.accentGold.blue / 255,
    );

    final rows = <List<String>>[
      ['Départ', pickupAddress],
      ['Destination', destinationAddress],
      if (driverName != null && driverName.isNotEmpty)
        ['Chauffeur', driverName],
      if (clientName != null && clientName.isNotEmpty) ['Client', clientName],
      ['Distance', '${invoice.distanceKm.toStringAsFixed(1)} km'],
      if (invoice.durationMinutes > 0)
        ['Durée', '${invoice.durationMinutes} min'],
      ['Tarif course', '${_fmt(invoice.rideFareAmount ?? invoice.finalPrice)} FCFA'],
      if ((invoice.tipAmount ?? 0) > 0)
        ['Pourboire', '${_fmt(invoice.tipAmount!)} FCFA'],
      if ((invoice.outstandingSettledAmount ?? 0) > 0)
        [
          'Régularisation',
          '${_fmt(invoice.outstandingSettledAmount!)} FCFA',
        ],
      if (invoice.paymentMethod != null && invoice.paymentMethod!.isNotEmpty)
        ['Paiement', invoice.paymentMethod!.toUpperCase()],
      [
        'Date',
        DateFormat('dd/MM/yyyy à HH:mm', 'fr')
            .format(invoice.completedAt ?? DateTime.now()),
      ],
      if (invoice.bookingId.isNotEmpty) ['N° course', invoice.bookingId],
    ];

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Center(
            child: pw.Text(
              'DREBA TAXI VTC',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: gold,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              'Reçu de course',
              style: const pw.TextStyle(fontSize: 12),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Center(
            child: pw.Text(
              '${_fmt(total)} FCFA',
              style: pw.TextStyle(
                fontSize: 26,
                fontWeight: pw.FontWeight.bold,
                color: gold,
              ),
            ),
          ),
          pw.SizedBox(height: 20),
          pw.Table.fromTextArray(
            headers: ['', ''],
            data: rows,
            headerStyle: const pw.TextStyle(fontSize: 0),
            cellStyle: const pw.TextStyle(fontSize: 11),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.2),
              1: const pw.FlexColumnWidth(2),
            },
          ),
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.Text(
              'Merci d\'avoir voyagé avec Taxi Dreba.',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    await shareExportBytes(
      bytes: bytes,
      filename: 'recu_course_${invoice.bookingId}.pdf',
      mimeType: 'application/pdf',
      text: 'Reçu de course Dreba',
    );
  }

  static String _fmt(double value) => _numberFormat.format(value.round());
}
