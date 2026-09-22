/**
 * Campagnes admin → inbox app, push FCM, WhatsApp.
 * Pas de nouveau trigger Firestore (quota Gen1 eur3) : HTTPS callables uniquement.
 */

const admin = require('firebase-admin');
const functions = require('firebase-functions');
const {
  toWhatsAppTo,
  toE164,
  buildWaMeUrl,
  buildWhatsAppPayload,
  resolveWhatsAppConfig,
  publicWhatsAppStatus,
  sendWhatsAppCloudMessage,
} = require('./whatsapp');

const COLLECTION = 'messagingCampaigns';
const GROWTH_COLLECTION = 'growthCampaigns';
const DEFAULT_COUNTRY_CODE = '227';
const BATCH_SIZE = 80;
const FCM_CHUNK = 80;
const INBOX_WRITE_CHUNK = 20;
const WA_DELAY_MS = 180;

const KINDS = new Set(['announcement', 'promo', 'info', 'alert', 'message']);
const TARGETS = new Set([
  'all',
  'clients',
  'drivers',
  'online_drivers',
  'approved_drivers',
  'inactive_clients',
  'custom_phones',
  'selected',
]);

function requireAuth(context) {
  if (!context || !context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'Authentification requise.');
  }
}

function clip(value, max) {
  return String(value || '').trim().slice(0, max);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function nowTs() {
  return admin.firestore.FieldValue.serverTimestamp();
}

function digitsOnly(raw) {
  return String(raw || '').replace(/\D/g, '');
}

function normalizePhoneE164(raw) {
  const e164 = toE164(raw);
  if (e164) return e164;
  const compact = String(raw || '').trim();
  return compact || null;
}

function local8(raw) {
  const digits = digitsOnly(raw);
  if (digits.length === 8) return digits;
  if (digits.length === 11 && digits.startsWith(DEFAULT_COUNTRY_CODE)) return digits.slice(3);
  if (digits.length > 8) return digits.slice(-8);
  return digits || '';
}

function inboxTypeForKind(kind) {
  switch (String(kind || '').toLowerCase()) {
    case 'promo':
      return 'promo';
    case 'alert':
      return 'alert';
    case 'info':
      return 'info';
    case 'message':
      return 'admin_message';
    default:
      return 'announcement';
  }
}

function urgencyForKind(kind) {
  return kind === 'alert' || kind === 'announcement' ? 'high' : 'normal';
}

function defaultScreenFor(kind, role) {
  if (role === 'driver') return 'driver_home';
  if (kind === 'promo') return 'client_home';
  return 'client_home';
}

function parseChannels(raw) {
  const src = raw && typeof raw === 'object' ? raw : {};
  return {
    inbox: src.inbox !== false,
    push: src.push !== false,
    inAppModal: src.inAppModal === true,
    whatsapp: src.whatsapp === true,
  };
}

function parseAudience(raw) {
  const src = raw && typeof raw === 'object' ? raw : {};
  let target = String(src.target || 'all').trim().toLowerCase();
  if (!TARGETS.has(target)) target = 'all';
  const phones = Array.isArray(src.phones) ? src.phones : [];
  const selected = Array.isArray(src.selected) ? src.selected : [];
  return {
    target,
    neighborhood: clip(src.neighborhood, 80).toLowerCase(),
    inactiveDays: Math.max(0, parseInt(src.inactiveDays, 10) || 30),
    phones: phones.map((p) => String(p || '').trim()).filter(Boolean).slice(0, 2000),
    selected: selected.slice(0, 2000).map((row) => ({
      role: row && row.role === 'driver' ? 'driver' : 'client',
      id: clip(row && (row.id || row.userId || row.driverId || row.clientId), 128),
      phone: clip(row && row.phone, 32),
      name: clip(row && row.name, 80),
    })),
  };
}

function parseCampaignInput(data) {
  const src = data && typeof data === 'object' ? data : {};
  let kind = String(src.kind || 'announcement').trim().toLowerCase();
  if (!KINDS.has(kind)) kind = 'announcement';
  const title = clip(src.title, 80);
  const body = clip(src.body || src.message, 2000);
  if (!title) {
    throw new functions.https.HttpsError('invalid-argument', 'Le titre est requis.');
  }
  if (!body) {
    throw new functions.https.HttpsError('invalid-argument', 'Le message est requis.');
  }
  const channels = parseChannels(src.channels);
  if (!channels.inbox && !channels.push && !channels.inAppModal && !channels.whatsapp) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'Choisissez au moins un canal (inbox, push, modal ou WhatsApp).',
    );
  }
  return {
    campaignId: clip(src.campaignId, 80),
    title,
    body,
    kind,
    imageUrl: clip(src.imageUrl, 500),
    ctaLabel: clip(src.ctaLabel, 40),
    ctaUrl: clip(src.ctaUrl, 500),
    ctaScreen: clip(src.ctaScreen, 64),
    channels,
    audience: parseAudience(src.audience),
    whatsapp: {
      mode: src.whatsapp && src.whatsapp.mode === 'template' ? 'template' : 'session',
      templateName: clip(src.whatsapp && src.whatsapp.templateName, 80),
      templateLanguage: clip(src.whatsapp && src.whatsapp.templateLanguage, 12) || 'fr',
      templateParams: Array.isArray(src.whatsapp && src.whatsapp.templateParams)
        ? src.whatsapp.templateParams.map((p) => clip(p, 200)).slice(0, 8)
        : [],
    },
    presentation: channels.inAppModal ? 'modal' : 'toast',
    scheduledAtMs: src.scheduledAtMs ? Number(src.scheduledAtMs) : 0,
    createdBy: clip(src.createdBy, 80),
    ongoing: src.ongoing === true,
  };
}

