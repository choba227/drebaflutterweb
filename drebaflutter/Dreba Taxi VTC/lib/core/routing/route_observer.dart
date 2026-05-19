import 'package:flutter/material.dart';

/// Observateur de routes partagé pour détecter le retour sur une page
/// (ex: après recharge, annulation). Évite les imports circulaires.
final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();
