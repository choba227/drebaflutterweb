import 'package:cloud_firestore/cloud_firestore.dart';

/// Compagnie de bus contrôlée par l'admin.
class BusCompany {
  final String id;
  final String name;
  final String? imageUrl;
  final String? phone;
  final String? appUrl;
  final String? webUrl;
  final String? ticketFormUrl;
  final bool active;

  BusCompany({
    required this.id,
    required this.name,
    this.imageUrl,
    this.phone,
    this.appUrl,
    this.webUrl,
    this.ticketFormUrl,
    this.active = true,
  });

  factory BusCompany.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return BusCompany(
      id: doc.id,
      name: d['name']?.toString() ?? '',
      imageUrl: d['imageUrl']?.toString(),
      phone: d['phone']?.toString(),
      appUrl: d['appUrl']?.toString(),
      webUrl: d['webUrl']?.toString(),
      ticketFormUrl: d['ticketFormUrl']?.toString(),
      active: d['active'] as bool? ?? true,
    );
  }
}

class BusCompanyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<BusCompany>> watchBusCompanies() {
    return _firestore
        .collection('busCompanies')
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => BusCompany.fromFirestore(d)).toList());
  }

  /// Récupère une compagnie par id (pour formulaire de résa quand pas de ticketFormUrl).
  Future<BusCompany?> getBusCompanyById(String id) async {
    if (id.isEmpty) return null;
    final doc = await _firestore.collection('busCompanies').doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    final company = BusCompany.fromFirestore(doc);
    return company.active ? company : null;
  }
}
