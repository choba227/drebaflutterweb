import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/utils/ride_label_helper.dart';
import '../../../../core/widgets/empty_state_widget.dart';
import '../../../../core/widgets/skeleton_loading.dart';

/// Ouvre le bottom sheet de signalement d'objet perdu (utilisé par LostItemsPage.showReportSheet et par le dashboard).
Future<void> _showLostItemReportSheetStatic(
  BuildContext context, {
  Booking? booking,
}) async {
  final firestore = FirestoreService();
  if (booking != null &&
      (booking.bookingId == null || booking.bookingId!.isEmpty)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Référence de course introuvable'),
        backgroundColor: AppTheme.errorRed,
      ),
    );
    return;
  }
  final rideName = booking != null
      ? RideLabelHelper.rideNameFromBooking(booking)
      : null;
  final descriptionController = TextEditingController();
  final detailsController = TextEditingController();
  String category = 'Téléphone';
  String lastSeen = 'Pick-up';
  String contactPreference = 'App';
  bool sharePhone = true;
  bool isSubmitting = false;

  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final sheetColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
  final titleColor = theme.colorScheme.onSurface;
  final subtitleColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey500;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).padding.bottom + 20,
            ),
            decoration: BoxDecoration(
              color: sheetColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: AppTheme.grey300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text(
                    'Objet perdu',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    rideName != null
                        ? 'Signalement pour $rideName'
                        : 'Signalement d\'objet perdu',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: subtitleColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(
                      labelText: 'Catégorie',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Téléphone',
                        child: Text('Téléphone'),
                      ),
                      DropdownMenuItem(value: 'Sac', child: Text('Sac')),
                      DropdownMenuItem(
                        value: 'Documents',
                        child: Text('Documents'),
                      ),
                      DropdownMenuItem(
                        value: 'Vêtements',
                        child: Text('Vêtements'),
                      ),
                      DropdownMenuItem(value: 'Autre', child: Text('Autre')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setModalState(() => category = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: lastSeen,
                    decoration: const InputDecoration(
                      labelText: 'Dernier endroit',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Pick-up',
                        child: Text('Pick-up'),
                      ),
                      DropdownMenuItem(value: 'Arrêt', child: Text('Arrêt')),
                      DropdownMenuItem(
                        value: 'Destination',
                        child: Text('Destination'),
                      ),
                      DropdownMenuItem(
                        value: 'Véhicule',
                        child: Text('Dans le véhicule'),
                      ),
                      DropdownMenuItem(value: 'Autre', child: Text('Autre')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setModalState(() => lastSeen = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descriptionController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description de l\'objet',
                      hintText: 'Ex: iPhone noir, sac bleu...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detailsController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Détails supplémentaires (optionnel)',
                      hintText: 'Contenu, marque, particularités...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: contactPreference,
                    decoration: const InputDecoration(
                      labelText: 'Préférence de contact',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'App',
                        child: Text('Dans l\'app'),
                      ),
                      DropdownMenuItem(value: 'Appel', child: Text('Appel')),
                      DropdownMenuItem(
                        value: 'WhatsApp',
                        child: Text('WhatsApp'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setModalState(() => contactPreference = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Partager mon numéro avec le chauffeur',
                      style: GoogleFonts.poppins(fontSize: 13),
                    ),
                    value: sharePhone,
                    onChanged: (value) =>
                        setModalState(() => sharePhone = value),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isSubmitting
                              ? null
                              : () => Navigator.pop(ctx),
                          child: const Text('Annuler'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final baseDescription = descriptionController
                                      .text
                                      .trim();
                                  final extraDetails = detailsController.text
                                      .trim();
                                  if (baseDescription.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Veuillez décrire l\'objet perdu',
                                        ),
                                        backgroundColor: AppTheme.errorRed,
                                      ),
                                    );
                                    return;
                                  }
                                  setModalState(() => isSubmitting = true);
                                  try {
                                    final clientPhone =
                                        await SessionService.getClientPhoneE164();
                                    final clientName =
                                        await SessionService.getClientName();
                                    if (clientPhone == null) {
                                      throw Exception(
                                        'Session client introuvable',
                                      );
                                    }
                                    final description = extraDetails.isEmpty
                                        ? baseDescription
                                        : '$baseDescription\nDétails: $extraDetails';
                                    final reportId = await firestore
                                        .createLostItemReport(
                                          bookingId: booking?.bookingId,
                                          clientPhone: clientPhone,
                                          clientName:
                                              clientName ?? 'Client DREBA',
                                          driverId: booking?.driverId,
                                          driverName: booking?.driverName,
                                          driverPhone: booking?.driverPhone,
                                          category: category,
                                          description: description,
                                          lastSeen: lastSeen,
                                          contactPreference: contactPreference,
                                          contactValue: sharePhone
                                              ? clientPhone
                                              : null,
                                          sharePhoneWithDriver: sharePhone,
                                          pickupAddress: booking?.pickupAddress,
                                          destinationAddress:
                                              booking?.destinationAddress,
                                          rideDate:
                                              booking?.createdAt ??
                                              booking?.scheduledDateTime,
                                          rideLabel: rideName,
                                        );
                                    if (booking?.driverId != null) {
                                      final rideRef =
                                          rideName ??
                                          booking!.bookingId ??
                                          reportId;
                                      await firestore.addDriverNotification(
                                        driverId: booking!.driverId!,
                                        title: 'Objet perdu signalé',
                                        message:
                                            'Un client signale un objet perdu sur la course $rideRef. Merci de l\'aider à le retrouver. Réf. $reportId',
                                        bookingId: booking.bookingId,
                                        type: 'lost_item',
                                        lostItemReportId: reportId,
                                        urgency: 'high',
                                        screen: 'driver_active_ride',
                                        notificationUid: 'lost_item:$reportId',
                                      );
                                    }
                                    if (context.mounted) {
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Signalement enregistré. Nous vous recontacterons.',
                                          ),
                                          backgroundColor:
                                              AppTheme.primaryGreen,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      setModalState(() => isSubmitting = false);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Erreur: ${e.toString()}',
                                          ),
                                          backgroundColor: AppTheme.errorRed,
                                        ),
                                      );
                                    }
                                  }
                                },
                          child: const Text('Envoyer'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Page dédiée aux objets perdus : liste, filtres, recherche et signalement.
/// Peut être utilisée comme onglet du dashboard ou en page pleine.
class LostItemsPage extends StatefulWidget {
  /// Numéro client E164 (ex: +22780123456). Si null, chargé depuis la session.
  final String? clientPhone;

  /// Courses terminées pour proposer "Associer à une course" au signalement.
  final List<Booking>? completedBookings;

  const LostItemsPage({super.key, this.clientPhone, this.completedBookings});

  /// Ouvre le bottom sheet de signalement d'objet perdu (depuis l'onglet ou une carte de réservation).
  static Future<void> showReportSheet(
    BuildContext context, {
    Booking? booking,
  }) async {
    await _showLostItemReportSheetStatic(context, booking: booking);
  }

  @override
  State<LostItemsPage> createState() => _LostItemsPageState();
}

class _LostItemsPageState extends State<LostItemsPage>
    with AutomaticKeepAliveClientMixin {
  final _firestore = FirestoreService();
  final _searchController = TextEditingController();
  String _statusFilter = 'all';
  String _searchQuery = '';
  String? _clientPhone;
  List<Map<String, dynamic>>? _cachedItems;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // Charger la session de manière synchrone si disponible, sinon async
    _clientPhone = widget.clientPhone;
    if (_clientPhone == null) {
      _loadSession();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LostItemsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.clientPhone != null &&
        widget.clientPhone != oldWidget.clientPhone &&
        widget.clientPhone != _clientPhone) {
      setState(() => _clientPhone = widget.clientPhone);
    }
  }

  Future<void> _loadSession() async {
    if (_clientPhone != null) return; // Déjà chargé
    final phone = await SessionService.getClientPhoneE164();
    if (mounted && phone != _clientPhone) {
      setState(() => _clientPhone = phone);
    }
  }

  List<Map<String, dynamic>> _filterItems(List<Map<String, dynamic>> items) {
    var out = items;
    if (_statusFilter != 'all') {
      out = out
          .where(
            (i) =>
                (i['status'] ?? 'open').toString().toLowerCase() ==
                _statusFilter,
          )
          .toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery;
      out = out.where((i) {
        final cat = (i['category'] ?? '').toString().toLowerCase();
        final desc = (i['description'] ?? '').toString().toLowerCase();
        final lastSeen = (i['lastSeen'] ?? '').toString().toLowerCase();
        return cat.contains(q) || desc.contains(q) || lastSeen.contains(q);
      }).toList();
    }
    return out;
  }

  static IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'open':
        return Icons.schedule;
      case 'in_progress':
        return Icons.autorenew;
      case 'resolved':
        return Icons.check_circle;
      case 'closed':
        return Icons.archive;
      default:
        return Icons.label_outline;
    }
  }

  static String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'all':
        return 'Tous';
      case 'open':
        return 'Ouvert';
      case 'in_progress':
        return 'En cours';
      case 'resolved':
        return 'Résolu';
      case 'closed':
        return 'Fermé';
      default:
        return status.toUpperCase();
    }
  }

  static Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'all':
        return AppTheme.grey600;
      case 'open':
        return AppTheme.accentGold;
      case 'in_progress':
        return AppTheme.primaryOrange;
      case 'resolved':
        return AppTheme.successGreen;
      case 'closed':
        return AppTheme.grey500;
      default:
        return AppTheme.grey600;
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '—';
    try {
      return DateFormat('dd/MM/yyyy HH:mm', 'fr').format(dt);
    } catch (_) {
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    }
  }

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String text,
    Color color,
  ) {
    final padding = ResponsiveHelper.spacing(context);
    return Padding(
      padding: EdgeInsets.only(bottom: padding * 0.6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          SizedBox(width: padding * 0.8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(fontSize: 14, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openReportSheet(Booking? booking) async {
    await _showLostItemReportSheetStatic(context, booking: booking);
  }

  void _openReportFromTabImpl() {
    final completed = widget.completedBookings ?? [];
    if (completed.isEmpty) {
      _openReportSheet(null);
      return;
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final textColor = theme.colorScheme.onSurface;

    showModalBottomSheet<Booking?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).padding.bottom + 16,
        ),
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Associer à une course récente ?',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
            ...completed.take(5).map((b) {
              return ListTile(
                leading: const Icon(
                  Icons.receipt_long,
                  color: AppTheme.primaryOrange,
                ),
                title: Text(
                  RideLabelHelper.rideNameFromBooking(b),
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  b.pickupAddress,
                  style: GoogleFonts.poppins(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(ctx, b),
              );
            }),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.help_outline, color: AppTheme.grey600),
              title: Text(
                'Je ne me souviens pas de la course',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
              ),
              onTap: () => Navigator.pop(ctx, null),
            ),
          ],
        ),
      ),
    ).then((selected) {
      if (!mounted) return;
      _openReportSheet(selected);
    });
  }

  void _openReportFromTab() {
    _openReportFromTabImpl();
  }

  void _showDetailSheet(Map<String, dynamic> item) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final titleColor = theme.colorScheme.onSurface;
    final detailTextColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final padding = ResponsiveHelper.spacing(context);
    final status = (item['status'] ?? 'open').toString();
    final statusColor = _statusColor(status);
    final bookingId = (item['bookingId'] ?? '').toString();
    final createdAt = item['createdAt'] as DateTime?;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: padding * 1.2,
          right: padding * 1.2,
          top: padding * 1.2,
          bottom: MediaQuery.of(ctx).padding.bottom + padding,
        ),
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(padding * 1.4),
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Objet perdu',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(isDark ? 0.25 : 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _statusLabel(status),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (bookingId.isNotEmpty)
                _buildDetailRow(
                  ctx,
                  Icons.confirmation_number_outlined,
                  RideLabelHelper.rideNameFromId(bookingId),
                  detailTextColor,
                ),
              _buildDetailRow(
                ctx,
                Icons.schedule,
                'Signalé le ${_formatDateTime(createdAt)}',
                detailTextColor,
              ),
              _buildDetailRow(
                ctx,
                Icons.category_outlined,
                'Catégorie: ${(item['category'] ?? '—')}',
                detailTextColor,
              ),
              _buildDetailRow(
                ctx,
                Icons.location_on,
                'Dernier endroit: ${(item['lastSeen'] ?? '—')}',
                detailTextColor,
              ),
              _buildDetailRow(
                ctx,
                Icons.info_outline,
                'Description: ${(item['description'] ?? '—')}',
                detailTextColor,
              ),
              _buildDetailRow(
                ctx,
                Icons.chat_outlined,
                'Contact: ${(item['contactPreference'] ?? '—')}',
                detailTextColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> item) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark
        ? AppTheme.darkTextSecondary
        : AppTheme.grey600;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;

    final category = (item['category'] ?? 'Objet').toString();
    final description = (item['description'] ?? '').toString();
    final status = (item['status'] ?? 'open').toString();
    final createdAt = item['createdAt'] as DateTime?;
    final bookingId = (item['bookingId'] ?? '').toString();
    final statusColor = _statusColor(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: isDark ? AppTheme.darkCard : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: () => _showDetailSheet(item),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.primaryOrange.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.primaryOrange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category,
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: secondaryColor,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      createdAt != null ? _formatDateTime(createdAt) : '—',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: tertiaryColor,
                      ),
                    ),
                    if (bookingId.isNotEmpty)
                      Text(
                        RideLabelHelper.rideNameFromId(bookingId),
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: tertiaryColor,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withOpacity(0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_statusIcon(status), size: 14, color: statusColor),
                    const SizedBox(width: 6),
                    Text(
                      _statusLabel(status),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final phone = _clientPhone ?? widget.clientPhone;
    if (phone == null) {
      return const SkeletonPageLoading(message: 'Chargement...');
    }

    final theme = Theme.of(context);
    final bgColor = theme.scaffoldBackgroundColor;

    return Container(
      color: bgColor,
      child: Stack(
        children: [
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _firestore.watchClientLostItems(phone),
            builder: (context, snapshot) {
              // Utiliser les données en cache si disponibles pendant le chargement
              List<Map<String, dynamic>> items;
              if (snapshot.connectionState == ConnectionState.waiting) {
                if (_cachedItems != null) {
                  // Afficher les données en cache pendant le rechargement
                  items = _filterItems(_cachedItems!);
                } else {
                  // Premier chargement : afficher le skeleton
                  return LayoutBuilder(
                    builder: (_, c) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: const SkeletonPageLoading(
                          message: 'Chargement...',
                        ),
                      ),
                    ),
                  );
                }
              } else {
                // Mettre à jour le cache avec les nouvelles données
                final data = snapshot.data ?? [];
                _cachedItems = data;
                items = _filterItems(data);
              }

              if (snapshot.hasError) {
                return LayoutBuilder(
                  builder: (_, c) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: EmptyStateWidget.networkError(
                        onRetry: () => setState(() {}),
                      ),
                    ),
                  ),
                );
              }

              return Stack(
                children: [
                  RefreshIndicator(
                    onRefresh: () async {
                      // Force un rebuild pour que le StreamBuilder réémette ; court délai pour afficher l'indicateur
                      if (mounted) setState(() {});
                      await Future.delayed(const Duration(milliseconds: 400));
                    },
                    color: AppTheme.primaryGreen,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Builder(
                            builder: (ctx) {
                              final t = Theme.of(ctx);
                              final isDark = t.brightness == Brightness.dark;
                              final fillColor = isDark
                                  ? AppTheme.darkCard
                                  : AppTheme.grey100;
                              final borderColor = isDark
                                  ? AppTheme.darkBorder
                                  : null;
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  8,
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (v) => setState(
                                    () => _searchQuery = v.toLowerCase(),
                                  ),
                                  style: GoogleFonts.poppins(
                                    color: t.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Rechercher (catégorie, description...)',
                                    hintStyle: GoogleFonts.poppins(
                                      color: t.colorScheme.onSurfaceVariant,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.search,
                                      size: 22,
                                      color: t.colorScheme.onSurfaceVariant,
                                    ),
                                    suffixIcon: _searchQuery.isNotEmpty
                                        ? IconButton(
                                            icon: Icon(
                                              Icons.clear,
                                              size: 20,
                                              color: t
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _searchQuery = '');
                                            },
                                          )
                                        : null,
                                    filled: true,
                                    fillColor: fillColor,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: borderColor != null
                                          ? BorderSide(color: borderColor)
                                          : BorderSide.none,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: borderColor != null
                                          ? BorderSide(color: borderColor)
                                          : BorderSide.none,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Builder(
                            builder: (ctx) {
                              final t = Theme.of(ctx);
                              final isDark = t.brightness == Brightness.dark;
                              final chipBg = isDark
                                  ? AppTheme.darkCard
                                  : Colors.white;
                              final chipBorder = isDark
                                  ? AppTheme.darkBorder
                                  : null;
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Row(
                                  children:
                                      [
                                        'all',
                                        'open',
                                        'in_progress',
                                        'resolved',
                                        'closed',
                                      ].map((s) {
                                        final sc = _statusColor(s);
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: FilterChip(
                                            label: Text(_statusLabel(s)),
                                            selected: _statusFilter == s,
                                            onSelected: (_) => setState(
                                              () => _statusFilter = s,
                                            ),
                                            showCheckmark: false,
                                            backgroundColor: chipBg,
                                            selectedColor: sc,
                                            side: chipBorder != null
                                                ? BorderSide(
                                                    color: _statusFilter == s
                                                        ? sc
                                                        : chipBorder,
                                                    width: _statusFilter == s
                                                        ? 1.4
                                                        : 1,
                                                  )
                                                : BorderSide(
                                                    color: _statusFilter == s
                                                        ? sc
                                                        : sc.withOpacity(0.45),
                                                    width: _statusFilter == s
                                                        ? 1.4
                                                        : 1,
                                                  ),
                                            labelStyle: GoogleFonts.poppins(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: _statusFilter == s
                                                  ? Colors.white
                                                  : (isDark
                                                        ? t
                                                              .colorScheme
                                                              .onSurface
                                                        : sc),
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                            ),
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                          ),
                                        );
                                      }).toList(),
                                ),
                              );
                            },
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 8)),
                        if (items.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: EmptyStateWidget.noLostItems(
                                onAction: _openReportFromTab,
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) => _buildCard(items[index]),
                                childCount: items.length,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (items.isNotEmpty)
                    Positioned(
                      right: 16,
                      bottom: 90,
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(16),
                        color: AppTheme.primaryOrange,
                        child: InkWell(
                          onTap: _openReportFromTab,
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 14,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Signaler un objet perdu',
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
