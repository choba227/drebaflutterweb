import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../../../core/models/wallet_transaction_model.dart';
import '../../../../core/models/client_wallet_snapshot.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/transaction_receipt_widget.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page flux transactions portefeuille client : historique monétaire complet.
/// Accessible en cliquant sur le portefeuille (dashboard ou recharge).
class ClientWalletFluxPage extends StatefulWidget {
  const ClientWalletFluxPage({super.key});

  @override
  State<ClientWalletFluxPage> createState() => _ClientWalletFluxPageState();
}

class _ClientWalletFluxPageState extends State<ClientWalletFluxPage> {
  String? _clientId;
  String? _phoneE164;
  String? _firebaseClientId;
  final _firestore = FirestoreService();
  final _numberFormat = NumberFormat('#,###', 'fr');
  int _fluxRetryKey = 0;
  bool _localeInitialized = false;

  @override
  void initState() {
    super.initState();
    _initializeLocale();
    _loadSession();
  }

  Future<void> _initializeLocale() async {
    try {
      await initializeDateFormatting('fr', null);
      if (mounted) setState(() => _localeInitialized = true);
    } catch (_) {
      if (mounted) setState(() => _localeInitialized = true);
    }
  }

  Future<void> _loadSession() async {
    final clientId = await SessionService.getClientId();
    final phone = await SessionService.getClientPhoneE164();
    await WalletService.prepareClientWalletSession(
      clientId: clientId,
      phoneE164: phone,
    );
    final walletId = WalletService.canonicalClientWalletId(
      clientId: clientId,
      phoneE164: phone,
    );
    if (mounted) {
      setState(() {
        _firebaseClientId = clientId;
        _phoneE164 = phone;
        _clientId = walletId;
      });
    }
  }

  Set<String> get _walletLookupIds => {
        if (_clientId != null && _clientId!.isNotEmpty) _clientId!,
      };

  String _labelForDescription(String? desc) {
    if (desc == null || desc.isEmpty) return 'Transaction';
    if (desc.toLowerCase().contains('pénalité')) return 'Pénalité';
    if (desc.toLowerCase().contains('paiement') || desc.toLowerCase().contains('course')) return 'Paiement course';
    if (desc.toLowerCase().contains('recharge') || desc.toLowerCase().contains('crédit')) return 'Recharge';
    if (desc.toLowerCase().contains('remboursement')) return 'Remboursement';
    return desc.length > 40 ? '${desc.substring(0, 40)}…' : desc;
  }

