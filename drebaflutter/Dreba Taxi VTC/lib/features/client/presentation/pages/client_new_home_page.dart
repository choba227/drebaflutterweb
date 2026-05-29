import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/booking_model.dart';
import '../../../../core/services/banner_service.dart';
import '../../../../core/services/bus_company_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/food_partner_service.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/modern_map_widget.dart';
import '../../../../core/widgets/theme_shortcut_button.dart';

/// Couleurs design HTML (Plus Jakarta / Tailwind)
const Color _primary = Color(0xFFFBC02D);
const Color _backgroundLight = Color(0xFFF8F7F5);
const Color _backgroundDark = Color(0xFF231D0F);

/// Nouvelle page d'accueil client conforme au design HTML fourni.
class ClientNewHomePage extends StatefulWidget {
  final List<Booking> bookings;
  final VoidCallback onNotificationsPressed;
  final VoidCallback onViewAllHistory;
  final void Function(Booking b) onShowBookingDetail;
  final VoidCallback? onReserveRide;

  /// Panneau bus / food / bannières (depuis l'accueil carte) : fermer au lieu d'ouvrir /reservation.
  final bool partnersPanelOnly;

  /// Contrôleur partagé avec [DraggableScrollableSheet] (modal partenaires).
  final ScrollController? scrollController;

  const ClientNewHomePage({
    super.key,
    required this.bookings,
    required this.onNotificationsPressed,
    required this.onViewAllHistory,
    required this.onShowBookingDetail,
    this.onReserveRide,
    this.partnersPanelOnly = false,
    this.scrollController,
  });

  @override
  State<ClientNewHomePage> createState() => _ClientNewHomePageState();
}

