import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dreba_taxi_vtc/core/config/otp_sms_config.dart';
import 'package:dreba_taxi_vtc/features/auth/presentation/widgets/uber_otp_scaffold.dart';

void main() {
  testWidgets('écran OTP sans rectangle Domaines autorisés', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: UberOtpScaffold(
          title: OtpSmsConfig.registrationHeadline,
          maskedPhone: '+227 87 ** ** 56',
          otpSlot: const SizedBox(height: 64, width: 280),
          resendSlot: const Text('Renvoyer le code'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Vérifiez votre numéro'), findsOneWidget);
    expect(find.textContaining('Domaines autorisés'), findsNothing);
    expect(find.textContaining('Je ne suis pas un robot'), findsNothing);
    expect(find.textContaining('Sur le web'), findsNothing);
  });
}
