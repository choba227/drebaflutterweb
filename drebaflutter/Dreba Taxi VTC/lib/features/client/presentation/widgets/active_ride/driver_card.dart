import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/utils/responsive_helper.dart';
import 'active_ride_tokens.dart';

/// Carte chauffeur : photo, nom, note, véhicule, plaque, message.
class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.name,
    required this.onMessage,
    this.avatarUrl,
    this.rating,
    this.vehicleLabel,
    this.plate,
    this.unreadCount = 0,
  });

  final String name;
  final String? avatarUrl;
  final double? rating;
  final String? vehicleLabel;
  final String? plate;
  final int unreadCount;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final ratingText =
        (rating != null && rating! > 0) ? rating!.toStringAsFixed(1) : null;
    final compact = ResponsiveHelper.isVerySmallScreen(context) ||
        ActiveRideTokens.isCompactHeight(context);
    final avatarSize = compact ? 56.0 : 72.0;
    final nameSize = compact ? 16.0 : 18.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: avatarSize,
          height: avatarSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ActiveRideTokens.drebaYellow, width: 3),
          ),
          child: ClipOval(
            child: avatarUrl != null && avatarUrl!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: avatarUrl!,
                    fit: BoxFit.cover,
                    width: avatarSize,
                    height: avatarSize,
                    placeholder: (_, __) => _avatarPlaceholder(compact),
                    errorWidget: (_, __, ___) => _avatarPlaceholder(compact),
                  )
                : _avatarPlaceholder(compact),
          ),
        ),
        SizedBox(width: compact ? 10 : 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: GoogleFonts.poppins(
                        fontSize: nameSize,
                        fontWeight: FontWeight.w600,
                        color: ActiveRideTokens.textPrimary,
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ratingText != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: ActiveRideTokens.drebaYellow,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      ratingText,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ActiveRideTokens.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
              if (vehicleLabel != null && vehicleLabel!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  vehicleLabel!,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: ActiveRideTokens.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (plate != null && plate!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: ActiveRideTokens.chipBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    plate!.trim().toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ActiveRideTokens.textPrimary,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        _MessageAction(onTap: onMessage, unreadCount: unreadCount),
      ],
    );
  }

  Widget _avatarPlaceholder([bool compact = false]) {
    return ColoredBox(
      color: ActiveRideTokens.chipBg,
      child: Icon(
        Icons.person_rounded,
        size: compact ? 28 : 36,
        color: ActiveRideTokens.drebaYellow,
      ),
    );
  }
}

class _MessageAction extends StatelessWidget {
  const _MessageAction({required this.onTap, required this.unreadCount});

  final VoidCallback onTap;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: ActiveRideTokens.chipBg,
                  shape: BoxShape.circle,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 22,
                      color: ActiveRideTokens.textPrimary,
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 16),
                          height: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: const BoxDecoration(
                            color: ActiveRideTokens.dangerRed,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unreadCount > 9 ? '9+' : '$unreadCount',
                            style: GoogleFonts.poppins(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Message',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: ActiveRideTokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
