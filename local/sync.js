'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const versionCommand='mintdesk.remoteVersion';
const delay=ms=>new Promise(resolve=>setTimeout(resolve,ms));
function compare(a,b){
  for(const v of [a,b])if(!/^\d{1,8}\.\d{1,8}\.\d{1,8}$/.test(v))throw Error('无法识别远端版本，已跳过安装');
  const x=a.split('.'),y=b.split('.');
  return x[0]-y[0] || x[1]-y[1] || x[2]-y[2];
}
async function timed(promise){
  let timer;
  try{return await Promise.race([promise,new Promise((_,reject)=>{
    timer=setTimeout(()=>reject(Error('远端响应超时')),12000);
  })]);}finally{clearTimeout(timer);}
}
function enable(v,ctx){
  if(v.env.remoteName!=='ssh-remote'||!ctx.extension||ctx.extension.extensionKind!==v.ExtensionKind.UI)return;
  const target=ctx.extension.packageJSON.bundledRemote;
  const log=v.window.createOutputChannel('MintDesk Remote');
  const file=path.join(ctx.extensionPath,'mintdesk-remote.vsix');
  let disposed=false,busy,timer,pending=false,lastPing=0,checked=false;
  const allowed=manual=>!disposed && v.env.remoteName==='ssh-remote' && v.workspace.isTrusted &&
    (manual||v.workspace.getConfiguration('mintdesk').get('autoInstallRemote',true));
  const report=(text,notify=false)=>{
    if(disposed)return;
    log.appendLine(new Date().toISOString()+' '+text);
    if(notify)void v.window.showInformationMessage('MintDesk Remote · '+text);
    return text;
  };
  async function running(){
    const names=await timed(v.commands.getCommands(true));
    if(!names.includes(versionCommand))return names.includes('mintdesk.testRemote')?'legacy':null;
    const reply=await timed(v.commands.executeCommand(versionCommand));
    if(!reply?.workspace || !reply.version)throw Error('无法确认 Remote 运行位置或版本');
    compare(reply.version,target.version);
    return reply.version;
  }
  async function check(manual){
    if(!allowed(manual))return;
    const folder=v.workspace.workspaceFolders?.find(f=>f.uri.scheme==='vscode-remote');
    if(folder)await timed(v.workspace.fs.stat(folder.uri));
    let old=await running();
    if(!old || old==='legacy'){
      // Let the remote host finish registering commands before treating it as missing.
      await delay(2000);
      if(!allowed(manual))return;
      old=await running();
    }
    if(old && old!=='legacy' && compare(old,target.version)>=0){
      pending=false;
      return report('当前运行 '+old+'，无需更新',manual);
    }
    if(pending)return report('已请求安装，请在任务结束后重载窗口，再检查版本',manual);
    if(!allowed(manual))return;
    const data=await fs.promises.readFile(file);
    if(crypto.createHash('sha256').update(data).digest('hex')!==target.sha256)throw Error('内置安装包校验失败');
    if(!allowed(manual))return;
    report((old?'升级 '+old:'未检测到 Remote')+' → '+target.version);
    await v.commands.executeCommand('workbench.extensions.installExtension',v.Uri.file(file));
    pending=true;
    if(disposed)return;
    for(let i=0;i<5;i++){
      await delay(600);
      if(disposed)return;
      const now=await running();
      if(now && now!=='legacy' && compare(now,target.version)>=0){
        pending=false;
        return report('已启用 '+now,manual);
      }
    }
    return report('已提交 '+target.version+' 安装，尚未确认生效。请在空闲时重载窗口并检查扩展是否已启用。',true);
  }
  function run(manual=false){
    if(busy)return busy;
    if(!allowed(manual))return;
    checked=true;
    busy=check(manual).catch(e=>{
      if(!disposed){
        log.appendLine(String(e.message||e));
        void v.window.showWarningMessage('MintDesk Remote 检查或安装未完成，请在输出面板查看 MintDesk Remote，连接就绪后运行「MintDesk: 检查并更新 Remote」。');
      }
    }).finally(()=>{busy=null});
    return busy;
  }
  function schedule(){
    if(!allowed(false))return;
    clearTimeout(timer);
    timer=setTimeout(()=>void run(),2500);
  }
  ctx.subscriptions.push(log,v.commands.registerCommand('mintdesk.checkRemote',()=>run(true)),
    v.workspace.onDidGrantWorkspaceTrust(schedule),
    v.workspace.onDidChangeWorkspaceFolders(schedule),
    v.workspace.onDidChangeConfiguration(e=>{if(e.affectsConfiguration('mintdesk.autoInstallRemote'))schedule()}),
    {dispose(){disposed=true;clearTimeout(timer)}});
  schedule();
  return {heartbeat(){
    const now=Date.now();
    if(checked && (!lastPing || now-lastPing>35000) && !busy)schedule();
    lastPing=now;
  }};
}
module.exports={enable,compare};
