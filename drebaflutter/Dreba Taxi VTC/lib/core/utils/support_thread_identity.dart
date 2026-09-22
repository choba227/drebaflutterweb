/// Identité du fil de chat support (1 conversation par utilisateur).
///
/// Client : `threadId` = téléphone E.164 (compatibilité avec les fils déjà
/// ouverts) puis `clientId` en secours. Chauffeur : `threadId` = `driverId`.
class SupportThreadIdentity {
  const SupportThreadIdentity({
    required this.threadId,
    required this.userRole,
    this.userName,
    this.userPhone,
    this.clientId,
    this.driverId,
  });

  final String threadId;
  final String userRole; // client | driver
  final String? userName;
  final String? userPhone;
  final String? clientId;
  final String? driverId;

  bool get isDriver => userRole == 'driver';

  static String? _trim(String? value) {
    final v = value?.trim();
    if (v == null || v.isEmpty) return null;
    return v;
  }

  static SupportThreadIdentity? resolve({
    String? driverId,
    String? driverName,
    String? driverPhone,
    String? clientId,
    String? clientName,
    String? clientPhone,
  }) {
    final dId = _trim(driverId);
    if (dId != null) {
      return SupportThreadIdentity(
        threadId: dId,
        userRole: 'driver',
        userName: _trim(driverName),
        userPhone: _trim(driverPhone),
        driverId: dId,
      );
    }
    final phone = _trim(clientPhone);
    final cId = _trim(clientId);
    final threadId = phone ?? cId;
    if (threadId == null) return null;
    return SupportThreadIdentity(
      threadId: threadId,
      userRole: 'client',
      userName: _trim(clientName),
      userPhone: phone,
      clientId: cId,
    );
  }
}
