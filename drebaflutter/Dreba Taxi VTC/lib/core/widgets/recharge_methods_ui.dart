import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Carte de solde compacte pour les pages de recharge.
class RechargeBalanceCard extends StatelessWidget {
  const RechargeBalanceCard({
    super.key,
    required this.label,
    required this.amountText,
    this.isLoading = false,
    this.accentColor = AppTheme.accentGold,
    this.trailing,
  });

  final String label;
  final String amountText;
  final bool isLoading;
  final Color accentColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: secondaryColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isLoading ? '...' : amountText,
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// En-tête de section pour une méthode de recharge.
class RechargeMethodSection extends StatelessWidget {
  const RechargeMethodSection({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final onSurface = theme.colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Sélecteur NITA / AMANA sous forme de puces.
class RechargeProviderChips extends StatelessWidget {
  const RechargeProviderChips({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;

    Widget chip(String id, String label) {
      final selected = value == id;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(id),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppTheme.accentGold : cardBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? AppTheme.accentGold : borderColor,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? theme.colorScheme.onPrimary : onSurface,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('nita', 'NITA'),
        const SizedBox(width: 10),
        chip('amana', 'AMANA'),
      ],
    );
  }
}

/// Sélecteur de montants pour WhatsApp.
class RechargeAmountSelector extends StatelessWidget {
  const RechargeAmountSelector({
    super.key,
    required this.amounts,
    required this.selectedAmount,
    required this.useCustomAmount,
    required this.customController,
    required this.onPresetTap,
    required this.onCustomTap,
    required this.onCustomChanged,
  });

  final List<double> amounts;
  final double? selectedAmount;
  final bool useCustomAmount;
  final TextEditingController customController;
  final ValueChanged<double> onPresetTap;
  final VoidCallback onCustomTap;
  final ValueChanged<String> onCustomChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final onSurface = theme.colorScheme.onSurface;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final hintColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: amounts.map((amount) {
            final isSelected = !useCustomAmount && selectedAmount == amount;
            return GestureDetector(
              onTap: () => onPresetTap(amount),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.accentGold : cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected ? AppTheme.accentGold : borderColor,
                  ),
                ),
                child: Text(
                  '${amount.toStringAsFixed(0)} F',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color:
                        isSelected ? theme.colorScheme.onPrimary : onSurface,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: customController,
          keyboardType: TextInputType.number,
          style: GoogleFonts.poppins(fontSize: 14, color: onSurface),
          decoration: InputDecoration(
            hintText: 'Autre montant',
            hintStyle: GoogleFonts.poppins(fontSize: 13, color: hintColor),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.accentGold, width: 2),
            ),
            suffixText: 'FCFA',
            fillColor: isDark ? AppTheme.darkCard : null,
            filled: isDark,
          ),
          onTap: onCustomTap,
          onChanged: onCustomChanged,
        ),
      ],
    );
  }
}
