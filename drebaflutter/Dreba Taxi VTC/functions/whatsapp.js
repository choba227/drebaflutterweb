/**
 * WhatsApp Cloud API (Meta) + liens click-to-chat wa.me.
 * Utilisé par les campagnes admin et l'envoi direct.
 */

const DEFAULT_GRAPH_VERSION = 'v21.0';
const DEFAULT_COUNTRY_CODE = '227';

function digitsOnly(raw) {
  return String(raw || '').replace(/\D/g, '');
}

function toWhatsAppTo(raw) {
  const digits = digitsOnly(raw);
  if (!digits) return null;
  if (digits.length === 8) return `${DEFAULT_COUNTRY_CODE}${digits}`;
  if (digits.length === 11 && digits.startsWith(DEFAULT_COUNTRY_CODE)) return digits;
  if (digits.length === 12 && digits.startsWith(`00${DEFAULT_COUNTRY_CODE}`)) {
    return digits.slice(2);
  }
  if (digits.length >= 10 && digits.length <= 15) return digits;
  return null;
}

function toE164(raw) {
  const to = toWhatsAppTo(raw);
  return to ? `+${to}` : null;
}

function buildWaMeUrl(phone, text) {
  const to = toWhatsAppTo(phone);
  if (!to) return null;
  const encoded = encodeURIComponent(String(text || '').slice(0, 4000));
  return encoded
    ? `https://wa.me/${to}?text=${encoded}`
    : `https://wa.me/${to}`;
}

function clip(value, max) {
  return String(value || '').trim().slice(0, max);
}

function buildTemplateComponents(params) {
  const list = Array.isArray(params) ? params : [];
  const parameters = list
    .map((p) => ({ type: 'text', text: clip(p, 1024) }))
    .filter((p) => p.text);
  if (parameters.length === 0) return [];
  return [{ type: 'body', parameters }];
}

function buildWhatsAppPayload({
  to,
  text,
  mode,
  templateName,
  templateLanguage,
  templateParams,
}) {
  const recipient = toWhatsAppTo(to);
  if (!recipient) {
    throw new Error('invalid_whatsapp_phone');
  }
  const useTemplate = mode === 'template' && String(templateName || '').trim();
  if (useTemplate) {
    return {
      messaging_product: 'whatsapp',
      recipient_type: 'individual',
      to: recipient,
      type: 'template',
      template: {
        name: String(templateName).trim(),
        language: { code: String(templateLanguage || 'fr').trim() || 'fr' },
        components: buildTemplateComponents(templateParams),
      },
    };
  }
  const body = clip(text, 4096);
  if (!body) throw new Error('empty_whatsapp_body');
  return {
    messaging_product: 'whatsapp',
    recipient_type: 'individual',
    to: recipient,
    type: 'text',
    text: { preview_url: false, body },
  };
}

function readFunctionsConfig() {
  try {
    const functions = require('firebase-functions');
    return (functions.config() && functions.config().whatsapp) || {};
  } catch (_) {
    return {};
  }
}

async function resolveWhatsAppConfig(db) {
  const envToken = process.env.WHATSAPP_TOKEN || process.env.WHATSAPP_ACCESS_TOKEN || '';
  const envPhoneId = process.env.WHATSAPP_PHONE_NUMBER_ID || '';
  const envWaba = process.env.WHATSAPP_BUSINESS_ACCOUNT_ID || '';
  const cfg = readFunctionsConfig();

  let stored = {};
  if (db) {
    try {
      const snap = await db.collection('adminSettings').doc('whatsappConfig').get();
      if (snap.exists) stored = snap.data() || {};
    } catch (_) {
      stored = {};
    }
  }

  const accessToken = String(
    envToken || cfg.token || cfg.access_token || stored.accessToken || '',
  ).trim();
  const phoneNumberId = String(
    envPhoneId || cfg.phone_number_id || stored.phoneNumberId || '',
  ).trim();
  const businessAccountId = String(
    envWaba || cfg.business_account_id || stored.businessAccountId || '',
  ).trim();
  const defaultTemplate = String(stored.defaultTemplate || cfg.template || '').trim();
  const defaultLanguage = String(stored.defaultLanguage || cfg.language || 'fr').trim() || 'fr';
  const graphVersion = String(stored.graphVersion || cfg.graph_version || DEFAULT_GRAPH_VERSION).trim();
  const enabled = stored.enabled !== false && Boolean(accessToken && phoneNumberId);

  return {
    enabled,
    configured: Boolean(accessToken && phoneNumberId),
    accessToken,
    phoneNumberId,
    businessAccountId,
    defaultTemplate,
    defaultLanguage,
    graphVersion: graphVersion || DEFAULT_GRAPH_VERSION,
    displayPhone: String(stored.displayPhone || '').trim(),
  };
}

function publicWhatsAppStatus(config) {
  return {
    configured: Boolean(config && config.configured),
    enabled: Boolean(config && config.enabled),
    phoneNumberId: config && config.phoneNumberId ? 'configured' : '',
    businessAccountId: config && config.businessAccountId ? 'configured' : '',
    defaultTemplate: (config && config.defaultTemplate) || '',
    defaultLanguage: (config && config.defaultLanguage) || 'fr',
    displayPhone: (config && config.displayPhone) || '',
    hasToken: Boolean(config && config.accessToken),
  };
}

async function sendWhatsAppCloudMessage({
  token,
  phoneNumberId,
  graphVersion,
  payload,
}) {
  if (!token || !phoneNumberId) {
    const err = new Error('whatsapp_not_configured');
    err.code = 'whatsapp_not_configured';
    throw err;
  }
  const version = graphVersion || DEFAULT_GRAPH_VERSION;
  const url = `https://graph.facebook.com/${version}/${encodeURIComponent(phoneNumberId)}/messages`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });
  let json = null;
  try {
    json = await res.json();
  } catch (_) {
    json = null;
  }
  if (!res.ok) {
    const apiError = json && json.error ? json.error : {};
    const err = new Error(apiError.message || `whatsapp_http_${res.status}`);
    err.code = apiError.code || res.status;
    err.details = apiError;
    throw err;
  }
  return {
    messageId: json && json.messages && json.messages[0] && json.messages[0].id,
    waId: json && json.contacts && json.contacts[0] && json.contacts[0].wa_id,
    raw: json,
  };
}

module.exports = {
  DEFAULT_GRAPH_VERSION,
  digitsOnly,
  toWhatsAppTo,
  toE164,
  buildWaMeUrl,
  buildWhatsAppPayload,
  resolveWhatsAppConfig,
  publicWhatsAppStatus,
  sendWhatsAppCloudMessage,
};
