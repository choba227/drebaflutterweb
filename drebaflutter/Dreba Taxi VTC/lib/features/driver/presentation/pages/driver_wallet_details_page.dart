import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/ride_invoice_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/utils/dreba_support.dart';
import '../../../../core/services/payment_confirmation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/widgets/skeleton_loading.dart';

/// Page des détails du portefeuille chauffeur : recettes après commission,
/// historique des encaissements par course.
class DriverWalletDetailsPage extends StatefulWidget {
  const DriverWalletDetailsPage({super.key});

  @override
  State<DriverWalletDetailsPage> createState() =>
      _DriverWalletDetailsPageState();
}

class _DriverWalletDetailsPageState extends State<DriverWalletDetailsPage> {
  String? _driverId;
  final _firestore = FirestoreService();
  final _paymentConfirmationService = PaymentConfirmationService();
  final _numberFormat = NumberFormat('#,###', 'fr');
  bool _isWithdrawing = false;
  bool _localeInitialized = false;
  final Set<String> _confirmingBookingIds =
      {}; // Pour éviter les confirmations multiples

  static const double _kMinWithdrawAmount = 1000;
  static const List<double> _kQuickAmounts = [2000, 5000, 10000, 20000];
  static const String _kDrebaWhatsAppNumber = '22787776776';

  @override
  void initState() {
    super.initState();
    _initializeLocale();
    _loadSession();
  }

  Future<void> _initializeLocale() async {
    try {
      await initializeDateFormatting('fr', null);
      if (mounted) {
        setState(() => _localeInitialized = true);
      }
    } catch (e) {
      debugPrint('Erreur initialisation locale: $e');
      if (mounted) {
        setState(
            () => _localeInitialized = true); // Continuer même en cas d'erreur
      }
    }
  }

