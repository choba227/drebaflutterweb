import '../models/transport_company_model.dart';

/// Configuration des compagnies de transport (bus interurbain).
/// Centralisé pour éviter les données en dur dans le routeur.
class TransportCompaniesConfig {
  static final List<TransportCompany> companies = [
    TransportCompany(
      id: 'amana_vip',
      name: 'Amana VIP',
      logoUrl: '',
      description: 'Voyagez confortablement avec Amana VIP',
      routes: ['Niamey - Zinder', 'Niamey - Maradi', 'Niamey - Agadez'],
      phoneNumber: '+227',
      email: 'contact@amanavip.ne',
    ),
    TransportCompany(
      id: 'salim_transport',
      name: 'Salim Transport',
      logoUrl: '',
      description: 'Transport rapide et sécurisé',
      routes: ['Niamey - Dosso', 'Niamey - Tillabéri', 'Niamey - Tahoua'],
      phoneNumber: '+227',
      email: 'contact@salimtransport.ne',
    ),
    TransportCompany(
      id: 'nizar_transport',
      name: 'Nizar Transport',
      logoUrl: '',
      description: 'Votre partenaire de voyage',
      routes: ['Niamey - Diffa', 'Niamey - Zinder', 'Niamey - Maradi'],
      phoneNumber: '+227',
      email: 'contact@nizartransport.ne',
    ),
  ];

  static TransportCompany? getById(String id) {
    try {
      return companies.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }
}
