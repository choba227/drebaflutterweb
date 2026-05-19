import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/driver_penalty_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/utils/app_error_helper.dart';
import '../../../../core/widgets/skeleton_loading.dart';

/// Page de gestion des pénalités chauffeur : liste, historique et contestation
class DriverPenaltiesPage extends StatefulWidget {
  const DriverPenaltiesPage({super.key});

  @override
  State<DriverPenaltiesPage> createState() => _DriverPenaltiesPageState();
}

class _DriverPenaltiesPageState extends State<DriverPenaltiesPage> {
  String? _driverId;
  final _penaltyService = DriverPenaltyService();
  final _numberFormat = NumberFormat('#,###', 'fr');
  bool _isLoading = true;
  List<Map<String, dynamic>> _penalties = [];
  double _totalPenalties = 0;
  int _contestedCount = 0;
  int _approvedCount = 0;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final id = await SessionService.getDriverId();
    if (mounted) {
      setState(() => _driverId = id);
      if (id != null) {
        await _loadPenalties();
      }
    }
  }

  Future<void> _loadPenalties() async {
    if (_driverId == null) return;
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final penalties = await _penaltyService.getPenaltyHistory(_driverId!);

      double total = 0;
      int contested = 0;
      int approved = 0;

      for (final penalty in penalties) {
        final pk = (penalty['penaltyKept'] as num?)?.toDouble() ?? 0.0;
        total += pk > 0 ? pk : (penalty['penaltyAmount'] as num?)?.toDouble() ?? (penalty['amount'] as num?)?.toDouble() ?? 0.0;
        final status = penalty['status'] as String? ?? 'applied';
        if (status == 'contested') contested++;
        if (status == 'approved') approved++;
      }

      if (mounted) {
        setState(() {
          _penalties = penalties;
          _totalPenalties = total;
          _contestedCount = contested;
          _approvedCount = approved;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement pénalités: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(e, 'Erreur lors du chargement des pénalités'),
          onRetry: _loadPenalties,
        );
      }
    }
  }

  Future<void> _showContestDialog(Map<String, dynamic> penalty) async {
    final penaltyId = penalty['id'] as String?;
    if (penaltyId == null || _driverId == null) return;

    // Vérifier le délai de 24h
    final createdAt = (penalty['createdAt'] as Timestamp?)?.toDate();
    if (createdAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Date de création invalide'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final now = DateTime.now();
    final hoursSinceCreation = now.difference(createdAt).inHours;

    if (hoursSinceCreation > 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Le délai de contestation (24h) est dépassé'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final status = penalty['status'] as String? ?? 'applied';
    if (status == 'contested' || status == 'approved') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cette pénalité a déjà été contestée'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    String? selectedReason;
    final justificationController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        final onSurface = theme.colorScheme.onSurface;
        final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
        final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey100;
        final borderColor = isDark ? AppTheme.darkBorder : null;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? AppTheme.darkSurfaceContainer : null,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.gavel, color: AppTheme.accentGold),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Contester une pénalité',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(8),
                        border: borderColor != null ? Border.all(color: borderColor) : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Détails de la pénalité',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildInfoRow('Type', penalty['description'] ?? penalty['reason'] ?? 'Pénalité d\'annulation'),
                          _buildInfoRow(
                            'Pénalité (50% commission)',
                            '${_numberFormat.format((penalty['penaltyKept'] as num?)?.toDouble() ?? penalty['penaltyAmount'] ?? penalty['amount'] ?? 0)} FCFA',
                          ),
                          if (((penalty['commissionRefunded'] as num?)?.toDouble() ?? 0.0) > 0.0)
                            _buildInfoRow(
                              'Remboursé (50% commission)',
                              '${_numberFormat.format(penalty['commissionRefunded'] ?? 0)} FCFA',
                              color: AppTheme.primaryGreen,
                            )
                          else if (((penalty['commissionAmount'] as num?)?.toDouble() ?? 0.0) > 0.0)
                            _buildInfoRow(
                              'Commission',
                              '${_numberFormat.format(penalty['commissionAmount'] ?? 0)} FCFA',
                            ),
                          if (((penalty['totalDebit'] as num?)?.toDouble() ?? 0.0) > 0.0)
                            _buildInfoRow(
                              'Total débité',
                              '${_numberFormat.format(penalty['totalDebit'] ?? 0)} FCFA',
                              isBold: true,
                              color: AppTheme.errorRed,
                            ),
                          const SizedBox(height: 4),
                          Text(
                            '⏰ Temps restant : ${24 - hoursSinceCreation} heures',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: secondaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Raison de la contestation *',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedReason,
                      decoration: InputDecoration(
                        fillColor: isDark ? AppTheme.darkCard : null,
                        filled: isDark,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: borderColor ?? theme.colorScheme.outline),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      dropdownColor: isDark ? AppTheme.darkSurfaceContainer : null,
                      style: GoogleFonts.poppins(color: onSurface),
                      items: const [
                        DropdownMenuItem(value: 'medical_emergency', child: Text('Urgence médicale')),
                        DropdownMenuItem(value: 'vehicle_breakdown', child: Text('Panne de véhicule')),
                        DropdownMenuItem(value: 'safety_issue', child: Text('Problème de sécurité')),
                        DropdownMenuItem(value: 'system_error', child: Text('Erreur système')),
                        DropdownMenuItem(value: 'client_cancelled', child: Text('Client a annulé')),
                        DropdownMenuItem(value: 'other', child: Text('Autre')),
                      ],
                      onChanged: (value) {
                        setDialogState(() => selectedReason = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Justification détaillée *',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: justificationController,
                      maxLines: 5,
                      maxLength: 500,
                      onChanged: (_) => setDialogState(() {}),
                      style: GoogleFonts.poppins(color: onSurface),
                      decoration: InputDecoration(
                        hintText: 'Expliquez en détail pourquoi vous contestez cette pénalité...',
                        hintStyle: GoogleFonts.poppins(color: secondaryColor),
                        fillColor: isDark ? AppTheme.darkCard : null,
                        filled: isDark,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: borderColor ?? theme.colorScheme.outline),
                        ),
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(
                    'Annuler',
                    style: GoogleFonts.poppins(color: secondaryColor),
                  ),
                ),
                ElevatedButton(
                  onPressed: selectedReason == null || justificationController.text.trim().isEmpty
                      ? null
                      : () async {
                          HapticFeedbackHelper.medium();
                          Navigator.pop(dialogContext);
                          await _submitContestation(
                            penaltyId: penaltyId,
                            reason: selectedReason!,
                            justification: justificationController.text.trim(),
                          );
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentGold,
                    disabledBackgroundColor: AppTheme.grey300,
                  ),
                  child: Text(
                    'Envoyer',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    justificationController.dispose();
  }

  Widget _buildInfoRow(String label, String value, {bool isBold = false, Color? color, Color? labelColor, Color? valueColor}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultLabel = labelColor ?? (isDark ? AppTheme.darkTextSecondary : AppTheme.grey600);
    final defaultVal = valueColor ?? (color ?? (isDark ? theme.colorScheme.onSurface : AppTheme.primaryBlack));
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$label :',
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: defaultLabel,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: color ?? defaultVal,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitContestation({
    required String penaltyId,
    required String reason,
    required String justification,
  }) async {
    if (_driverId == null) return;

    try {
      final result = await _penaltyService.contestPenalty(
        penaltyId: penaltyId,
        driverId: _driverId!,
        reason: reason,
        justification: justification,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? 'Contestation enregistrée avec succès'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 3),
          ),
        );
        await _loadPenalties();
      }
    } catch (e) {
      if (mounted) {
        AppErrorHelper.showError(
          context,
          message: AppErrorHelper.userMessageFromException(e, 'Impossible d\'envoyer la contestation'),
          showContactSupport: true,
        );
      }
    }
  }

  Widget _buildPenaltyCard(Map<String, dynamic> penalty) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    final createdAt = (penalty['createdAt'] as Timestamp?)?.toDate();
    final dateStr = createdAt != null
        ? DateFormat('dd MMM yyyy, HH:mm', 'fr').format(createdAt)
        : 'Date inconnue';

    final status = penalty['status'] as String? ?? 'applied';
    final statusColor = status == 'contested'
        ? AppTheme.warningOrange
        : status == 'approved'
            ? AppTheme.successGreen
            : AppTheme.errorRed;

    final statusText = status == 'contested'
        ? 'En contestation'
        : status == 'approved'
            ? 'Approuvée'
            : 'Appliquée';

    final canContest = status == 'applied' && createdAt != null;
    final hoursSinceCreation = createdAt != null
        ? DateTime.now().difference(createdAt).inHours
        : 25;
    final canContestNow = canContest && hoursSinceCreation <= 24;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isDark ? AppTheme.darkCard : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: statusColor.withOpacity(0.3),
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: statusColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        penalty['description'] ?? penalty['reason'] ?? 'Pénalité d\'annulation',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Chip(
                        label: Text(
                          statusText,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: statusColor.withOpacity(0.15),
                        labelStyle: TextStyle(color: statusColor),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (((penalty['penaltyKept'] as num?)?.toDouble() ?? 0.0) > 0) ...[
              _buildInfoRow('Pénalité (50% commission)',
                  '${_numberFormat.format(penalty['penaltyKept'] ?? 0)} FCFA',
                  color: AppTheme.errorRed),
              _buildInfoRow('Remboursé (50% commission)',
                  '${_numberFormat.format(penalty['commissionRefunded'] ?? 0)} FCFA',
                  color: AppTheme.primaryGreen),
            ] else ...[
            _buildInfoRow(
              'Pénalité (50% commission)',
              '${_numberFormat.format((penalty['penaltyKept'] as num?)?.toDouble() ?? penalty['penaltyAmount'] ?? penalty['amount'] ?? 0)} FCFA',
            ),
            if (((penalty['commissionRefunded'] as num?)?.toDouble() ?? 0.0) > 0)
              _buildInfoRow(
                'Remboursé (50% commission)',
                '${_numberFormat.format(penalty['commissionRefunded'] ?? 0)} FCFA',
                color: AppTheme.primaryGreen,
              )
            else if (((penalty['commissionAmount'] as num?)?.toDouble() ?? 0.0) > 0)
              _buildInfoRow('Commission non remboursée',
                  '${_numberFormat.format(penalty['commissionAmount'] ?? 0)} FCFA'),
            if (((penalty['totalDebit'] as num?)?.toDouble() ?? 0.0) > 0)
              _buildInfoRow(
                'Total débité',
                '${_numberFormat.format(penalty['totalDebit'] ?? 0)} FCFA',
                isBold: true,
                color: AppTheme.errorRed,
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Date : $dateStr',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: secondaryColor,
              ),
            ),
            if (penalty['bookingId'] != null)
              Text(
                RideLabelHelper.rideNameFromId(
                    (penalty['bookingId'] as String?) ?? ''),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: secondaryColor,
                ),
              ),
            if (penalty['reason'] != null)
              Text(
                'Raison : ${penalty['reason']}',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: secondaryColor,
                ),
              ),
            if (canContestNow) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _showContestDialog(penalty),
                  icon: const Icon(Icons.gavel, size: 18),
                  label: Text(
                    'Contester',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.warningOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ] else if (status == 'contested') ...[
              const SizedBox(height: 8),
              Text(
                'Contestation en cours d\'examen',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: AppTheme.warningOrange,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ] else if (!canContest && hoursSinceCreation > 24) ...[
              const SizedBox(height: 8),
              Text(
                'Délai de contestation expiré',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: tertiaryColor,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final appBarBg = theme.appBarTheme.backgroundColor ?? theme.scaffoldBackgroundColor;

    if (_driverId == null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: appBarBg,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: onSurface),
            onPressed: () {
              HapticFeedbackHelper.light();
              context.pop();
            },
          ),
          title: Text(
            'Mes pénalités',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: onSurface,
            ),
          ),
        ),
        body: const SkeletonPageLoading(message: 'Chargement des pénalités...'),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: onSurface),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
        title: Text(
          'Mes pénalités',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: onSurface,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: onSurface),
            onPressed: () {
              HapticFeedbackHelper.light();
              _loadPenalties();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const SkeletonListLoading(itemCount: 4)
          : RefreshIndicator(
              onRefresh: _loadPenalties,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Statistiques
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.errorRed.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.errorRed.withOpacity(0.3),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total pénalités',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: secondaryColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_numberFormat.format(_totalPenalties)} FCFA',
                                  style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.errorRed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.warningOrange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.warningOrange.withOpacity(0.3),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'En contestation',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: secondaryColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$_contestedCount',
                                  style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.warningOrange,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.successGreen.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.successGreen.withOpacity(0.3),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Approuvées',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: secondaryColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$_approvedCount',
                                  style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.successGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    
                    // Titre historique
                    Text(
                      'Historique des pénalités',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Liste des pénalités
                    if (_penalties.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(48.0),
                          child: Column(
                            children: [
                              Icon(
                                Icons.check_circle,
                                size: 64,
                                color: AppTheme.successGreen,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Aucune pénalité',
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Vous n\'avez aucune pénalité enregistrée.',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: secondaryColor,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ..._penalties.map((penalty) => _buildPenaltyCard(penalty)),
                  ],
                ),
              ),
            ),
    );
  }
}
