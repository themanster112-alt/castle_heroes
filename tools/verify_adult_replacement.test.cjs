const {test}=require('node:test');
const fs=require('node:fs'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const {verify}=require('./verify_reviewed_batch.cjs');
const audit=JSON.parse(fs.readFileSync('data/imports/adult_replacement_2026-10-25.json','utf8'));
// Later owner cleanups are undone first, so this audit keeps checking the historical bank.
// Newest audit first, so each one is undone against the bank as it left it.
const laterAudits=['giveaway_fixes_2026-11-20.json','owner_bank_edits_2026-11-18.json','owner_bank_edits_2026-11-14.json','math_replacements_2026-11-13.json','question_levels_2026-11-12.json','question_fixes_2026-11-12.json','question_explanations_2026-11-11.json','question_review_2026-11-11.json','question_cleanup_2026-11-11.json'];
const undoCleanups=(rows,bank)=>{
  for(const file of laterAudits){
    const cleanup=JSON.parse(fs.readFileSync('data/imports/'+file,'utf8'));
    rows=[...rows.map(row=>cleanup.updated.find(u=>u.bank===bank&&u.id===row.id)?.before??row),...cleanup.removed.filter(r=>r.bank===bank).map(r=>r.record)];
  }
  return rows.sort((a,b)=>Number(a.id)-Number(b.id));
};
const hash=content=>crypto.createHash('sha256').update(content).digest('hex');
test('Replacement reconstructs the exact previous bank and leaves the child bank unchanged',()=>{
  // Later batches (from 2026-11-10) append ids >= 398 (adults) and >= 221
  // (children); the bank as it stood after this replacement is the prefix.
  const snapshot=(rows,firstLaterId)=>JSON.stringify(rows.filter(row=>Number(row.id)<firstLaterId),null,2)+'\n';
  const current=undoCleanups(JSON.parse(fs.readFileSync('data/adults_questions.json','utf8')),'adults').filter(row=>Number(row.id)<398);
  assert.equal(hash(snapshot(current,398)),audit.afterHashes.adults);
  const restored=[...current.filter(row=>Number(row.id)<=311),...audit.removed.map(row=>row.record)].sort((a,b)=>Number(a.id)-Number(b.id));
  assert.equal(hash(JSON.stringify(restored,null,2)+'\n'),audit.beforeHashes.adults);
  const children=snapshot(undoCleanups(JSON.parse(fs.readFileSync('data/children_questions.json','utf8')),'children'),221);
  assert.equal(hash(children),audit.beforeHashes.children);
  assert.equal(hash(children),audit.afterHashes.children);
});
test('All replacement calculations validate; probability answers agree with independent enumeration',()=>{
  const batch=JSON.parse(fs.readFileSync('data/imports/verified_86_2026-10-25_adults.json','utf8'));
  assert.equal(batch.questions.length,86);
  assert.equal(verify(batch).calculations,22);
  const row=n=>batch.questions.find(q=>q.source.endsWith('-'+String(n).padStart(2,'0')));
  const answer=n=>{const q=row(n);return q.options[q.correctOptionIndex];};
  const fraction=text=>{const[n,d]=text.split('/').map(Number);return n/d;};
  const die=[1,2,3,4,5,6];
  assert.equal(fraction(answer(7)),die.filter(n=>[2,3,5].includes(n)).length/die.length);
  const coins=[0,1].flatMap(a=>[0,1].map(b=>[a,b]));
  assert.equal(fraction(answer(8)),coins.filter(([a,b])=>a||b).length/coins.length);
  const balls=['R','R','R','B','B'];
  const pairs=balls.flatMap((a,i)=>balls.flatMap((b,j)=>i===j?[]:[[a,b]]));
  assert.equal(fraction(answer(19)),pairs.filter(([a,b])=>a==='R'&&b==='R').length/pairs.length);
  assert.equal(Number(answer(24)),2**10%7);
  assert.equal(fraction(answer(42)),2**-(24/6));
});
