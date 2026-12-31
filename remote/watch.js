'use strict';
const fs = require('fs'), path = require('path'), os = require('os');
const {threadName}=require('./titles');
const { StringDecoder } = require('string_decoder');
const { createHash } = require('crypto');
function source(p) {
  if (typeof p.source !== 'string' || !['vscode','appServer','desktop'].includes(p.source)) return;
  if (/desktop|codex app/i.test(p.originator || '') || p.source==='desktop') return 'desktop';
  if (p.source==='vscode' || /vscode/i.test(p.originator || '')) return 'vscode';
}
function watch(send,root=path.join(process.env.CODEX_HOME||path.join(os.homedir(),'.codex'),'sessions'),clock=Date.now) {
  const start=clock(), tracked=new Map(), seen=new Set();
  let lastScan=0;
  function discover(dir,depth=0) {
    if(depth>3) return;
    for(const e of fs.readdirSync(dir,{withFileTypes:true})) {
      const f=path.join(dir,e.name);
      if(e.isDirectory() && /^\d+$/.test(e.name)) discover(f,depth+1);
      if(!e.isFile() || !/^rollout-.*\.jsonl$/.test(e.name) || tracked.has(f)) continue;
      try {
        const st=fs.statSync(f);
        if(st.mtimeMs<start-60000) continue;
        const fd=fs.openSync(f,'r');
        const buf=Buffer.alloc(131072);
        let n;try {n=fs.readSync(fd,buf,0,buf.length,0)} finally {fs.closeSync(fd)}
        const first=JSON.parse(buf.toString('utf8',0,n).split('\n')[0]);
        if(first.type!=='session_meta')continue;
        const p=first.payload, kind=source(p);
        tracked.set(f,{kind,thread:p.id,project:path.basename(p.cwd||'')||'Codex',pos:Math.max(0,st.size-1048576),pending:'',decoder:new StringDecoder('utf8')});
      } catch {} // session header may still be in flight
    }
  }
  function processLine(s,line) {
    if(!line.includes('task_complete'))return;
    let e;try{e=JSON.parse(line)}catch{return}
    const p=e.payload;
    if(e.type!=='event_msg'||p?.type!=='task_complete'||!p.turn_id)return;
    const at=Date.parse(e.timestamp);
    if(!Number.isFinite(at)||at<start||seen.has(p.turn_id))return;
    seen.add(p.turn_id);
    if(seen.size>4096)seen.delete(seen.values().next().value);
    send({...(s.kind==="desktop"?{threadId:s.thread}:{}),title:threadName(path.dirname(root),s.thread),source:s.kind,project:s.project.slice(0,80),id:createHash('sha256').update(p.turn_id).digest('hex'),at});
  }
  function tick(){
    if(!fs.existsSync(root))return false;
    if(clock()-lastScan>=3000){discover(root);lastScan=clock()}
    for(const [f,s] of tracked){
      if(!s.kind)continue;
      try{
        const size=fs.statSync(f).size;
        if(size<s.pos){tracked.delete(f);continue}
        if(size===s.pos)continue;
        const fd=fs.openSync(f,'r');
        try{
          const buf=Buffer.alloc(65536);
          while(s.pos<size){
            const n=fs.readSync(fd,buf,0,Math.min(buf.length,size-s.pos),s.pos);
            if(!n)break;
            s.pos+=n;
            const lines=(s.pending+s.decoder.write(buf.subarray(0,n))).split('\n');
            s.pending=lines.pop();
            if(s.pending.length>4194304)s.pending='';
            for(const line of lines)processLine(s,line);
          }
        }finally{fs.closeSync(fd)}
      }catch{tracked.delete(f)}
    }
    return true;
  }
  return tick;
}
module.exports={watch,source};
if(require.main===module){
 const emit=e=>console.log(JSON.stringify(e));
 const scan=watch(emit);
 let status;
 const tick=()=>{let ok=false;try{ok=scan()}catch{}
 if(ok!==status){emit({status:ok?'ready':'missing'});status=ok}};
 tick();setInterval(tick,1200);
}
