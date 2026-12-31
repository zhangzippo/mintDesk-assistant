'use strict';
const fs=require('fs'),path=require('path');
const clean=s=>typeof s==='string'?s.replace(/[\x00-\x1f\x7f]/g,' ').trim().slice(0,120):'';
function threadName(home,id) {
 if (!id) return '';
 try {
  const file=path.join(home,'session_index.jsonl');
  const fd=fs.openSync(file,'r');
  try {
   let end=fs.fstatSync(fd).size,carry='';
   while(end>0) {
    const length=Math.min(65536,end); end-=length;
    const chunk=Buffer.alloc(length);
    fs.readSync(fd,chunk,0,length,end);
    const lines=(chunk.toString('latin1')+carry).split('\n');
    carry=end?lines.shift():'';
    for(let i=lines.length-1;i>=0;i--){
     if(!lines[i].includes(id))continue;
     try{const row=JSON.parse(Buffer.from(lines[i],'latin1').toString('utf8'));
      if(row.id===id)return clean(row.thread_name);
     }catch{}
    }
   }
  } finally {fs.closeSync(fd)}
 }catch{}
 return '';
}
function workspaceName(vscode,fallback) {
 const ws=vscode.workspace;
 const override=clean(ws?.getConfiguration('mintdesk')?.get('taskName'));
 const template=clean(ws?.getConfiguration('window')?.get('title'));
 const prefix=template.split(/\s*[·—|]|\s+ws-[\da-f]+|\$\{/i)[0].trim();
 return override || (prefix&&!/^ws-[a-f0-9]+$/i.test(prefix)?prefix:'') || clean(ws?.name) || fallback;
}
module.exports={threadName,workspaceName};
