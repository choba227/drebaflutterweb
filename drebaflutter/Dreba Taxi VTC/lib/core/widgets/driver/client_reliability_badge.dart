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
  String? _loadedForId;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _hydrateFromCacheOrLoad();
    _ready = true;
  }

  @override
  void didUpdateWidget(ClientReliabilityBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldId = oldWidget.clientId?.trim() ?? '';
    final newId = widget.clientId?.trim() ?? '';
    if (oldId != newId) {
      _hydrateFromCacheOrLoad();
    }
  }

  void _hydrateFromCacheOrLoad() {
    final id = widget.clientId?.trim() ?? '';

    void apply({
      required String? loadedForId,
      required double? score,
      required bool loading,
    }) {
      if (_ready && mounted) {
        setState(() {
          _loadedForId = loadedForId;
          _score = score;
          _loading = loading;
        });
      } else {
        _loadedForId = loadedForId;
        _score = score;
        _loading = loading;
      }
    }

    if (id.isEmpty) {
      apply(loadedForId: null, score: null, loading: false);
      return;
    }

    // Même client déjà chargé dans ce State : ne rien refaire.
    if (_loadedForId == id && _score != null) {
      apply(loadedForId: id, score: _score, loading: false);
      return;
    }

    final cached = ClientScoringService.cachedScore(id);
    if (cached != null) {
      apply(loadedForId: id, score: cached, loading: false);
      return;
    }

    apply(loadedForId: _loadedForId, score: _score, loading: _score == null);
    _loadScore(id);
  }

  Future<void> _loadScore(String id) async {
    // Évite le spinner si on a déjà une note (ex. remount après collapse panneau).
    final showSpinner = _score == null || _loadedForId != id;
    if (showSpinner && mounted) {
      setState(() => _loading = true);
    } else {
      _loading = false;
    }

    try {
      final score = await ClientScoringService().calculateClientScore(id);
      if (!mounted) return;
      // Ignorer un résultat obsolète si le clientId a changé pendant l'await.
      if ((widget.clientId?.trim() ?? '') != id) return;
      setState(() {
        _score = score;
        _loadedForId = id;
        _loading = false;
      });
    } catch (_) {
      if (mounted && (widget.clientId?.trim() ?? '') == id) {
        setState(() => _loading = false);
      }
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
