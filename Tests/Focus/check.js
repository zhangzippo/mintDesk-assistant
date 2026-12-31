'use strict';
// Run with the path to the Swift probe. All files live in a private, temporary home.
const assert=require('node:assert/strict');
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),Module=require('node:module');
const {promisify}=require('node:util');
const exec=promisify(require('node:child_process').execFile);
const {enableFocus}=require('../../local/focus');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'mintdesk-focus-'));
const root=path.join(tmp,'Library','Application Support','MintDesk');
const ctx={subscriptions:[]};
const originalHome=os.homedir, load=Module._load;
const response=async (token,project='same') => {
  const {stdout}=await exec(process.argv[2],[root,token,project],{timeout:5000});
  return stdout.trim();
};
function windowMock(ssh=true){
 const state={focused:false}, ui={
  env:{remoteName:ssh?'ssh-remote':undefined},
  workspace:{workspaceFolders:[{uri:{scheme:'file',fsPath:'/test/薄荷'}}]},
  window:{state},calls:0,
  commands:{registerCommand:(name,f)=>{assert.equal(name,'mintdesk.receive');ui.receive=f;return {dispose(){}};},
   executeCommand:async command=>{
    assert.equal(command,'workbench.action.focusWindow');
    ui.calls++;
    if(ui.refuse)throw Error('Not available');
    setTimeout(()=>{state.focused=true},55);
   }}
 };
 return ui;
}
async function run(){
 const a=windowMock(),b=windowMock();
 os.homedir=()=>tmp;
 Module._load=function(id,...args){return id==='vscode'?a:load.call(this,id,...args)};
 require('../../local/extension').activate(ctx);
 Module._load=load;os.homedir=originalHome;
 const tokenB=enableFocus(b,ctx,root);
 const id='a'.repeat(64);
 a.receive({source:'vscode',project:'same\n\x1fsting:grade',at:Date.now(),id,windowToken:tokenB});
 const notice=JSON.parse(fs.readFileSync(path.join(root,'Inbox',id+'.json'),'utf8'));
 assert.equal(notice.project,'same\n\x1fsting:grade');
 const tokenA=notice.windowToken;
 assert.match(tokenA,/^[0-9a-f]{32}$/);
 assert.notEqual(tokenA,tokenB);
 assert.equal(a.calls+b.calls,0);
 assert.equal(await response(tokenA),'focused');
 assert.equal(a.calls,1);assert.equal(b.calls,0);
 assert.equal(await response(tokenB),'focused');
 assert.equal(a.calls,1);assert.equal(b.calls,1);
 assert.equal(await response('../invalid'),'unavailable');
 b.refuse=true;
 assert.equal(await response(tokenB),'failed');
 assert.equal(b.calls,2);
 const c=windowMock(false),d=windowMock(false);
 enableFocus(c,ctx,root);
 assert.equal(await response('local','薄荷'),'focused');
 assert.equal(c.calls,1);
 assert.equal(await response('local','薄'),'unavailable');
 enableFocus(d,ctx,root);
 assert.equal(await response('local','薄荷'),'ambiguous');
 assert.equal(c.calls,1);assert.equal(d.calls,0);
 for(const x of ctx.subscriptions)x.dispose();
 assert.equal(await response(tokenA),'unavailable');
 assert.deepEqual(fs.readdirSync(path.join(root,'Focus')),[]);
 console.log('PASS: SSH receipt, same titles, rejected override, delayed focus, unavailable command, local roots, duplicates and closed windows');
}
run().finally(()=>{
 Module._load=load;os.homedir=originalHome;
 fs.rmSync(tmp,{recursive:true,force:true});
}).catch(e=>{console.error(e);process.exitCode=1});
