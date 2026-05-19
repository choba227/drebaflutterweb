import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Gère le paiement mobile (NITA ou AMANA)
  /// Utilise le QR code du chauffeur si disponible, sinon utilise le téléphone
  Future<void> handleMobilePayment({
    required String paymentMethod, // 'nita' or 'amana'
    required String driverPhone,
    required String driverName,
    required String bookingId,
    double? amount,
    String? qrCode, // QR code du compte NITA/AMANA du chauffeur
  }) async {
    try {
      // Préparer les informations à copier
      // Si QR code disponible, l'utiliser, sinon utiliser téléphone
      final paymentInfo = qrCode ?? driverPhone;

      // Copier dans le presse-papier
      await Clipboard.setData(ClipboardData(text: paymentInfo));
      
      // Enregistrer la transaction de paiement dans Firestore
      await _firestore.collection('paymentTransactions').add({
        'bookingId': bookingId,
        'paymentMethod': paymentMethod,
        'status': 'pending',
        'amount': amount,
        'driverPhone': driverPhone,
        'driverName': driverName,
        'qrCode': qrCode,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // URLs des applications (schémas personnalisés)
      String appUrl;
      String appName;
      
      if (paymentMethod == 'nita') {
        // MYNITA app URL scheme
        appUrl = 'mynita://'; // Schéma personnalisé pour MYNITA
        appName = 'MYNITA';
      } else if (paymentMethod == 'amana') {
        // AMANATA app URL scheme
        appUrl = 'amanata://'; // Schéma personnalisé pour AMANATA
        appName = 'AMANATA';
      } else {
        throw Exception('Méthode de paiement non supportée');
      }

      // Essayer d'ouvrir l'application
      final uri = Uri.parse(appUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        // Si l'application n'est pas installée, ouvrir le Play Store / App Store
        // ou afficher un message
        throw Exception('L\'application $appName n\'est pas installée');
      }
    } catch (e) {
      throw Exception('Erreur lors du paiement mobile: $e');
    }
  }

  /// Enregistre une transaction de paiement
  Future<void> recordPaymentTransaction({
    required String bookingId,
    required String paymentMethod,
    required String status,
    double? amount,
    Map<String, dynamic>? metadata,
  }) async {
    await _firestore.collection('paymentTransactions').add({
      'bookingId': bookingId,
      'paymentMethod': paymentMethod,
      'status': status,
      'amount': amount,
      'metadata': metadata,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
