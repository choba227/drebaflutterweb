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

  static String clientUnblockRequestMessage({
    required String clientId,
    required String clientName,
    required String clientPhone,
    required String reason,
    int? cancellationCount,
    String? lastBookingId,
    String? lastCancelReason,
  }) {
    final buffer = StringBuffer()
      ..writeln('Bonjour Dréba,')
      ..writeln('Je suis client Dréba Taxi VTC et mon compte est suspendu.')
      ..writeln('')
      ..writeln('Identité :')
      ..writeln('- Nom : $clientName')
      ..writeln('- Téléphone : $clientPhone')
      ..writeln('- ID client : $clientId')
      ..writeln('')
      ..writeln('Situation :')
      ..writeln('- Motif blocage : $reason');
    if (cancellationCount != null) {
      buffer.writeln('- Nombre d\'annulations enregistrées : $cancellationCount');
    }
    if (lastBookingId != null && lastBookingId.isNotEmpty) {
      buffer.writeln('- Dernière course concernée : $lastBookingId');
    }
    if (lastCancelReason != null && lastCancelReason.isNotEmpty) {
      buffer.writeln('- Dernière raison d\'annulation : $lastCancelReason');
    }
    buffer
      ..writeln('')
      ..writeln(
          'Merci de vérifier mon historique et de m\'aider à débloquer mon compte.');
    return buffer.toString();
  }
}
