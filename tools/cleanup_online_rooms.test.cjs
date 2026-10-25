const {test} = require('node:test');
const assert = require('node:assert/strict');
const {eligible} = require('./cleanup_online_rooms.cjs');
const now = Date.parse('2026-10-25T12:00:00Z');
const hour = 3600000;
const timestamp = ago => ({timestampValue: new Date(now - ago * hour).toISOString()});
function room() {
  return {
    name: 'projects/castle-heroes-online-20261021/databases/(default)/documents/rooms/12345',
    updateTime: new Date(now - 48 * hour).toISOString(),
    fields: {status: {stringValue: 'waiting'}, createdAt: timestamp(48), updatedAt: timestamp(48)},
  };
}
test('Only stale expired rooms in the intended project and collection qualify', () => {
  assert.equal(eligible(room(), now), true);
  for (const name of ['projects/another/databases/(default)/documents/rooms/12345',
    'projects/castle-heroes-online-20261021/databases/(default)/documents/clocks/12345']) {
    assert.equal(eligible({...room(), name}, now), false);
  }
  assert.equal(eligible({...room(), updateTime: undefined}, now), false);
  assert.equal(eligible({...room(), fields: {}}, now), false);
});
test('Waiting and active rooms retain their full lifetime and 24-hour grace', () => {
  const doc = room();
  doc.fields.createdAt = timestamp(24);
  assert.equal(eligible(doc, now), false);
  doc.fields.createdAt = timestamp(48);
  doc.fields.startedAt = timestamp(26);
  doc.fields.status.stringValue = 'playing';
  assert.equal(eligible(doc, now), false);
  doc.fields.startedAt = timestamp(28);
  assert.equal(eligible(doc, now), true);
  doc.fields.updatedAt = timestamp(1);
  assert.equal(eligible(doc, now), false);
  doc.fields.updatedAt = {timestampValue: 'invalid'};
  assert.equal(eligible(doc, now), false);
});
test('Firestore metadata protects recently modified rooms even with an old stored timestamp', () => {
  const doc = room();
  doc.updateTime = new Date(now - hour).toISOString();
  assert.equal(eligible(doc, now), false);
  doc.updateTime = new Date(now - 24 * hour).toISOString();
  assert.equal(eligible(doc, now), true);
});
