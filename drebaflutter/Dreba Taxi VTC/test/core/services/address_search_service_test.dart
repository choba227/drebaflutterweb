import 'package:dreba_taxi_vtc/core/services/address_search_service.dart';
import 'package:flutter_test/flutter_test.dart';

AddressSuggestion _s({
  required String address,
  required double lat,
  required double lng,
  String? street,
  String locality = 'Niamey',
  String subLocality = '',
}) {
  return AddressSuggestion(
    address: address,
    latitude: lat,
    longitude: lng,
    street: street ?? address,
    locality: locality,
    subLocality: subLocality,
  );
}

void main() {
  group('AddressSearchService.mergeAndRankSuggestions', () {
    test('priorise les lieux/business pertinents au texte saisi', () {
      final results = AddressSearchService.mergeAndRankSuggestions(
        query: 'hotel',
        primary: [
          _s(
            address: 'Noom Hotel Niamey',
            lat: 13.51,
            lng: 2.11,
            street: 'Noom Hotel',
          ),
        ],
        secondary: [
          _s(
            address: 'Aéroport International Diori Hamani',
            lat: 13.48,
            lng: 2.18,
          ),
        ],
      );

      expect(results, isNotEmpty);
      expect(results.first.address.toLowerCase(), contains('hotel'));
    });

    test('dédoublonne les résultats sur même point/adresse', () {
      final results = AddressSearchService.mergeAndRankSuggestions(
        query: 'katako',
        primary: [
          _s(
            address: 'Marché Katako, Niamey',
            lat: 13.5287771,
            lng: 2.1031199,
          ),
        ],
        secondary: [
          _s(
            address: 'Marche Katako',
            lat: 13.5287770,
            lng: 2.1031198,
          ),
        ],
      );

      expect(results.length, 1);
      expect(results.first.address.toLowerCase(), contains('katako'));
    });
  });
}
