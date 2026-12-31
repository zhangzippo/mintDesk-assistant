'use strict';
const {randomBytes} = require('crypto');
const {workspaceName} = require('./titles');

// Match direct shell commands only. A boundary keeps "runner" and "gradebook" out.
// Don't store arguments, output or other command lines.
function trialKind(value) {
  if(typeof value !== 'string')return;
  return /^[ \t]*sting[ \t]+trial[ \t]+(grade|run)(?=[ \t\r\n]|$)/.exec(value)?.[1];
}

function listenForTrials(vscode,context,deliver) {
  const window=vscode.window;
  if(typeof window?.onDidEndTerminalShellExecution!=='function')return;
  const sent=new WeakSet();
  // A shell integration execution identifies a single invocation, even across
  // terminals running identical commands. The final command line is most accurate.
  context.subscriptions.push(window.onDidEndTerminalShellExecution(({execution})=>{
    if(sent.has(execution))return;
    const kind=trialKind(execution.commandLine?.value);
    if(!kind)return;
    sent.add(execution);
    const project=workspaceName(vscode,'Terminal').replace(/\s+/g,' ').slice(0,55);
    // Local 0.1 transports only project, id and timestamp. A reserved control
    // marker distinguishes these from sanitized Codex titles on the Mac.
    deliver({source:'vscode',project:project+'\n\x1fsting:'+kind,
      id:randomBytes(32).toString('hex'),at:Date.now()});
  }));
}
module.exports={listenForTrials,trialKind};
