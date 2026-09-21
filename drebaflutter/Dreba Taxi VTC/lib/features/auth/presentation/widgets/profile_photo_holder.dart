import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_animations.dart';
import '../../../../core/theme/app_theme.dart';

/// Holder rond photo de profil (paramètres compte) : galerie tous formats
/// ou appareil photo.
class ProfilePhotoHolder extends StatelessWidget {
  const ProfilePhotoHolder({
    super.key,
    this.bytes,
    this.networkUrl,
    this.loading = false,
    this.radius = 60,
    required this.onTap,
  });

  final Uint8List? bytes;
  final String? networkUrl;
  final bool loading;
  final double radius;
  final VoidCallback onTap;

  ImageProvider? get _provider {
    if (bytes != null && bytes!.isNotEmpty) return MemoryImage(bytes!);
    final url = networkUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return CachedNetworkImageProvider(url);
    }
    return null;
  }

  bool get _hasPhoto => _provider != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bg = isDark ? AppTheme.darkCard : AppTheme.grey200;
    final image = _provider;

    return Semantics(
      button: true,
      label: _hasPhoto
          ? 'Modifier la photo de profil'
          : 'Ajouter une photo de profil',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: loading ? null : onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: radius * 2,
            height: radius * 2,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : AppAnimations.modalForward,
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: bg,
                      border: Border.all(
                        color: AppTheme.accentGold.withValues(alpha: 0.35),
                        width: 2,
                      ),
                      image: image != null
                          ? DecorationImage(image: image, fit: BoxFit.cover)
                          : null,
                    ),
                    child: image == null
                        ? Icon(
                            Icons.person,
                            size: radius,
                            color: isDark
                                ? AppTheme.darkTextTertiary
                                : AppTheme.grey500,
                          )
                        : null,
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.accentGold,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.surface,
                        width: 3,
                      ),
                    ),
                    child: loading
                        ? Padding(
                            padding: const EdgeInsets.all(8),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onPrimary,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt,
                            color: AppTheme.primaryBlack,
                            size: 18,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum ProfilePhotoSourceChoice { gallery, camera, remove }

/// Feuille Galerie / Caméra / Retirer — même logique que les paramètres.
Future<ProfilePhotoSourceChoice?> showProfilePhotoSourceSheet(
  BuildContext context, {
  bool canRemove = false,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final secondary =
      isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

  return showModalBottomSheet<ProfilePhotoSourceChoice>(
    context: context,
    backgroundColor: theme.colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkBorder : AppTheme.grey300,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  'Galerie',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Tous les formats d’image',
                  style: GoogleFonts.poppins(fontSize: 12, color: secondary),
                ),
                onTap: () =>
                    Navigator.pop(ctx, ProfilePhotoSourceChoice.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(
                  'Prendre une photo',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                onTap: () =>
                    Navigator.pop(ctx, ProfilePhotoSourceChoice.camera),
              ),
              if (canRemove)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline,
                    color: AppTheme.errorRed,
                  ),
                  title: Text(
                    'Retirer la photo',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.errorRed,
                    ),
                  ),
                  onTap: () =>
                      Navigator.pop(ctx, ProfilePhotoSourceChoice.remove),
                ),
            ],
          ),
        ),
      );
    },
  );
}

ImageSource? imageSourceForPhotoChoice(ProfilePhotoSourceChoice choice) {
  return switch (choice) {
    ProfilePhotoSourceChoice.gallery => ImageSource.gallery,
    ProfilePhotoSourceChoice.camera => ImageSource.camera,
    ProfilePhotoSourceChoice.remove => null,
  };
}
