/**
 * Cloud Functions pour Dréba VTC
 * Envoie des notifications push aux chauffeurs quand une nouvelle demande est créée à proximité.
 */

const functions = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();

const RADIUS_KM = 15; // Rayon par défaut pour trouver les chauffeurs
const EARTH_RADIUS_KM = 6371;
const DEFAULT_COUNTRY_CODE = '227';
const FCM_ANDROID_CHANNEL = 'dreba_vtc_channel_v2';
const FCM_ANDROID_SOUND = 'dreba_notification';

const VTC_CRITICAL_TYPES = new Set(['new_booking']);

const VTC_URGENT_TYPES = new Set([
  'new_booking',
  'ride_chat',
  'support_chat',
  'driver_arrived',
  'driver_en_route',
  'ride_started',
  'arrived_destination',
  'booking_update',
  'alert',
  'announcement',
]);

function fcmUrgencyForType(type) {
  if (VTC_CRITICAL_TYPES.has(type)) return 'critical';
  if (VTC_URGENT_TYPES.has(type)) return 'high';
  return 'normal';
}

function fcmScreenForType(type, role) {
  const t = String(type || '');
  if (t === 'ride_chat') {
    return role === 'driver' ? 'driver_active_ride' : 'client_active_ride';
  }
  if (t === 'support_chat') return 'support';
  if (t === 'new_booking') return 'driver_requests';
  if (t === 'driver_arrived' || t === 'driver_en_route') {
    return role === 'driver' ? 'driver_active_ride' : 'client_waiting';
  }
  if (t === 'ride_started' || t === 'arrived_destination') {
    return role === 'driver' ? 'driver_active_ride' : 'client_active_ride';
  }
  if (t === 'booking_update') {
    return role === 'driver' ? 'driver_active_ride' : 'client_active_ride';
  }
  if (t === 'recharge_update' || t === 'withdrawal_update') {
    return role === 'driver' ? 'driver_history' : 'client_bookings';
  }
  if (
    t === 'promo' ||
    t === 'announcement' ||
    t === 'info' ||
    t === 'alert' ||
    t === 'admin_message'
  ) {
    return role === 'driver' ? 'driver_home' : 'client_home';
  }
  return '';
}

function stringifyFcmData(extraData = {}) {
  const out = {};
  Object.entries(extraData).forEach(([key, value]) => {
    if (value === undefined || value === null) return;
    if (String(key).startsWith('_')) return;
    out[String(key)] = String(value);
  });
  return out;
}

function notificationUidForType(type, { bookingId = '', entityId = '' } = {}) {
  const normalizedType = String(type || 'notification').trim().toLowerCase();
  const bId = String(bookingId || '').trim();
  const eId = String(entityId || '').trim();
  if (normalizedType === 'ride_chat') return '';
  if (bId) return `${normalizedType}:${bId}`;
  if (eId) return `${normalizedType}:${eId}`;
  return '';
}

async function writeInboxNotification({
  db,
  collectionName,
  recipientId,
  item,
}) {
  const recipient = String(recipientId || '').trim();
  if (!recipient) return;
  const colRef = db.collection(collectionName).doc(recipient).collection('items');
  const uid = String(item.notificationUid || '').trim();
  if (uid) {
    await colRef.doc(uid).set(item, { merge: true });
    return;
  }
  await colRef.add(item);
}

/**
 * Payload push style grandes apps VTC : son custom, vibration, heads-up, TTL course.
 */
function buildVtcPushMessage({
  token,
  title,
  body,
  type = 'notification',
  bookingId = '',
  screen = '',
  urgency,
  role = '',
  notificationUid = '',
  extraData = {},
}) {
  const normalizedType = String(type || 'notification');
  const resolvedUrgency = urgency || fcmUrgencyForType(normalizedType);
  const isCritical = resolvedUrgency === 'critical';
  const isHigh = isCritical || resolvedUrgency === 'high';
  const resolvedScreen = screen || fcmScreenForType(normalizedType, role);

  const data = stringifyFcmData({
    type: normalizedType,
    bookingId,
    notificationUid,
    screen: resolvedScreen,
    title,
    body,
    click_action: 'FLUTTER_NOTIFICATION_CLICK',
    urgency: resolvedUrgency,
    ...extraData,
  });

  const androidNotification = {
    channelId: FCM_ANDROID_CHANNEL,
    sound: FCM_ANDROID_SOUND,
    // Son custom uniquement (évite conflit defaultSound + dreba_notification).
    defaultSound: false,
    defaultVibrateTimings: true,
    visibility: 'public',
    notificationPriority: isCritical ? 'PRIORITY_MAX' : 'PRIORITY_HIGH',
    priority: isCritical ? 'max' : 'high',
    ...(bookingId ? { tag: `dreba_${bookingId}` } : {}),
  };

  return {
    token,
    notification: { title, body },
    data,
    android: {
      priority: 'high',
      ttl: isCritical ? 45000 : (isHigh ? 600000 : 3600000),
      ...(bookingId ? { collapseKey: `ride_${bookingId}` } : {}),
      notification: androidNotification,
    },
    apns: {
      headers: {
        'apns-priority': isCritical || isHigh ? '10' : '5',
      },
      payload: {
        aps: {
          alert: { title, body },
          sound: 'default',
          badge: 1,
          ...(isCritical || isHigh ? { 'interruption-level': 'time-sensitive' } : {}),
        },
      },
    },
  };
}

async function sendVtcPush(params) {
  return admin.messaging().send(buildVtcPushMessage(params));
}

/**
 * Normalise un numéro de téléphone au format E.164 (+227XXXXXXXX).
 * Retourne null si le format est invalide.
 */
function normalizePhoneToE164(raw) {
  const digits = String(raw || '').replace(/\D/g, '');
  if (!digits) return null;
  if (digits.length === 8) return `+${DEFAULT_COUNTRY_CODE}${digits}`;
  if (digits.length === 11 && digits.startsWith(DEFAULT_COUNTRY_CODE)) {
    return `+${digits}`;
  }
  return null;
}

