import 'dart:async';

/// Cache de streams Firestore multi-écouteurs (évite
/// `Bad state: Stream has already been listened to` sur le web après
/// `context.go` / remount dashboard).
///
/// Les factories (souvent `async*`) produisent des streams single-subscription.
/// On les encapsule dans un [StreamController.broadcast] à compteur de refs :
/// - 1er listener → souscrit à une nouvelle instance factory
/// - dernier listener parti → annule la souscription sous-jacente
/// - nouvel listener plus tard → nouvelle factory (safe remount)
class FirestoreStreamCache {
  FirestoreStreamCache._();

  static final Map<String, Stream<dynamic>> _streams = {};

  static Stream<T> getOrCreate<T>(String key, Stream<T> Function() factory) {
    final existing = _streams[key];
    if (existing != null) return existing.cast<T>();

    StreamSubscription<T>? subscription;
    late final StreamController<T> controller;

    controller = StreamController<T>.broadcast(
      onListen: () {
        if (subscription != null) return;
        try {
          subscription = factory().listen(
            controller.add,
            onError: controller.addError,
            onDone: () {
              subscription = null;
            },
            cancelOnError: false,
          );
        } catch (e, st) {
          controller.addError(e, st);
        }
      },
      onCancel: () async {
        final sub = subscription;
        subscription = null;
        await sub?.cancel();
      },
    );

    _streams[key] = controller.stream;
    return controller.stream;
  }

  static void invalidate(String key) {
    _streams.remove(key);
  }

  static void invalidatePrefix(String prefix) {
    _streams.removeWhere((k, _) => k.startsWith(prefix));
  }

  static void clear() {
    _streams.clear();
  }
}