  Future<void> _loadSession() async {
    final id = await SessionService.getDriverId();
    if (id != null) {
      await WalletService.ensureDriverWallet(id);
    }
    if (mounted) setState(() => _driverId = id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final surfaceColor = isDark ? AppTheme.darkScaffold : Colors.white;

    final driverId = _driverId;
    if (driverId == null) {
      return Scaffold(
        backgroundColor: surfaceColor,
        appBar: AppBar(
          backgroundColor: surfaceColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: onSurface),
            onPressed: () {
              HapticFeedbackHelper.light();
              context.pop();
            },
          ),
          title: Text(
            'Portefeuille',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: onSurface,
            ),
          ),
        ),
        body:
            const SkeletonPageLoading(message: 'Chargement du portefeuille...'),
      );
    }

    return Scaffold(
      backgroundColor: surfaceColor,
      appBar: AppBar(
        backgroundColor: surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: onSurface),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
        title: Text(
          'Portefeuille',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Carte solde total (recettes digitales après commission) — mise à jour en temps réel
            RepaintBoundary(
              child: StreamBuilder<double>(
                stream: WalletService.watchDriverBalance(driverId),
                builder: (context, balanceSnap) {
                  final balance = balanceSnap.data ?? 0.0;
                  final isLoading =
                      balanceSnap.connectionState == ConnectionState.waiting &&
                          !balanceSnap.hasData;
                  final isNegative = balance < 0;
                  return Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isNegative
                            ? [
                                AppTheme.errorRed,
                                AppTheme.errorRed.withOpacity(0.8),
                              ]
                            : [
                                AppTheme.accentGold,
                                AppTheme.accentGold.withOpacity(0.8),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: (isNegative
                                  ? AppTheme.errorRed
                                  : AppTheme.accentGold)
                              .withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(
                              isNegative
                                  ? Icons.warning_amber_rounded
                                  : Icons.account_balance_wallet,
                              size: 40,
                              color: Colors.white.withOpacity(0.9),
                            ),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.asset(
                                'assets/icons/icone_logo_dreba.png',
                                height: 32,
                                width: 32,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'DREBA',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          isNegative
                              ? 'Solde déficitaire'
                              : 'Solde portefeuille',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.9),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Éviter d'afficher 0 FCFA pendant le chargement
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.95, end: 1.0)
                                    .animate(
                                  CurvedAnimation(
                                      parent: animation, curve: Curves.easeOut),
                                ),
                                child: child,
                              ),
                            );
                          },
                          child: Text(
                            isLoading
                                ? 'Chargement...'
                                : '${isNegative ? '-' : ''}${_numberFormat.format(balance.abs().round())} FCFA',
                            key: ValueKey(isLoading ? 'loading' : balance),
                            style: GoogleFonts.poppins(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => context.push('/driver-recharge'),
                      icon: const Icon(Icons.add_circle_outline),
                      label: Text(
                        'Recharger',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/driver-penalties'),
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: Text(
                        'Pénalités',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorRed,
                        side: BorderSide(color: AppTheme.errorRed, width: 2),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildOperatingDepositWithdrawSection(driverId),
            const SizedBox(height: 12),
            _buildWithdrawCreditSection(driverId),
            const SizedBox(height: 12),
            _buildWithdrawalHistory(driverId),
            const SizedBox(height: 12),
            _buildCommissionDeductionsSection(driverId),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Historique des encaissements',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: RepaintBoundary(
                child: StreamBuilder<List<RideInvoice>>(
                  stream: _firestore.watchDriverRideInvoices(driverId),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.error_outline,
                                  size: 48, color: AppTheme.errorRed),
                              const SizedBox(height: 16),
                              Text(
                                'Erreur de chargement',
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                snapshot.error.toString(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: secondaryColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final invoices = snapshot.data!;
                    if (invoices.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 64, color: secondaryColor),
                            const SizedBox(height: 16),
                            Text(
                              'Aucun encaissement pour le moment',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                color: secondaryColor,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Vos recettes apparaîtront ici après chaque course terminée',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: secondaryColor,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: invoices.length,
                      itemBuilder: (context, index) {
                        final inv = invoices[index];
                        // Isoler chaque élément avec RepaintBoundary et clé stable
                        return RepaintBoundary(
                          key: ValueKey('invoice_${inv.bookingId}_$index'),
                          child: _buildInvoiceTile(inv),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWithdrawalHistory(String driverId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    return RepaintBoundary(
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _firestore.watchDriverWithdrawals(driverId),
        builder: (context, snapshot) {
          final withdrawals = snapshot.data ?? [];
          if (withdrawals.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Historique des retraits',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: withdrawals.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final w = withdrawals[index];
                    final amount = (w['amount'] as num?)?.toDouble() ?? 0.0;
                    final ts = w['timestamp'] as DateTime?;
                    final status = w['status'] as String? ?? 'pending';
                    final method = w['withdrawalMethod'] as String?;
                    String dateStr = '—';
                    if (ts != null) {
                      if (_localeInitialized) {
                        try {
                          dateStr =
                              DateFormat('dd/MM/yyyy HH:mm', 'fr').format(ts);
                        } catch (e) {
                          // Fallback si erreur de formatage
                          dateStr =
                              '${ts.day.toString().padLeft(2, '0')}/${ts.month.toString().padLeft(2, '0')}/${ts.year} ${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}';
                        }
                      } else {
                        // Fallback si la locale n'est pas encore initialisée
                        dateStr =
                            '${ts.day.toString().padLeft(2, '0')}/${ts.month.toString().padLeft(2, '0')}/${ts.year} ${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}';
                      }
                    }
                    final methodLabel = _withdrawalMethodLabel(method);
                    return Card(
                      elevation: 0,
                      color: isDark ? AppTheme.darkCard : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: borderColor),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _statusColor(status).withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.account_balance_wallet_outlined,
                                color: _statusColor(status),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '-${_numberFormat.format(amount.round())} FCFA',
                                    style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    dateStr,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: secondaryColor,
                                    ),
                                  ),
                                  if (methodLabel != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      methodLabel,
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        color: tertiaryColor,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _statusColor(status).withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _statusLabel(status),
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _statusColor(status),
                                ),
                              ),
                            ),
                            if (status == 'pending') ...[
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => _cancelWithdrawal(
                                  context,
                                  driverId,
                                  w['id'] as String,
                                  amount,
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppTheme.errorRed,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  'Annuler',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }

  /// Section dédiée : prélèvements des commissions avec tous les détails.
  Widget _buildCommissionDeductionsSection(String driverId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey50;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    return RepaintBoundary(
      child: StreamBuilder<List<RideInvoice>>(
        stream: _firestore.watchDriverRideInvoices(driverId),
        builder: (context, snapshot) {
          final invoices = snapshot.data ?? [];
          final withCommission =
              invoices.where((inv) => inv.commissionTotal > 0).toList();
          if (withCommission.isEmpty) {
            return const SizedBox.shrink();
          }
          final totalCommission = withCommission.fold<double>(
            0,
            (sum, inv) => sum + inv.commissionTotal,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(
                      Icons.percent_rounded,
                      size: 20,
                      color: secondaryColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Prélèvements des commissions',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Déductions au profit de la plateforme Dréba (non reversées au chauffeur).',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: tertiaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total commissions prélevées',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: secondaryColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '-${_numberFormat.format(totalCommission.round())} FCFA',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.errorRed,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${withCommission.length} course${withCommission.length > 1 ? 's' : ''}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: tertiaryColor,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.receipt_long_rounded,
                        size: 28,
                        color: AppTheme.accentGold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Détail par course',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: withCommission.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final inv = withCommission[index];
                    return _buildCommissionDetailTile(context, inv);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCommissionDetailTile(BuildContext context, RideInvoice inv) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    String dateStr = '—';
    final date = inv.completedAt ?? inv.createdAt;
    if (date != null) {
      if (_localeInitialized) {
        try {
          dateStr = DateFormat('dd/MM/yyyy HH:mm', 'fr').format(date);
        } catch (e) {
          dateStr =
              '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
        }
      } else {
        dateStr =
            '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
      }
    }
    final percent = inv.totalBeforeCommission > 0
        ? (inv.commissionTotal / inv.totalBeforeCommission * 100)
            .toStringAsFixed(0)
        : '—';
    return Card(
      elevation: 0,
      color: isDark ? AppTheme.darkCard : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.directions_car_rounded,
                    size: 20,
                    color: AppTheme.accentGold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Course #${inv.bookingId.length > 8 ? inv.bookingId.substring(0, 8) : inv.bookingId}',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateStr,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: secondaryColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _rideModeLabel(inv.rideMode),
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Montant TTC client',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: secondaryColor,
                  ),
                ),
                Text(
                  '${_numberFormat.format(inv.finalPrice.round())} FCFA',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Commission prélevée ($percent%)',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: secondaryColor,
                  ),
                ),
                Text(
                  '-${_numberFormat.format(inv.commissionTotal.round())} FCFA',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.errorRed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Net versé (recettes)',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppTheme.grey600,
                  ),
                ),
                Text(
                  '+${_numberFormat.format((inv.driverEarnings + (inv.tipAmount ?? 0)).round())} FCFA',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _withdrawalMethodLabel(String? method) {
    switch (method) {
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'whatsapp':
        return 'Demande WhatsApp';
      default:
        return null;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'completed':
        return 'Effectué';
      case 'approved':
        return 'Approuvé';
      case 'pending':
        return 'En attente';
      case 'rejected':
        return 'Refusé';
      case 'cancelled':
        return 'Annulé';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return AppTheme.successGreen;
      case 'approved':
        return AppTheme.successGreen;
      case 'pending':
        return AppTheme.accentGold;
      case 'rejected':
        return AppTheme.errorRed;
      case 'cancelled':
        return AppTheme.grey600;
      default:
        return AppTheme.grey600;
    }
  }

  Future<void> _cancelWithdrawal(
    BuildContext context,
    String driverId,
    String withdrawalId,
    double amount,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler le retrait'),
        content: Text(
          'Annuler la demande de retrait de ${_numberFormat.format(amount.round())} FCFA ? Le montant sera recrédité sur vos gains retirables.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Non'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorRed),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    HapticFeedbackHelper.light();
    final ok = await _firestore.cancelDriverWithdrawal(
      driverId: driverId,
      withdrawalId: withdrawalId,
    );
    if (!context.mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Retrait annulé. Le montant a été recrédité.'),
          backgroundColor: AppTheme.successGreen,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible d\'annuler ce retrait (déjà traité ou erreur).',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Widget _buildOperatingDepositWithdrawSection(String driverId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey50;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final minDeposit = WalletService.minBalanceToOperateFCFA;

    return StreamBuilder<double>(
      stream: WalletService.watchDriverBalance(driverId),
      builder: (context, snapshot) {
        final balance = snapshot.data ?? 0.0;
        final canRequest = balance >= minDeposit;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Retrait du dépôt minimum (${minDeposit.toStringAsFixed(0)} FCFA)',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Le solde minimum pour recevoir des courses est retirable sur demande auprès de Dréba (appel ou WhatsApp).',
                style: GoogleFonts.poppins(fontSize: 13, color: secondaryColor),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canRequest
                          ? () => DrebaSupport.openWhatsApp(
                                message: DrebaSupport.withdrawalRequestMessage(
                                  driverId: driverId,
                                  driverName: 'Chauffeur',
                                  amount: minDeposit,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp Dréba'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canRequest ? () => DrebaSupport.call() : null,
                      icon: const Icon(Icons.phone),
                      label: const Text('Appeler Dréba'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWithdrawCreditSection(String driverId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey50;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    return StreamBuilder<double>(
      stream: _firestore.watchDriverWithdrawableEarnings(driverId),
      builder: (context, snapshot) {
        final isLoading = snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final withdrawableEarnings = snapshot.data ?? 0.0;
        final canWithdraw =
            !isLoading && withdrawableEarnings >= _kMinWithdrawAmount;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Retrait des gains (crédit client)',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 4),
              // Animation légère sur le solde disponible
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: child,
                  );
                },
                child: Text(
                  isLoading
                      ? 'Chargement des gains retirables...'
                      : withdrawableEarnings > 0
                          ? 'Gains retirables : ${_numberFormat.format(withdrawableEarnings.round())} FCFA'
                          : 'Gains retirables : 0 FCFA. Seuls les paiements via crédit client sont retirables.',
                  key: ValueKey(isLoading ? 'loading' : withdrawableEarnings),
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: withdrawableEarnings < 0
                        ? AppTheme.errorRed
                        : secondaryColor,
                    fontWeight: withdrawableEarnings < 0
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Important: les recharges, NITA/AMANA et espèces ne sont pas retirables via Dreba.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isWithdrawing || !canWithdraw
                      ? null
                      : () =>
                          _showWithdrawDialog(driverId, withdrawableEarnings),
                  icon: _isWithdrawing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(
                    canWithdraw
                        ? 'Retirer mes gains (min. ${_numberFormat.format(_kMinWithdrawAmount.round())} FCFA)'
                        : 'Solde insuffisant pour retirer',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryGreen,
                    side: const BorderSide(color: AppTheme.primaryGreen),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openWhatsAppWithdrawalRequest(
      String driverId, double amount) async {
    final message =
        'Bonjour, je souhaite retirer *${amount.toStringAsFixed(0)} FCFA* '
        'de mes gains retirables (paiements via crédit client). Mon ID: $driverId';
    final uri = Uri.parse(
      'https://wa.me/$_kDrebaWhatsAppNumber?text=${Uri.encodeComponent(message)}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Impossible d\'ouvrir WhatsApp. Contactez: wa.me/$_kDrebaWhatsAppNumber',
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _showWithdrawDialog(String driverId, double maxAmount) async {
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
            final dialogBg = isDark ? AppTheme.darkSurfaceContainer : null;
            final chipLabelColor = isDark ? onSurface : null;
            return AlertDialog(
              backgroundColor: dialogBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Text(
                'Retrait des gains retirables',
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
                      'Montant (min ${_numberFormat.format(_kMinWithdrawAmount.round())} FCFA)',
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
                        for (final amt in _kQuickAmounts)
                          if (amt <= maxAmount)
                            FilterChip(
                              label: Text(
                                '${_numberFormat.format(amt.round())} F',
                                style: GoogleFonts.poppins(
                                  color: chipLabelColor ??
                                      theme.colorScheme.onSurface,
                                ),
                              ),
                              selected:
                                  controller.text == amt.toStringAsFixed(0),
                              onSelected: (_) {
                                controller.text = amt.toStringAsFixed(0);
                                setState(() {});
                              },
                            ),
                        if (maxAmount >= _kMinWithdrawAmount)
                          FilterChip(
                            label: Text(
                              'Tout retirer',
                              style: GoogleFonts.poppins(
                                color: chipLabelColor ??
                                    theme.colorScheme.onSurface,
                              ),
                            ),
                            selected:
                                controller.text == maxAmount.toStringAsFixed(0),
                            onSelected: (_) {
                              controller.text = maxAmount.toStringAsFixed(0);
                              setState(() {});
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText:
                            'Ou saisir (max ${_numberFormat.format(maxAmount.round())})',
                        hintStyle: GoogleFonts.poppins(
                          color: onSurfaceVariant.withOpacity(0.8),
                          fontSize: 16,
                        ),
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest
                            .withOpacity(0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: theme.colorScheme.outline.withOpacity(0.3),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: theme.colorScheme.outline.withOpacity(0.3),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: AppTheme.primaryGreen,
                            width: 2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 16),
                        suffixText: 'FCFA',
                        suffixStyle: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Mode de retrait',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            'NITA',
                            style: GoogleFonts.poppins(
                                color: chipLabelColor ?? onSurface),
                          ),
                          selected: selectedMethod == 'nita',
                          onSelected: (_) =>
                              setState(() => selectedMethod = 'nita'),
                        ),
                        ChoiceChip(
                          label: Text(
                            'AMANA',
                            style: GoogleFonts.poppins(
                                color: chipLabelColor ?? onSurface),
                          ),
                          selected: selectedMethod == 'amana',
                          onSelected: (_) =>
                              setState(() => selectedMethod = 'amana'),
                        ),
                        ChoiceChip(
                          label: Text(
                            'Demande WhatsApp',
                            style: GoogleFonts.poppins(
                                color: chipLabelColor ?? onSurface),
                          ),
                          selected: selectedMethod == 'whatsapp',
                          onSelected: (_) =>
                              setState(() => selectedMethod = 'whatsapp'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Le virement sera effectué sous 24-48h.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'Annuler',
                    style: GoogleFonts.poppins(color: onSurfaceVariant),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    final v = double.tryParse(
                        controller.text.replaceAll(RegExp(r'[^\d.]'), ''));
                    if (v == null || v < _kMinWithdrawAmount) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Minimum: ${_kMinWithdrawAmount.toStringAsFixed(0)} FCFA',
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
                            'Maximum: ${maxAmount.toStringAsFixed(0)} FCFA',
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

    if (result != null && mounted) {
      final amount = result['amount'] as double? ?? 0.0;
      final method = result['method'] as String?;
      if (amount < _kMinWithdrawAmount) return;
      setState(() => _isWithdrawing = true);
      final ok = await _firestore.withdrawDriverEligibleEarnings(
        driverId: driverId,
        amount: amount,
        withdrawalMethod: method,
      );
      if (mounted) {
        setState(() => _isWithdrawing = false);
        if (ok) {
          HapticFeedbackHelper.medium();
          if (method == 'whatsapp') {
            _openWhatsAppWithdrawalRequest(driverId, amount);
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                method == 'whatsapp'
                    ? 'Demande enregistrée. Envoyez le message via WhatsApp.'
                    : 'Demande de retrait de ${amount.toStringAsFixed(0)} FCFA enregistrée. Virement sous 24-48h.',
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
      }
    }
  }

  Widget _buildInvoiceTile(RideInvoice inv) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final iconColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey400;

    final date = inv.completedAt ?? inv.createdAt;
    String dateStr = '—';
    if (date != null) {
      if (_localeInitialized) {
        try {
          dateStr = DateFormat('dd/MM/yyyy HH:mm', 'fr').format(date);
        } catch (e) {
          // Fallback si erreur de formatage
          dateStr =
              '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        }
      } else {
        // Fallback si la locale n'est pas encore initialisée
        dateStr =
            '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      }
    }
    final earnings = inv.driverEarnings + (inv.tipAmount ?? 0);
    final paymentSource = _paymentSourceLabel(inv.paymentMethod);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: isDark ? AppTheme.darkCard : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: () => _showInvoiceDetail(inv),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.directions_car,
                  color: AppTheme.primaryGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      RideLabelHelper.rideNameFromId(inv.bookingId),
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dateStr,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: secondaryColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      paymentSource,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: tertiaryColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _rideModeLabel(inv.rideMode),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.accentGold,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '+${_numberFormat.format(earnings.round())} FCFA',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryGreen,
                    ),
                  ),
                  if (inv.tipAmount != null && inv.tipAmount! > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Dont pourboire ${_numberFormat.format(inv.tipAmount!.round())} FCFA',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentGold,
                        ),
                      ),
                    ),
                  // Paiement en attente de confirmation chauffeur (espèces / NITA / AMANA)
                  if (inv.paymentStatus == 'pending' &&
                      (inv.paymentMethod?.toLowerCase() == 'nita' ||
                          inv.paymentMethod?.toLowerCase() == 'amana' ||
                          inv.paymentMethod?.toLowerCase() == 'cash'))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: _buildPendingPaymentBadge(inv),
                    ),
                ],
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: iconColor),
            ],
          ),
        ),
      ),
    );
  }

  String _paymentSourceLabel(String? method) {
    switch (method) {
      case 'wallet':
        return 'Portefeuille client';
      case 'nita':
        return 'NITA';
      case 'amana':
        return 'AMANA';
      case 'cash':
        return 'Espèce';
      default:
        return method ?? '—';
    }
  }

  String _rideModeLabel(String? mode) {
    return 'Mode seul';
  }

  /// Badge pour paiement en attente avec bouton de confirmation
  Widget _buildPendingPaymentBadge(RideInvoice inv) {
    final isConfirming = _confirmingBookingIds.contains(inv.bookingId);

    return InkWell(
      onTap: isConfirming ? null : () => _confirmPayment(inv),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.accentGold.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.accentGold.withOpacity(0.5),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isConfirming)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.accentGold,
                ),
              )
            else
              Icon(
                Icons.check_circle_outline,
                size: 12,
                color: AppTheme.accentGold,
              ),
            const SizedBox(width: 4),
            Text(
              isConfirming ? 'Confirmation...' : 'Confirmer paiement',
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppTheme.accentGold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Confirme espèces, NITA ou AMANA
  Future<void> _confirmPayment(RideInvoice inv) async {
    if (_driverId == null || inv.bookingId.isEmpty) return;

    final paymentMethod = inv.paymentMethod?.toLowerCase();
    if (paymentMethod != 'nita' &&
        paymentMethod != 'amana' &&
        paymentMethod != 'cash') {
      return;
    }

    final isCash = paymentMethod == 'cash';
    final confirmationCodeController = TextEditingController();
    String? confirmationCode;
    final displayAmount =
        (inv.clientTotalCharged ?? inv.finalPrice).round();

    final dialogTheme = Theme.of(context);
    final dialogOnSurface = dialogTheme.colorScheme.onSurface;
    final dialogSecondary = dialogTheme.brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;

    final confirmed = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          isCash ? 'Confirmer réception espèces' : 'Confirmer le paiement',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Montant: ${_numberFormat.format(displayAmount)} FCFA',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: dialogOnSurface,
                ),
              ),
              if (!isCash) ...[
                const SizedBox(height: 16),
                Text(
                  'Code de transaction ${paymentMethod?.toUpperCase()} (recommandé)',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: confirmationCodeController,
                  decoration: InputDecoration(
                    hintText: 'Ex: TXN123456789',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    helperText:
                        'Ce code permet de vérifier le paiement en cas de litige',
                  ),
                  onChanged: (value) => confirmationCode =
                      value.trim().isEmpty ? null : value.trim(),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accentGold.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.accentGold.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        size: 20, color: AppTheme.accentGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Assurez-vous d\'avoir bien reçu le paiement avant de confirmer. Le client sera notifié.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: dialogOnSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: Text(
              'Annuler',
              style: GoogleFonts.poppins(
                color: dialogSecondary,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop({
              'confirmed': true,
              'code': confirmationCodeController.text.trim().isEmpty
                  ? null
                  : confirmationCodeController.text.trim(),
            }),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryGreen,
            ),
            child: Text(
              'Confirmer',
              style: GoogleFonts.poppins(),
            ),
          ),
        ],
      ),
    );

    if (confirmed == null || confirmed['confirmed'] != true) return;
    confirmationCode = confirmed['code'] as String?;

    setState(() {
      _confirmingBookingIds.add(inv.bookingId);
    });

    HapticFeedbackHelper.selection();

    try {
      final success = await _paymentConfirmationService.confirmExternalPayment(
        bookingId: inv.bookingId,
        driverId: _driverId!,
        paymentMethod: paymentMethod!,
        confirmationCode: confirmationCode,
      );

      if (!mounted) return;

      if (success) {
        HapticFeedbackHelper.success();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Paiement confirmé ! Votre portefeuille a été crédité.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppTheme.primaryGreen,
            duration: const Duration(seconds: 3),
          ),
        );
      } else {
        HapticFeedbackHelper.error();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erreur lors de la confirmation. Veuillez réessayer.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      debugPrint('Erreur confirmation paiement: $e');
      if (!mounted) return;
      HapticFeedbackHelper.error();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erreur: ${e.toString()}',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: AppTheme.errorRed,
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _confirmingBookingIds.remove(inv.bookingId);
        });
      }
    }
  }

  void _showInvoiceDetail(RideInvoice inv) {
    final date = inv.completedAt ?? inv.createdAt;
    String dateStr = '—';
    if (date != null) {
      if (_localeInitialized) {
        try {
          dateStr = DateFormat('dd/MM/yyyy à HH:mm', 'fr').format(date);
        } catch (e) {
          // Fallback si erreur de formatage
          dateStr =
              '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        }
      } else {
        // Fallback si la locale n'est pas encore initialisée
        dateStr =
            '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} à ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final dragHandleColor =
        isDark ? AppTheme.darkTextTertiary : AppTheme.grey300;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: dragHandleColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Détail de l\'encaissement',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 20),
              _detailRow('Course', '#${inv.bookingId}'),
              _detailRow('Mode', _rideModeLabel(inv.rideMode)),
              _detailRow('Date', dateStr),
              _detailRow(
                  'Source paiement', _paymentSourceLabel(inv.paymentMethod)),
              _detailRow('Prix total client',
                  '${_numberFormat.format(inv.finalPrice.round())} FCFA'),
              _detailRow('Commission',
                  '-${_numberFormat.format(inv.commissionTotal.round())} FCFA'),
              _detailRowPourboire(
                inv.tipAmount != null && inv.tipAmount! > 0
                    ? '+${_numberFormat.format(inv.tipAmount!.round())} FCFA'
                    : '0 FCFA',
                hasTip: inv.tipAmount != null && inv.tipAmount! > 0,
              ),
              const Divider(height: 24),
              _detailRow(
                'Vos recettes',
                '+${_numberFormat.format((inv.driverEarnings + (inv.tipAmount ?? 0)).round())} FCFA',
                isHighlight: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool isHighlight = false}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final onSurface = theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: secondaryColor,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w500,
              color: isHighlight ? AppTheme.primaryGreen : onSurface,
            ),
          ),
        ],
      ),
    );
  }

  /// Ligne dédiée au pourboire : police et couleurs plus visibles.
  Widget _detailRowPourboire(String value, {required bool hasTip}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Pourboire',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.accentGold,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: hasTip ? AppTheme.accentGold : secondaryColor,
            ),
          ),
        ],
      ),
    );
  }
}
