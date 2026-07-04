# AGENTS.md

## Cursor Cloud specific instructions

### Product overview
This repo contains a single primary product: the Flutter app **Dréba Taxi VTC** (French ride-hailing / VTC app, client + driver), located in `drebaflutter/Dreba Taxi VTC/` (note the space in the folder name — always quote the path). Vercel deploys the **web** target from that folder. There is also an optional Firebase Cloud Functions package (`drebaflutter/Dreba Taxi VTC/functions/`, Node.js) and a serverless `api/directions.js`, which are not needed to run or develop the app locally.

### Toolchain
- Flutter SDK (stable channel, currently 3.44.4 / Dart 3.12.2) is installed at `~/flutter` and added to `PATH` via `~/.bashrc`. `pubspec.yaml` requires Flutter `>=3.38.4` and Dart `>=3.12.0`.
- The startup update script already runs `flutter pub get`, so dependencies are refreshed automatically.
- If a non-interactive shell does not have `flutter` on `PATH`, invoke it directly as `~/flutter/bin/flutter`.

### Running / developing (all commands from `drebaflutter/Dreba Taxi VTC/`)
- Web dev server (primary target in Cursor Cloud — no Android emulator available):
  `flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080`
  First compile is slow (~40s) and the page may be blank until the Dart web build finishes; then it is served at `http://localhost:8080`.
- Chrome is also available as a device (`flutter devices` lists `chrome` and `linux`).
- Lint/analyze: `flutter analyze` (expect ~700+ `info`-level lint suggestions; these are pre-existing and non-fatal).
- Tests: `flutter test`. Note: 6 widget tests currently fail because they build pages without providing `AppLocalizations` localization delegates (e.g. `test/auth_login_widget_test.dart` asserts on localized text like "Connexion"). These failures are pre-existing and unrelated to environment setup.

### Config / secrets notes
- `lib/core/config/firebase_options.dart` is committed (client-side Firebase keys) so the app boots and reaches the UI without extra secrets.
- The Google Sign-In web client ID is injected into `web/index.html` (already present). To use a different one, set `GOOGLE_SIGNIN_CLIENT_ID` (env or `.env.local`) and run `node scripts/inject_web_client_id.js`.
- Phone/Google/Apple auth require live Firebase backends; the onboarding → profile choice → login UI is fully reachable and interactive without logging in.
