import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/features/client/presentation/widgets/active_ride/active_ride_widgets.dart';

void main() {
  testWidgets('BottomRideSheet affiche le titre et les actions', (tester) async {
    var messageTapped = false;
    var cancelTapped = false;
    var stopTapped = false;
    var masquerTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BottomRideSheet(
            driverName: 'Mahamadou A.',
            driverRating: 4.8,
            vehicleLabel: 'Toyota Corolla • Noir',
            plate: 'NI 1234 AB',
            amountFcfa: 1750,
            paymentLabel: 'Payé par wallet',
            distanceKm: 2.4,
            durationMin: 7,
            progress: 0.45,
            onMasquer: () => masquerTapped = true,
            onMessage: () => messageTapped = true,
            onSafetyTap: () {},
            onAddStop: () => stopTapped = true,
            onCancel: () => cancelTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('En course'), findsOneWidget);
    expect(find.text('Vous êtes en route vers votre destination.'), findsOneWidget);
    expect(find.text('Mahamadou A.'), findsOneWidget);
    expect(find.text('NI 1234 AB'), findsOneWidget);
    expect(find.text('Votre sécurité est notre priorité'), findsOneWidget);

    await tester.tap(find.text('Masquer'));
    await tester.pump();
    expect(masquerTapped, isTrue);

    await tester.tap(find.text('Message'));
    await tester.pump();
    expect(messageTapped, isTrue);

    await tester.ensureVisible(find.text('Arrêt intermédiaire'));
    await tester.pumpAndSettle();
    expect(find.text('Annuler la course'), findsOneWidget);
    expect(find.text('Arrêt intermédiaire'), findsOneWidget);

    await tester.tap(find.text('Arrêt intermédiaire'));
    await tester.pump();
    expect(stopTapped, isTrue);

    await tester.tap(find.text('Annuler la course'));
    await tester.pump();
    expect(cancelTapped, isTrue);
  });

  testWidgets('FloatingButtons expose retour, assistance et SOS', (tester) async {
    var back = false;
    var assist = false;
    var sos = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: SizedBox(
                width: 400,
                height: 800,
                child: Stack(
                  fit: StackFit.expand,
                  children: FloatingButtons.positionedChildren(
                    context: context,
                    onBack: () => back = true,
                    onAssistance: () => assist = true,
                    onSos: () => sos = true,
                    speedKmh: 48,
                    bottomInset: 100,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('48'), findsOneWidget);
    expect(find.text('km/h'), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pump();
    expect(back, isTrue);

    await tester.tap(find.byTooltip('Assistance'));
    await tester.pump();
    expect(assist, isTrue);

    await tester.tap(find.byTooltip('SOS'));
    await tester.pump();
    expect(sos, isTrue);
  });
}
