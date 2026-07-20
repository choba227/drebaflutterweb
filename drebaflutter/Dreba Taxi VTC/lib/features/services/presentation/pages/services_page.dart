import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/dreba_support.dart';
import '../../../../core/utils/responsive_helper.dart';

class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/client-dashboard');
            }
          },
        ),
        title: Text(
          'Nos Services',
          style: GoogleFonts.poppins(
            fontSize: ResponsiveHelper.titleFontSize(context) * 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => _showNotifications(context),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTitleSection(),
              _buildMainServicesSection(context),
              _buildAdditionalServicesSection(context),
              _buildInfoSection(),
              SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitleSection() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = theme.colorScheme.onSurface;
    final subtitleColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final verticalPadding = ResponsiveHelper.verticalPadding(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final subtitleSize = ResponsiveHelper.subtitleFontSize(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        verticalPadding,
        horizontalPadding,
        verticalPadding * 0.5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nos Services',
            style: GoogleFonts.poppins(
              fontSize: titleSize,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
          SizedBox(height: verticalPadding * 0.5),
          Text(
            'Choisissez le service qui correspond à vos besoins',
            style: GoogleFonts.poppins(
              fontSize: subtitleSize * 0.75,
              fontWeight: FontWeight.w400,
              color: subtitleColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainServicesSection(BuildContext context) {
    final theme = Theme.of(context);
    final titleColor = theme.colorScheme.onSurface;

    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final verticalPadding = ResponsiveHelper.verticalPadding(context);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Services principaux',
            style: GoogleFonts.poppins(
              fontSize: ResponsiveHelper.subtitleFontSize(context),
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
              SizedBox(height: verticalPadding),
              _buildServiceCard(
                context,
                title: 'Course',
                description:
                    'Transport rapide et efficace pour vos déplacements en ville',
                icon: Icons.directions_car_outlined,
                color: AppTheme.primaryBlack,
                onTap: () => context.push('/reservation'),
              )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: 50.ms)
                  .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 50.ms),
              SizedBox(height: verticalPadding * 0.75),
              _buildServiceCard(
                context,
                title: 'Réservation',
                description:
                    'Réservez votre course à l\'avance pour une meilleure planification',
                icon: Icons.calendar_today_outlined,
                color: AppTheme.accentBlue,
                onTap: () => context.push('/reservation'),
              )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: 100.ms)
                  .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 100.ms),
          SizedBox(height: verticalPadding * 0.75),
          _buildServiceCard(
            context,
            title: 'VIP',
            description:
                'Service premium avec véhicules haut de gamme et chauffeurs expérimentés',
            icon: Icons.star_outline,
            color: AppTheme.accentPurple,
            onTap: () => context.push('/reservation'),
          )
              .animate()
              .fadeIn(duration: 300.ms, delay: 150.ms)
              .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 150.ms),
        ],
      ),
    );
  }

  Widget _buildServiceCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool hasPromo = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final titleColor = theme.colorScheme.onSurface;
    final descColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final arrowColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey400;

    final borderRadius = ResponsiveHelper.borderRadius(context);
    final iconSize = ResponsiveHelper.iconSize(context,
        small: 32, medium: 36, large: 40);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final subtitleSize = ResponsiveHelper.subtitleFontSize(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        child: Container(
          padding: EdgeInsets.all(ResponsiveHelper.spacing(context) * 1.2),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: borderColor,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(ResponsiveHelper.spacing(context)),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.25 : 0.1),
                  borderRadius: BorderRadius.circular(borderRadius * 0.75),
                ),
                child: Icon(icon, size: iconSize, color: color),
              ),
              SizedBox(width: ResponsiveHelper.spacing(context)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: GoogleFonts.poppins(
                              fontSize: subtitleSize,
                              fontWeight: FontWeight.w600,
                              color: titleColor,
                            ),
                          ),
                        ),
                        if (hasPromo)
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal:
                                  ResponsiveHelper.spacing(context) * 0.5,
                              vertical:
                                  ResponsiveHelper.spacing(context) * 0.25,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen,
                              borderRadius:
                                  BorderRadius.circular(borderRadius * 0.5),
                            ),
                            child: Text(
                              'Promo',
                              style: GoogleFonts.poppins(
                                fontSize: bodySize * 0.7,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(
                        height: ResponsiveHelper.spacing(context) * 0.5),
                    Text(
                      description,
                      style: GoogleFonts.poppins(
                        fontSize: bodySize,
                        fontWeight: FontWeight.w400,
                        color: descColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                size: ResponsiveHelper.iconSize(context,
                    small: 14, medium: 16, large: 18),
                color: arrowColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdditionalServicesSection(BuildContext context) {
    final theme = Theme.of(context);
    final titleColor = theme.colorScheme.onSurface;

    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final verticalPadding = ResponsiveHelper.verticalPadding(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        verticalPadding * 1.5,
        horizontalPadding,
        verticalPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Autres services',
            style: GoogleFonts.poppins(
              fontSize: ResponsiveHelper.subtitleFontSize(context),
              fontWeight: FontWeight.w600,
              color: titleColor,
            ),
          ),
              SizedBox(height: verticalPadding),
              _buildAdditionalServiceItem(
                context,
                icon: Icons.business_center_outlined,
                title: 'Service entreprise',
                description: 'Solutions de transport pour les entreprises',
              )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: 200.ms)
                  .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 200.ms),
              SizedBox(height: verticalPadding * 0.75),
              _buildAdditionalServiceItem(
                context,
                icon: Icons.airport_shuttle_outlined,
                title: 'Transfert aéroport',
                description: 'Transport vers et depuis l\'aéroport',
              )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: 250.ms)
                  .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 250.ms),
              SizedBox(height: verticalPadding * 0.75),
              _buildAdditionalServiceItem(
                context,
                icon: Icons.event_outlined,
                title: 'Événements',
                description:
                    'Transport pour mariages, anniversaires et autres événements',
              )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: 300.ms)
                  .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 300.ms),
              SizedBox(height: verticalPadding * 0.75),
          _buildAdditionalServiceItem(
            context,
            icon: Icons.directions_bus_outlined,
            title: 'Voyage interurbain',
            description:
                'Réservez vos billets de bus (Niamey, Zinder, Maradi...)',
            onTap: () => context.push('/bus-booking/amana_vip'),
          )
              .animate()
              .fadeIn(duration: 300.ms, delay: 350.ms)
              .slideX(begin: -0.1, end: 0, duration: 300.ms, delay: 350.ms),
        ],
      ),
    );
  }

  Widget _buildAdditionalServiceItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? AppTheme.darkCard : AppTheme.grey50;
    final titleColor = theme.colorScheme.onSurface;
    final descColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final iconColor = isDark ? AppTheme.darkAccentYellow : AppTheme.primaryGreen;

    final borderRadius = ResponsiveHelper.borderRadius(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final subtitleSize = ResponsiveHelper.subtitleFontSize(context);

    final child = Container(
      padding:
          EdgeInsets.all(ResponsiveHelper.horizontalPadding(context) * 0.8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: isDark ? Border.all(color: AppTheme.darkBorder) : null,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: ResponsiveHelper.iconSize(context),
            color: iconColor,
          ),
          SizedBox(width: ResponsiveHelper.spacing(context)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: subtitleSize * 0.9,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                SizedBox(height: ResponsiveHelper.spacing(context) * 0.25),
                Text(
                  description,
                  style: GoogleFonts.poppins(
                    fontSize: bodySize * 0.9,
                    fontWeight: FontWeight.w400,
                    color: descColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return onTap != null
        ? Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(borderRadius),
              child: child,
            ),
          )
        : child;
  }

  Widget _buildInfoSection() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);

    return Container(
      margin: EdgeInsets.all(horizontalPadding),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryBlack,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.support_agent_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Besoin d\'aide ?',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Contactez Dréba pour une demande spéciale.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton(
                    onPressed: () => DrebaSupport.call(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          isDark ? Colors.white : AppTheme.primaryBlack,
                      foregroundColor:
                          isDark ? AppTheme.primaryBlack : Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'Appeler',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    onPressed: () => DrebaSupport.openWhatsApp(
                      message: 'Bonjour Dréba, j\'ai une question sur vos services.',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark
                          ? Colors.white
                          : AppTheme.primaryBlack,
                      side: BorderSide(
                        color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'WhatsApp',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showNotifications(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sheetColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final titleColor = theme.colorScheme.onSurface;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkBorder : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Text(
                    'Notifications',
                    style: GoogleFonts.poppins(
                      fontSize: ResponsiveHelper.titleFontSize(context),
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => context.push('/settings'),
                    child: Text(
                      'Paramètres',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: isDark ? AppTheme.darkBorder : null),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  _buildNotificationItem(
                    context,
                    title: 'Nouveaux services disponibles',
                    message: 'Découvrez nos nouveaux services de transport',
                    time: 'Il y a 2 heures',
                    isRead: false,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationItem(
    BuildContext context, {
    required String title,
    required String message,
    required String time,
    required bool isRead,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isRead
        ? (isDark ? AppTheme.darkCard : Colors.white)
        : theme.colorScheme.primary.withOpacity(isDark ? 0.15 : 0.05);
    final borderColor = isRead
        ? (isDark ? AppTheme.darkBorder : AppTheme.grey200)
        : theme.colorScheme.primary.withOpacity(isDark ? 0.4 : 0.3);
    final titleColor = theme.colorScheme.onSurface;
    final msgColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final timeColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(isDark ? 0.25 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications,
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: msgColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: timeColor,
                  ),
                ),
              ],
            ),
          ),
          if (!isRead)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