  IconData _iconForTransaction(WalletTransaction t) {
    if (t.isDebit) {
      if (t.description.toLowerCase().contains('pénalité')) return Icons.warning_amber_rounded;
      return Icons.payment;
    }
    return Icons.add_circle_outline;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final surfaceColor = isDark ? AppTheme.darkScaffold : Colors.white;

    if (_clientId == null) {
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
            'Historique des transactions',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: onSurface,
            ),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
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
          'Historique des transactions',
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
            RepaintBoundary(
              child: StreamBuilder<ClientWalletSnapshot>(
                stream: _walletLookupIds.isEmpty
                    ? const Stream<ClientWalletSnapshot>.empty()
                    : WalletService.watchClientWalletForSession(
                        clientId: _firebaseClientId ?? _clientId,
                        phoneE164: _phoneE164,
                      ),
                builder: (context, balanceSnap) {
                  final balance = balanceSnap.data?.balance ?? 0.0;
                  final isNegative = balance < 0;
                  return Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isNegative
                            ? [AppTheme.errorRed, AppTheme.errorRed.withOpacity(0.8)]
                            : [AppTheme.accentGold, AppTheme.accentGold.withOpacity(0.8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: (isNegative ? AppTheme.errorRed : AppTheme.accentGold).withOpacity(0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isNegative ? Icons.warning_amber_rounded : Icons.account_balance_wallet,
                          color: Colors.white,
                          size: 32,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isNegative ? 'Montant dû' : 'Solde actuel',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: Colors.white.withOpacity(0.9),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${isNegative ? '-' : ''}${_numberFormat.format(balance.abs().round())} FCFA',
                                style: GoogleFonts.poppins(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: StreamBuilder<List<WalletTransaction>>(
                key: ValueKey('client_flux_${_clientId}_$_fluxRetryKey'),
                stream: _firestore.watchClientWalletTransactionsForSession(
                  clientId: _firebaseClientId ?? _clientId,
                  phoneE164: _phoneE164,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ListView(
                      padding: ResponsiveHelper.containerPadding(context),
                      children: [
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.outline),
                                const SizedBox(height: 16),
                                Text(
                                  'Impossible de charger les transactions.',
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 24),
                                TextButton.icon(
                                  onPressed: () => setState(() => _fluxRetryKey++),
                                  icon: const Icon(Icons.refresh, size: 20),
                                  label: const Text('Réessayer'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  final list = snapshot.data ?? [];
                  final isLoading = snapshot.connectionState == ConnectionState.waiting && list.isEmpty;

                  if (isLoading) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Chargement…',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  if (list.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.receipt_long_outlined, size: 64, color: theme.colorScheme.outline),
                            const SizedBox(height: 16),
                            Text(
                              'Aucune transaction pour le moment',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: onSurface,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Vos paiements et recharges apparaîtront ici.',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final dateFormat = _localeInitialized
                      ? DateFormat('dd MMM yyyy, HH:mm', 'fr')
                      : DateFormat('dd/MM/yyyy HH:mm');

                  return ListView.builder(
                    padding: ResponsiveHelper.containerPadding(context),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final t = list[index];
                      final isDebit = t.isDebit;
                      final amountColor = isDebit ? AppTheme.errorRed : AppTheme.primaryGreen;
                      final displayAmount = t.amount;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            HapticFeedbackHelper.light();
                            _showTransactionDetail(context, t, dateFormat, theme, isDark);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: amountColor.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _iconForTransaction(t),
                                    size: 22,
                                    color: amountColor,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _labelForDescription(t.description),
                                        style: GoogleFonts.poppins(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: onSurface,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (t.timestamp != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          dateFormat.format(t.timestamp!),
                                          style: GoogleFonts.poppins(
                                            fontSize: 12,
                                            color: theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${displayAmount >= 0 ? '+' : ''}${_numberFormat.format(displayAmount.round())} FCFA',
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: amountColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTransactionDetail(
    BuildContext context,
    WalletTransaction t,
    DateFormat dateFormat,
    ThemeData theme,
    bool isDark,
  ) {
    final isDebit = t.isDebit;
    final amountColor = isDebit ? AppTheme.errorRed : AppTheme.primaryGreen;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).padding.bottom + 24,
        ),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkSurfaceContainer : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Icon(
                  _iconForTransaction(t),
                  size: 28,
                  color: amountColor,
                ),
                const SizedBox(width: 12),
                Text(
                  _labelForDescription(t.description),
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _detailRow('Montant', '${t.amount >= 0 ? '+' : ''}${_numberFormat.format(t.amount.round())} FCFA', amountColor),
            if (t.timestamp != null)
              _detailRow('Date', dateFormat.format(t.timestamp!), theme.colorScheme.onSurfaceVariant),
            if (t.bookingId != null)
              _detailRow('Course', t.bookingId!, theme.colorScheme.onSurfaceVariant),
            if (t.description.isNotEmpty && t.description != _labelForDescription(t.description))
              _detailRow('Détail', t.description, theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                TransactionReceiptWidget.showReceiptDialog(
                  context,
                  data: TransactionReceiptData(
                    receiptTitle: 'Reçu Dréba',
                    operationType: _labelForDescription(t.description),
                    amount: t.amount,
                    dateTime: t.timestamp ?? DateTime.now(),
                    statusLabel: 'Terminé',
                    paymentMethod: t.isDebit ? 'Portefeuille' : 'Recharge',
                    reference: t.id,
                    bookingId: t.bookingId,
                    isDebit: t.isDebit,
                  ),
                );
              },
              icon: const Icon(Icons.receipt_long, size: 20),
              label: const Text('Télécharger le reçu'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, Color valueColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
