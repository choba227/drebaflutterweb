import 'package:url_launcher/url_launcher.dart';

/// Coordonnées support Dréba (retrait, déblocage compte, assistance).
class DrebaSupport {
  DrebaSupport._();

  static const String phoneE164 = '+22787776776';
  static const String whatsAppNumber = '22787776776';

  static Future<void> call() async {
    final uri = Uri.parse('tel:$phoneE164');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> openWhatsApp({String? message}) async {
    final text = message ?? '';
    final encoded = Uri.encodeComponent(text);
    final uri = Uri.parse(
      'https://wa.me/$whatsAppNumber${text.isNotEmpty ? '?text=$encoded' : ''}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static String withdrawalRequestMessage({
    required String driverId,
    required String driverName,
    required double amount,
  }) {
    return 'Bonjour Dréba, je suis chauffeur ($driverName, ID: $driverId). '
        'Je souhaite retirer ${amount.toStringAsFixed(0)} FCFA de mon portefeuille. Merci.';
  }

  static String unblockRequestMessage({
    required String driverId,
    required String driverName,
    required String reason,
  }) {
    return 'Bonjour Dréba, je suis chauffeur ($driverName, ID: $driverId). '
        'Mon compte est bloqué ($reason). Merci de m\'aider à le débloquer.';
  }
}