function toFiniteNumber(value) {
  const n = typeof value === 'number' ? value : parseFloat(value);
  return Number.isFinite(n) ? n : null;
}

function getClientIp(req) {
  const forwarded = req.headers['x-forwarded-for'];
  if (typeof forwarded === 'string' && forwarded.trim().length > 0) {
    return forwarded.split(',')[0].trim();
  }
  return req.ip || null;
}

/**
 * Endpoint HTTP pour publier UNE seule demande web (page tarif)
 * par numéro client vérifié/normalisé.
 */
exports.createWebBookingOnce = functions.https.onRequest(async (req, res) => {
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.set('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    res.status(204).send('');
    return;
  }
  if (req.method !== 'POST') {
    res.status(405).json({ ok: false, error: 'method_not_allowed' });
    return;
  }

  try {
    const payload = req.body || {};
    const pickupAddress = String(payload.pickupAddress || '').trim();
    const destinationAddress = String(payload.destinationAddress || '').trim();
    const clientName = String(payload.clientName || '').trim();
    const rawPhone = String(payload.clientPhone || '').trim();
    const serviceType = String(payload.serviceType || 'simple').toLowerCase();

    const pickupLocationRaw = payload.pickupLocation || {};
    const destinationLocationRaw = payload.destinationLocation || {};
    const pickupLat = toFiniteNumber(
      pickupLocationRaw.lat ?? pickupLocationRaw.latitude,
    );
    const pickupLng = toFiniteNumber(
      pickupLocationRaw.lng ?? pickupLocationRaw.longitude ?? pickupLocationRaw.lon,
    );
    const destinationLat = toFiniteNumber(
      destinationLocationRaw.lat ?? destinationLocationRaw.latitude,
    );
    const destinationLng = toFiniteNumber(
      destinationLocationRaw.lng ??
        destinationLocationRaw.longitude ??
        destinationLocationRaw.lon,
    );
    const estimatedPrice = toFiniteNumber(payload.estimatedPrice);
    const estimatedDistance = toFiniteNumber(payload.estimatedDistance);
    const estimatedDurationRaw = toFiniteNumber(payload.estimatedDuration);
    const estimatedDuration =
      estimatedDurationRaw == null ? null : Math.max(1, Math.round(estimatedDurationRaw));

    const clientPhone = normalizePhoneToE164(rawPhone);

    if (!pickupAddress || !destinationAddress || pickupLat == null || pickupLng == null) {
      res.status(400).json({ ok: false, error: 'invalid_route_payload' });
      return;
    }
    if (!clientPhone) {
      res.status(400).json({ ok: false, error: 'invalid_phone' });
      return;
    }

    const db = admin.firestore();
    const lockRef = db.collection('webBookingLocks').doc(clientPhone);
    const bookingRef = db.collection('bookings').doc();
    const now = new Date();
    const yyyy = now.getFullYear();
    const mm = String(now.getMonth() + 1).padStart(2, '0');
    const dd = String(now.getDate()).padStart(2, '0');
    const dateKey = `${yyyy}${mm}${dd}`;
    const ddMmYy = `${dd}${mm}${String(yyyy % 100).padStart(2, '0')}`;
    const counterRef = db.collection('bookingCounters').doc(dateKey);

    let referenceCode = '';

    await db.runTransaction(async (tx) => {
      const lockSnap = await tx.get(lockRef);
      if (lockSnap.exists && lockSnap.data()?.used === true) {
        throw new functions.https.HttpsError(
          'already-exists',
          'web_booking_already_used',
        );
      }

      const counterSnap = await tx.get(counterRef);
      const current = (counterSnap.data()?.count || 0);
      const nextCount = Number(current) + 1;
      referenceCode = `N°${nextCount}-${ddMmYy}`;

      tx.set(counterRef, {
        count: nextCount,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });

      tx.set(bookingRef, {
        status: 'pending',
        pickupAddress,
        pickupLocation: {
          lat: pickupLat,
          lng: pickupLng,
          latitude: pickupLat,
          longitude: pickupLng,
        },
        destinationAddress,
        destinationLocation:
          destinationLat != null && destinationLng != null
            ? {
                lat: destinationLat,
                lng: destinationLng,
                latitude: destinationLat,
                longitude: destinationLng,
              }
            : null,
        clientId: clientPhone,
        clientName: clientName || null,
        clientPhone,
        serviceType,
        taxiCategory: serviceType,
        paymentMethod: 'cash',
        paymentTiming: 'after',
        estimatedPrice: estimatedPrice ?? null,
        estimatedDistance: estimatedDistance ?? null,
        estimatedDuration: estimatedDuration ?? null,
        requestSource: 'web_tarif_page',
        isWebBooking: true,
        referenceCode,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      tx.set(lockRef, {
        used: true,
        usedAt: admin.firestore.FieldValue.serverTimestamp(),
        bookingId: bookingRef.id,
        requestSource: 'web_tarif_page',
        userAgent: String(req.headers['user-agent'] || '').slice(0, 500),
        ip: getClientIp(req),
      }, { merge: true });
    });

    await db.collection('adminNotifications').add({
      type: 'web_booking_created',
      priority: 'high',
      title: 'Nouvelle demande web',
      message: `${pickupAddress} -> ${destinationAddress}`,
      bookingId: bookingRef.id,
      clientId: clientPhone,
      source: 'web_tarif_page',
      isRead: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    res.status(200).json({
      ok: true,
      bookingId: bookingRef.id,
      referenceCode,
      clientPhone,
    });
  } catch (error) {
    const message = error?.message || String(error);
    if (
      error?.code === 'already-exists' ||
      message === 'web_booking_already_used'
    ) {
      res.status(409).json({
        ok: false,
        error: 'web_booking_already_used',
        message:
          'Une demande web existe deja pour ce numero. Pour une nouvelle course, telechargez l application.',
      });
      return;
    }
    console.error('createWebBookingOnce error:', error);
    res.status(500).json({ ok: false, error: 'internal_error' });
  }
});

/**
 * Calcule la distance en km entre deux points (formule Haversine).
 */
function haversineDistance(lat1, lon1, lat2, lon2) {
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLon = (lon2 - lon1) * Math.PI / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return EARTH_RADIUS_KM * c;
}

/**
 * Construit les clés candidates pour retrouver un token client.
 */
function getClientPhoneCandidates(rawClientId) {
  const value = String(rawClientId || '').trim();
  if (!value) return [];

  const candidates = new Set([value, value.replace(/\s/g, '')]);
  const compact = value.replace(/\s/g, '');
  const digits = compact.replace(/\D/g, '');

  if (compact.startsWith('+')) {
    candidates.add(compact.slice(1));
  } else if (digits.length > 0) {
    candidates.add(digits);
  }

  if (digits.length === 8) {
    candidates.add(`+227${digits}`);
    candidates.add(`227${digits}`);
  }

  if (digits.length === 11 && digits.startsWith('227')) {
    const local8 = digits.slice(3);
    candidates.add(`+${digits}`);
    candidates.add(digits);
    candidates.add(local8);
    candidates.add(`+227${local8}`);
  }

  return Array.from(candidates).filter(Boolean);
}

/**
 * Trouve un token FCM client depuis clientFcmTokens puis clients.
 */
async function resolveClientFcmToken(db, rawClientId) {
  const keys = getClientPhoneCandidates(rawClientId);
  for (const key of keys) {
    const tokenDoc = await db.collection('clientFcmTokens').doc(key).get();
    if (tokenDoc.exists && tokenDoc.data().fcmToken) {
      return tokenDoc.data().fcmToken;
    }

    const clientDoc = await db.collection('clients').doc(key).get();
    if (clientDoc.exists && clientDoc.data().fcmToken) {
      return clientDoc.data().fcmToken;
    }
  }

  return null;
}

/**
 * Trouve un token FCM chauffeur depuis la collection drivers.
 */
async function resolveDriverFcmToken(db, driverId) {
  if (!driverId) return null;
  const driverDoc = await db.collection('drivers').doc(driverId).get();
  if (!driverDoc.exists) return null;
  return driverDoc.data().fcmToken || null;
}

/**
 * Déclenché à la création d'une réservation.
 * Trouve les chauffeurs en ligne à proximité et leur envoie une notification push.
 */
exports.notifyDriversOnNewBooking = functions.firestore
  .document('bookings/{bookingId}')
  .onCreate(async (snap, context) => {
    const booking = snap.data();
    const bookingId = context.params.bookingId;

    if (booking.status !== 'pending') return null;

    const pickup = booking.pickupLocation || {};
    const lat = pickup.lat ?? pickup.latitude;
    const lng = pickup.lng ?? pickup.longitude ?? pickup.lon;
    if (lat == null || lng == null) {
      console.log('Booking sans coordonnées pickup, skip');
      return null;
    }

    const pickupLat = typeof lat === 'number' ? lat : parseFloat(lat);
    const pickupLng = typeof lng === 'number' ? lng : parseFloat(lng);

    const pickupAddress = booking.pickupAddress || 'Nouvelle demande';
    const serviceType = booking.serviceType || booking.taxiCategory;

    const db = admin.firestore();
    const driversSnap = await db.collection('drivers')
      .where('isOnline', '==', true)
      .get();

    const messages = [];
    const notificationsToWrite = [];

    for (const doc of driversSnap.docs) {
      const driver = doc.data();
      const driverId = doc.id;
      const fcmToken = driver.fcmToken;
      if (!fcmToken) continue;

      const loc = driver.location || {};
      const dLat = loc.lat ?? loc.latitude;
      const dLng = loc.lng ?? loc.longitude ?? loc.lon;
      if (dLat == null || dLng == null) continue;

      const driverLat = typeof dLat === 'number' ? dLat : parseFloat(dLat);
      const driverLng = typeof dLng === 'number' ? dLng : parseFloat(dLng);

      const distance = haversineDistance(pickupLat, pickupLng, driverLat, driverLng);
      if (distance > RADIUS_KM) continue;

      if (serviceType && driver.serviceType && driver.serviceType !== serviceType) {
        continue;
      }

      const title = 'Nouvelle demande';
      const body = `${pickupAddress} • ${Math.round(distance * 10) / 10} km`;
      const notificationUid = notificationUidForType('new_booking', { bookingId });

      messages.push(buildVtcPushMessage({
        token: fcmToken,
        title,
        body,
        type: 'new_booking',
        bookingId,
        screen: 'driver_requests',
        urgency: 'critical',
        role: 'driver',
        notificationUid,
        extraData: {
          distanceKm: String(Math.round(distance * 10) / 10),
        },
      }));

      notificationsToWrite.push({
        driverId,
        title,
        message: body,
        bookingId,
        type: 'new_booking',
        urgency: 'critical',
        screen: 'driver_requests',
        notificationUid,
      });
    }

    if (messages.length > 0) {
      try {
        const response = await admin.messaging().sendEach(messages);
        console.log(`Sent ${response.successCount}/${messages.length} FCM notifications for booking ${bookingId}`);
      } catch (err) {
        console.error('FCM send error:', err);
      }

      for (const n of notificationsToWrite) {
        try {
          await writeInboxNotification({
            db,
            collectionName: 'driverNotifications',
            recipientId: n.driverId,
            item: {
              title: n.title,
              message: n.message,
              bookingId: n.bookingId,
              type: n.type,
              urgency: n.urgency || fcmUrgencyForType(n.type),
              screen: n.screen || fcmScreenForType(n.type, 'driver'),
              notificationUid: n.notificationUid || '',
              isRead: false,
              pushDelivered: true,
              pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
              createdAt: admin.firestore.FieldValue.serverTimestamp(),
            },
          });
        } catch (err) {
          console.error('Write notification error:', err);
        }
      }
    }

    return null;
  });

/**
 * Déclenché à la mise à jour d'une réservation.
 * Notifie le client quand le statut ou rideStatus change :
 * - rideStatus 'arrived' : chauffeur arrivé au point de prise en charge (5m)
 * - rideStatus 'arrived_destination' : arrivée à destination
 * - status : accepté, en cours, terminé, annulé, rejeté
 */
async function sendClientBookingNotification(
  db,
  clientPhone,
  bookingId,
  after,
  title,
  body,
  type,
  screen,
) {
  let normalizedPhone = String(clientPhone).replace(/\s/g, '');
  if (!normalizedPhone.startsWith('+')) normalizedPhone = `+${normalizedPhone}`;

  const token = await resolveClientFcmToken(db, normalizedPhone);
  if (!token) {
    console.log(`No FCM token for client ${normalizedPhone}`);
    return;
  }

  const resolvedType = type || 'booking_update';
  const notificationUid = notificationUidForType(resolvedType, { bookingId });
  const resolvedScreen = screen || fcmScreenForType(resolvedType, 'client');
  const resolvedUrgency = fcmUrgencyForType(resolvedType);

  try {
    await sendVtcPush({
      token,
      title,
      body,
      type: resolvedType,
      bookingId,
      screen: resolvedScreen,
      urgency: resolvedUrgency,
      role: 'client',
      notificationUid,
      extraData: {
        status: String(after.status || ''),
        rideStatus: String(after.rideStatus || ''),
      },
    });
    console.log(`Sent client notification for booking ${bookingId}: ${title}`);
  } catch (err) {
    console.error('FCM client send error:', err);
  }

  try {
    await writeInboxNotification({
      db,
      collectionName: 'clientNotifications',
      recipientId: normalizedPhone,
      item: {
        title,
        message: body,
        bookingId,
        type: resolvedType,
        urgency: resolvedUrgency,
        ...(resolvedScreen ? { screen: resolvedScreen } : {}),
        ...(notificationUid ? { notificationUid } : {}),
        status: after.status || '',
        rideStatus: after.rideStatus || '',
        isRead: false,
        pushDelivered: true,
        pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      },
    });
  } catch (err) {
    console.error('Write client notification error:', err);
  }
}

async function refundDriverCommissionOnClientCancel(db, bookingId, before, after) {
  const becameCancelled =
    before.status !== 'cancelled' && after.status === 'cancelled';
  if (!becameCancelled) return;
  if (after.cancelledBy !== 'client') return;

  const driverId = typeof after.driverId === 'string' ? after.driverId.trim() : '';
  if (!driverId) return;

  const commissionDeducted = Number(after.commissionDeducted) || 0;
  if (commissionDeducted <= 0) return;
  if (after.commissionRefunded === true) return;

  const bookingRef = db.collection('bookings').doc(bookingId);
  const creditRef = db.collection('driverCredits').doc(driverId);

  await db.runTransaction(async (tx) => {
    const bookingSnap = await tx.get(bookingRef);
    if (!bookingSnap.exists) return;
    const data = bookingSnap.data() || {};
    if (data.cancelledBy !== 'client') return;
    if (data.commissionRefunded === true) return;

    const amount = Number(data.commissionDeducted) || 0;
    if (amount <= 0) return;

    const chargedFromWithdrawable = Math.min(
      Math.max(Number(data.commissionChargedFromWithdrawable) || 0, 0),
      amount,
    );
    const balanceToRestore = amount - chargedFromWithdrawable;

    const creditSnap = await tx.get(creditRef);
    const creditData = creditSnap.data() || {};
    const balance = Number(creditData.balance) || 0;
    const withdrawable = Number(creditData.withdrawableEarnings) || 0;
    const newBalance = balance + balanceToRestore;
    const newWithdrawable = withdrawable + chargedFromWithdrawable;

    tx.set(
      creditRef,
      {
        driverId,
        balance: newBalance,
        withdrawableEarnings: newWithdrawable,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    const txRef = db.collection('transactions').doc();
    const txPayload = {
      driverId,
      bookingId,
      type: 'commission_refund',
      amount,
      status: 'completed',
      description: 'Remboursement commission après annulation client (serveur)',
      balanceBefore: balance,
      balanceAfter: newBalance,
      withdrawableBefore: withdrawable,
      withdrawableAfter: newWithdrawable,
      source: 'cloud_function',
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (chargedFromWithdrawable > 0) {
      txPayload.withdrawableRestored = chargedFromWithdrawable;
    }
    tx.set(txRef, txPayload);

    tx.update(bookingRef, {
      commissionRefunded: true,
      commissionRefundedAt: admin.firestore.FieldValue.serverTimestamp(),
      commissionRefundedAmount: amount,
      commissionRetainedAmount: 0,
    });
  });

  console.log(`Commission refunded on client cancel for booking ${bookingId}`);
}

exports.notifyClientOnBookingUpdate = functions.firestore
  .document('bookings/{bookingId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data() || {};
    const after = change.after.data() || {};
    const bookingId = context.params.bookingId;
    const db = admin.firestore();

    // Filet de sécurité : remboursement commission (idempotent).
    // Branché ici car un nouveau trigger Gen1 sur eur3 n'est plus déployable.
    try {
      await refundDriverCommissionOnClientCancel(db, bookingId, before, after);
    } catch (err) {
      console.error(`refundDriverCommissionOnClientCancel ${bookingId}:`, err);
    }

    let clientPhone = after.clientPhone || after.clientId || '';
    if (!clientPhone) {
      console.log('Booking sans clientPhone/clientId, skip');
      return null;
    }

    const driverName = after.driverName || 'Votre chauffeur';
    const pickupAddress = after.pickupAddress || 'Votre course';

    const prevRideStatus = before.rideStatus || '';
    const newRideStatus = after.rideStatus || '';
    const prevStatus = before.status || '';
    const newStatus = after.status || '';
    const prevDriverId = String(before.driverId || '').trim();
    const newDriverId = String(after.driverId || '').trim();

    // Réattribution admin : même course, autre chauffeur (avant départ client)
    if (
      newDriverId &&
      prevDriverId &&
      newDriverId !== prevDriverId &&
      (newStatus === 'accepted' || newStatus === 'in_progress' || newStatus === 'pending')
    ) {
      await sendClientBookingNotification(
        db,
        clientPhone,
        bookingId,
        after,
        'Nouveau chauffeur assigné',
        `${driverName} prend maintenant en charge votre course.`,
        'driver_reassigned',
        'client_waiting',
      );
      return null;
    }

    // Chauffeur arrivé au pickup
    if (
      (newRideStatus === 'arrived' || newRideStatus === 'driver_arrived') &&
      prevRideStatus !== 'arrived' &&
      prevRideStatus !== 'driver_arrived'
    ) {
      await sendClientBookingNotification(
        db,
        clientPhone,
        bookingId,
        after,
        'Votre chauffeur est arrivé',
        `${driverName} est au point de prise en charge.`,
        'driver_arrived',
        'client_waiting',
      );
      return null;
    }

    // Course démarrée
    if (
      (newRideStatus === 'en_route' || newRideStatus === 'departed') &&
      prevRideStatus !== 'en_route' &&
      prevRideStatus !== 'departed'
    ) {
      await sendClientBookingNotification(
        db,
        clientPhone,
        bookingId,
        after,
        'Course démarrée',
        `${driverName} a démarré la course.`,
        'ride_started',
        'client_active_ride',
      );
      if (prevStatus === newStatus) return null;
    }

    // Chauffeur en route (approche) — sans changement de status
    if (
      newRideStatus === 'driver_approaching' &&
      prevRideStatus !== 'driver_approaching' &&
      prevStatus === newStatus &&
      newStatus === 'accepted'
    ) {
      await sendClientBookingNotification(
        db,
        clientPhone,
        bookingId,
        after,
        'Chauffeur en route',
        `${driverName} se dirige vers vous.`,
        'driver_en_route',
        'client_waiting',
      );
      return null;
    }

    // rideStatus destination
    if (newRideStatus === 'arrived_destination' && prevRideStatus !== 'arrived_destination') {
      if (newStatus !== 'completed') {
        await sendClientBookingNotification(
          db,
          clientPhone,
          bookingId,
          after,
          'Vous êtes arrivé à destination',
          'Merci d\'avoir utilisé Dréba VTC.',
          'arrived_destination',
          'client_active_ride',
        );
        return null;
      }
    }

    // Changement de status
    if (prevStatus === newStatus) return null;

    let title = '';
    let body = '';
    let screen = '';

    switch (newStatus) {
      case 'accepted':
        title = `${driverName} a accepté votre demande`;
        body = `Départ : ${pickupAddress}`;
        screen = 'client_waiting';
        break;
      case 'in_progress':
        title = 'Course en cours';
        body = 'Votre chauffeur a démarré la course.';
        screen = 'client_active_ride';
        break;
      case 'completed':
        title = 'Course terminée';
        body = 'Merci d\'avoir utilisé Dréba VTC.';
        screen = 'client_bookings';
        break;
      case 'cancelled':
        title = 'Course annulée';
        body = after.cancelReason || 'Votre réservation a été annulée.';
        screen = 'client_bookings';
        break;
      case 'rejected':
        title = 'Recherche en cours';
        body = 'Aucun chauffeur disponible pour le moment. Nous cherchons une solution.';
        screen = 'client_matching';
        break;
      default:
        return null;
    }

    await sendClientBookingNotification(
      db,
      clientPhone,
      bookingId,
      after,
      title,
      body,
      'booking_update',
      screen,
    );
    return null;
  });

/**
 * Déclenché à la création d'une notification client.
 * Envoie un push FCM si la notification n'a pas déjà été poussée.
 */
exports.notifyClientOnNotificationCreate = functions.firestore
  .document('clientNotifications/{clientId}/items/{itemId}')
  .onCreate(async (snap, context) => {
    const data = snap.data() || {};
    if (data.pushDelivered === true) return null;

    const db = admin.firestore();
    const clientId = context.params.clientId;
    const token = await resolveClientFcmToken(db, clientId);
    if (!token) {
      console.log(`No client token found for notification ${clientId}`);
      return null;
    }

    const title = String(data.title || 'Dréba VTC');
    const body = String(data.message || data.body || 'Nouvelle notification');
    const type = String(data.type || 'booking_update');
    const bookingId = data.bookingId ? String(data.bookingId) : '';
    const screen = (data.screen ? String(data.screen) : '') || fcmScreenForType(type, 'client');
    const urgency = String(data.urgency || fcmUrgencyForType(type));
    const notificationUid =
      String(data.notificationUid || notificationUidForType(type, { bookingId }) || '');

    try {
      await sendVtcPush({
        token,
        title,
        body,
        type,
        bookingId,
        screen,
        urgency,
        notificationUid,
        role: 'client',
        extraData: {
          notificationId: context.params.itemId,
          ...(data.campaignId ? { campaignId: String(data.campaignId) } : {}),
          ...(data.presentation ? { presentation: String(data.presentation) } : {}),
          ...(data.imageUrl ? { imageUrl: String(data.imageUrl) } : {}),
          ...(data.ctaLabel ? { ctaLabel: String(data.ctaLabel) } : {}),
          ...(data.ctaUrl ? { ctaUrl: String(data.ctaUrl) } : {}),
          ...(data.ctaScreen ? { ctaScreen: String(data.ctaScreen) } : {}),
          ...(data.threadId ? { threadId: String(data.threadId) } : {}),
        },
      });

      await snap.ref.set({
        pushDelivered: true,
        pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
      console.log(`Client push sent for ${clientId}/${context.params.itemId}`);
    } catch (err) {
      console.error('Client push dispatch error:', err);
    }

    return null;
  });

/**
 * Déclenché à la création d'une notification chauffeur.
 * Envoie un push FCM si la notification n'a pas déjà été poussée.
 */
exports.notifyDriverOnNotificationCreate = functions.firestore
  .document('driverNotifications/{driverId}/items/{itemId}')
  .onCreate(async (snap, context) => {
    const data = snap.data() || {};
    if (data.pushDelivered === true) return null;

    const db = admin.firestore();
    const driverId = context.params.driverId;
    const token = await resolveDriverFcmToken(db, driverId);
    if (!token) {
      console.log(`No driver token found for notification ${driverId}`);
      return null;
    }

    const title = String(data.title || 'Dréba VTC');
    const body = String(data.message || data.body || 'Nouvelle notification');
    const type = String(data.type || 'new_booking');
    const bookingId = data.bookingId ? String(data.bookingId) : '';
    const screen = (data.screen ? String(data.screen) : '') || fcmScreenForType(type, 'driver');
    const urgency = String(
      data.urgency ||
      (type === 'new_booking' ? 'critical' : fcmUrgencyForType(type)),
    );
    const notificationUid =
      String(data.notificationUid || notificationUidForType(type, { bookingId }) || '');

    try {
      await sendVtcPush({
        token,
        title,
        body,
        type,
        bookingId,
        screen,
        role: 'driver',
        urgency,
        notificationUid,
        extraData: {
          notificationId: context.params.itemId,
          ...(data.campaignId ? { campaignId: String(data.campaignId) } : {}),
          ...(data.presentation ? { presentation: String(data.presentation) } : {}),
          ...(data.imageUrl ? { imageUrl: String(data.imageUrl) } : {}),
          ...(data.ctaLabel ? { ctaLabel: String(data.ctaLabel) } : {}),
          ...(data.ctaUrl ? { ctaUrl: String(data.ctaUrl) } : {}),
          ...(data.ctaScreen ? { ctaScreen: String(data.ctaScreen) } : {}),
          ...(data.threadId ? { threadId: String(data.threadId) } : {}),
        },
      });

      await snap.ref.set({
        pushDelivered: true,
        pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
      console.log(`Driver push sent for ${driverId}/${context.params.itemId}`);
    } catch (err) {
      console.error('Driver push dispatch error:', err);
    }

    return null;
  });

/**
 * Déclenché à la mise à jour d'une demande de recharge client.
 * Notifie le client quand le statut change (approuvée, rejetée).
 */
exports.notifyClientOnRechargeUpdate = functions.firestore
  .document('rechargeRequests/{requestId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();
    const requestId = context.params.requestId;

    const prevStatus = before.status || '';
    const newStatus = after.status || '';
    if (prevStatus === newStatus || prevStatus === 'approved' || prevStatus === 'rejected') return null;

    const clientId = after.clientId || before.clientId;
    if (!clientId) {
      console.log('Recharge sans clientId, skip');
      return null;
    }

    const db = admin.firestore();
    const clientDoc = await db.collection('clients').doc(clientId).get();
    if (!clientDoc.exists) return null;

    const clientData = clientDoc.data();
    const clientPhone = clientData?.phone || clientId;
    const normalizedPhone = String(clientPhone).replace(/\s/g, '');
    const phoneE164 = normalizedPhone.startsWith('+') ? normalizedPhone : `+${normalizedPhone}`;

    const token = await resolveClientFcmToken(db, phoneE164);
    if (!token) {
      console.log(`No client token found for recharge ${clientId}`);
      return null;
    }

    const amount = after.amount || 0;
    const method = after.method || 'mobile_money';
    const reason = after.rejectionReason || '';

    let title = '';
    let body = '';
    const type = newStatus === 'approved' ? 'recharge_approved' : 'recharge_rejected';
    const notificationUid = notificationUidForType(type, { entityId: requestId });
    const screen = 'client_bookings';

    if (newStatus === 'approved') {
      title = 'Recharge approuvée';
      body = `Votre recharge de ${amount.toString()} FCFA par ${method} a été approuvée. Votre portefeuille a été crédité.`;
    } else if (newStatus === 'rejected') {
      title = 'Recharge rejetée';
      body = `Votre recharge de ${amount.toString()} FCFA par ${method} a été rejetée.${reason ? ' Raison: ' + reason : ''}`;
    } else {
      return null;
    }

    try {
      await sendVtcPush({
        token,
        title,
        body,
        type,
        screen,
        urgency: 'normal',
        notificationUid,
        role: 'client',
        extraData: {
          requestId,
          status: newStatus,
        },
      });

      // Créer aussi une notification dans clientNotifications pour l'historique
      await writeInboxNotification({
        db,
        collectionName: 'clientNotifications',
        recipientId: phoneE164,
        item: {
          title,
          message: body,
          type,
          requestId,
          screen,
          urgency: 'normal',
          notificationUid,
          amount,
          method,
          isRead: false,
          pushDelivered: true,
          pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      });

      console.log(`Sent client recharge notification for ${requestId} status ${newStatus}`);
    } catch (err) {
      console.error('FCM client recharge send error:', err);
    }

    return null;
  });

/**
 * Déclenché à la mise à jour d'une demande de recharge chauffeur.
 * Notifie le chauffeur quand le statut change (approuvée, rejetée).
 */
exports.notifyDriverOnRechargeUpdate = functions.firestore
  .document('driverRechargeRequests/{requestId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();
    const requestId = context.params.requestId;

    const prevStatus = before.status || '';
    const newStatus = after.status || '';
    if (prevStatus === newStatus || prevStatus === 'approved' || prevStatus === 'rejected') return null;

    const driverId = after.driverId || before.driverId;
    if (!driverId) {
      console.log('Recharge sans driverId, skip');
      return null;
    }

    const db = admin.firestore();
    const token = await resolveDriverFcmToken(db, driverId);
    if (!token) {
      console.log(`No driver token found for recharge ${driverId}`);
      return null;
    }

    const amount = after.amount || 0;
    const method = after.method || 'mobile_money';
    const reason = after.rejectionReason || '';

    let title = '';
    let body = '';
    const type = newStatus === 'approved' ? 'recharge_approved' : 'recharge_rejected';
    const notificationUid = notificationUidForType(type, { entityId: requestId });
    const screen = 'driver_history';

    if (newStatus === 'approved') {
      title = 'Recharge approuvée';
      body = `Votre recharge de ${amount.toString()} FCFA par ${method} a été approuvée. Votre compte a été crédité.`;
    } else if (newStatus === 'rejected') {
      title = 'Recharge rejetée';
      body = `Votre recharge de ${amount.toString()} FCFA par ${method} a été rejetée.${reason ? ' Raison: ' + reason : ''}`;
    } else {
      return null;
    }

    try {
      await sendVtcPush({
        token,
        title,
        body,
        type,
        screen,
        urgency: 'normal',
        notificationUid,
        role: 'driver',
        extraData: {
          requestId,
          status: newStatus,
        },
      });

      // Créer aussi une notification dans driverNotifications pour l'historique
      await writeInboxNotification({
        db,
        collectionName: 'driverNotifications',
        recipientId: driverId,
        item: {
          title,
          message: body,
          type,
          requestId,
          screen,
          urgency: 'normal',
          notificationUid,
          amount,
          method,
          isRead: false,
          pushDelivered: true,
          pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      });

      console.log(`Sent driver recharge notification for ${requestId} status ${newStatus}`);
    } catch (err) {
      console.error('FCM driver recharge send error:', err);
    }

    return null;
  });

/**
 * Déclenché à la création d'une notification admin.
 * Envoie un push FCM si la notification n'a pas déjà été poussée.
 * Note: L'admin doit avoir un token FCM enregistré dans adminSettings/adminFcmTokens
 */
exports.notifyAdminOnNotificationCreate = functions.firestore
  .document('adminNotifications/{notificationId}')
  .onCreate(async (snap, context) => {
    const data = snap.data() || {};
    if (data.pushDelivered === true) return null;

    const db = admin.firestore();
    
    // Récupérer tous les tokens FCM admin
    const adminTokensDoc = await db.collection('adminSettings').doc('adminFcmTokens').get();
    if (!adminTokensDoc.exists) {
      console.log('No admin FCM tokens configured');
      return null;
    }

    const tokensData = adminTokensDoc.data() || {};
    const fromList = Array.isArray(tokensData.tokens) ? tokensData.tokens : [];
    const fromDevices = Array.isArray(tokensData.devices)
      ? tokensData.devices.map((d) => (d && d.token) || '')
      : [];
    const adminTokens = [...new Set(
      [...fromList, ...fromDevices]
        .map((t) => (typeof t === 'string' ? t : (t && t.token) || ''))
        .map((t) => String(t || '').trim())
        .filter(Boolean),
    )];
    
    if (adminTokens.length === 0) {
      console.log('No admin FCM tokens found');
      return null;
    }

    const title = String(data.title || data.type || 'Dréba VTC Admin');
    const body = String(data.message || data.reason || 'Nouvelle notification admin');
    const type = String(data.type || 'admin_notification');
    const priority = data.priority || 'medium';

    const adminUrgency =
      priority === 'critical' ? 'critical' : (priority === 'high' ? 'high' : 'normal');

    const messages = adminTokens.map((token) => buildVtcPushMessage({
      token,
      title,
      body,
      type,
      urgency: adminUrgency,
      extraData: {
        notificationId: context.params.notificationId,
        priority,
        ...(data.bookingId ? { bookingId: String(data.bookingId) } : {}),
        ...(data.driverId ? { driverId: String(data.driverId) } : {}),
        ...(data.clientId ? { clientId: String(data.clientId) } : {}),
        ...(data.disputeId ? { disputeId: String(data.disputeId) } : {}),
        ...(data.alertId ? { alertId: String(data.alertId) } : {}),
        ...(data.threadId ? { threadId: String(data.threadId) } : {}),
        ...(data.userId ? { userId: String(data.userId) } : {}),
        ...(data.type === 'support_chat' ? { screen: 'support' } : {}),
      },
    }));

    try {
      const response = await admin.messaging().sendEach(messages);
      console.log(`Sent ${response.successCount}/${messages.length} admin push notifications`);

      const invalid = [];
      (response.responses || []).forEach((res, index) => {
        if (res.success) return;
        const code = String((res.error && (res.error.code || res.error.errorInfo?.code)) || '');
        if (
          code.includes('registration-token-not-registered') ||
          code.includes('invalid-registration-token')
        ) {
          invalid.push(adminTokens[index]);
        }
      });
      if (invalid.length) {
        const drop = new Set(invalid);
        const remainingTokens = adminTokens.filter((t) => !drop.has(t));
        const remainingDevices = (Array.isArray(tokensData.devices) ? tokensData.devices : [])
          .filter((d) => d && d.token && !drop.has(d.token));
        await adminTokensDoc.ref.set({
          tokens: remainingTokens,
          devices: remainingDevices,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        console.log(`Pruned ${invalid.length} invalid admin FCM token(s)`);
      }

      // Marquer comme envoyé
      await snap.ref.set({
        pushDelivered: true,
        pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
    } catch (err) {
      console.error('Admin push dispatch error:', err);
    }

    return null;
  });

/**
 * Déclenché à la mise à jour d'un retrait chauffeur.
 * 1) Règle le wallet de façon idempotente (hold / débit / restauration)
 * 2) Notifie le chauffeur (approuvé, rejeté, complété)
 */
exports.notifyDriverOnWithdrawalUpdate = functions.firestore
  .document('driverWithdrawals/{withdrawalId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data() || {};
    const after = change.after.data() || {};
    const withdrawalId = context.params.withdrawalId;

    const prevStatus = before.status || '';
    const newStatus = after.status || '';
    if (prevStatus === newStatus) return null;

    const driverId = after.driverId || before.driverId;
    if (!driverId) {
      console.log('Withdrawal sans driverId, skip');
      return null;
    }

    const db = admin.firestore();
    const withdrawalRef = db.collection('driverWithdrawals').doc(withdrawalId);
    const creditRef = db.collection('driverCredits').doc(driverId);
    const amount = Number(after.amount) || 0;

    // --- Règlement wallet (idempotent) ---
    try {
      await db.runTransaction(async (tx) => {
        const wSnap = await tx.get(withdrawalRef);
        if (!wSnap.exists) return;
        const w = wSnap.data() || {};
        if (w.walletSettled === true) return;

        const status = w.status || '';
        const deducted = Number(w.eligibleEarningsDeducted) || 0;
        const cSnap = await tx.get(creditRef);
        const c = cSnap.data() || {};
        const withdrawable = Number(c.withdrawableEarnings) || 0;
        const linkedTxId = typeof w.transactionId === 'string' ? w.transactionId : '';

        const markTxStatus = (statusValue) => {
          if (!linkedTxId) return;
          tx.set(
            db.collection('transactions').doc(linkedTxId),
            {
              status: statusValue,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
        };

        // Approbation / complétion
        if (
          (status === 'approved' || status === 'completed') &&
          prevStatus === 'pending'
        ) {
          if (deducted > 0 || w.walletHoldApplied === true) {
            // Hold déjà appliqué à la demande : ne pas re-débiter.
            tx.update(withdrawalRef, {
              walletSettled: true,
              walletSettledAt: admin.firestore.FieldValue.serverTimestamp(),
              settlementMode: 'hold_on_request',
              eligibleEarningsDeducted: deducted > 0 ? deducted : amount,
            });
            markTxStatus(status === 'completed' ? 'completed' : 'approved');
            return;
          }

          // Legacy pending sans hold : débiter maintenant (une seule fois).
          if (amount > withdrawable + 0.01) {
            tx.update(withdrawalRef, {
              settlementError: 'INSUFFICIENT_WITHDRAWABLE',
              settlementErrorAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            console.error(
              `Withdrawal ${withdrawalId}: solde gains insuffisant (${withdrawable} < ${amount})`,
            );
            return;
          }
          tx.set(
            creditRef,
            {
              driverId,
              withdrawableEarnings: withdrawable - amount,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
          tx.update(withdrawalRef, {
            walletSettled: true,
            walletSettledAt: admin.firestore.FieldValue.serverTimestamp(),
            settlementMode: 'debit_on_approve',
            eligibleEarningsDeducted: amount,
            walletHoldApplied: true,
          });
          markTxStatus(status === 'completed' ? 'completed' : 'approved');
          return;
        }

        // Rejet / annulation : restaurer le hold si présent
        if (
          (status === 'rejected' || status === 'cancelled') &&
          prevStatus === 'pending'
        ) {
          if (w.walletRestored === true) {
            tx.update(withdrawalRef, {
              walletSettled: true,
              walletSettledAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            return;
          }
          const toRestore = deducted > 0 ? deducted : 0;
          if (toRestore > 0) {
            tx.set(
              creditRef,
              {
                driverId,
                withdrawableEarnings: withdrawable + toRestore,
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
              },
              { merge: true },
            );
          }
          tx.update(withdrawalRef, {
            walletSettled: true,
            walletRestored: true,
            walletSettledAt: admin.firestore.FieldValue.serverTimestamp(),
            settlementMode: 'restore_on_reject',
          });
          markTxStatus(status);
        }
      });
    } catch (err) {
      console.error('Withdrawal wallet settlement error:', err);
    }

    const token = await resolveDriverFcmToken(db, driverId);
    if (!token) {
      console.log(`No driver token found for withdrawal ${driverId}`);
      return null;
    }

    const reason = after.rejectionReason || '';

    let title = '';
    let body = '';
    const type = 'withdrawal_update';
    const notificationUid = notificationUidForType(type, { entityId: withdrawalId });
    const screen = 'driver_history';

    switch (newStatus) {
      case 'approved':
        title = 'Retrait approuvé';
        body = `Votre demande de retrait de ${amount.toString()} FCFA a été approuvée. Le montant sera transféré sous peu.`;
        break;
      case 'rejected':
        title = 'Retrait rejeté';
        body = `Votre demande de retrait de ${amount.toString()} FCFA a été rejetée.${reason ? ' Raison: ' + reason : ''}`;
        break;
      case 'completed':
        title = 'Retrait complété';
        body = `Votre retrait de ${amount.toString()} FCFA a été complété.`;
        break;
      default:
        return null;
    }

    try {
      await sendVtcPush({
        token,
        title,
        body,
        type,
        screen,
        urgency: 'normal',
        notificationUid,
        role: 'driver',
        extraData: {
          withdrawalId,
          status: newStatus,
        },
      });

      await writeInboxNotification({
        db,
        collectionName: 'driverNotifications',
        recipientId: driverId,
        item: {
          title,
          message: body,
          type,
          withdrawalId,
          screen,
          urgency: 'normal',
          notificationUid,
          status: newStatus,
          amount,
          isRead: false,
          pushDelivered: true,
          pushDeliveredAt: admin.firestore.FieldValue.serverTimestamp(),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      });

      console.log(`Sent driver withdrawal notification for ${withdrawalId} status ${newStatus}`);
    } catch (err) {
      console.error('FCM driver withdrawal send error:', err);
    }

    return null;
  });

/**
 * Campagnes admin (inbox / push / WhatsApp).
 * Callables HTTPS uniquement — pas de nouveau trigger Firestore Gen1.
 */
const messagingCampaigns = require('./messaging_campaigns');
Object.assign(exports, messagingCampaigns.bindExports({
  writeInboxNotification,
  sendVtcPush,
  resolveClientFcmToken,
  resolveDriverFcmToken,
}));
