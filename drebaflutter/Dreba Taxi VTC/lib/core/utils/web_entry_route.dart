import 'package:flutter/foundation.dart' show kIsWeb;

/// Point d'entrée public : sur web, on évite le splash interactif (#FEC400).
const String kWebPublicEntryRoute = '/welcome-choice';

String publicEntryRoute() => kIsWeb ? kWebPublicEntryRoute : '/welcome';
