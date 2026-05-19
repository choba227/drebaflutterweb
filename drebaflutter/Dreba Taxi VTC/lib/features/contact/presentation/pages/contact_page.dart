import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

class ContactPage extends StatefulWidget {
  const ContactPage({super.key});

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _firestoreService = FirestoreService();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _firstNameController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    HapticFeedbackHelper.medium();

    setState(() => _isSubmitting = true);

    try {
      await _firestoreService.sendContactMessage(
        name: _nameController.text.trim(),
        firstName: _firstNameController.text.trim(),
        subject: _subjectController.text,
        message: _messageController.text.trim(),
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Message envoyé avec succès ! Nous vous répondrons dans les plus brefs délais.'),
          backgroundColor: AppTheme.accentGold,
        ),
      );

      // Reset form
      _formKey.currentState!.reset();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur lors de l\'envoi: ${e.toString()}'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _launchURL(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// Ouvre WhatsApp avec un message pré-rempli
  Future<void> _openWhatsApp({String? text}) async {
    final msg = text != null && text.isNotEmpty
        ? Uri.encodeComponent(text)
        : Uri.encodeComponent('Bonjour, je souhaite vous contacter concernant Taxi DREBA.');
    final uri = Uri.parse('https://wa.me/22787776776?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _makePhoneCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _sendEmail(String email) async {
    final uri = Uri.parse('mailto:$email');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  bool _hasFormContent() {
    return _nameController.text.trim().isNotEmpty ||
        _firstNameController.text.trim().isNotEmpty ||
        _messageController.text.trim().isNotEmpty ||
        _subjectController.text.trim().isNotEmpty;
  }

  Future<void> _handleBack() async {
    HapticFeedbackHelper.light();
    if (!_hasFormContent()) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final shouldPop = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter le formulaire ?'),
        content: const Text(
          'Votre message ne sera pas envoyé. Souhaitez-vous quitter ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rester'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (shouldPop == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hasFormContent(),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Header avec logo
            _buildHeader(context),
            
            // Contenu
            Expanded(
              child: CustomScrollView(
                slivers: [
                  // Content
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                // À propos Section
                _buildAboutSection(),

                // Services Section
                _buildServicesSection(),

                // Contact Info & Form Section
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Theme.of(context).colorScheme.primary,
                        Theme.of(context).colorScheme.primary.withOpacity(0.8),
                      ],
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      Text(
                        'Contactez-nous',
                        style: GoogleFonts.poppins(
                          fontSize: ResponsiveHelper.titleFontSize(context),
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                      Padding(
                        padding: ResponsiveHelper.containerPadding(context),
                        child: ResponsiveHelper.isSmallScreen(context)
                            ? Column(
                                children: [
                                  _buildContactInfo(),
                                  SizedBox(height: ResponsiveHelper.itemSpacing(context)),
                                  _buildContactForm(),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: _buildContactInfo()),
                                  SizedBox(width: ResponsiveHelper.itemSpacing(context)),
                                  Expanded(child: _buildContactForm()),
                                ],
                              ),
                      ),
                      SizedBox(height: ResponsiveHelper.verticalPadding(context) * 2),
                    ],
                  ),
                ),
              ],
            ),
          ),
                  // Map Section
                  SliverToBoxAdapter(
                    child: _buildMapSection(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildAboutSection() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = theme.colorScheme.onSurface;
    final bodyColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey700;
    final cardBg = theme.colorScheme.primary.withOpacity(isDark ? 0.2 : 0.1);
    final cardBorder = theme.colorScheme.primary.withOpacity(isDark ? 0.35 : 0.2);

    final verticalPadding = ResponsiveHelper.verticalPadding(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final subtitleSize = ResponsiveHelper.subtitleFontSize(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final borderRadius = ResponsiveHelper.borderRadius(context);
    final padding = ResponsiveHelper.spacing(context);

    return Container(
      padding: ResponsiveHelper.containerPadding(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'À propos de Taxi DREBA',
            style: GoogleFonts.poppins(
              fontSize: titleSize,
              fontWeight: FontWeight.w700,
              color: titleColor,
              letterSpacing: -0.3,
            ),
          ),
          SizedBox(height: verticalPadding),
          Text(
            'Taxi DREBA est le pionnier de la révolution de la mobilité au Niger. Nous transformons la façon dont les Nigériens se déplacent en offrant des solutions de mobilité modernes, sûres et accessibles à tous.',
            style: GoogleFonts.poppins(
              fontSize: bodySize,
              fontWeight: FontWeight.w400,
              color: bodyColor,
              height: 1.6,
              letterSpacing: 0.2,
            ),
          ),
          SizedBox(height: verticalPadding),
          Container(
            padding: EdgeInsets.all(padding * 1.2),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(borderRadius * 1.2),
              border: Border.all(
                color: cardBorder,
                width: ResponsiveHelper.borderWidth(context),
              ),
              boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pourquoi choisir Taxi DREBA ?',
                  style: GoogleFonts.poppins(
                    fontSize: subtitleSize,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                    letterSpacing: -0.2,
                  ),
                ),
                    SizedBox(height: padding),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildFeatureItem('Innovation Technologique'),
                              _buildFeatureItem('Application mobile intuitive'),
                              _buildFeatureItem('Suivi GPS en temps réel'),
                              _buildFeatureItem('Paiement électronique sécurisé'),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildFeatureItem('Engagement Qualité'),
                              _buildFeatureItem('Conducteurs certifiés'),
                              _buildFeatureItem('Véhicules inspectés'),
                              _buildFeatureItem('Support client réactif'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
  }

  Widget _buildFeatureItem(String text) {
    final theme = Theme.of(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final padding = ResponsiveHelper.spacing(context);
    final textColor = theme.colorScheme.onSurface;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: padding * 0.3),
      child: Row(
        children: [
          Icon(
            Icons.check_circle,
            size: ResponsiveHelper.iconSize(context, small: 16, medium: 18, large: 20),
            color: theme.colorScheme.primary,
          ),
          SizedBox(width: padding * 0.8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: bodySize,
                fontWeight: FontWeight.w500,
                color: textColor,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServicesSection() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sectionBg = isDark ? AppTheme.darkScaffold : AppTheme.grey50;
    final titleColor = theme.colorScheme.onSurface;

    final verticalPadding = ResponsiveHelper.verticalPadding(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final itemSpacing = ResponsiveHelper.itemSpacing(context);

    return Container(
      padding: ResponsiveHelper.containerPadding(context),
      decoration: BoxDecoration(
        color: sectionBg,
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
              letterSpacing: -0.3,
            ),
          ),
          SizedBox(height: verticalPadding),
          Row(
            children: [
              Expanded(
                child: _buildServiceCard('Taxi Simple', Icons.directions_car, AppTheme.accentBlue),
              ),
              SizedBox(width: itemSpacing),
              Expanded(
                child: _buildServiceCard('Taxi Standard', Icons.airport_shuttle, AppTheme.primaryGreen),
              ),
              SizedBox(width: itemSpacing),
              Expanded(
                child: _buildServiceCard('Taxi VIP', Icons.directions_car_filled, AppTheme.primaryYellow),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServiceCard(String title, IconData icon, Color color) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? AppTheme.darkCard : Colors.white;

    final borderRadius = ResponsiveHelper.borderRadius(context);
    final padding = ResponsiveHelper.spacing(context);
    final bodySize = ResponsiveHelper.bodyFontSize(context);
    final iconSize = ResponsiveHelper.iconSize(context, small: 28, medium: 32, large: 36);

    return Container(
      padding: EdgeInsets.all(padding * 1.2),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        border: Border.all(
          color: color.withOpacity(isDark ? 0.5 : 0.3),
          width: ResponsiveHelper.borderWidth(context),
        ),
        boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(padding * 0.8),
            decoration: BoxDecoration(
              color: color.withOpacity(isDark ? 0.25 : 0.15),
              borderRadius: BorderRadius.circular(borderRadius * 0.8),
            ),
            child: Icon(icon, size: iconSize, color: color),
          ),
          SizedBox(height: padding * 0.8),
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: bodySize,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.2,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildContactInfo() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final titleColor = theme.colorScheme.onSurface;

    final borderRadius = ResponsiveHelper.borderRadius(context);
    final padding = ResponsiveHelper.spacing(context);
    final subtitleSize = ResponsiveHelper.subtitleFontSize(context);
    final verticalPadding = ResponsiveHelper.verticalPadding(context);

    return Container(
      padding: EdgeInsets.all(padding * 1.5),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(borderRadius * 1.2),
        border: Border.all(
          color: borderColor,
          width: ResponsiveHelper.borderWidth(context),
        ),
        boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
      ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nos coordonnées',
                style: GoogleFonts.poppins(
                  fontSize: subtitleSize,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: -0.2,
                ),
              ),
              SizedBox(height: verticalPadding),
              _buildContactItem(
                Icons.location_on,
                'Adresse',
                '123 Avenue de la Mobilité\nNiamey, Niger',
                null,
              ),
              SizedBox(height: verticalPadding * 0.8),
              _buildContactItem(
                Icons.phone,
                'Téléphone / WhatsApp',
                '+227 87 77 67 76',
                () => _makePhoneCall('+22787776776'),
              ),
              SizedBox(height: verticalPadding * 0.8),
              _buildContactItem(
                Icons.email,
                'Email',
                'taxidreba@gmail.com',
                () => _sendEmail('taxidreba@gmail.com'),
              ),
              SizedBox(height: verticalPadding * 0.8),
              _buildContactItem(
                Icons.access_time,
                'Heures d\'ouverture',
                'Tous les jours: 7h00 - 23h00\nService disponible 7 jours sur 7',
                null,
              ),
              SizedBox(height: verticalPadding * 1.2),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openWhatsApp(),
                  icon: const Icon(Icons.chat, size: 20),
                  label: const Text('Nous contacter via WhatsApp'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Color(0xFF25D366),
                    side: const BorderSide(color: Color(0xFF25D366)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              SizedBox(height: verticalPadding * 1.2),
              Text(
                'Suivez-nous',
                style: GoogleFonts.poppins(
                  fontSize: subtitleSize * 0.9,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: -0.1,
                ),
              ),
              SizedBox(height: padding),
              Row(
                children: [
                  _buildSocialButton(
                    Icons.facebook,
                    () => _launchURL('https://www.facebook.com/drebavtc'),
                  ),
                  SizedBox(width: padding),
                  _buildSocialButton(
                    Icons.alternate_email,
                    () => _launchURL('https://www.twitter.com/drebavtc'),
                  ),
                  SizedBox(width: padding),
                  _buildSocialButton(
                    Icons.camera_alt,
                    () => _launchURL('https://www.instagram.com/drebavtc'),
                  ),
                  SizedBox(width: padding),
                  _buildSocialButton(
                    Icons.chat,
                    () => _launchURL('https://wa.me/22787776776'),
                  ),
                ],
              ),
            ],
          ),
        );
  }

  Widget _buildContactItem(IconData icon, String label, String value, VoidCallback? onTap) {
    return LayoutBuilder(
      builder: (context, _) {
        final bodySize = ResponsiveHelper.bodyFontSize(context);
        final padding = ResponsiveHelper.spacing(context);
        
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(ResponsiveHelper.borderRadius(context) * 0.8),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: padding * 0.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    color: AppTheme.primaryGreen,
                    size: ResponsiveHelper.iconSize(context),
                  ),
                  SizedBox(width: padding),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: bodySize * 0.95,
                            color: AppTheme.primaryBlack,
                            letterSpacing: 0.1,
                          ),
                        ),
                        SizedBox(height: padding * 0.3),
                        Text(
                          value,
                          style: GoogleFonts.poppins(
                            fontSize: bodySize,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.grey700,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSocialButton(IconData icon, VoidCallback onTap) {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final iconSize = ResponsiveHelper.iconSize(context, small: 18, medium: 20, large: 22);
        final buttonSize = ResponsiveHelper.isSmallScreen(context) ? 44.0 : 48.0;
        
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(borderRadius),
            child: Container(
              width: buttonSize,
              height: buttonSize,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen,
                shape: BoxShape.circle,
                boxShadow: ResponsiveHelper.buttonShadows(context),
              ),
              child: Icon(
                icon,
                color: Colors.white,
                size: iconSize,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContactForm() {
    return LayoutBuilder(
      builder: (context, _) {
        final borderRadius = ResponsiveHelper.borderRadius(context);
        final padding = ResponsiveHelper.spacing(context);
        final subtitleSize = ResponsiveHelper.subtitleFontSize(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        
        return Container(
          padding: EdgeInsets.all(padding * 1.5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(borderRadius * 1.2),
            border: Border.all(
              color: AppTheme.grey200,
              width: ResponsiveHelper.borderWidth(context),
            ),
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Envoyez-nous un message',
                  style: GoogleFonts.poppins(
                    fontSize: subtitleSize,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryBlack,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: verticalPadding),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nom *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value?.isEmpty ?? true ? 'Le nom est requis' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _firstNameController,
                        decoration: const InputDecoration(
                          labelText: 'Prénom *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value?.isEmpty ?? true ? 'Le prénom est requis' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _subjectController.text.isEmpty ? null : _subjectController.text,
                  decoration: const InputDecoration(
                    labelText: 'Sujet *',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Réservation', child: Text('Réservation')),
                    DropdownMenuItem(value: 'Devenir Chauffeur', child: Text('Devenir Chauffeur')),
                    DropdownMenuItem(value: 'Service client', child: Text('Service client')),
                    DropdownMenuItem(value: 'Partenariat', child: Text('Partenariat')),
                    DropdownMenuItem(value: 'Autre', child: Text('Autre')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _subjectController.text = value;
                    }
                  },
                  validator: (value) => value == null ? 'Le sujet est requis' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                    labelText: 'Email (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Téléphone (optionnel)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _messageController,
                  decoration: const InputDecoration(
                    labelText: 'Message *',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 4,
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Le message est requis' : null,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitForm,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.send),
                              SizedBox(width: 8),
                              Text('Envoyer le message'),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMapSection() {
    return Container(
      height: 300,
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
        color: Colors.grey.shade200,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.map, size: 64, color: Colors.grey.shade400),
              const SizedBox(height: 16),
              Text(
                '123 Avenue de la Mobilité\nNiamey, Niger',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => _launchURL('https://maps.google.com/?q=13.5127,2.1124'),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Ouvrir dans Google Maps'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return LayoutBuilder(
      builder: (context, _) {
        final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
        final verticalPadding = ResponsiveHelper.verticalPadding(context);
        final titleSize = ResponsiveHelper.titleFontSize(context);
        final iconSize = ResponsiveHelper.iconSize(context);
        
        return Container(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding * 1.2,
            horizontalPadding,
            verticalPadding * 0.8,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: ResponsiveHelper.cardShadows(context),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(
                  Icons.arrow_back,
                  color: AppTheme.primaryBlack,
                  size: iconSize,
                ),
                onPressed: _handleBack,
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
              SizedBox(width: horizontalPadding * 0.4),
              Flexible(
                child: Text(
                  'Contactez-nous',
                  style: GoogleFonts.poppins(
                    fontSize: titleSize * 0.75,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryBlack,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(
                  Icons.notifications_outlined,
                  color: AppTheme.primaryBlack,
                  size: iconSize,
                ),
                onPressed: () {
                  _showNotifications(context);
                },
                padding: EdgeInsets.all(horizontalPadding * 0.3),
                constraints: BoxConstraints(
                  minWidth: iconSize + horizontalPadding * 0.6,
                  minHeight: iconSize + horizontalPadding * 0.6,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showNotifications(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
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
                color: Colors.grey[300],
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
                      color: AppTheme.primaryBlack,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => context.push('/settings'),
                    child: Text(
                      'Paramètres',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  _buildNotificationItem(
                    context,
                    title: 'Message reçu',
                    message: 'Nous avons bien reçu votre message',
                    time: 'Il y a 1 heure',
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isRead ? Colors.white : AppTheme.primaryGreen.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isRead ? AppTheme.grey200 : AppTheme.primaryGreen.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.notifications,
              color: AppTheme.primaryGreen,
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
                    color: AppTheme.primaryBlack,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: AppTheme.grey600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: AppTheme.grey500,
                  ),
                ),
              ],
            ),
          ),
          if (!isRead)
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppTheme.primaryGreen,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
