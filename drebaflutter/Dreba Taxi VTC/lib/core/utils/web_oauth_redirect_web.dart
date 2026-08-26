import 'package:web/web.dart' as web;

const _kRoleKey = 'dreba_google_redirect_role';

void saveGoogleRedirectIntent(String role) {
  web.window.sessionStorage.setItem(_kRoleKey, role);
}

String? peekGoogleRedirectIntent() {
  final value = web.window.sessionStorage.getItem(_kRoleKey);
  if (value == null || value.isEmpty) return null;
  return value;
}

String? takeGoogleRedirectIntent() {
  final value = peekGoogleRedirectIntent();
  web.window.sessionStorage.removeItem(_kRoleKey);
  return value;
}
