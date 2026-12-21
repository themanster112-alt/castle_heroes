// Checks every exported online transition against firestore.online.v3.rules using
// Firebase's rules test API with mocked lookups. Read-only: deploys and writes nothing.
// Prepare: flutter test --dart-define=EXPORT_RULE_FIXTURES=true test/online_protocol_test.dart
//          node tools/publish_online_catalog.cjs --dry-run
const fs=require('fs'),path=require('path');
const fx=JSON.parse(fs.readFileSync('.dart_tool/online-rule-fixtures.json','utf8'));
const cat=JSON.parse(fs.readFileSync('.dart_tool/online-catalog-v2.json','utf8'));
(async()=>{
const auth=require(path.join(process.env.APPDATA,'npm/node_modules/firebase-tools/lib/auth.js'));
const token=(await auth.getAccessToken(auth.getGlobalDefaultAccount().tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform'])).access_token;
const now=Date.parse('2026-11-11T10:00:00Z');const ts=ms=>new Date(ms).toISOString();
const cases=[];
const mk=(label,before,after,expect,{user,timeShift=0}={})=>{
  const last=after.events[String(before.revision)];
  const automatic=['next','timeout','forfeit'].includes(last.kind);
  const phaseStart=now-(automatic?(before.phaseSeconds+2)*1000:1000);
  const b={...before,createdAt:ts(now-120000),startedAt:ts(now-90000),updatedAt:ts(now-1000),phaseStartedAt:ts(phaseStart)};
  const a={...after,createdAt:b.createdAt,startedAt:b.startedAt,updatedAt:ts(now),phaseStartedAt:['cannon','eliminate'].includes(last.kind)?b.phaseStartedAt:ts(now)};
  const qkey=a.state.question||b.state.question;
  const qd=qkey?cat.questions[qkey]:{};
  const uid=(user??last.actor)===0?'host':'guest';
  cases.push({label,expect});
  return {expectation:expect,request:{method:'update',path:'/databases/(default)/documents/rooms/12345',auth:{uid},time:ts(now),resource:{data:a}},resource:{data:b},
    functionMocks:[{function:'get',args:[{anyValue:{}}],result:{value:{data:{...qd,counts:cat.counts}}}},{function:'exists',args:[{anyValue:{}}],result:{value:true}}]};
};
const tests=fx.cases.map(c=>mk(c.label,c.before,c.after,'ALLOW'));
// Protocol 6, a tournament's quick match (9 stones, no easy ones).
// Prepare: flutter test --dart-define=EXPORT_RULE_FIXTURES=true test/online_quick_test.dart
const qpath='.dart_tool/online-rule-fixtures-quick.json';
if(fs.existsSync(qpath)){
  const qfx=JSON.parse(fs.readFileSync(qpath,'utf8'));
  qfx.cases.forEach(c=>tests.push(mk(c.label,c.before,c.after,'ALLOW')));
  const q1=qfx.cases.find(c=>c.label==='quick: medium stone at once');
  const skipped=JSON.parse(JSON.stringify(q1.after));skipped.events[String(q1.before.revision)].value=4;skipped.state.stones={'0':[4],'1':[]};
  tests.push(mk('quick: stone 4 is not part of the match',q1.before,skipped,'DENY'));
  const q2=qfx.cases.find(c=>c.label==='quick: forfeit after 10 stones');
  const cheat=JSON.parse(JSON.stringify(q2.after));cheat.state.winner=1-q2.before.state.team;
  tests.push(mk('quick: forfeit after 10 stones cannot give a win',q2.before,cheat,'DENY'));
  const q3=qfx.cases.find(c=>c.label==='quick: forfeit after 12 stones');
  const none=JSON.parse(JSON.stringify(q3.after));none.state.winner=-1;
  tests.push(mk('quick: forfeit after 12 stones must give the win',q3.before,none,'DENY'));
}
// negative: eliminate the correct answer
const el=fx.cases.find(c=>c.label==='eliminate wrong option');
const bad=JSON.parse(JSON.stringify(el.after));const ans=cat.questions[el.before.state.question].answer;
bad.events[String(el.before.revision)].value=ans;
tests.push(mk('eliminate the correct answer',el.before,bad,'DENY'));
const ex=fx.cases.find(c=>c.label==='extra time');
const greedy=JSON.parse(JSON.stringify(ex.after));greedy.phaseSeconds+=20;
tests.push(mk('extra time longer than the full timer',ex.before,greedy,'DENY'));
const exTwice=JSON.parse(JSON.stringify(ex));exTwice.before.state.helpersUsed=[true,false,false,true];
tests.push(mk('extra time twice',exTwice.before,ex.after,'DENY'));
// Tampering that the removed whole-state key comparison used to catch.
const ans1=fx.cases.find(c=>c.label==='correct normal answer');
const extra=JSON.parse(JSON.stringify(ans1.after));extra.state.hack=1;
tests.push(mk('answer adds a state key',ans1.before,extra,'DENY'));
const missing=JSON.parse(JSON.stringify(ans1.after));delete missing.state.usedTexts;
tests.push(mk('answer removes a state key',ans1.before,missing,'DENY'));
const two=JSON.parse(JSON.stringify(ans1.after));two.events[String(ans1.before.revision+1)]=two.events[String(ans1.before.revision)];
tests.push(mk('two events in one write',ans1.before,two,'DENY'));
const rewrite=JSON.parse(JSON.stringify(ans1.after));rewrite.events["0"]={...rewrite.events["0"],value:13};
tests.push(mk('rewrites an old event',ans1.before,rewrite,'DENY'));
// Castle (protocol 5): a stone already played cannot be chosen again.
const firstChoice=fx.cases.find(c=>c.label==='choose easy question');
const reuseBefore=JSON.parse(JSON.stringify(firstChoice.before));reuseBefore.state.stones={'0':[1],'1':[]};
const reuseAfter=JSON.parse(JSON.stringify(firstChoice.after));reuseAfter.state.stones={'0':[1,1],'1':[]};
tests.push(mk('castle stone chosen twice',reuseBefore,reuseAfter,'DENY'));
const forgotten=JSON.parse(JSON.stringify(firstChoice.after));forgotten.state.stones={'0':[],'1':[]};
tests.push(mk('castle stone not recorded',firstChoice.before,forgotten,'DENY'));
const twice=JSON.parse(JSON.stringify(el));
twice.before.state.helpersUsed=[true,false,false,false];
tests.push(mk('eliminate twice',twice.before,el.after,'DENY'));
// Room creation with the optional, cosmetic badge list on the host profile.
const createRoom=(label,badges,expect,extra={})=>{
  const room={players:[{uid:'host',name:'فحص',age:1,character:0,...(badges?{badges}:{})}],status:'waiting',protocol:fx.initial.protocol,version:fx.version,seed:5,events:{},revision:0,phase:'waiting',turnUid:'host',createdAt:ts(now),updatedAt:ts(now),startedAt:null,phaseStartedAt:null,phaseSeconds:0,state:null,visibility:'public',...extra};
  cases.push({label,expect});
  tests.push({expectation:expect,request:{method:'create',path:'/databases/(default)/documents/rooms/12345',auth:{uid:'host'},time:ts(now),resource:{data:room}},
    functionMocks:[{function:'exists',args:[{anyValue:{}}],result:{value:true}}]});
};
createRoom('create without badges',null,'ALLOW');
createRoom('create with 3 badges',['perfect','scholar','streak'],'ALLOW');
createRoom('create with 13 badges',Array(13).fill('perfect'),'DENY');
createRoom('create with badges not a list','perfect','DENY');
// Rooms are deleted by Firestore 15 days after creation.
const inDays=d=>ts(now+d*864e5);
createRoom('create with expiry in 15 days',null,'ALLOW',{expireAt:inDays(15)});
createRoom('create with expiry tomorrow',null,'DENY',{expireAt:inDays(1)});
createRoom('create with expiry in a year',null,'DENY',{expireAt:inDays(365)});
createRoom('create with expiry not a time',null,'DENY',{expireAt:'soon'});
// Cloud profiles: only the Google owner, only the known fields.
const prof=(label,expect,{uid='p1',path='p1',identities={'google.com':['1']},data,method='create'}={})=>{
  cases.push({label,expect});
  tests.push({expectation:expect,request:{method,path:'/databases/(default)/documents/profiles/'+path,
    auth:{uid,token:{firebase:{identities,sign_in_provider:'google.com'}}},time:ts(now),
    resource:method==='get'?undefined:{data:data??{name:'ليان',age:'child',character:'scout',stats:{wins:1},updatedAt:ts(now)}}}});
};
prof('profile: google owner saves','ALLOW');
prof('profile: owner reads','ALLOW',{method:'get'});
prof('profile: guest cannot save','DENY',{identities:{}});
prof('profile: someone else cannot save','DENY',{uid:'p2'});
prof('profile: someone else cannot read','DENY',{uid:'p2',method:'get'});
prof('profile: unknown field','DENY',{data:{name:'x',age:'child',character:'scout',stats:{},updatedAt:ts(now),photo:'u'}});
prof('profile: long name','DENY',{data:{name:'x'.repeat(21),age:'child',character:'scout',stats:{},updatedAt:ts(now)}});
prof('seen history: owner saves','ALLOW',{path:'p1/history/seen',data:{q:['سؤال'],updatedAt:ts(now)}});
prof('seen history: owner reads','ALLOW',{path:'p1/history/seen',method:'get'});
prof('seen history: guest cannot save','DENY',{path:'p1/history/seen',identities:{},data:{q:[],updatedAt:ts(now)}});
prof('seen history: someone else cannot read','DENY',{uid:'p2',path:'p1/history/seen',method:'get'});
prof('seen history: other document name','DENY',{path:'p1/history/x',data:{q:[],updatedAt:ts(now)}});
prof('seen history: too long','DENY',{path:'p1/history/seen',data:{q:Array(801).fill('a'),updatedAt:ts(now)}});
prof('seen history: unknown field','DENY',{path:'p1/history/seen',data:{q:[],updatedAt:ts(now),x:1}});
// "حذف حسابي": only the owner deletes their profile, history and clock.
prof('delete account: owner deletes profile','ALLOW',{method:'delete'});
prof('delete account: owner deletes seen history','ALLOW',{method:'delete',path:'p1/history/seen'});
prof('delete account: someone else cannot delete profile','DENY',{method:'delete',uid:'p2'});
prof('delete account: someone else cannot delete history','DENY',{method:'delete',uid:'p2',path:'p1/history/seen'});
for (const [label,uid,expect] of [['delete account: owner deletes clock','p1','ALLOW'],['delete account: someone else cannot delete clock','p2','DENY']]) {
  cases.push({label,expect});
  tests.push({expectation:expect,request:{method:'delete',path:'/databases/(default)/documents/clocks/p1',auth:{uid},time:ts(now),resource:{data:{at:ts(now)}}}});
}
// Reactions and rematch, with the room's players mocked.
const roomMock=[{function:'get',args:[{anyValue:{}}],result:{value:{data:{players:[{uid:'host'},{uid:'guest'}]}}}}];
const sub=(label,expect,{uid='host',path='reactions/host',data,method='create',old}={})=>{
  cases.push({label,expect});
  tests.push({expectation:expect,request:{method,path:'/databases/(default)/documents/rooms/12345/'+path,auth:{uid},time:ts(now),
    resource:method==='get'?undefined:{data}},...(old?{resource:{data:old}}:{}),functionMocks:roomMock});
};
sub('reaction: player sends 👏','ALLOW',{data:{emoji:'👏',at:ts(now)}});
sub('reaction: text is not allowed','DENY',{data:{emoji:'hello',at:ts(now)}});
sub('reaction: outsider','DENY',{uid:'x',path:'reactions/x',data:{emoji:'👏',at:ts(now)}});
sub('reaction: as the other player','DENY',{path:'reactions/guest',data:{emoji:'👏',at:ts(now)}});
sub('reaction: faster than 2 seconds','DENY',{method:'update',data:{emoji:'🔥',at:ts(now)},old:{emoji:'👏',at:ts(now-1000)}});
sub('reaction: after 3 seconds','ALLOW',{method:'update',data:{emoji:'🔥',at:ts(now)},old:{emoji:'👏',at:ts(now-3000)}});
sub('reaction: opponent reads','ALLOW',{uid:'guest',method:'get'});
sub('rematch: player offers a new room','ALLOW',{path:'rematch/next',data:{code:'54321',by:'host',at:ts(now)}});
sub('rematch: bad code','DENY',{path:'rematch/next',data:{code:'5432',by:'host',at:ts(now)}});
sub('rematch: in the other name','DENY',{path:'rematch/next',data:{code:'54321',by:'guest',at:ts(now)}});
sub('rematch: outsider','DENY',{uid:'x',path:'rematch/next',data:{code:'54321',by:'x',at:ts(now)}});
// TV mode: a display session claimed by the room's host lets the TV read the room.
const doc=n=>'/databases/(default)/documents/'+n;
const mockExists=v=>({function:'exists',args:[{anyValue:{}}],result:{value:v}});
const mockGet=d=>({function:'get',args:[{anyValue:{}}],result:{value:{data:d}}});
const tv=(label,expect,{method='create',uid='tv',path='tv_sessions/12345',before,after,mocks=[]}={})=>{
  cases.push({label,expect});
  tests.push({expectation:expect,request:{method,path:doc(path),auth:{uid},time:ts(now),...(after?{resource:{data:after}}:{})},
    ...(before?{resource:{data:before}}:{}),functionMocks:mocks});
};
const sess={viewer:'tv',createdAt:ts(now-1000),expireAt:ts(now+6*36e5)};
const fresh={viewer:'tv',createdAt:ts(now),expireAt:ts(now+6*36e5)};
tv('tv session: TV opens a session','ALLOW',{after:fresh,mocks:[mockExists(false)]});
tv('tv session: room already exists','DENY',{after:fresh,mocks:[mockExists(true)]});
tv('tv session: viewer is someone else','DENY',{after:{...fresh,viewer:'other'},mocks:[mockExists(false)]});
tv('tv session: code is not 5 digits','DENY',{path:'tv_sessions/abc12',after:fresh,mocks:[mockExists(false)]});
tv('tv session: lives two days','DENY',{after:{...fresh,expireAt:ts(now+2*864e5)},mocks:[mockExists(false)]});
tv('tv session: extra field','DENY',{after:{...fresh,host:'host'},mocks:[mockExists(false)]});
tv('tv session: viewer reads','ALLOW',{method:'get',before:sess});
tv('tv session: stranger cannot read','DENY',{method:'get',uid:'x',before:sess});
tv('tv session: nobody deletes','DENY',{method:'delete',before:sess});
const claimMocks=[mockExists(true),mockGet({players:[{uid:'host'},{uid:'guest'}]})];
tv('tv session: room host claims it','ALLOW',{method:'update',uid:'host',before:sess,after:{...sess,host:'host'},mocks:claimMocks});
tv('tv session: second player cannot claim','DENY',{method:'update',uid:'guest',before:sess,after:{...sess,host:'guest'},mocks:claimMocks});
tv('tv session: claimed twice','DENY',{method:'update',uid:'host',before:{...sess,host:'host'},after:{...sess,host:'host'},mocks:claimMocks});
tv('tv session: claim also changes the viewer','DENY',{method:'update',uid:'host',before:sess,after:{...sess,viewer:'host',host:'host'},mocks:claimMocks});
tv('tv session: claim without a room','DENY',{method:'update',uid:'host',before:sess,after:{...sess,host:'host'},mocks:[mockExists(false)]});
const playing={...fx.cases[0].before,players:[{uid:'host',name:'أ',age:1,character:0},{uid:'guest',name:'ب',age:1,character:0}],status:'playing',createdAt:ts(now-9e5)};
const claimed=[mockExists(true),mockGet({viewer:'tv',host:'host'})];
tv('tv watch: TV reads a claimed room','ALLOW',{method:'get',path:'rooms/12345',before:playing,mocks:claimed});
tv('tv watch: not claimed yet','DENY',{method:'get',path:'rooms/12345',before:playing,mocks:[mockExists(true),mockGet({viewer:'tv'})]});
tv('tv watch: stranger cannot read','DENY',{method:'get',uid:'x',path:'rooms/12345',before:playing,mocks:claimed});
tv('tv watch: session of another TV','DENY',{method:'get',uid:'tv2',path:'rooms/12345',before:playing,mocks:claimed});
tv('tv watch: TV cannot write the room','DENY',{method:'update',path:'rooms/12345',before:playing,after:{...playing,revision:99},mocks:claimed});
// TV tournament: the TV runs it, phones only add themselves to an open lobby.
const lobby={viewer:'tv',createdAt:ts(now-1000),expireAt:ts(now+6*36e5),status:'lobby',players:{},matches:{}};
const newLobby={viewer:'tv',createdAt:ts(now),expireAt:ts(now+6*36e5),status:'lobby',players:{},matches:{}};
const pl=(n)=>({name:'لاعب'+n,age:0,character:1});
const four={a:pl(1),b:pl(2),c:pl(3)};
tv('tournament: TV opens one','ALLOW',{path:'tv_tournaments/12345',after:newLobby});
tv('tournament: not as someone else','DENY',{path:'tv_tournaments/12345',after:{...newLobby,viewer:'x'}});
tv('tournament: bad code','DENY',{path:'tv_tournaments/abc',after:newLobby});
tv('tournament: starts with players','DENY',{path:'tv_tournaments/12345',after:{...newLobby,players:{x:pl(1)}}});
tv('tournament: starts running','DENY',{path:'tv_tournaments/12345',after:{...newLobby,status:'running'}});
tv('tournament: lives two days','DENY',{path:'tv_tournaments/12345',after:{...newLobby,expireAt:ts(now+2*864e5)}});
tv('tournament: anyone signed in reads','ALLOW',{method:'get',uid:'p1',path:'tv_tournaments/12345',before:lobby});
tv('tournament: nobody deletes','DENY',{method:'delete',path:'tv_tournaments/12345',before:lobby});
tv('tournament: a phone joins','ALLOW',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,p1:pl(4)}}});
tv('tournament: a sixth player','ALLOW',{method:'update',uid:'p6',path:'tv_tournaments/12345',before:{...lobby,players:{...four,d:pl(4),e:pl(5)}},after:{...lobby,players:{...four,d:pl(4),e:pl(5),p6:pl(6)}}});
tv('tournament: a seventh player','DENY',{method:'update',uid:'p7',path:'tv_tournaments/12345',before:{...lobby,players:{...four,d:pl(4),e:pl(5),f:pl(6)}},after:{...lobby,players:{...four,d:pl(4),e:pl(5),f:pl(6),p7:pl(7)}}});
tv('tournament: joins twice','DENY',{method:'update',uid:'a',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,a:pl(9)}}});
tv('tournament: joins under another name','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,zz:pl(4)}}});
tv('tournament: joins after the start','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,status:'running',players:four},after:{...lobby,status:'running',players:{...four,p1:pl(4)}}});
tv('tournament: unknown profile field','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,p1:{...pl(4),photo:'u'}}}});
tv('tournament: long name','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,p1:{...pl(4),name:'x'.repeat(21)}}}});
tv('tournament: a phone writes the bracket','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,status:'running',players:four},after:{...lobby,status:'running',players:four,matches:{sf1:{a:'a',b:'b'}}}});
tv('tournament: a phone sets the champion','DENY',{method:'update',uid:'p1',path:'tv_tournaments/12345',before:{...lobby,status:'running',players:four},after:{...lobby,status:'running',players:four,champion:'p1'}});
tv('tournament: TV writes the bracket','ALLOW',{method:'update',uid:'tv',path:'tv_tournaments/12345',before:{...lobby,players:{...four,d:pl(4)}},after:{...lobby,players:{...four,d:pl(4)},status:'running',matches:{sf1:{a:'a',b:'b'}}}});
tv('tournament: TV sets the champion','ALLOW',{method:'update',uid:'tv',path:'tv_tournaments/12345',before:{...lobby,status:'running'},after:{...lobby,status:'done',champion:'a'}});
tv('tournament: TV edits the players','DENY',{method:'update',uid:'tv',path:'tv_tournaments/12345',before:{...lobby,players:four},after:{...lobby,players:{...four,e:pl(5)}}});
tv('tournament: TV changes the viewer','DENY',{method:'update',uid:'tv',path:'tv_tournaments/12345',before:lobby,after:{...lobby,viewer:'other'}});
const body={source:{files:[{name:'r.rules',content:fs.readFileSync('firestore.online.v3.rules','utf8')}]},testSuite:{testCases:tests}};
const r=await fetch('https://firebaserules.googleapis.com/v1/projects/castle-heroes-online-20261021:test',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(body)});
const d=await r.json();if(!r.ok){console.log(JSON.stringify(d).slice(0,800));return;}
let failed=d.testResults?.length!==cases.length;(d.testResults||[]).forEach((x,i)=>{if(x.state!=='SUCCESS')failed=true;console.log(x.state==='SUCCESS'?'PASS':'FAIL',cases[i].expect,cases[i].label,x.state!=='SUCCESS'?JSON.stringify(x.debugMessages||'')+JSON.stringify(x.errorPosition||''):'');});if(failed)process.exitCode=1;
})().catch(error=>{console.error(error.message);process.exitCode=1;});
