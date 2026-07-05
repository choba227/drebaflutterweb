import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/ride_invoice_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/payment_confirmation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/widgets/driver_ride_amount_display.dart';

/// Encaissements par course (factures) — section Finances > Mouvements.
class DriverRideInvoicesSection extends StatelessWidget {
  const DriverRideInvoicesSection({
    super.key,
    required this.driverId,
  });

  final String driverId;

  static final _numberFormat = NumberFormat('#,###', 'fr');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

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
                      color: AppTheme.primaryGreen.withOpacity(isDark ? 0.25 : 0.15),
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
            ...invoices.map(
              (inv) => _InvoiceTile(invoice: inv, driverId: driverId),
            ),
          ],
        );
      },
    );
  }
}

class _InvoiceTile extends StatefulWidget {
  const _InvoiceTile({required this.invoice, required this.driverId});

  final RideInvoice invoice;
  final String driverId;

  @override
  State<_InvoiceTile> createState() => _InvoiceTileState();
}

class _InvoiceTileState extends State<_InvoiceTile> {
  bool _isConfirming = false;

  RideInvoice get invoice => widget.invoice;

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

  Future<void> _confirmPayment(BuildContext sheetContext) async {
    final method = (invoice.paymentMethod ?? '').toLowerCase();
    if (!{'cash', 'nita', 'amana'}.contains(method)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Confirmer l\'encaissement',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Text(
          method == 'cash'
              ? 'Confirmez avoir reçu ${(invoice.clientTotalCharged ?? invoice.finalPrice).toStringAsFixed(0)} FCFA en espèces.'
              : 'Confirmez avoir reçu le paiement $method.',
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _isConfirming = true);
    final success = await PaymentConfirmationService().confirmExternalPayment(
      bookingId: invoice.bookingId,
      driverId: widget.driverId,
      paymentMethod: method,
    );
    if (!mounted) return;
    setState(() => _isConfirming = false);
    if (success) {
      Navigator.pop(sheetContext);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paiement confirmé. Gains crédités si éligibles.'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de confirmer. Réessayez dans quelques minutes.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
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
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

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
              _row(ctx, 'Course', RideLabelHelper.rideNameFromId(inv.bookingId)),
              _row(ctx, 'Date', dateStr),
              _row(ctx, 'Paiement', _paymentLabel(inv.paymentMethod)),
              _row(
                ctx,
                'Prix client',
                '${DriverRideInvoicesSection._numberFormat.format(inv.finalPrice.round())} FCFA',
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
              if (inv.paymentStatus == 'pending' &&
                  {'cash', 'nita', 'amana'}
                      .contains((inv.paymentMethod ?? '').toLowerCase())) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isConfirming
                        ? null
                        : () => _confirmPayment(ctx),
                    icon: _isConfirming
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.payments_outlined),
                    label: Text(
                      inv.paymentMethod == 'cash'
                          ? 'Confirmer espèces reçues'
                          : 'Confirmer paiement ${inv.paymentMethod?.toUpperCase()}',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Fermer', style: GoogleFonts.poppins(color: secondaryColor)),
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
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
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
                    if (invoice.paymentStatus == 'pending' &&
                        {'cash', 'nita', 'amana'}
                            .contains((invoice.paymentMethod ?? '').toLowerCase()))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Encaissement à confirmer',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryOrange,
                          ),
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
