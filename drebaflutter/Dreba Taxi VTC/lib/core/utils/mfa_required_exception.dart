import 'package:firebase_auth/firebase_auth.dart';

/// Sign-in Firebase interrompu : un second facteur SMS est requis (comme Uber / Bolt).
class MfaRequiredException implements Exception {
  const MfaRequiredException(this.resolver);

  final MultiFactorResolver resolver;

  @override
  String toString() => 'MfaRequiredException';
}
