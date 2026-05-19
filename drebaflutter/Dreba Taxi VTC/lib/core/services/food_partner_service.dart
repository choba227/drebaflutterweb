import 'package:cloud_firestore/cloud_firestore.dart';

/// Produit/service d'un partenaire nourriture.
class FoodProduct {
  final String id;
  final String name;
  final String? imageUrl;
  final double? price;
  final String? description;

  FoodProduct({
    required this.id,
    required this.name,
    this.imageUrl,
    this.price,
    this.description,
  });

  factory FoodProduct.fromMap(String id, Map<String, dynamic> m) {
    return FoodProduct(
      id: id,
      name: m['name']?.toString() ?? '',
      imageUrl: m['imageUrl']?.toString(),
      price: (m['price'] as num?)?.toDouble(),
      description: m['description']?.toString(),
    );
  }
}

/// Partenaire nourriture (restaurant).
class FoodPartner {
  final String id;
  final String name;
  final String? imageUrl;
  final double rating;
  final String deliveryTime; // ex: "15-20 min"
  final String categories; // ex: "Burgers • Américain • $$"
  final String? phone;
  final String? whatsapp;
  final String? webUrl;
  final List<FoodProduct> products;
  final bool active;

  FoodPartner({
    required this.id,
    required this.name,
    this.imageUrl,
    this.rating = 0,
    this.deliveryTime = '-- min',
    this.categories = '',
    this.phone,
    this.whatsapp,
    this.webUrl,
    this.products = const [],
    this.active = true,
  });

  factory FoodPartner.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    final productsData = d['products'] as List<dynamic>? ?? [];
    final products = <FoodProduct>[];
    for (var i = 0; i < productsData.length; i++) {
      final m = productsData[i] is Map ? Map<String, dynamic>.from(productsData[i] as Map) : <String, dynamic>{};
      products.add(FoodProduct.fromMap('p$i', m));
    }
    return FoodPartner(
      id: doc.id,
      name: d['name']?.toString() ?? '',
      imageUrl: d['imageUrl']?.toString(),
      rating: (d['rating'] as num?)?.toDouble() ?? 0,
      deliveryTime: d['deliveryTime']?.toString() ?? '-- min',
      categories: d['categories']?.toString() ?? '',
      phone: d['phone']?.toString(),
      whatsapp: d['whatsapp']?.toString(),
      webUrl: d['webUrl']?.toString(),
      products: products,
      active: d['active'] as bool? ?? true,
    );
  }
}

class FoodPartnerService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<FoodPartner>> watchFoodPartners() {
    return _firestore
        .collection('foodPartners')
        .where('active', isEqualTo: true)
        .limit(20)
        .snapshots()
        .map((snap) => snap.docs.map((d) => FoodPartner.fromFirestore(d)).toList());
  }
}
