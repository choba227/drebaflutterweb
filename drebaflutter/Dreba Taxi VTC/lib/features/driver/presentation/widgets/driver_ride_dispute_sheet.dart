import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/driver_ride_dispute_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';

/// Modal litige / réclamation chauffeur (style cartes sélectionnables).
Future<void> showDriverRideDisputeSheet({
  required BuildContext context,
  required String bookingId,
  required String driverId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DriverRideDisputeSheet(
      bookingId: bookingId,
      driverId: driverId,
    ),
  );
}

class _DriverRideDisputeSheet extends StatefulWidget {
  const _DriverRideDisputeSheet({
    required this.bookingId,
    required this.driverId,
  });

  final String bookingId;
  final String driverId;

  @override
  State<_DriverRideDisputeSheet> createState() =>
      _DriverRideDisputeSheetState();
}

class _DriverRideDisputeSheetState extends State<_DriverRideDisputeSheet> {
  String? _selectedTypeId;
  final _detailsController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  IconData _iconFor(String key) {
    switch (key) {
      case 'money_off':
        return Icons.money_off_rounded;
      case 'price_change':
        return Icons.price_change_outlined;
      case 'report':
        return Icons.report_gmailerrorred_rounded;
      case 'health_and_safety':
        return Icons.health_and_safety_outlined;
      case 'wrong_location':
        return Icons.wrong_location_outlined;
      case 'person_off':
        return Icons.person_off_outlined;
      case 'gpp_maybe':
        return Icons.gpp_maybe_outlined;
      default:
        return Icons.support_agent_rounded;
    }
  }

  Future<void> _submit() async {
    final typeId = _selectedTypeId;
    if (typeId == null || _submitting) return;
    HapticFeedbackHelper.medium();
    setState(() => _submitting = true);
    final result = await DriverRideDisputeService().reportDispute(
      bookingId: widget.bookingId,
      driverId: widget.driverId,
      typeId: typeId,
      details: _detailsController.text,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    Navigator.pop(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result['success'] == true
              ? (result['message'] as String? ?? 'Signalement envoyé')
              : (result['error'] as String? ?? 'Erreur'),
        ),
        backgroundColor: result['success'] == true
            ? AppTheme.primaryGreen
            : AppTheme.errorRed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkSurfaceContainer : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Signaler un problème',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Choisissez le motif. L\'admin Dréba recevra une notification.',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  shrinkWrap: true,
                  children: [
                    for (final type in DriverRideDisputeService.disputeTypes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              HapticFeedbackHelper.selection();
                              setState(() => _selectedTypeId = type.id);
                            },
                            child: Ink(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _selectedTypeId == type.id
                                      ? AppTheme.primaryGreen
                                      : (isDark
                                            ? AppTheme.darkBorder
                                            : AppTheme.grey200),
                                  width: _selectedTypeId == type.id ? 2 : 1,
                                ),
                                color: _selectedTypeId == type.id
                                    ? AppTheme.primaryGreen.withOpacity(0.08)
                                    : (isDark
                                          ? AppTheme.darkCard
                                          : Colors.white),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: AppTheme.accentGold.withOpacity(
                                          0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        _iconFor(type.icon),
                                        color: AppTheme.accentGold,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            type.label,
                                            style: GoogleFonts.poppins(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            type.description,
                                            style: GoogleFonts.poppins(
                                              fontSize: 11.5,
                                              color: AppTheme.grey600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_selectedTypeId == type.id)
                                      const Icon(
                                        Icons.check_circle,
                                        color: AppTheme.primaryGreen,
                                        size: 22,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _detailsController,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: 'Précisions (optionnel)',
                        hintStyle: GoogleFonts.poppins(fontSize: 13),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      style: GoogleFonts.poppins(fontSize: 13),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _selectedTypeId == null || _submitting
                        ? null
                        : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Envoyer à l\'admin',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
