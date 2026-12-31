const vscode=require('vscode'),fs=require('fs'),os=require('os'),path=require('path');
exports.activate=ctx=>{
 const root=path.join(os.homedir(),'Library','Application Support','MintDesk');
 const dir=path.join(root,'Inbox');
 const manager=require('./sync').enable(vscode,ctx);
 const windowToken=require('./focus').enableFocus(vscode,ctx,root);
 ctx.subscriptions.push(vscode.commands.registerCommand('mintdesk.receive',e=>{
  if(vscode.env.remoteName!=='ssh-remote'||!e)return;
  fs.mkdirSync(dir,{recursive:true,mode:0o700});
  const ping=['ready','missing'].includes(e.status);
  if(!ping&&(!/^[a-f0-9]{64}$/.test(e.id)||typeof e.project!=='string'||!Number.isFinite(e.at)))return;
  if(ping)manager?.heartbeat();
  const name=ping?'status':String(e.id);
  const payload=ping?{status:e.status,at:Date.now()}:{project:e.project.substring(0,80),id:name,at:e.at,source:'remote',windowToken};
  const tmp=path.join(dir,name+'.'+process.pid+'.tmp');
  fs.writeFileSync(tmp,JSON.stringify(payload),{mode:0o600});fs.renameSync(tmp,path.join(dir,name+'.json'));
 }));
}
