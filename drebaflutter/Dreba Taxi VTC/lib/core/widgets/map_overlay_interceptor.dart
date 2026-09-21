import 'package:flutter/widgets.dart';

import 'map_overlay_interceptor_stub.dart'
    if (dart.library.io) 'map_overlay_interceptor_stub.dart'
    if (dart.library.html) 'map_overlay_interceptor_web.dart'
    if (dart.library.js_interop) 'map_overlay_interceptor_web.dart'
    as impl;

/// Intercepte les clics web au-dessus de GoogleMap SANS rectangle blanc
/// dans les coins arrondis (le HtmlElementView de [PointerInterceptor]
/// est un rectangle opaque par défaut).
class MapOverlayInterceptor extends StatelessWidget {
  const MapOverlayInterceptor({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return impl.buildMapOverlayInterceptor(
      child: child,
      borderRadius: borderRadius,
    );
  }
}
