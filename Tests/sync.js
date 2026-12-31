'use strict';
const assert=require('node:assert/strict'),path=require('node:path');
const {enable,compare}=require('../local/sync');
assert(compare('0.10.0','0.4.0')>0);
assert.throws(()=>compare('unknown','0.4.0'));
const original=setTimeout;
global.setTimeout=(fn,ms)=>original(fn,ms===12000?1000:ms===2500?500:1);
function fixture(version,opts={}){
 const calls=[],handlers={},log=[],warn=[];
 let trusted=opts.trusted!==false;
 const commands={
  registerCommand:(name,fn)=>{handlers[name]=fn;return {dispose(){}}},
  getCommands:async()=>version==='legacy'?['mintdesk.testRemote']:version?['mintdesk.remoteVersion']:[],
  async executeCommand(cmd,uri){
   if(cmd==='mintdesk.remoteVersion')return {version,workspace:!opts.wrongHost};
   assert.equal(cmd,'workbench.extensions.installExtension');
   assert.equal(uri,path.resolve(__dirname,'../dist/mintdesk-remote.vsix'));
   calls.push(uri);
   if(!opts.stale)version='0.4.0';
  }
 };
 const on=()=>({dispose(){}});
 const v={env:{remoteName:opts.remote??'ssh-remote'},ExtensionKind:{UI:1},Uri:{file:x=>x},commands,
  window:{createOutputChannel:()=>({appendLine:t=>log.push(t),dispose(){}}),showInformationMessage:()=>{},showWarningMessage:t=>warn.push(t)},
  workspace:{get isTrusted(){return trusted},getConfiguration:()=>({get:()=>!opts.off}),workspaceFolders:[{uri:{scheme:'vscode-remote'}}],
   fs:{stat:async()=>{if(opts.offline)throw Error('offline')}},
   onDidGrantWorkspaceTrust:on,onDidChangeWorkspaceFolders:on,onDidChangeConfiguration:on}};
 const pkg=JSON.parse(JSON.stringify(require('../local/package.json')));
 if(opts.corrupt)pkg.bundledRemote.sha256='bad';
 const ctx={extension:{packageJSON:pkg,extensionKind:1},extensionPath:path.resolve(__dirname,'../dist'),subscriptions:[]};
 const manager=enable(v,ctx);
 return {calls,warn,manager,check:handlers['mintdesk.checkRemote'],close(){ctx.subscriptions.forEach(x=>x.dispose())}};
}
(async()=>{
 for(const remote of ['','wsl','dev-container'])assert(!fixture(null,{remote}).manager);
 for(const [ver,opts,expected,warning] of [[null,{},1],['legacy',{stale:true},1],['0.3.9',{},1],['0.4.0',{},0],['1.0.0',{},0],[null,{trusted:false},0],[null,{corrupt:true},0,true],['0.3.9',{wrongHost:true},0,true],['invalid',{},0,true],[null,{offline:true},0,true]]){
  const f=fixture(ver,opts);
  await Promise.all([f.check(),f.check()]);
  await f.check();
  assert.equal(f.calls.length,expected);assert.equal(!!f.warn.length,!!warning);
  f.close();
 }
 const off=fixture(null,{off:true});
 await new Promise(r=>original(r,520));
 assert.equal(off.calls.length,0);off.close();
 console.log('PASS: SSH gating, trust, disabled auto-check, versions, offline, integrity, dedup and pending reload');
})().catch(e=>{console.error(e);process.exitCode=1});
