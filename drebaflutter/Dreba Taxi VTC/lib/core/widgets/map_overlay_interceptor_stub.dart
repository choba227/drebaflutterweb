import 'package:flutter/widgets.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

Widget buildMapOverlayInterceptor({
  required Widget child,
  required BorderRadius borderRadius,
}) {
  return PointerInterceptor(child: child);
}
