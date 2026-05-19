import 'package:dreba_taxi_vtc/core/config/firebase_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android Firebase options are always configured', () {
    final options = DefaultFirebaseOptions.android;

    expect(options.apiKey.trim(), isNotEmpty);
    expect(options.appId.trim(), isNotEmpty);
    expect(options.messagingSenderId.trim(), isNotEmpty);
    expect(options.projectId.trim(), isNotEmpty);
    expect(options.storageBucket?.trim(), isNotEmpty);
    expect(options.projectId, 'testvtc-3ba2b');
  });
}
