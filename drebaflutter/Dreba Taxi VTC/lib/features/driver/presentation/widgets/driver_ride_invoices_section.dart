import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/ride_invoice_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/payment_confirmation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/widgets/driver_ride_amount_display.dart';
import 'driver_ride_dispute_sheet.dart';

/// Encaissements par course (factures) — section Finances > Transactions.
class DriverRideInvoicesSection extends StatelessWidget {
  const DriverRideInvoicesSection({super.key, required this.driverId});

  final String driverId;

  static final _numberFormat = NumberFormat('#,###', 'fr');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;

    return StreamBuilder<List<RideInvoice>>(
      stream: FirestoreService().watchDriverRideInvoices(driverId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(color: AppTheme.accentGold),
            ),
          );
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Impossible de charger les encaissements.',
              style: GoogleFonts.poppins(fontSize: 13, color: secondaryColor),
            ),
          );
        }

        final invoices = snapshot.data ?? [];
        final pendingExternalInvoices =
            invoices.where((inv) {
              final status = (inv.paymentStatus ?? '').toLowerCase();
              final method = (inv.paymentMethod ?? '').toLowerCase();
              return status == 'pending' &&
                  (method == 'cash' || method == 'nita' || method == 'amana');
            }).toList()..sort((a, b) {
              final ad = a.completedAt ?? a.createdAt;
              final bd = b.completedAt ?? b.createdAt;
              if (ad == null && bd == null) return 0;
              if (ad == null) return 1;
              if (bd == null) return -1;
              return bd.compareTo(ad);
            });
        final settledInvoices = invoices
            .where((inv) => !pendingExternalInvoices.contains(inv))
            .toList();
        if (invoices.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Aucun encaissement par course pour le moment.',
              style: GoogleFonts.poppins(fontSize: 13, color: secondaryColor),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withOpacity(
                        isDark ? 0.25 : 0.15,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.receipt_long_outlined,
                      size: 20,
                      color: AppTheme.primaryGreen,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Encaissements par course',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if (pendingExternalInvoices.isNotEmpty) ...[
              Text(
                'Paiements non finalisés (rare)',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentGold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Normalement confirmés automatiquement à « Terminer ». '
                'Utilisez Confirmer ou Signaler un problème si besoin.',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 8),
              ...pendingExternalInvoices.map(
                (inv) => _PendingExternalInvoiceTile(
                  invoice: inv,
                  driverId: driverId,
                ),
              ),
              const SizedBox(height: 12),
            ],
            ...settledInvoices.map((inv) => _InvoiceTile(invoice: inv)),
            if (settledInvoices.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  'Aucun encaissement confirmé pour le moment.',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: secondaryColor,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PendingExternalInvoiceTile extends StatefulWidget {
  const _PendingExternalInvoiceTile({
    required this.invoice,
    required this.driverId,
  });

  final RideInvoice invoice;
  final String driverId;

  @override
  State<_PendingExternalInvoiceTile> createState() =>
      _PendingExternalInvoiceTileState();
}

class _PendingExternalInvoiceTileState
    extends State<_PendingExternalInvoiceTile> {
  bool _isSubmitting = false;

  String _paymentLabel(String? method) {
    switch (method?.toLowerCase()) {
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'cash':
      default:
        return 'Espèces';
    }
  }

  Future<void> _confirmPayment() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final method = (widget.invoice.paymentMethod ?? 'cash').toLowerCase();
    final confirmed = await PaymentConfirmationService().confirmExternalPayment(
      bookingId: widget.invoice.bookingId,
      driverId: widget.driverId,
      paymentMethod: method,
      confirmationMethod: 'driver_manual',
      skipMinDelay: true,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          confirmed
              ? 'Paiement ${_paymentLabel(method)} confirmé avec succès.'
              : 'Confirmation impossible (déjà traité, litige en cours, ou contrôle sécurité). Signalez un problème si besoin.',
        ),
        backgroundColor: confirmed
            ? AppTheme.successGreen
            : AppTheme.primaryOrange,
      ),
    );
  }

  Future<void> _openDispute() async {
    await showDriverRideDisputeSheet(
      context: context,
      bookingId: widget.invoice.bookingId,
      driverId: widget.driverId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final amount =
        widget.invoice.clientTotalCharged ?? widget.invoice.finalPrice;
    final paymentMethod = _paymentLabel(widget.invoice.paymentMethod);
    final date = widget.invoice.completedAt ?? widget.invoice.createdAt;
    final dateText = date == null
        ? 'Date indisponible'
        : DateFormat('dd/MM/yyyy HH:mm', 'fr').format(date);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            RideLabelHelper.rideNameFromId(widget.invoice.bookingId),
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$dateText • $paymentMethod',
            style: GoogleFonts.poppins(fontSize: 11.5, color: AppTheme.grey600),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${DriverRideInvoicesSection._numberFormat.format(amount.round())} FCFA',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppTheme.primaryGreen,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _confirmPayment,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline, size: 16),
                label: Text(_isSubmitting ? 'Confirmation...' : 'Confirmer'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryGreen,
                  foregroundColor: Colors.white,
                  textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isSubmitting ? null : _openDispute,
              child: Text(
                'Signaler un problème',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({required this.invoice});

  final RideInvoice invoice;

  static String _paymentLabel(String? method) {
    switch (method?.toLowerCase()) {
      case 'wallet':
        return 'Portefeuille client';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'cash':
        return 'Espèces';
      default:
        return method ?? '—';
    }
  }

  void _showDetail(BuildContext context) {
    final inv = invoice;
    final date = inv.completedAt ?? inv.createdAt;
    final dateStr = date != null
        ? DateFormat('dd/MM/yyyy à HH:mm', 'fr').format(date)
        : '—';
    final earnings = inv.driverEarnings + (inv.tipAmount ?? 0);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Détail de l\'encaissement',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              _row(
                ctx,
                'Course',
                RideLabelHelper.rideNameFromId(inv.bookingId),
              ),
              _row(ctx, 'Date', dateStr),
              _row(ctx, 'Paiement', _paymentLabel(inv.paymentMethod)),
              _row(
                ctx,
                'Prix course (verrouillé)',
                '${DriverRideInvoicesSection._numberFormat.format(inv.finalPrice.round())} FCFA',
              ),
              if ((inv.outstandingSettledAmount ?? 0) > 0)
                _row(
                  ctx,
                  'Régularisation',
                  '+${DriverRideInvoicesSection._numberFormat.format(inv.outstandingSettledAmount!.round())} FCFA',
                ),
              _row(
                ctx,
                'Total client',
                '${DriverRideInvoicesSection._numberFormat.format((inv.clientTotalCharged ?? inv.finalPrice).round())} FCFA',
              ),
              _row(
                ctx,
                'Commission',
                '-${DriverRideInvoicesSection._numberFormat.format(inv.commissionTotal.round())} FCFA',
              ),
              if (inv.tipAmount != null && inv.tipAmount! > 0)
                _row(
                  ctx,
                  'Pourboire',
                  '+${DriverRideInvoicesSection._numberFormat.format(inv.tipAmount!.round())} FCFA',
                ),
              const Divider(height: 24),
              _row(
                ctx,
                'Vos gains',
                '+${DriverRideInvoicesSection._numberFormat.format(earnings.round())} FCFA',
                highlight: true,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Fermer',
                  style: GoogleFonts.poppins(color: secondaryColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: highlight ? AppTheme.primaryGreen : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final date = invoice.completedAt ?? invoice.createdAt;
    final dateStr = date != null
        ? DateFormat('dd/MM/yyyy HH:mm', 'fr').format(date)
        : '—';
    final earnings = invoice.driverEarnings + (invoice.tipAmount ?? 0);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: isDark ? AppTheme.darkCard : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: () => _showDetail(context),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.directions_car_rounded,
                  color: AppTheme.primaryGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      RideLabelHelper.rideNameFromId(invoice.bookingId),
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      dateStr,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: secondaryColor,
                      ),
                    ),
                    Text(
                      _paymentLabel(invoice.paymentMethod),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.accentGold,
                      ),
                    ),
                  ],
                ),
              ),
              DriverRideAmountDisplay(
                netAmount: earnings,
                grossAmount: invoice.finalPrice,
                showPlusPrefix: true,
                netFontSize: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
