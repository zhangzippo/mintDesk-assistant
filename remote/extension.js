const vscode=require('vscode'),{watch}=require('./watch');
const {workspaceName,threadName}=require('./titles');
// Keep the 0.1 local receiver compatible with new remote windows.
function formatEvent(e){
 const task=workspaceName(vscode,e.project).replace(/\s+/g,' ').slice(0,38);
 return {...e,project:e.title?task+'\n'+e.title.slice(0,79-task.length):task};
}
function probe(){
 const fs=require('fs'),path=require('path');
 const home=process.env.CODEX_HOME||path.join(require('os').homedir(),'.codex');
 let found=false;
 try{
  const index=path.join(home,'session_index.jsonl');
  const fd=fs.openSync(index,'r');
  try{
   const n=fs.fstatSync(fd).size,b=Buffer.alloc(Math.min(n,16384));
   fs.readSync(fd,b,0,b.length,n-b.length);
   for(const line of b.toString().split('\n').reverse()){
    try{if(threadName(home,JSON.parse(line).id)){found=true;break}}catch{}
   }
  }finally{fs.closeSync(fd)}
 }catch{}
 return found?'测试 · 可读取会话标题':'测试 · 暂无会话标题';
}
exports.activate=ctx=>{
 ctx.subscriptions.push(vscode.commands.registerCommand('mintdesk.remoteVersion',()=>({
   version:ctx.extension.packageJSON.version, workspace:ctx.extension.extensionKind===vscode.ExtensionKind.Workspace
 })));
 if(vscode.env.remoteName!=='ssh-remote')return;
 const deliver=e=>vscode.commands.executeCommand('mintdesk.receive',e).catch(()=>{});
 require('./terminal').listenForTrials(vscode,ctx,deliver);
 const tick=watch(e=>{if(e.source==='vscode')deliver(formatEvent(e))});
 let next=0;
 function poll(){
   let ok=false;try{ok=tick()}catch{}
   if(Date.now()>next){deliver({status:ok?'ready':'missing'});next=Date.now()+15000}
 }
 poll();const timer=setInterval(poll,1200);
 ctx.subscriptions.push({dispose:()=>clearInterval(timer)},vscode.commands.registerCommand('mintdesk.testRemote',()=>deliver(formatEvent({source:'vscode',project:'远程通道测试',title:probe(),at:Date.now(),id:require('crypto').randomBytes(32).toString('hex')}))));
}
