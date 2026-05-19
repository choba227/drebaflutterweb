import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SurgeBadge extends StatelessWidget {
  final double multiplier;
  
  const SurgeBadge({
    super.key,
    required this.multiplier,
  });
  
  Color get _color {
    if (multiplier >= 1.5) return const Color(0xFFDC2626); // Rouge élevé
    if (multiplier >= 1.15) return const Color(0xFFF59E0B); // Orange moyen
    return const Color(0xFF10B981); // Vert normal
  }
  
  @override
  Widget build(BuildContext context) {
    final percentage = ((multiplier - 1) * 100).toInt();
    
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 14, color: _color),
          const SizedBox(width: 4),
          Text(
            '+$percentage%',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _color,
            ),
          ),
        ],
      ),
    );
  }
}
