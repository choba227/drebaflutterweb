import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// HtmlElementView transparent + border-radius, pour ne pas peindre un
/// rectangle blanc dans les coins arrondis du modal au-dessus de la carte.
Widget buildMapOverlayInterceptor({
  required Widget child,
  required BorderRadius borderRadius,
}) {
  final cssRadius =
      '${borderRadius.topLeft.x}px ${borderRadius.topRight.x}px '
      '${borderRadius.bottomRight.x}px ${borderRadius.bottomLeft.x}px';
  return Stack(
    children: <Widget>[
      Positioned.fill(
        child: HtmlElementView.fromTagName(
          tagName: 'div',
          isVisible: false,
          onElementCreated: (Object element) {
            final el = element as web.HTMLElement;
            _applyTransparentRounded(el, cssRadius);
            el.addEventListener(
              'mousedown',
              (web.Event event) {
                event.preventDefault();
              }.toJS,
            );
          },
        ),
      ),
      child,
    ],
  );
}

void _applyTransparentRounded(web.HTMLElement start, String cssRadius) {
  web.HTMLElement? html = start;
  for (var i = 0; i < 6 && html != null; i++) {
    final style = html.style;
    style.setProperty('background', 'transparent', 'important');
    style.setProperty('background-color', 'transparent', 'important');
    style.borderRadius = cssRadius;
    style.overflow = 'hidden';
    style.width = '100%';
    style.height = '100%';
    final parent = html.parentElement;
    html = parent == null ? null : parent as web.HTMLElement;
  }
}