function recipientKey(role, id, phone) {
  const ident = String(id || phone || '').trim();
  return `${role}:${ident}`.slice(0, 180);
}

function isBlocked(data) {
  return data.isBlocked === true || data.blocked === true || data.isDeleted === true || data.active === false;
}

function lastActivityMs(data) {
  const candidates = [
    data.lastRideAt,
    data.lastBookingAt,
    data.lastActiveAt,
    data.updatedAt,
    data.createdAt,
  ];
  for (const c of candidates) {
    if (!c) continue;
    if (typeof c.toMillis === 'function') return c.toMillis();
    if (c instanceof Date) return c.getTime();
    const n = Date.parse(c);
    if (Number.isFinite(n)) return n;
  }
  return 0;
}

function matchesNeighborhood(data, neighborhood) {
  if (!neighborhood) return true;
  const hay = [
    data.neighborhood,
    data.city,
    data.zone,
    data.lastPickupAddress,
    data.lastDestination,
    data.address,
  ]
    .map((v) => String(v || '').toLowerCase())
    .join(' ');
  return hay.includes(neighborhood);
}

function clientRecipient(doc) {
  const data = doc.data() || {};
  if (isBlocked(data)) return null;
  const phone = normalizePhoneE164(data.phone || data.clientPhone || doc.id);
  const id = String(data.clientId || doc.id || '').trim();
  if (!phone && !id) return null;
  return {
    role: 'client',
    id: id || local8(phone) || phone,
    phone: phone || '',
    name: clip(`${data.firstName || ''} ${data.lastName || ''}`.trim() || data.name || '', 80),
    key: recipientKey('client', id || phone, phone),
  };
}

function driverRecipient(doc, { onlineOnly, approvedOnly }) {
  const data = doc.data() || {};
  if (isBlocked(data)) return null;
  if (onlineOnly && data.isOnline !== true && data.status !== 'online') return null;
  if (approvedOnly) {
    const status = String(data.status || '').toLowerCase();
    if (status && !['approved', 'active'].includes(status)) return null;
  }
  const id = String(data.driverId || doc.id || '').trim();
  const phone = normalizePhoneE164(data.phone || '');
  if (!id && !phone) return null;
  return {
    role: 'driver',
    id: id || phone,
    phone: phone || '',
    name: clip(`${data.firstName || ''} ${data.lastName || ''}`.trim() || data.name || '', 80),
    key: recipientKey('driver', id || phone, phone),
  };
}

