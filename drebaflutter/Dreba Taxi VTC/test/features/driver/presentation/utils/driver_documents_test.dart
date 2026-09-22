import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/models/driver_model.dart';
import 'package:dreba_taxi_vtc/features/driver/presentation/utils/driver_documents.dart';

Driver _driver({
  String? license,
  String? plate,
  String? brand,
  String? color,
  String? licensePhoto,
  String? identityPhoto,
  String? vehiclePhoto,
}) {
  return Driver(
    driverId: 'd1',
    phone: '90000000',
    firstName: 'Amina',
    lastName: 'Issa',
    status: 'approved',
    license: license,
    plate: plate,
    vehicleBrand: brand,
    vehicleColor: color,
    licensePhotoUrl: licensePhoto,
    identityCardPhotoUrl: identityPhoto,
    vehiclePhotoUrl: vehiclePhoto,
  );
}

void main() {
  test('lists permis, carte nationale and vehicle', () {
    final docs = driverDocumentsOf(
      _driver(
        license: 'NE-123',
        plate: 'AB-1',
        brand: 'Toyota',
        color: 'Blanc',
        licensePhoto: 'https://example.com/l.jpg',
        identityPhoto: 'https://example.com/i.jpg',
        vehiclePhoto: 'https://example.com/v.jpg',
      ),
    );

    expect(docs.map((d) => d.kind).toList(), [
      DriverDocumentKind.license,
      DriverDocumentKind.identityCard,
      DriverDocumentKind.vehicle,
    ]);
    expect(docs[0].title, 'Permis de conduire');
    expect(docs[0].subtitle, 'N° NE-123');
    expect(docs[0].hasPhoto, isTrue);
    expect(docs[0].actionLabel, 'Remplacer');
    expect(docs[0].firestoreField, 'licensePhotoUrl');

    expect(docs[1].title, 'Carte nationale d\'identité');
    expect(docs[1].hasPhoto, isTrue);

    expect(docs[2].title, 'Photo du véhicule');
    expect(docs[2].subtitle, 'Toyota · Blanc · AB-1');
    expect(docs[2].hasPhoto, isTrue);
  });

  test('marks missing photos and empty metadata', () {
    final docs = driverDocumentsOf(_driver());

    expect(docs.every((d) => d.hasPhoto == false), isTrue);
    expect(docs.every((d) => d.actionLabel == 'Ajouter'), isTrue);
    expect(docs[0].subtitle, 'Numéro non renseigné');
    expect(docs[0].statusLabel, 'Manquant');
    expect(docs[2].subtitle, 'Véhicule utilisé pour les courses');
  });
}
