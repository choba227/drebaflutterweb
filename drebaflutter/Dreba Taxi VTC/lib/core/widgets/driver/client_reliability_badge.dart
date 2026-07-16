import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/client_scoring_service.dart';
import '../../theme/app_theme.dart';
import '../common/score_badge.dart';

/// Badge de fiabilité client affiché côté chauffeur (acceptation de course).
class ClientReliabilityBadge extends StatefulWidget {
  const ClientReliabilityBadge({
    super.key,
    required this.clientId,
    this.clientName,
    this.compact = false,
    /// Quand false (ex. nom déjà affiché au-dessus), n'affiche que la note.
    this.showName = true,
  });

  final String? clientId;
  final String? clientName;
  final bool compact;
  final bool showName;

  @override
  State<ClientReliabilityBadge> createState() => _ClientReliabilityBadgeState();
}

class _ClientReliabilityBadgeState extends State<ClientReliabilityBadge> {
  double? _score;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadScore();
  }

  @override
  void didUpdateWidget(ClientReliabilityBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clientId != widget.clientId) {
      _loadScore();
    }
  }

  Future<void> _loadScore() async {
    final id = widget.clientId?.trim() ?? '';
    if (id.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final score = await ClientScoringService().calculateClientScore(id);
      if (mounted) {
        setState(() {
          _score = score;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SizedBox(
        width: widget.compact ? 72 : 96,
        height: widget.compact ? 24 : 28,
        child: const Center(
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final score = _score ?? 0.5;
    final name = widget.clientName?.trim();
    final starRating = (score * 5).clamp(0.5, 5.0);

    if (widget.compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showName) ...[
            const Icon(Icons.person_outline, size: 14, color: AppTheme.grey600),
            const SizedBox(width: 4),
            Text(
              name?.isNotEmpty == true ? name! : 'Client',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
          ],
          const Icon(Icons.star, size: 13, color: AppTheme.primaryOrange),
          Text(
            starRating.toStringAsFixed(1),
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primaryOrange,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.grey50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.grey200),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppTheme.primaryOrange.withValues(alpha: 0.15),
            child: Text(
              (name?.isNotEmpty == true ? name!.substring(0, 1) : 'C')
                  .toUpperCase(),
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name?.isNotEmpty == true ? name! : 'Client',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Fiabilité client',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppTheme.grey600,
                  ),
                ),
              ],
            ),
          ),
          ScoreBadge(
            score: score,
            label: '★ ${starRating.toStringAsFixed(1)}',
            showPercentage: false,
          ),
        ],
      ),
    );
  }
}