async function scanCollection(db, name, mapper) {
  const out = [];
  let cursor = null;
  while (true) {
    let query = db.collection(name).orderBy(admin.firestore.FieldPath.documentId()).limit(400);
    if (cursor) query = query.startAfter(cursor);
    const snap = await query.get();
    if (snap.empty) break;
    snap.docs.forEach((doc) => {
      const rec = mapper(doc);
      if (rec) out.push(rec);
    });
    cursor = snap.docs[snap.docs.length - 1];
    if (snap.size < 400) break;
  }
  return out;
}

function dedupeRecipients(list) {
  const map = new Map();
  list.forEach((r) => {
    if (!r || !r.key) return;
    if (!map.has(r.key)) map.set(r.key, r);
  });
  return Array.from(map.values());
}

async function resolveAudience(db, audience) {
  const target = audience.target;
  let list = [];

  if (target === 'selected') {
    list = audience.selected
      .map((row) => {
        const phone = normalizePhoneE164(row.phone) || '';
        const id = row.id || local8(phone) || phone;
        if (!id && !phone) return null;
        return {
          role: row.role,
          id,
          phone,
          name: row.name || '',
          key: recipientKey(row.role, id, phone),
        };
      })
      .filter(Boolean);
    return dedupeRecipients(list);
  }

  if (target === 'custom_phones') {
    list = audience.phones
      .map((p) => {
        const phone = normalizePhoneE164(p);
        if (!phone) return null;
        return {
          role: 'client',
          id: local8(phone) || phone,
          phone,
          name: '',
          key: recipientKey('client', phone, phone),
        };
      })
      .filter(Boolean);
    return dedupeRecipients(list);
  }

  const wantClients = ['all', 'clients', 'inactive_clients'].includes(target);
  const wantDrivers = ['all', 'drivers', 'online_drivers', 'approved_drivers'].includes(target);

  if (wantClients) {
    const inactiveCutoff = target === 'inactive_clients'
      ? Date.now() - audience.inactiveDays * 24 * 60 * 60 * 1000
      : 0;
    const clients = await scanCollection(db, 'clients', (doc) => {
      const rec = clientRecipient(doc);
      if (!rec) return null;
      const data = doc.data() || {};
      if (!matchesNeighborhood(data, audience.neighborhood)) return null;
      if (inactiveCutoff) {
        const last = lastActivityMs(data);
        if (last && last > inactiveCutoff) return null;
      }
      return rec;
    });
    list = list.concat(clients);
  }

  if (wantDrivers) {
    const drivers = await scanCollection(db, 'drivers', (doc) =>
      driverRecipient(doc, {
        onlineOnly: target === 'online_drivers',
        approvedOnly: target === 'approved_drivers' || target === 'all' || target === 'drivers',
      }),
    );
    list = list.concat(drivers);
  }

  return dedupeRecipients(list);
}

function buildInboxItem(campaign, role) {
  const type = inboxTypeForKind(campaign.kind);
  const screen = campaign.ctaScreen || defaultScreenFor(campaign.kind, role);
  const expiresAt = new Date(Date.now() + 14 * 24 * 60 * 60 * 1000);
  return {
    title: campaign.title,
    message: campaign.body,
    type,
    urgency: urgencyForKind(campaign.kind),
    screen,
    campaignId: campaign.id || campaign.campaignId || '',
    notificationUid: `campaign:${campaign.id || campaign.campaignId}`,
    imageUrl: campaign.imageUrl || '',
    ctaLabel: campaign.ctaLabel || '',
    ctaUrl: campaign.ctaUrl || '',
    ctaScreen: screen,
    presentation: campaign.presentation || (campaign.channels && campaign.channels.inAppModal ? 'modal' : 'toast'),
    kind: campaign.kind,
    isRead: false,
    createdAt: nowTs(),
    expiresAt: admin.firestore.Timestamp.fromDate(expiresAt),
  };
}

