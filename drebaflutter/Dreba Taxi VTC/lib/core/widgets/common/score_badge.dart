import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ScoreBadge extends StatelessWidget {
  final double score; // 0.0 - 1.0
  final String? label;
  final bool showPercentage;
  
  const ScoreBadge({
    super.key,
    required this.score,
    this.label,
    this.showPercentage = true,
  });
  
  Color get _color {
    if (score >= 0.8) return const Color(0xFF10B981); // Vert excellent
    if (score >= 0.6) return const Color(0xFF3B82F6); // Bleu bon
    if (score >= 0.4) return const Color(0xFFF59E0B); // Orange moyen
    return const Color(0xFFEF4444); // Rouge faible
  }
  
  String get _text {
    if (score >= 0.8) return label ?? 'Excellent';
    if (score >= 0.6) return label ?? 'Bon';
    if (score >= 0.4) return label ?? 'Moyen';
    return label ?? 'Faible';
  }
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _text,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _color,
            ),
          ),
          if (showPercentage) ...[
            const SizedBox(width: 4),
            Text(
              '${(score * 100).toInt()}%',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
