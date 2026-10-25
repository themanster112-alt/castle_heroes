const {test} = require('node:test');
const assert = require('node:assert/strict');
const {prepare, encode} = require('./sync_question_cleanup.cjs');
const root = 'projects/castle-heroes-20261014/databases/(default)/documents';
const before = {id: '137', question: 'وقت الوصول؟', options: ['0.375', '0.3541666666666667', '0.3333333333333333'], correctOptionIndex: 1, flagUrl: null, level: 2, category: 'الحساب والمنطق'};
const after = {...before, options: ['9:00', '8:30', '8:00']};
const doc = row => ({name: `${root}/adults_questions/${row.id}`, updateTime: '2026-10-25T12:00:00Z', fields: Object.fromEntries(Object.entries(row).filter(([key]) => key !== 'id').map(([key, value]) => [key, encode(value)]))});
const audit = {removed: [], updated: [{bank: 'adults', id: '137', before, after}]};
test('Cleanup edits only reviewed fields, preserves topics and skips an applied update', () => {
  const remote = new Map([['adults_questions/137', doc(before)]]);
  const result = prepare(audit, remote);
  assert.deepEqual(result.writes[0].updateMask.fieldPaths, ['options']);
  assert.equal(result.writes[0].currentDocument.updateTime, doc(before).updateTime);
  assert.equal(prepare(audit, new Map([['adults_questions/137', doc(after)]])).writes.length, 0);
});
test('A conflicting remote answer aborts cleanup, including deletion', () => {
  const remote = new Map([['adults_questions/137', doc({...before, correctOptionIndex: 0})]]);
  assert.throws(() => prepare(audit, remote), /Unreviewed remote content/);
  const deletion = {updated: [], removed: [{bank: 'adults', id: '137', record: before}]};
  assert.throws(() => prepare(deletion, remote), /Unreviewed remote content/);
});
test('Deletion uses the reviewed identity and update-time guard; missing revised rows are not recreated', () => {
  const deletion = {updated: [], removed: [{bank: 'adults', id: '137', record: before}]};
  const result = prepare(deletion, new Map([['adults_questions/137', doc(before)]]));
  assert.deepEqual(result.writes, [{delete: `${root}/adults_questions/137`, currentDocument: {updateTime: doc(before).updateTime}}]);
  assert.equal(prepare(deletion, new Map()).writes.length, 0);
  assert.throws(() => prepare(audit, new Map()), /missing remotely/);
  assert.throws(() => prepare(audit, new Map([['adults_questions/137', {...doc(before), name: 'projects/other/documents/adults_questions/137'}]])), /Invalid remote identity/);
});
test('Replacement adds a fresh ID with create-if-absent and refuses overwriting a conflicting question', () => {
  const record={...after,id:'312'};
  const replacement={removed:[{bank:'adults',id:'137',record:before}],updated:[],added:[{bank:'adults',id:'312',record}]};
  const remote=new Map([['adults_questions/137',doc(before)]]);
  const result=prepare(replacement,remote);
  assert.equal(result.writes.length,2);
  assert.equal(result.counts.deleted,1);
  assert.equal(result.counts.added,1);
  assert.deepEqual(result.writes[1].currentDocument,{exists:false});
  assert.equal(result.writes[1].update.name,`${root}/adults_questions/312`);
  assert.equal(result.writes[1].update.fields.questionNumber.integerValue,'312');
  const applied=new Map([['adults_questions/312',doc(record)]]);
  assert.equal(prepare(replacement,applied).writes.length,0);
  applied.set('adults_questions/312',doc({...record,correctOptionIndex:0}));
  assert.throws(()=>prepare(replacement,applied),/addition conflict/);
});
