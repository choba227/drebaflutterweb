/// Cache de streams Firestore pour éviter les abonnements multiples (bug SDK web ca9).
class FirestoreStreamCache {
  FirestoreStreamCache._();

  static final Map<String, Stream<dynamic>> _streams = {};

  static Stream<T> getOrCreate<T>(String key, Stream<T> Function() factory) {
    final existing = _streams[key];
    if (existing != null) return existing.cast<T>();
    final stream = factory();
    _streams[key] = stream;
    return stream;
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
