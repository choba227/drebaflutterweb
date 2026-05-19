class TransportCompany {
  final String id;
  final String name;
  final String logoUrl;
  final String description;
  final List<String> routes;
  final String phoneNumber;
  final String email;
  final bool isActive;

  TransportCompany({
    required this.id,
    required this.name,
    required this.logoUrl,
    required this.description,
    required this.routes,
    required this.phoneNumber,
    required this.email,
    this.isActive = true,
  });

  factory TransportCompany.fromMap(Map<String, dynamic> map) {
    return TransportCompany(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      logoUrl: map['logoUrl'] ?? '',
      description: map['description'] ?? '',
      routes: List<String>.from(map['routes'] ?? []),
      phoneNumber: map['phoneNumber'] ?? '',
      email: map['email'] ?? '',
      isActive: map['isActive'] ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'logoUrl': logoUrl,
      'description': description,
      'routes': routes,
      'phoneNumber': phoneNumber,
      'email': email,
      'isActive': isActive,
    };
  }
}
