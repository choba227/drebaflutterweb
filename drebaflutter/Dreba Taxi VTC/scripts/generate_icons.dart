// Script pour générer les icônes Android et iOS à partir du logo DREBA
// Exécuter: dart run scripts/generate_icons.dart
// ignore_for_file: avoid_print

import 'dart:io';
import 'package:image/image.dart' as img;

void main() async {
  final scriptDir = Directory.current;
  final projectRoot =
      scriptDir.path.endsWith('scripts') ? scriptDir.parent : scriptDir.path;
  final logoPath = '$projectRoot/assets/icons/icone_logo_dreba.png';

  final logoFile = File(logoPath);
  if (!await logoFile.exists()) {
    print('ERREUR: Logo introuvable: $logoPath');
    exit(1);
  }

  print('Génération des icônes à partir de: $logoPath');

  final bytes = await logoFile.readAsBytes();
  img.Image? source = img.decodeImage(bytes);
  if (source == null) {
    print('ERREUR: Impossible de décoder l\'image');
    exit(1);
  }

  // Utiliser l'image telle quelle (avec transparence si présente)
  img.Image sourceImg = source;

  // Android - tailles mipmap
  final androidSizes = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };

  for (final entry in androidSizes.entries) {
    final resized =
        img.copyResize(sourceImg, width: entry.value, height: entry.value);
    final outDir =
        Directory('$projectRoot/android/app/src/main/res/${entry.key}');
    await outDir.create(recursive: true);
    await File('${outDir.path}/ic_launcher.png')
        .writeAsBytes(img.encodePng(resized));
    print(
        '  Android: ${entry.key}/ic_launcher.png (${entry.value}x${entry.value})');
  }

  // iOS - mapping fichier -> taille en pixels
  final iosIcons = {
    'Icon-App-20x20@1x.png': 20,
    'Icon-App-20x20@2x.png': 40,
    'Icon-App-20x20@3x.png': 60,
    'Icon-App-29x29@1x.png': 29,
    'Icon-App-29x29@2x.png': 58,
    'Icon-App-29x29@3x.png': 87,
    'Icon-App-40x40@1x.png': 40,
    'Icon-App-40x40@2x.png': 80,
    'Icon-App-40x40@3x.png': 120,
    'Icon-App-50x50@1x.png': 50,
    'Icon-App-50x50@2x.png': 100,
    'Icon-App-57x57@1x.png': 57,
    'Icon-App-57x57@2x.png': 114,
    'Icon-App-60x60@2x.png': 120,
    'Icon-App-60x60@3x.png': 180,
    'Icon-App-72x72@1x.png': 72,
    'Icon-App-72x72@2x.png': 144,
    'Icon-App-76x76@1x.png': 76,
    'Icon-App-76x76@2x.png': 152,
    'Icon-App-83.5x83.5@2x.png': 167,
    'Icon-App-1024x1024@1x.png': 1024,
  };

  final iosDir =
      Directory('$projectRoot/ios/Runner/Assets.xcassets/AppIcon.appiconset');
  await iosDir.create(recursive: true);

  for (final entry in iosIcons.entries) {
    final resized =
        img.copyResize(sourceImg, width: entry.value, height: entry.value);
    await File('${iosDir.path}/${entry.key}')
        .writeAsBytes(img.encodePng(resized));
    print('  iOS: ${entry.key} (${entry.value}x${entry.value})');
  }

  // Web icons
  final webDir = Directory('$projectRoot/web');
  if (await webDir.exists()) {
    for (final size in [192, 512]) {
      final resized = img.copyResize(sourceImg, width: size, height: size);
      await File('$projectRoot/web/icons/Icon-$size.png')
          .writeAsBytes(img.encodePng(resized));
      print('  Web: Icon-$size.png');
    }
    if (await File('$projectRoot/web/icons/Icon-maskable-192.png').exists()) {
      final resized = img.copyResize(sourceImg, width: 192, height: 192);
      await File('$projectRoot/web/icons/Icon-maskable-192.png')
          .writeAsBytes(img.encodePng(resized));
      print('  Web: Icon-maskable-192.png');
    }
    if (await File('$projectRoot/web/icons/Icon-maskable-512.png').exists()) {
      final resized = img.copyResize(sourceImg, width: 512, height: 512);
      await File('$projectRoot/web/icons/Icon-maskable-512.png')
          .writeAsBytes(img.encodePng(resized));
      print('  Web: Icon-maskable-512.png');
    }
    final favicon = img.copyResize(sourceImg, width: 32, height: 32);
    await File('$projectRoot/web/favicon.png')
        .writeAsBytes(img.encodePng(favicon));
    print('  Web: favicon.png');
  }

  print('\nIcônes générées avec succès!');
}
