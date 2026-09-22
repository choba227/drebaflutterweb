const assert = require('assert');
const {
  digitsOnly,
  toWhatsAppTo,
  toE164,
  buildWaMeUrl,
  buildWhatsAppPayload,
  publicWhatsAppStatus,
} = require('../whatsapp');

assert.strictEqual(digitsOnly('+227 90 12 34 56'), '22790123456');
assert.strictEqual(toWhatsAppTo('90 12 34 56'), '22790123456');
assert.strictEqual(toWhatsAppTo('+22790123456'), '22790123456');
assert.strictEqual(toE164('90123456'), '+22790123456');

const url = buildWaMeUrl('90123456', 'Bonjour Dréba');
assert.ok(url.startsWith('https://wa.me/22790123456?text='));
assert.ok(url.includes('Bonjour'));

const sessionPayload = buildWhatsAppPayload({
  to: '+22790123456',
  text: 'Promo weekend',
  mode: 'session',
});
assert.strictEqual(sessionPayload.type, 'text');
assert.strictEqual(sessionPayload.to, '22790123456');
assert.strictEqual(sessionPayload.text.body, 'Promo weekend');

const templatePayload = buildWhatsAppPayload({
  to: '22790123456',
  text: 'ignored',
  mode: 'template',
  templateName: 'dreba_annonce',
  templateLanguage: 'fr',
  templateParams: ['Promo', 'Ce weekend'],
});
assert.strictEqual(templatePayload.type, 'template');
assert.strictEqual(templatePayload.template.name, 'dreba_annonce');
assert.strictEqual(templatePayload.template.components[0].parameters.length, 2);

const status = publicWhatsAppStatus({
  configured: true,
  enabled: true,
  accessToken: 'secret',
  phoneNumberId: '123',
  defaultTemplate: 'hello',
  defaultLanguage: 'fr',
  displayPhone: '+22787776776',
});
assert.strictEqual(status.hasToken, true);
assert.strictEqual(status.phoneNumberId, 'configured');
assert.ok(!JSON.stringify(status).includes('secret'));

assert.throws(() => buildWhatsAppPayload({ to: '12', text: 'x', mode: 'session' }));
assert.throws(() => buildWhatsAppPayload({ to: '90123456', text: '', mode: 'session' }));

console.log('whatsapp.test.js ok');
