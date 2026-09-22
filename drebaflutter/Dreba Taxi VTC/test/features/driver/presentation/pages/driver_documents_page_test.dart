import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/models/driver_model.dart';
import 'package:dreba_taxi_vtc/features/driver/presentation/pages/driver_documents_page.dart';
import 'package:dreba_taxi_vtc/features/driver/presentation/utils/driver_documents.dart';

void main() {
  testWidgets('lists documents and invokes consult / replace', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DriverDocumentItem? consulted;
    DriverDocumentItem? replaced;

    final documents = driverDocumentsOf(
      Driver(
        driverId: 'd1',
        phone: '90000000',
        firstName: 'Amina',
        lastName: 'Issa',
        status: 'approved',
        license: 'NE-123',
        plate: 'AB-1',
        licensePhotoUrl: 'https://example.com/license.jpg',
        identityCardPhotoUrl: '',
        vehiclePhotoUrl: 'https://example.com/vehicle.jpg',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriverDocumentsList(
            documents: documents,
            onConsult: (doc) async => consulted = doc,
            onReplace: (doc) async => replaced = doc,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Permis de conduire'), findsOneWidget);
    expect(find.text('Carte nationale d\'identité'), findsOneWidget);
    expect(find.text('Photo du véhicule'), findsOneWidget);
    expect(find.text('N° NE-123'), findsOneWidget);
    expect(find.text('Fourni'), findsNWidgets(2));
    expect(find.text('Manquant'), findsOneWidget);
    expect(find.text('Ajouter'), findsOneWidget);
    expect(find.text('Remplacer'), findsNWidgets(2));

    await tester.tap(find.text('Consulter').first);
    await tester.pump();
    expect(consulted?.kind, DriverDocumentKind.license);

    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    expect(replaced?.kind, DriverDocumentKind.identityCard);
  });
}