function buildPushExtra(campaign, role, inboxItem) {
  return {
    campaignId: String(campaign.id || campaign.campaignId || ''),
    kind: String(campaign.kind || ''),
    presentation: String(inboxItem.presentation || ''),
    imageUrl: String(campaign.imageUrl || ''),
    ctaLabel: String(campaign.ctaLabel || ''),
    ctaUrl: String(campaign.ctaUrl || ''),
    ctaScreen: String(inboxItem.screen || ''),
    role: String(role || ''),
  };
}

async function writeInboxForRecipient(db, helpers, campaign, recipient, item, pushDelivered) {
  const collectionName = recipient.role === 'driver' ? 'driverNotifications' : 'clientNotifications';
  const keys = new Set();
  if (recipient.id) keys.add(String(recipient.id));
  if (recipient.phone) {
    keys.add(recipient.phone);
    keys.add(digitsOnly(recipient.phone));
    const eight = local8(recipient.phone);
    if (eight) keys.add(eight);
  }
  const payload = {
    ...item,
    pushDelivered: pushDelivered === true,
    ...(pushDelivered === true ? { pushDeliveredAt: nowTs() } : {}),
  };
  for (const key of keys) {
    if (!key) continue;
    await helpers.writeInboxNotification({
      db,
      collectionName,
      recipientId: key,
      item: payload,
    });
  }
}

async function sendPushForRecipient(db, helpers, campaign, recipient, item) {
  const token = recipient.role === 'driver'
    ? await helpers.resolveDriverFcmToken(db, recipient.id)
    : await helpers.resolveClientFcmToken(db, recipient.phone || recipient.id);
  if (!token) return { ok: false, reason: 'no_token' };
  try {
    await helpers.sendVtcPush({
      token,
      title: campaign.title,
      body: campaign.body,
      type: item.type,
      screen: item.screen,
      urgency: item.urgency,
      role: recipient.role,
      notificationUid: item.notificationUid,
      extraData: buildPushExtra(campaign, recipient.role, item),
    });
    return { ok: true };
  } catch (err) {
    return { ok: false, reason: String(err && err.message ? err.message : err).slice(0, 180) };
  }
}

async function sendWhatsAppForRecipient(config, campaign, recipient) {
  if (!recipient.phone && !recipient.id) {
    return { ok: false, reason: 'no_phone', waMe: null };
  }
  const to = toWhatsAppTo(recipient.phone || recipient.id);
  const text = `${campaign.title}\n\n${campaign.body}${campaign.ctaUrl ? `\n\n${campaign.ctaUrl}` : ''}`;
  const waMe = buildWaMeUrl(to || recipient.phone, text);
  if (!config || !config.configured || !config.enabled) {
    return { ok: false, reason: 'whatsapp_not_configured', waMe, skippedApi: true };
  }
  try {
    const payload = buildWhatsAppPayload({
      to,
      text,
      mode: campaign.whatsapp && campaign.whatsapp.mode,
      templateName: (campaign.whatsapp && campaign.whatsapp.templateName) || config.defaultTemplate,
      templateLanguage: (campaign.whatsapp && campaign.whatsapp.templateLanguage) || config.defaultLanguage,
      templateParams: (campaign.whatsapp && campaign.whatsapp.templateParams) || [campaign.title, campaign.body],
    });
    const result = await sendWhatsAppCloudMessage({
      token: config.accessToken,
      phoneNumberId: config.phoneNumberId,
      graphVersion: config.graphVersion,
      payload,
    });
    return { ok: true, messageId: result.messageId, waMe };
  } catch (err) {
    return {
      ok: false,
      reason: String(err && err.message ? err.message : err).slice(0, 220),
      waMe,
    };
  }
}

