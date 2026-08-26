import 'package:web/web.dart' as web;

web.HTMLElement? _asHtml(web.Element? el) {
  if (el == null) return null;
  return el as web.HTMLElement;
}

void _clearChildren(web.HTMLElement el) {
  // Éviter innerHTML : bloqué par Trusted Types sur Flutter web.
  while (el.firstChild != null) {
    el.removeChild(el.firstChild!);
  }
}

void _setFlutterPointerEvents(String value) {
  for (final tag in ['flt-glass-pane', 'flutter-view', 'flt-scene-host']) {
    final list = web.document.getElementsByTagName(tag);
    for (var i = 0; i < list.length; i++) {
      _asHtml(list.item(i))?.style.pointerEvents = value;
    }
  }
}

/// Prépare le conteneur DOM `#recaptcha-container` pour un widget visible.
void prepareWebRecaptchaContainer(String elementId) {
  final doc = web.document;
  var el = _asHtml(doc.getElementById(elementId));
  if (el == null) {
    final created = doc.createElement('div') as web.HTMLElement;
    created.id = elementId;
    doc.body?.append(created);
    el = created;
  }
  _clearChildren(el);
  final style = el.style;
  style.setProperty('display', 'block', 'important');
  style.setProperty('visibility', 'visible', 'important');
  style.setProperty('pointer-events', 'auto', 'important');
  style.setProperty('z-index', '2147483647', 'important');
  style.setProperty('position', 'fixed', 'important');
  style.setProperty('bottom', '24px', 'important');
  style.setProperty('left', '50%', 'important');
  style.setProperty('transform', 'translateX(-50%)', 'important');
  // Le canvas Flutter intercepte sinon les clics reCAPTCHA.
  _setFlutterPointerEvents('none');
  ensureWebRecaptchaContainerOnTop(elementId);
}

void hideWebRecaptchaContainer(String elementId) {
  _setFlutterPointerEvents('auto');
  final el = _asHtml(web.document.getElementById(elementId));
  if (el == null) return;
  _clearChildren(el);
  el.style.display = 'none';
}

/// Remonte le conteneur en fin de <body> pour rester au-dessus du canvas Flutter.
void ensureWebRecaptchaContainerOnTop(String elementId) {
  final el = web.document.getElementById(elementId);
  final body = web.document.body;
  if (el == null || body == null) return;
  body.append(el);
}
