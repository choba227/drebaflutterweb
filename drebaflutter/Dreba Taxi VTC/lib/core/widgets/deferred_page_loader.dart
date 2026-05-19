import 'dart:async';

import 'package:flutter/material.dart';

/// Charge une bibliothèque différée puis affiche le widget fourni.
/// Réduit le temps de chargement initial en ne chargeant certaines pages qu'à la navigation.
class DeferredPageLoader extends StatefulWidget {
  const DeferredPageLoader({
    super.key,
    required this.loadLibrary,
    required this.builder,
    this.timeout = const Duration(seconds: 12),
  });

  final Future<void> Function() loadLibrary;
  final Widget Function() builder;
  final Duration timeout;

  @override
  State<DeferredPageLoader> createState() => _DeferredPageLoaderState();
}

class _DeferredPageLoaderState extends State<DeferredPageLoader> {
  late Future<void> _future;

  void _startLoading() {
    _future = widget.loadLibrary().timeout(
      widget.timeout,
      onTimeout: () => throw TimeoutException(
        'Le chargement a dépassé ${widget.timeout.inSeconds} secondes.',
      ),
    );
  }

  void _retry() {
    setState(_startLoading);
  }

  @override
  void initState() {
    super.initState();
    _startLoading();
  }

  @override
  void didUpdateWidget(covariant DeferredPageLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadLibrary != widget.loadLibrary ||
        oldWidget.timeout != widget.timeout) {
      _startLoading();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        // Important: pour un Future<void>, snapshot.hasData reste false même après succès.
        // Il faut se baser sur l'état de connexion pour arrêter le loader.
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final isTimeout = snapshot.error is TimeoutException;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isTimeout ? Icons.wifi_off_outlined : Icons.error_outline,
                    size: 48,
                    color: Colors.grey,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isTimeout ? 'Connexion lente' : 'Erreur de chargement',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isTimeout
                        ? 'La page prend trop de temps à charger. Vérifiez votre connexion puis réessayez.'
                        : 'Impossible de charger la page pour le moment. Veuillez réessayer.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          );
        }
        return widget.builder();
      },
    );
  }
}