async function persistRecipients(db, campaignId, recipients) {
  for (let i = 0; i < recipients.length; i += 400) {
    const chunk = recipients.slice(i, i + 400);
    const batch = db.batch();
    chunk.forEach((r) => {
      const ref = db.collection(COLLECTION).doc(campaignId).collection('recipients').doc(r.key);
      batch.set(ref, {
        role: r.role,
        userId: r.id || '',
        phone: r.phone || '',
        name: r.name || '',
        processed: false,
        createdAt: nowTs(),
      }, { merge: true });
    });
    await batch.commit();
  }
}

async function maybeWriteGrowthCampaign(db, campaign) {
  if (!campaign.ongoing) return;
  if (!['all', 'clients', 'inactive_clients'].includes(campaign.audience.target)) return;
  await db.collection(GROWTH_COLLECTION).doc(campaign.id).set({
    title: campaign.title,
    body: campaign.body,
    audience: campaign.audience.neighborhood ? 'neighborhood' : 'all',
    neighborhood: campaign.audience.neighborhood || '',
    status: 'active',
    sourceCampaignId: campaign.id,
    kind: campaign.kind,
    updatedAt: nowTs(),
    createdAt: nowTs(),
  }, { merge: true });
}

function emptyStats() {
  return {
    audienceCount: 0,
    processed: 0,
    inboxWritten: 0,
    pushSent: 0,
    pushFailed: 0,
    pushSkipped: 0,
    whatsappSent: 0,
    whatsappFailed: 0,
    whatsappSkipped: 0,
    opened: 0,
    clicked: 0,
  };
}

async function processRecipientChunk({ db, helpers, campaign, recipients, config }) {
  const stats = {
    processed: 0,
    inboxWritten: 0,
    pushSent: 0,
    pushFailed: 0,
    pushSkipped: 0,
    whatsappSent: 0,
    whatsappFailed: 0,
    whatsappSkipped: 0,
  };
  const channels = campaign.channels || parseChannels(campaign.channels);
  const writeInbox = channels.inbox || channels.inAppModal || channels.push;
  const sendPush = channels.push === true;
  const sendWa = channels.whatsapp === true;

  for (let i = 0; i < recipients.length; i += INBOX_WRITE_CHUNK) {
    const slice = recipients.slice(i, i + INBOX_WRITE_CHUNK);
    const prepared = await Promise.all(slice.map(async (recipient) => {
      const recRef = db.collection(COLLECTION).doc(campaign.id)
        .collection('recipients').doc(recipient.key);
      const item = buildInboxItem(campaign, recipient.role);
      const result = {
        processed: true,
        processedAt: nowTs(),
        inbox: false,
        push: 'skipped',
        whatsapp: 'skipped',
        waMeUrl: '',
        error: '',
      };

      if (writeInbox) {
        try {
          // Toujours marquer pushDelivered pour éviter un double envoi via le trigger inbox.
          await writeInboxForRecipient(db, helpers, campaign, recipient, item, true);
          result.inbox = true;
          stats.inboxWritten += 1;
        } catch (err) {
          result.error = String(err && err.message ? err.message : err).slice(0, 180);
        }
      }

      if (sendPush) {
        const push = await sendPushForRecipient(db, helpers, campaign, recipient, item);
        if (push.ok) {
          result.push = 'sent';
          stats.pushSent += 1;
        } else {
          result.push = 'failed';
          result.error = result.error || push.reason || '';
          if (push.reason === 'no_token') stats.pushSkipped += 1;
          else stats.pushFailed += 1;
        }
      } else {
        stats.pushSkipped += 1;
      }

      return { recipient, recRef, result };
    }));

    for (const row of prepared) {
      if (sendWa) {
        const wa = await sendWhatsAppForRecipient(config, campaign, row.recipient);
        row.result.waMeUrl = wa.waMe || '';
        if (wa.ok) {
          row.result.whatsapp = 'sent';
          stats.whatsappSent += 1;
        } else if (wa.skippedApi) {
          row.result.whatsapp = 'click_to_chat';
          stats.whatsappSkipped += 1;
        } else {
          row.result.whatsapp = 'failed';
          row.result.error = row.result.error || wa.reason || '';
          stats.whatsappFailed += 1;
        }
        await sleep(WA_DELAY_MS);
      }
      stats.processed += 1;
      await row.recRef.set(row.result, { merge: true });
    }
  }

  return stats;
}

