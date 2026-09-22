const assert = require('assert');
const {
  inboxTypeForKind,
  urgencyForKind,
  parseChannels,
  parseAudience,
  recipientKey,
  matchesNeighborhood,
} = require('../messaging_campaigns');

assert.strictEqual(inboxTypeForKind('promo'), 'promo');
assert.strictEqual(inboxTypeForKind('alert'), 'alert');
assert.strictEqual(inboxTypeForKind('message'), 'admin_message');
assert.strictEqual(inboxTypeForKind('unknown'), 'announcement');
assert.strictEqual(urgencyForKind('alert'), 'high');
assert.strictEqual(urgencyForKind('promo'), 'normal');

const channels = parseChannels({ push: false, inAppModal: true });
assert.strictEqual(channels.inbox, true);
assert.strictEqual(channels.push, false);
assert.strictEqual(channels.inAppModal, true);

const audience = parseAudience({
  target: 'inactive_clients',
  neighborhood: 'Niamey',
  inactiveDays: '45',
  phones: ['90 12 34 56'],
});
assert.strictEqual(audience.target, 'inactive_clients');
assert.strictEqual(audience.neighborhood, 'niamey');
assert.strictEqual(audience.inactiveDays, 45);
assert.deepStrictEqual(audience.phones, ['90 12 34 56']);

assert.strictEqual(recipientKey('client', 'abc', '+22790'), 'client:abc');
assert.ok(matchesNeighborhood({ lastPickupAddress: 'Yantala Niamey' }, 'yantala'));
assert.ok(!matchesNeighborhood({ city: 'Dosso' }, 'niamey'));
assert.ok(matchesNeighborhood({ city: 'Dosso' }, ''));

const selected = parseAudience({
  target: 'selected',
  selected: [{ role: 'driver', id: 'd1', phone: '90123456', name: 'Ali' }],
});
assert.strictEqual(selected.selected[0].role, 'driver');
assert.strictEqual(selected.selected[0].id, 'd1');

console.log('messaging_campaigns.test.js ok');