class _ClientNewHomePageState extends State<ClientNewHomePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _bannerService = BannerService();
  final _foodPartnerService = FoodPartnerService();
  final _firestore = FirestoreService();

  String? _clientName;
  String? _clientPhotoUrl;
  String _locationLabel = 'Localisation...';
  bool _loadingLocation = false;

  final PageController _bannerController = PageController();
  Timer? _bannerTimer;
  int _currentBannerPage = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadLocation();
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final phone = await SessionService.getClientPhoneE164();
    if (phone == null) return;
    final explicitClientId = await SessionService.getClientId();
    final phone8 = phone.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '');
    var client = await _firestore.getClient(explicitClientId ?? phone8);
    if (client == null && explicitClientId != null) {
      client = await _firestore.getClient(phone8);
    }
    if (!mounted) return;
    setState(() {
      if (client != null) {
        _clientName = client.fullName;
        _clientPhotoUrl = client.profilePhotoUrl;
      } else {
        _clientName = null; // sera mis à jour par getClientName
      }
    });
    if (_clientName == null) {
      final name = await SessionService.getClientName();
      if (mounted) setState(() => _clientName = name ?? 'Dreba');
    }
  }

  Future<void> _loadLocation() async {
    if (_loadingLocation) return;
    setState(() => _loadingLocation = true);
    try {
      final pos = LocationService.cachedPosition ??
          await LocationService.getCurrentPosition();
      if (pos != null && mounted) {
        final region = await LocationService.getRegionFromCoordinates(
          pos.latitude,
          pos.longitude,
        );
        if (region != null && region.trim().isNotEmpty) {
          setState(() => _locationLabel = region);
        } else {
          setState(() => _locationLabel = 'Ma position');
        }
      } else if (mounted) {
        setState(() => _locationLabel = 'Activez la localisation');
      }
    } catch (_) {
      if (mounted) setState(() => _locationLabel = 'Ma position');
    }
    if (mounted) setState(() => _loadingLocation = false);
  }

  List<Booking> get _recentBookings =>
      widget.bookings
          .where((b) => b.driverId != null && b.status == 'completed')
          .toList()
        ..sort((a, b) {
          final da = a.updatedAt ?? a.createdAt ?? DateTime(2000);
          final db = b.updatedAt ?? b.createdAt ?? DateTime(2000);
          return db.compareTo(da);
        })
        ..take(3);

  Future<void> _goToReservation() async {
    if (widget.partnersPanelOnly) {
      HapticFeedbackHelper.medium();
      if (mounted) Navigator.of(context).pop();
      return;
    }
    try {
      final phone = await SessionService.getClientPhoneE164();
      if (phone != null) {
        final active = await _firestore.getActiveClientBooking(phone);
        if (active != null && active.bookingId != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Vous avez déjà une course en attente ou en cours. Terminez-la ou annulez-la avant de réserver.',
              ),
              backgroundColor: AppTheme.primaryOrange,
              duration: Duration(seconds: 3),
            ),
          );
          return;
        }
      }
    } catch (_) {
      // Ne pas bloquer la réservation si Firestore est temporairement instable (web).
    }

    double? lat;
    double? lng;
    String address = 'Ma position';
    try {
      final pos = LocationService.cachedPosition ??
          await LocationService.getLastKnownPosition() ??
          await LocationService.getCurrentPosition();
      lat = pos?.latitude;
      lng = pos?.longitude;
    } catch (_) {}

    if (lat == null || lng == null) {
      if (kIsWeb) {
        lat = LocationService.fallbackLatitude;
        lng = LocationService.fallbackLongitude;
        address = 'Niamey — indiquez votre adresse de départ';
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Localisation non disponible : saisissez votre point de départ sur la carte.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Activez la localisation pour continuer.'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }
    }

    widget.onReserveRide?.call();
    if (mounted) {
      context.push('/reservation', extra: {
        'initialPickup': {
          'latitude': lat,
          'longitude': lng,
          'address': address,
        },
      });
    }
  }

  Widget _buildMainScroll(bool isDark, double hp, Color scaffoldBg) {
    return CustomScrollView(
      controller: widget.scrollController,
      physics: widget.scrollController != null
          ? const ClampingScrollPhysics()
          : null,
      slivers: [
        if (!widget.partnersPanelOnly)
          SliverToBoxAdapter(child: _buildHeader(isDark, hp)),
        if (!widget.partnersPanelOnly)
          SliverToBoxAdapter(child: _buildBannerSection(isDark, hp)),
        SliverToBoxAdapter(child: _buildServicesSection(isDark, hp)),
        SliverToBoxAdapter(child: _buildFoodPartnersSection(isDark, hp)),
        if (!widget.partnersPanelOnly)
          SliverToBoxAdapter(child: _buildActivitySection(isDark, hp)),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);
    final scaffoldBg = isDark ? _backgroundDark : _backgroundLight;

    if (widget.partnersPanelOnly) {
      return ColoredBox(
        color: scaffoldBg,
        child: _buildMainScroll(isDark, hp, scaffoldBg),
      );
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: _buildMainScroll(isDark, hp, scaffoldBg),
      ),
    );
  }

  Widget _buildHeader(bool isDark, double hp) {
    final fg = isDark ? Colors.white : const Color(0xFF1E293B);
    final surface = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final surfaceDark = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final scaffoldBg = isDark ? _backgroundDark : _backgroundLight;
    return Container(
      padding: EdgeInsets.fromLTRB(hp, 12, hp, 12),
      decoration: BoxDecoration(
        color: scaffoldBg.withValues(alpha: 0.8),
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/icons/icone_logo_dreba.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.directions_car,
                  color: Colors.black87,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _clientName ?? 'Dreba',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on, color: _primary, size: 14),
                    const SizedBox(width: 2),
                    _loadingLocation
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _primary,
                            ),
                          )
                        : Text(
                            _locationLabel,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                  ],
                ),
              ],
            ),
          ),
          Material(
            color: surface,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              onTap: () {
                HapticFeedbackHelper.light();
                widget.onNotificationsPressed();
              },
              borderRadius: BorderRadius.circular(999),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.notifications_outlined,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const ThemeShortcutButton(iconSize: 22),
          const SizedBox(width: 12),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: surfaceDark,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _primary, width: 2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: _clientPhotoUrl != null && _clientPhotoUrl!.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: _clientPhotoUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Icon(
                        Icons.person,
                        color: _primary,
                      ),
                      errorWidget: (_, __, ___) => Icon(
                        Icons.person,
                        color: _primary,
                      ),
                    )
                  : Icon(Icons.person, color: _primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBannerSection(bool isDark, double hp) {
    return StreamBuilder<List<AppBanner>>(
      stream: _bannerService.watchActiveBanners(),
      builder: (context, snap) {
        final banners = snap.data ?? [];
        if (banners.isEmpty) {
          return _buildDefaultBanner(isDark, hp);
        }
        _startBannerAutoplay(banners);
        return Padding(
          padding: EdgeInsets.all(hp),
          child: SizedBox(
            height: 176,
            child: PageView.builder(
              controller: _bannerController,
              itemCount: banners.length,
              onPageChanged: (index) {
                _currentBannerPage = index;
                _startBannerAutoplay(banners);
              },
              itemBuilder: (context, i) {
                final b = banners[i];
                return _BannerCard(
                  banner: b,
                  isDark: isDark,
                  onTap: () async {
                    _bannerService.incrementClicks(b.id);
                    if (b.redirectUrl != null && b.redirectUrl!.isNotEmpty) {
                      final uri = Uri.tryParse(b.redirectUrl!);
                      if (uri != null && await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    }
                  },
                  onViewed: () => _bannerService.incrementViews(b.id),
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _startBannerAutoplay(List<AppBanner> banners) {
    _bannerTimer?.cancel();
    if (!mounted || banners.isEmpty) return;
    final safeIndex = _currentBannerPage % banners.length;
    final delaySeconds = banners[safeIndex].displayDelaySeconds;
    final duration = Duration(seconds: delaySeconds > 0 ? delaySeconds : 5);
    _bannerTimer = Timer(duration, () {
      if (!mounted || banners.isEmpty) return;
      _currentBannerPage = (_currentBannerPage + 1) % banners.length;
      _bannerController.animateToPage(
        _currentBannerPage,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
      _startBannerAutoplay(banners);
    });
  }

  Widget _buildDefaultBanner(bool isDark, double hp) {
    return Padding(
      padding: EdgeInsets.all(hp),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _goToReservation(),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 176,
            decoration: BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'OFFRE SPÉCIALE',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '20% de réduction sur votre première course',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Material(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: () => _goToReservation(),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Text(
                              'En profiter',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: -20,
                  bottom: -10,
                  child: Icon(
                    Icons.local_taxi,
                    size: 120,
                    color: Colors.black.withValues(alpha: 0.2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServicesSection(bool isDark, double hp) {
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Padding(
      padding: EdgeInsets.all(hp),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nos Services',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 16),
          // Réserver une course - pleine largeur
          Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () {
                HapticFeedbackHelper.medium();
                _goToReservation();
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: borderColor),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.hail, color: _primary, size: 28),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Réserver une course',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          Text(
                            'VTC & Taxi à proximité',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: const Color(0xFF94A3B8),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ServiceCard(
                  icon: Icons.directions_bus,
                  iconColor: const Color(0xFF2563EB),
                  bgColor: isDark
                      ? const Color(0xFF1E3A5F).withValues(alpha: 0.5)
                      : const Color(0xFFDBEAFE),
                  title: 'Voyage en bus',
                  subtitle: 'Trajets interurbains',
                  isDark: isDark,
                  onTap: () => _openBusPortal(),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ServiceCard(
                  icon: Icons.fastfood,
                  iconColor: const Color(0xFFEA580C),
                  bgColor: isDark
                      ? const Color(0xFF431407).withValues(alpha: 0.5)
                      : const Color(0xFFFFEDD5),
                  title: 'Dreba Eats',
                  subtitle: 'Livraison de repas',
                  isDark: isDark,
                  onTap: () => _openFoodPortal(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openBusPortal() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _BusPortalPage(),
      ),
    );
  }

  void _openFoodPortal() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _FoodPortalPage(
          onSelectPartner: (p) => _showFoodPartnerPopup(p),
        ),
      ),
    );
  }

  void _showComingSoon(String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$name — À venir'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildFoodPartnersSection(bool isDark, double hp) {
    return StreamBuilder<List<FoodPartner>>(
      stream: _foodPartnerService.watchFoodPartners(),
      builder: (context, snap) {
        final partners = snap.data ?? _defaultFoodPartners;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hp),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Partenaires Nourriture',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _showComingSoon('Voir tout'),
                    child: Text(
                      'Voir tout',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: hp),
                itemCount: partners.length,
                itemBuilder: (context, i) {
                  return Padding(
                    padding: EdgeInsets.only(right: i < partners.length - 1 ? 16 : 0),
                    child: _FoodPartnerCard(
                      partner: partners[i],
                      isDark: isDark,
                      onTap: () => _showFoodPartnerPopup(partners[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  static final List<FoodPartner> _defaultFoodPartners = [
    FoodPartner(
      id: '1',
      name: 'Burger Palace',
      imageUrl: 'https://lh3.googleusercontent.com/aida-public/AB6AXuD-ahp-K9MJ55rtopHI2o9jk-WODgk92OJnG3xtwCZp_f_vLPmcGp7XdudJg3k4ZrezHtASKKR_ayZDeu745yrjCyEJxNYxRFBjWBgtzUqlJWci2YVa9WASdYt8KH0N4lT-2coRtOYQUx7RasrcWc9LTuvqYZ71hEVROF6zR2Q0UEoK7Hoc0dM5G57tqST8E59FoAp-IAMF_Q3_h6Pg6pGVUb2pQoptbqPissPu2uWAyGEYFlouTF4vlhcwFdy5Z4TfRIf-HNR9cFU',
      rating: 4.8,
      deliveryTime: '15-20 min',
      categories: 'Burgers • Américain • \u0024\u0024',
    ),
    FoodPartner(
      id: '2',
      name: 'Pizza Napoli',
      imageUrl: 'https://lh3.googleusercontent.com/aida-public/AB6AXuB9hPUKEtFgSAMAKRBzso5p6aEFuhjd_0bv-w02fi4bWZ8K7qXqd2kS3U5HQKvIRNGg9BBHmlp483pfQa4fUSlEtrPnff8bFYh1EklIV9Xz7ldQlxzFwWQ3_i5YdIhwD3XwcarnsaDaAQNDAOUWKXua-2ATei7UEbvU6gCOgw1I2IlxtyDy7g_r3soA9rmEUnFqw2CGqQIxkWEilAb2rb67ofzWaZbwdgD41T8cc7bxkXWGWnIkqkFUj_4-zcinpcgHDzM_ersOaNk',
      rating: 4.5,
      deliveryTime: '25-30 min',
      categories: 'Italien • Pizza • \u0024\u0024',
    ),
    FoodPartner(
      id: '3',
      name: 'Grill & Spice',
      imageUrl: 'https://lh3.googleusercontent.com/aida-public/AB6AXuA19Y4wGKXY0HhSrhON732G73MytoD2sBFrfgbWzp57H0aERVGwT6rH80IFwfcyJbEWzmJfvSVus92OlZpLb5Xw_Ql0dxyP99GFtMdzhCHUbgcr0cXC3YMJDKFppVae_ZfDePi1ytciIOIrbj_IwDSS8xiNV0DUfDQbELJYDcOCP9QKGYAkKHZMkIEiCUuUYL-_C4p2jZ1m9vAwZ4L8IyiKo3sBacR3I3bpG_B-xxuPrtqDiblp074gq8iJtym32M0kUWgJOIOL6F4',
      rating: 4.9,
      deliveryTime: '20-25 min',
      categories: r'Africain • Grillade • $',
    ),
  ];

  void _showFoodPartnerPopup(FoodPartner p) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              p.name,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            if (p.phone != null && p.phone!.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:${p.phone}')),
                  icon: const Icon(Icons.phone),
                  label: const Text('Appeler'),
                ),
              ),
            if (p.whatsapp != null && p.whatsapp!.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _startFoodDeliveryFlow(p);
                  },
                  icon: const Icon(Icons.chat),
                  label: const Text('Commander avec livraison'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.black87,
                  ),
                ),
              ),
            ],
            if ((p.phone ?? '').isEmpty && (p.whatsapp ?? '').isEmpty)
              Text(
                'Informations de contact non disponibles.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _startFoodDeliveryFlow(FoodPartner partner) async {
    final phoneRaw = partner.whatsapp ?? partner.phone;
    if (phoneRaw == null || phoneRaw.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ce partenaire n\'a pas de contact WhatsApp ou téléphone disponible.',
          ),
        ),
      );
      return;
    }

    final pos = LocationService.cachedPosition ??
        await LocationService.getCurrentPosition();
    final initialLat = pos?.latitude;
    final initialLng = pos?.longitude;

    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (context) => _FoodDeliveryMapPage(
          initialLat: initialLat,
          initialLng: initialLng,
          partnerName: partner.name,
        ),
      ),
    );

    if (result == null) return;

    final lat = result['lat'] as double?;
    final lng = result['lng'] as double?;
    final address = result['address'] as String? ?? 'Adresse non définie';

    // Enregistrer la commande dans Firestore pour suivi interne
    try {
      final clientPhone = await SessionService.getClientPhoneE164();
      final clientId = await SessionService.getClientId();
      await _firestore.createFoodOrder({
        'partnerId': partner.id,
        'partnerName': partner.name,
        'clientId': clientId,
        'clientPhone': clientPhone,
        'deliveryLat': lat,
        'deliveryLng': lng,
        'deliveryAddress': address,
        'channel': 'whatsapp',
      });
    } catch (_) {}
    final cleanNumber = phoneRaw.replaceAll(RegExp(r'\D'), '');

    final text = Uri.encodeComponent(
      'Bonjour, je souhaite commander chez ${partner.name}.\n\n'
      'Adresse de livraison : $address\n'
      'Coordonnées GPS : ${lat ?? '-'}, ${lng ?? '-'}\n\n'
      'Commande via Dreba Eats.',
    );

    final uri = Uri.parse('https://wa.me/$cleanNumber?text=$text');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible d\'ouvrir WhatsApp. Vérifiez que l\'application est installée.',
          ),
        ),
      );
    }
  }

  Widget _buildActivitySection(bool isDark, double hp) {
    final recent = _recentBookings;
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Padding(
      padding: EdgeInsets.all(hp),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Activité Récente',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              if (recent.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    HapticFeedbackHelper.light();
                    widget.onViewAllHistory();
                  },
                  child: Row(
                    children: [
                      Text(
                        'Voir plus',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 18, color: _primary),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (recent.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.history,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Aucun trajet récent',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...recent.map((b) {
              final from = b.pickupAddress.split(',').first;
              final to = (b.destinationAddress ?? '').split(',').first;
              final label = '$from → $to';
              final date = b.updatedAt ?? b.createdAt;
              final dateStr = date != null
                  ? DateFormat('d MMM', 'fr').format(date)
                  : '—';
              final price = b.estimatedPrice ?? 0.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () {
                      HapticFeedbackHelper.light();
                      widget.onShowBookingDetail(b);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        border: Border.all(color: borderColor),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.history,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Dernier trajet',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                Text(
                                  'De $label • $dateStr',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    color: const Color(0xFF64748B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${price.toStringAsFixed(0)} FCFA',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _BannerCard extends StatefulWidget {
  final AppBanner banner;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onViewed;

  const _BannerCard({
    required this.banner,
    required this.isDark,
    required this.onTap,
    required this.onViewed,
  });

  @override
  State<_BannerCard> createState() => _BannerCardState();
}

class _BannerCardState extends State<_BannerCard> {
  bool _viewed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_viewed) {
        _viewed = true;
        widget.onViewed();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.banner;
    final hasImage = b.imageUrl != null && b.imageUrl!.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: _primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: b.imageUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => _placeholderContent(b),
                  ),
                )
              else
                _placeholderContent(b),
              if (hasImage)
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.6),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (b.title.isNotEmpty)
                      Text(
                        b.title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    if (b.redirectUrl != null && b.redirectUrl!.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'En profiter',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholderContent(AppBanner b) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            b.title.isNotEmpty ? b.title : 'Offre spéciale',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _ServiceCard({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.title,
    required this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoodPartnerCard extends StatelessWidget {
  final FoodPartner partner;
  final bool isDark;
  final VoidCallback onTap;

  const _FoodPartnerCard({
    required this.partner,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return SizedBox(
      width: 280,
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        child: partner.imageUrl != null
                            ? CachedNetworkImage(
                                imageUrl: partner.imageUrl!,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => _placeholder(),
                              )
                            : _placeholder(),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.star,
                                size: 12,
                                color: _primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                partner.rating.toStringAsFixed(1),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              partner.name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                Icons.schedule,
                                size: 12,
                                color: const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                partner.deliveryTime,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        partner.categories,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0xFFE2E8F0),
      child: Icon(Icons.restaurant, color: Colors.grey[400], size: 48),
    );
  }
}

class _BusPortalPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Voyage en bus',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: StreamBuilder<List<BusCompany>>(
        stream: BusCompanyService().watchBusCompanies(),
        builder: (context, snap) {
          final theme = Theme.of(context);
          final companies = snap.data ?? [];
          if (companies.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.directions_bus,
                    size: 64,
                    color: _primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aucune compagnie de bus disponible pour le moment.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: companies.length,
            itemBuilder: (context, i) {
              final c = companies[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: c.imageUrl != null
                      ? CircleAvatar(
                          backgroundImage: CachedNetworkImageProvider(c.imageUrl!),
                        )
                      : CircleAvatar(
                          backgroundColor: _primary.withValues(alpha: 0.2),
                          child: Icon(Icons.directions_bus, color: _primary),
                        ),
                  title: Text(
                    c.name,
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    final hasFormLink = c.ticketFormUrl != null &&
                        c.ticketFormUrl!.trim().isNotEmpty;
                    if (hasFormLink) {
                      launchUrl(
                        Uri.parse(c.ticketFormUrl!),
                        mode: LaunchMode.externalApplication,
                      );
                    } else {
                      context.push('/bus-booking-form/${c.id}');
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _FoodPortalPage extends StatelessWidget {
  final void Function(FoodPartner) onSelectPartner;

  const _FoodPortalPage({required this.onSelectPartner});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Dreba Eats',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: StreamBuilder<List<FoodPartner>>(
        stream: FoodPartnerService().watchFoodPartners(),
        builder: (context, snap) {
          final partners = snap.data ?? [];
          if (partners.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.fastfood,
                    size: 64,
                    color: _primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aucun partenaire nourriture disponible pour le moment.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: partners.length,
            itemBuilder: (context, i) {
              final p = partners[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _FoodPartnerCard(
                  partner: p,
                  isDark: theme.brightness == Brightness.dark,
                  onTap: () => onSelectPartner(p),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _FoodDeliveryMapPage extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final String partnerName;

  const _FoodDeliveryMapPage({
    required this.initialLat,
    required this.initialLng,
    required this.partnerName,
  });

  @override
  State<_FoodDeliveryMapPage> createState() => _FoodDeliveryMapPageState();
}

class _FoodDeliveryMapPageState extends State<_FoodDeliveryMapPage> {
  LatLng? _selectedPoint;
  String? _selectedAddress;
  bool _isLoadingAddress = false;

  Future<void> _onMapTap(LatLng point) async {
    setState(() {
      _selectedPoint = point;
      _selectedAddress = null;
      _isLoadingAddress = true;
    });
    try {
      final addr = await LocationService.getAddressFromCoordinates(
        point.latitude,
        point.longitude,
      );
      if (!mounted) return;
      setState(() {
        _selectedAddress =
            addr.isNotEmpty && addr != 'Erreur de géocodage' ? addr : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _selectedAddress = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingAddress = false;
        });
      }
    }
  }

  void _confirm() {
    final point = _selectedPoint;
    if (point == null) return;
    Navigator.of(context).pop({
      'lat': point.latitude,
      'lng': point.longitude,
      'address': _selectedAddress ??
          'Point carte (${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)})',
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initialLat = widget.initialLat ?? 13.5127;
    final initialLng = widget.initialLng ?? 2.1124;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Adresse de livraison',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ModernMapWidget(
                    initialLat: initialLat,
                    initialLng: initialLng,
                    pickupLocation: _selectedPoint,
                    show3DEffect: false,
                    animatePulse: true,
                    showZoomControls: true,
                    showMyLocationButton: true,
                    onMapTap: _onMapTap,
                  ),
                ),
              ),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16).copyWith(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Touchez la carte pour choisir le point de livraison pour ${widget.partnerName}.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_isLoadingAddress)
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Récupération de l\'adresse…',
                          style: GoogleFonts.plusJakartaSans(fontSize: 13),
                        ),
                      ],
                    )
                  else if (_selectedPoint != null)
                    Text(
                      _selectedAddress ??
                          'Point sélectionné : ${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                    )
                  else
                    Text(
                      'Aucun point sélectionné pour le moment.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _selectedPoint == null ? null : _confirm,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: _primary,
                        foregroundColor: Colors.black87,
                      ),
                      child: Text(
                        'Confirmer cette adresse',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
