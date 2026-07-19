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

/// Orange foncé type branding NITA (sélection).
const Color kNitaBrandOrange = Color(0xFFE65100);

/// Vert branding Amana (sélection).
const Color kAmanaBrandGreen = Color(0xFF2E7D32);

/// Sélecteur NITA / AMANA sous forme de pastilles.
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
    final unselectedBg = isDark ? AppTheme.darkCard : Colors.white;

    Widget chip({
      required String id,
      required String label,
      required Color selectedColor,
    }) {
      final selected = value == id;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => onChanged(id),
            borderRadius: BorderRadius.circular(999),
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? selectedColor : unselectedBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? selectedColor : borderColor,
                  width: 1.5,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Center(
                  child: Text(
                    label,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(id: 'nita', label: 'NITA', selectedColor: kNitaBrandOrange),
        const SizedBox(width: 10),
        chip(id: 'amana', label: 'AMANA', selectedColor: kAmanaBrandGreen),
      ],
    );
  }
}

/// Bouton d’action recharge : fond noir, texte orange Dreba.
class RechargeActionButton extends StatelessWidget {
  const RechargeActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final child = isLoading
        ? const SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.accentGold,
            ),
          )
        : (icon != null
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: AppTheme.accentGold),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accentGold,
                    ),
                  ),
                ],
              )
            : Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentGold,
                ),
              ));

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryBlack,
          foregroundColor: AppTheme.accentGold,
          disabledBackgroundColor:
              AppTheme.primaryBlack.withValues(alpha: 0.55),
          disabledForegroundColor:
              AppTheme.accentGold.withValues(alpha: 0.7),
          padding: const EdgeInsets.symmetric(vertical: 14),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: child,
      ),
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