function mergeStats(base, delta) {
  const out = { ...emptyStats(), ...(base || {}) };
  Object.keys(delta || {}).forEach((k) => {
    out[k] = Number(out[k] || 0) + Number(delta[k] || 0);
  });
  return out;
}

async function loadCampaign(db, campaignId) {
  const snap = await db.collection(COLLECTION).doc(campaignId).get();
  if (!snap.exists) {
    throw new functions.https.HttpsError('not-found', 'Campagne introuvable.');
  }
  return { id: snap.id, ...snap.data() };
}

async function processBatch(data, context, helpers) {
  requireAuth(context);
  const campaignId = clip(data && data.campaignId, 80);
  if (!campaignId) {
    throw new functions.https.HttpsError('invalid-argument', 'campaignId manquant.');
  }
  const db = admin.firestore();
  const campaign = await loadCampaign(db, campaignId);
  if (['cancelled', 'draft'].includes(campaign.status)) {
    return { ok: true, done: true, status: campaign.status, stats: campaign.stats || emptyStats() };
  }
  if (campaign.status === 'scheduled') {
    const when = campaign.scheduledAt && typeof campaign.scheduledAt.toMillis === 'function'
      ? campaign.scheduledAt.toMillis()
      : Number(campaign.scheduledAtMs || 0);
    if (when && when > Date.now()) {
      return { ok: true, done: false, status: 'scheduled', stats: campaign.stats || emptyStats() };
    }
  }

  await db.collection(COLLECTION).doc(campaignId).set({
    status: 'sending',
    sendingAt: nowTs(),
  }, { merge: true });

  const pending = await db.collection(COLLECTION).doc(campaignId)
    .collection('recipients')
    .where('processed', '==', false)
    .limit(BATCH_SIZE)
    .get();

  if (pending.empty) {
    const finalStats = campaign.stats || emptyStats();
    await db.collection(COLLECTION).doc(campaignId).set({
      status: 'sent',
      sentAt: nowTs(),
      updatedAt: nowTs(),
    }, { merge: true });
    return { ok: true, done: true, status: 'sent', stats: finalStats };
  }

  const recipients = pending.docs.map((d) => {
    const row = d.data() || {};
    return {
      key: d.id,
      role: row.role === 'driver' ? 'driver' : 'client',
      id: row.userId || '',
      phone: row.phone || '',
      name: row.name || '',
    };
  });

  const config = await resolveWhatsAppConfig(db);
  const delta = await processRecipientChunk({
    db,
    helpers,
    campaign: { ...campaign, id: campaignId },
    recipients,
    config,
  });

  const stats = mergeStats(campaign.stats, delta);
  const remaining = pending.size >= BATCH_SIZE;
  await db.collection(COLLECTION).doc(campaignId).set({
    stats,
    status: remaining ? 'sending' : 'sent',
    updatedAt: nowTs(),
    ...(remaining ? {} : { sentAt: nowTs() }),
  }, { merge: true });

  return {
    ok: true,
    done: !remaining,
    status: remaining ? 'sending' : 'sent',
    processedThisBatch: delta.processed,
    stats,
  };
}

