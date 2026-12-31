const fs=require('fs'),path=require('path'),os=require('os'),assert=require('assert/strict'),Module=require('module');
const {watch}=require('../remote/watch');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'mint-test-'));
process.env.CODEX_HOME=tmp;
const dir=path.join(tmp,'sessions');fs.mkdirSync(dir);
const now=Date.now();
function file(id,originator,source='vscode'){
 const f=path.join(dir,'rollout-'+id+'.jsonl');
 fs.writeFileSync(f,JSON.stringify({type:'session_meta',payload:{source,originator,cwd:'/work/薄荷'}})+'\n');return f;
}
function event(id,type='task_complete',time=now+2){
 return JSON.stringify({timestamp:new Date(time).toISOString(),type:'event_msg',payload:{type,turn_id:id,last_agent_message:'private'}})+'\n';
}
let events=[];
const tick=watch(e=>events.push(e),dir,()=>now);
const a=file('a','Codex Desktop'),b=file('b','codex_vscode'),c=file('c','Codex Desktop',{subagent:{}});
fs.appendFileSync(a,event('old','task_complete',now-5000)+event('cancel','turn_aborted'));
fs.appendFileSync(c,event('sub'));tick();assert.equal(events.length,0);
fs.appendFileSync(a,event('one').slice(0,28));tick();assert.equal(events.length,0);
fs.appendFileSync(a,event('one').slice(28)+event('one'));fs.appendFileSync(b,event('two'));tick();tick();
assert.deepEqual(events.map(e=>e.source).sort(),['desktop','vscode']);
assert(!JSON.stringify(events).includes('private'));
const commands=new Map();
const vscode={env:{remoteName:'ssh-remote'},commands:{registerCommand:(k,f)=>commands.set(k,f),executeCommand:async(k,e)=>commands.get(k)(e)}};
const old=Module._load;
Module._load=function(id,...args){return id==='vscode'?vscode:old.call(this,id,...args)};
const ctx={subscriptions:[]};
os.homedir=()=>tmp;
let poll;global.setInterval=f=>{poll=f};
require('../local/extension').activate(ctx);
require('../remote/extension').activate(ctx);
fs.appendFileSync(b,event('three','task_complete',Date.now()+5));poll();
const inbox=path.join(tmp,'Library/Application Support/MintDesk/Inbox');
const messages=fs.readdirSync(inbox).map(f=>JSON.parse(fs.readFileSync(path.join(inbox,f))));
assert(messages.some(m=>m.status==='ready'));
assert(messages.some(m=>m.source==='remote'&&m.project==='薄荷'));
console.log('PASS: routing, history, abort, subagent, partial lines, deduplication, mock SSH bridge');
fs.rmSync(tmp,{recursive:true});
const {threadName,workspaceName}=require('../remote/titles');
const data=fs.mkdtempSync(path.join(os.tmpdir(),'mint-titles-'));
fs.writeFileSync(path.join(data,'session_index.jsonl'),['旧名称','标题更新'].map(thread_name=>JSON.stringify({id:'key',thread_name})).join('\n')+'\n{');
assert.equal(threadName(data,'key'),'标题更新');
assert.equal(threadName(data,'missing'),'');
assert.equal(workspaceName({workspace:{getConfiguration:key=>({get:()=>key==='window'?'mockoon-body-too-large · ws-3d3c75f47e — workspace':''})}},'workspace'),'mockoon-body-too-large');
assert.equal(workspaceName({workspace:{getConfiguration:key=>({get:()=>key==='window'?'${activeEditorShort}':''})}},'fallback'),'fallback');
fs.rmSync(data,{recursive:true});
console.log('PASS: latest title, incomplete index, window template and fallback');
