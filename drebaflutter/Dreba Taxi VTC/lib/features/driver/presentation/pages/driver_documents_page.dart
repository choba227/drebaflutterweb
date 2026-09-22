import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/models/driver_model.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/universal_media_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../utils/driver_documents.dart';

/// Consultation et remplacement des pièces chauffeur (permis, CNI, véhicule).
class DriverDocumentsPage extends StatefulWidget {
  const DriverDocumentsPage({
    super.key,
    this.previewDriver,
  });

  /// Uniquement pour `kDebugMode` (`/driver-documents?demo=1`) et les tests.
  final Driver? previewDriver;

  static Driver get demoDriver => Driver(
        driverId: 'demo',
        phone: '90000000',
        firstName: 'Amina',
        lastName: 'Issa',
        status: 'approved',
        license: 'NE-123456',
        plate: 'AA-1234',
        vehicleBrand: 'Toyota',
        vehicleColor: 'Blanc',
        licensePhotoUrl:
            'https://picsum.photos/seed/dreba-license/800/500',
        identityCardPhotoUrl:
            'https://picsum.photos/seed/dreba-cni/800/500',
        vehiclePhotoUrl:
            'https://picsum.photos/seed/dreba-vehicle/800/500',
      );

  @override
  State<DriverDocumentsPage> createState() => _DriverDocumentsPageState();
}

class _DriverDocumentsPageState extends State<DriverDocumentsPage> {
  FirestoreService? _firestore;
  StorageService? _storage;
  UniversalMediaPicker? _mediaPicker;

  FirestoreService get _fs => _firestore ??= FirestoreService();
  StorageService get _store => _storage ??= StorageService();
  UniversalMediaPicker get _picker => _mediaPicker ??= UniversalMediaPicker();

  String? _driverId;
  Driver? _driver;
  bool _isLoading = true;
  bool _isPreview = false;
  String? _error;
  DriverDocumentKind? _replacingKind;

  static bool get _debugDemoRequested {
    if (!kDebugMode) return false;
    if (Uri.base.queryParameters['demo'] == '1') return true;
    final fragment = Uri.base.fragment;
    if (fragment.contains('demo=1')) return true;
    try {
      final parsed = Uri.parse(fragment.startsWith('/') ? fragment : '/$fragment');
      return parsed.queryParameters['demo'] == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    final preview = widget.previewDriver ??
        (_debugDemoRequested ? DriverDocumentsPage.demoDriver : null);
    if (preview != null) {
      _driver = preview;
      _driverId = preview.driverId;
      _isPreview = true;
      _isLoading = false;
    } else {
      _loadDocuments();
    }
  }

  Future<void> _loadDocuments() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _fs.ensureAnonymousAuth();
      final driverId = await SessionService.getDriverId();
      if (driverId == null || driverId.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _error = 'session';
        });
        return;
      }
      final driver = await _fs.getDriver(driverId);
      if (!mounted) return;
      setState(() {
        _driverId = driverId;
        _driver = driver;
        _isLoading = false;
        if (driver == null) {
          _error = 'missing';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _consult(DriverDocumentItem doc) async {
    if (!doc.hasPhoto) return;
    HapticFeedbackHelper.light();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _DocumentViewerPage(
          title: doc.title,
          imageUrl: doc.photoUrl!.trim(),
        ),
      ),
    );
  }

  Future<ImageSource?> _chooseSource() {
    final theme = Theme.of(context);
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: theme.colorScheme.onSurface,
                ),
                title: Text(
                  'Galerie',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                leading: Icon(
                  Icons.photo_camera_outlined,
                  color: theme.colorScheme.onSurface,
                ),
                title: Text(
                  'Appareil photo',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<bool> _confirmReplacement({
    required DriverDocumentItem doc,
    required Uint8List bytes,
  }) async {
    final theme = Theme.of(context);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.grey300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  doc.hasPhoto ? 'Remplacer ${doc.title}' : 'Ajouter ${doc.title}',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Vérifiez que le document est lisible, entier et bien éclairé.',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    height: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurface,
                          side: const BorderSide(color: AppTheme.grey300),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Annuler',
                          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryBlack,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Enregistrer',
                          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _replace(DriverDocumentItem doc) async {
    if (_driverId == null || _replacingKind != null) return;
    HapticFeedbackHelper.selection();
    final source = await _chooseSource();
    if (source == null || !mounted) return;

    late final PickedUploadMedia? picked;
    try {
      picked = await _picker.pick(source);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur sélection photo: $e')),
      );
      return;
    }
    if (picked == null || !mounted) return;

    final confirmed = await _confirmReplacement(
      doc: doc,
      bytes: picked.bytes,
    );
    if (!confirmed || !mounted) return;
    if (_isPreview) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aperçu démo : l\'enregistrement est désactivé.'),
        ),
      );
      return;
    }

    setState(() => _replacingKind = doc.kind);
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final url = await _store.uploadXFile(
        picked.uploadFile,
        'drivers/$_driverId/${doc.storageFolder}_$ts.jpg',
      );
      await _fs.updateDriver(_driverId!, {
        doc.firestoreField: url,
      });
      if (doc.hasPhoto) {
        await CachedNetworkImage.evictFromCache(doc.photoUrl!.trim());
      }
      await _loadDocuments();
      if (!mounted) return;
      HapticFeedbackHelper.success();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${doc.title} mis à jour.'),
          backgroundColor: AppTheme.primaryBlack,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Impossible d\'enregistrer le document: $e'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _replacingKind = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final horizontal = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      backgroundColor: isDark ? theme.scaffoldBackgroundColor : AppTheme.grey50,
      appBar: AppBar(
        title: Text(
          'Documents',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.colorScheme.onSurface),
          onPressed: () {
            HapticFeedbackHelper.light();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/driver-dashboard');
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error == 'session'
              ? const _MessageState(
                  icon: Icons.lock_outline,
                  title: 'Session introuvable',
                  subtitle: 'Reconnectez-vous pour consulter vos documents.',
                )
              : _error == 'missing' || _driver == null
                  ? _MessageState(
                      icon: Icons.folder_off_outlined,
                      title: 'Documents indisponibles',
                      subtitle:
                          'Impossible de charger votre dossier chauffeur.',
                      actionLabel: 'Réessayer',
                      onAction: _loadDocuments,
                    )
                  : _error != null
                      ? _MessageState(
                          icon: Icons.error_outline,
                          title: 'Erreur de chargement',
                          subtitle: 'Réessayez dans un instant.',
                          actionLabel: 'Réessayer',
                          onAction: _loadDocuments,
                        )
                      : DriverDocumentsList(
                          documents: driverDocumentsOf(_driver!),
                          replacingKind: _replacingKind,
                          onConsult: _consult,
                          onReplace: _replace,
                          onRefresh: _isPreview ? null : _loadDocuments,
                          padding: EdgeInsets.fromLTRB(
                            horizontal,
                            8,
                            horizontal,
                            32,
                          ),
                        ),
    );
  }
}