async function dispatchCampaign(data, context, helpers) {
  requireAuth(context);
  const input = parseCampaignInput(data);
  const db = admin.firestore();
  const ref = input.campaignId
    ? db.collection(COLLECTION).doc(input.campaignId)
    : db.collection(COLLECTION).doc();
  const campaignId = ref.id;
  const recipients = await resolveAudience(db, input.audience);
  if (recipients.length === 0) {
    throw new functions.https.HttpsError('failed-precondition', 'Aucun destinataire pour cette audience.');
  }

  const scheduled = Number(input.scheduledAtMs) > Date.now() + 15000;
  const payload = {
    title: input.title,
    body: input.body,
    kind: input.kind,
    imageUrl: input.imageUrl,
    ctaLabel: input.ctaLabel,
    ctaUrl: input.ctaUrl,
    ctaScreen: input.ctaScreen,
    channels: input.channels,
    audience: input.audience,
    whatsapp: input.whatsapp,
    presentation: input.presentation,
    ongoing: input.ongoing === true,
    createdBy: input.createdBy || (context.auth && context.auth.uid) || 'admin',
    createdAt: nowTs(),
    updatedAt: nowTs(),
    scheduledAtMs: scheduled ? Number(input.scheduledAtMs) : 0,
    scheduledAt: scheduled ? admin.firestore.Timestamp.fromMillis(Number(input.scheduledAtMs)) : null,
    status: scheduled ? 'scheduled' : 'sending',
    stats: { ...emptyStats(), audienceCount: recipients.length },
  };

  await ref.set(payload, { merge: true });
  await persistRecipients(db, campaignId, recipients);
  await maybeWriteGrowthCampaign(db, { ...input, id: campaignId });

  if (scheduled) {
    return {
      ok: true,
      campaignId,
      status: 'scheduled',
      audienceCount: recipients.length,
    };
  }

  const campaign = { ...payload, id: campaignId, campaignId };
  let stats = payload.stats;
  let guard = 0;
  while (guard < 80) {
    guard += 1;
    const result = await processBatch({ campaignId }, context, helpers);
    stats = result.stats;
    if (result.done) break;
  }
  return {
    ok: true,
    campaignId,
    status: 'sent',
    audienceCount: recipients.length,
    stats,
  };
}

async function previewAudience(data, context) {
  requireAuth(context);
  const audience = parseAudience(data && data.audience);
  const db = admin.firestore();
  const recipients = await resolveAudience(db, audience);
  return {
    ok: true,
    count: recipients.length,
    sample: recipients.slice(0, 12).map((r) => ({
      role: r.role,
      name: r.name,
      phone: r.phone,
      id: r.id,
    })),
  };
}

async function processDue(data, context, helpers) {
  requireAuth(context);
  const db = admin.firestore();
  const now = admin.firestore.Timestamp.now();
  const due = await db.collection(COLLECTION)
    .where('status', '==', 'scheduled')
    .limit(5)
    .get();
  const sending = await db.collection(COLLECTION)
    .where('status', '==', 'sending')
    .limit(5)
    .get();

  const results = [];
  for (const doc of [...due.docs, ...sending.docs]) {
    const row = doc.data() || {};
    if (row.status === 'scheduled') {
      const when = row.scheduledAt && typeof row.scheduledAt.toMillis === 'function'
        ? row.scheduledAt.toMillis()
        : Number(row.scheduledAtMs || 0);
      if (when && when > Date.now()) continue;
    }
    const result = await processBatch({ campaignId: doc.id }, context, helpers);
    results.push({ campaignId: doc.id, ...result });
  }
  return { ok: true, processed: results.length, results };
}

