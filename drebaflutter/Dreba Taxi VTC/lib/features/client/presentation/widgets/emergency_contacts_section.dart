import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_theme.dart';

/// Contacts SOS repliables (complétion et modification de profil).
class EmergencyContactsSection extends StatefulWidget {
  const EmergencyContactsSection({
    super.key,
    required this.name1,
    required this.phone1,
    required this.name2,
    required this.phone2,
    this.initiallyExpanded = false,
  });

  final TextEditingController name1;
  final TextEditingController phone1;
  final TextEditingController name2;
  final TextEditingController phone2;
  final bool initiallyExpanded;

  @override
  State<EmergencyContactsSection> createState() =>
      _EmergencyContactsSectionState();
}

class _EmergencyContactsSectionState extends State<EmergencyContactsSection> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  InputDecoration _dec(BuildContext context, String label, {String? prefix}) {
    final theme = Theme.of(context);
    return InputDecoration(
      labelText: label,
      prefixText: prefix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      filled: true,
      fillColor: theme.colorScheme.surface,
    );
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final muted = onSurface.withValues(alpha: 0.65);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppTheme.darkBorder
              : AppTheme.grey200,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Row(
                children: [
                  const Icon(Icons.health_and_safety_outlined, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Contacts d\'urgence (SOS)',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Optionnel — prévenus en cas d\'alerte pendant une course.',
                          style: GoogleFonts.poppins(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
              child: Column(
                children: [
                  TextFormField(
                    controller: widget.name1,
                    decoration: _dec(context, 'Contact 1 — nom'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: widget.phone1,
                    keyboardType: TextInputType.phone,
                    decoration: _dec(
                      context,
                      'Contact 1 — téléphone',
                      prefix: '+227 ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: widget.name2,
                    decoration: _dec(context, 'Contact 2 — nom (optionnel)'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: widget.phone2,
                    keyboardType: TextInputType.phone,
                    decoration: _dec(
                      context,
                      'Contact 2 — téléphone',
                      prefix: '+227 ',
                    ),
                  ),
                ],
              ),
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
          ),
        ],
      ),
    );
  }
}