/// Liste des cartes documents — extraite pour les tests widget sans Firebase.
class DriverDocumentsList extends StatelessWidget {
  const DriverDocumentsList({
    super.key,
    required this.documents,
    required this.onConsult,
    required this.onReplace,
    this.replacingKind,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 32),
  });

  final List<DriverDocumentItem> documents;
  final DriverDocumentKind? replacingKind;
  final Future<void> Function(DriverDocumentItem doc) onConsult;
  final Future<void> Function(DriverDocumentItem doc) onReplace;
  final Future<void> Function()? onRefresh;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = ListView(
      padding: padding,
      children: [
        Text(
          'Consultez vos pièces et remplacez-les si besoin.',
          style: GoogleFonts.poppins(
            fontSize: 14,
            height: 1.4,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        for (final doc in documents) ...[
          _DocumentCard(
            document: doc,
            replacing: replacingKind == doc.kind,
            onConsult: () => onConsult(doc),
            onReplace: () => onReplace(doc),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.replacing,
    required this.onConsult,
    required this.onReplace,
  });

  final DriverDocumentItem document;
  final bool replacing;
  final VoidCallback onConsult;
  final VoidCallback onReplace;

  IconData get _icon {
    switch (document.kind) {
      case DriverDocumentKind.license:
        return Icons.badge_outlined;
      case DriverDocumentKind.identityCard:
        return Icons.credit_card_outlined;
      case DriverDocumentKind.vehicle:
        return Icons.directions_car_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasPhoto = document.hasPhoto;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: hasPhoto ? onConsult : onReplace,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: isDark ? AppTheme.darkCard : AppTheme.grey100,
                      child: hasPhoto
                          ? CachedNetworkImage(
                              imageUrl: document.photoUrl!.trim(),
                              fit: BoxFit.cover,
                              memCacheWidth: 800,
                              placeholder: (_, _) => Center(
                                child: Icon(_icon, size: 40, color: AppTheme.grey400),
                              ),
                              errorWidget: (_, _, _) => Center(
                                child: Icon(_icon, size: 40, color: AppTheme.grey400),
                              ),
                            )
                          : Center(
                              child: Icon(_icon, size: 44, color: AppTheme.grey400),
                            ),
                    ),
                    if (replacing)
                      const ColoredBox(
                        color: Color(0x66000000),
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        document.title,
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    _StatusChip(provided: hasPhoto),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  document.subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: hasPhoto && !replacing ? onConsult : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurface,
                          disabledForegroundColor: AppTheme.grey400,
                          side: BorderSide(
                            color: hasPhoto ? AppTheme.grey300 : AppTheme.grey200,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Consulter',
                          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: replacing ? null : onReplace,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryBlack,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppTheme.grey300,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          document.actionLabel,
                          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                        ),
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
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.provided});

  final bool provided;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = provided
        ? (isDark ? const Color(0xFF1F3A2A) : const Color(0xFFEEF6F0))
        : (isDark ? const Color(0xFF2A2A2A) : AppTheme.grey100);
    final fg = provided
        ? (isDark ? const Color(0xFF8FCB9B) : const Color(0xFF2E7D32))
        : (isDark ? AppTheme.darkTextSecondary : AppTheme.grey700);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        provided ? 'Fourni' : 'Manquant',
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppTheme.grey400),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 14,
                height: 1.4,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DocumentViewerPage extends StatelessWidget {
  const _DocumentViewerPage({
    required this.title,
    required this.imageUrl,
  });

  final String title;
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            placeholder: (_, _) => const CircularProgressIndicator(
              color: Colors.white,
            ),
            errorWidget: (_, _, _) => Text(
              'Impossible d\'afficher ce document.',
              style: GoogleFonts.poppins(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