async function sendDirectWhatsApp(data, context) {
  requireAuth(context);
  const phones = Array.isArray(data && data.phones) ? data.phones : [];
  const single = clip(data && data.phone, 32);
  const targets = (phones.length ? phones : [single]).map((p) => String(p || '').trim()).filter(Boolean);
  if (targets.length === 0) {
    throw new functions.https.HttpsError('invalid-argument', 'Aucun numéro WhatsApp.');
  }
  const text = clip(data && (data.text || data.body || data.message), 4096);
  const title = clip(data && data.title, 80);
  const bodyText = title && text ? `${title}\n\n${text}` : (text || title);
  if (!bodyText) {
    throw new functions.https.HttpsError('invalid-argument', 'Le message WhatsApp est vide.');
  }

  const db = admin.firestore();
  const config = await resolveWhatsAppConfig(db);
  const mode = data && data.mode === 'template' ? 'template' : 'session';
  const results = [];

  for (const phone of targets.slice(0, 200)) {
    const waMe = buildWaMeUrl(phone, bodyText);
    if (!config.configured || !config.enabled) {
      results.push({ phone, ok: false, reason: 'whatsapp_not_configured', waMe });
      continue;
    }
    try {
      const payload = buildWhatsAppPayload({
        to: phone,
        text: bodyText,
        mode,
        templateName: clip(data && data.templateName, 80) || config.defaultTemplate,
        templateLanguage: clip(data && data.templateLanguage, 12) || config.defaultLanguage,
        templateParams: Array.isArray(data && data.templateParams)
          ? data.templateParams
          : [title || bodyText],
      });
      const sent = await sendWhatsAppCloudMessage({
        token: config.accessToken,
        phoneNumberId: config.phoneNumberId,
        graphVersion: config.graphVersion,
        payload,
      });
      results.push({ phone, ok: true, messageId: sent.messageId, waMe });
    } catch (err) {
      results.push({
        phone,
        ok: false,
        reason: String(err && err.message ? err.message : err).slice(0, 220),
        waMe,
      });
    }
    await sleep(WA_DELAY_MS);
  }

  const sentCount = results.filter((r) => r.ok).length;
  await db.collection('adminAuditLogs').add({
    action: 'whatsapp_direct_send',
    actor: (context.auth && context.auth.uid) || 'admin',
    count: targets.length,
    sent: sentCount,
    createdAt: nowTs(),
  });

  return {
    ok: true,
    configured: config.configured,
    sent: sentCount,
    failed: results.length - sentCount,
    results,
  };
}

async function getWhatsAppStatus(data, context) {
  requireAuth(context);
  const db = admin.firestore();
  const config = await resolveWhatsAppConfig(db);
  return { ok: true, ...publicWhatsAppStatus(config) };
}

function httpsCallable(options, handler) {
  const region = functions.region('us-central1');
  const runtime = options ? region.runWith(options) : region;
  return runtime.https.onCall(handler);
}

function bindExports(helpers) {
  return {
    previewMessagingAudience: httpsCallable(
      { timeoutSeconds: 120, memory: '512MB' },
      (data, context) => previewAudience(data, context),
    ),
    dispatchMessagingCampaign: httpsCallable(
      { timeoutSeconds: 540, memory: '1GB' },
      (data, context) => dispatchCampaign(data, context, helpers),
    ),
    processMessagingCampaignBatch: httpsCallable(
      { timeoutSeconds: 540, memory: '1GB' },
      (data, context) => processBatch(data, context, helpers),
    ),
    processDueMessagingCampaigns: httpsCallable(
      { timeoutSeconds: 540, memory: '1GB' },
      (data, context) => processDue(data, context, helpers),
    ),
    sendDirectWhatsApp: httpsCallable(
      { timeoutSeconds: 120, memory: '256MB' },
      (data, context) => sendDirectWhatsApp(data, context),
    ),
    getWhatsAppConfigStatus: httpsCallable(
      null,
      (data, context) => getWhatsAppStatus(data, context),
    ),
  };
}

module.exports = {
  COLLECTION,
  KINDS,
  TARGETS,
  inboxTypeForKind,
  urgencyForKind,
  parseChannels,
  parseAudience,
  parseCampaignInput,
  recipientKey,
  matchesNeighborhood,
  lastActivityMs,
  bindExports,
  previewAudience,
  dispatchCampaign,
  processBatch,
  processDue,
  sendDirectWhatsApp,
  getWhatsAppStatus,
};
