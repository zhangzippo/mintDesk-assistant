'use strict';
const fs = require('fs'), path = require('path');
const {randomBytes, createHash} = require('crypto');

const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
async function focusWindow(vscode) {
  // The workbench routes this to the native window owning this UI extension.
  // A successful command alone doesn't prove that macOS moved focus.
  await vscode.commands.executeCommand('workbench.action.focusWindow');
  for (let i = 0; i < 24; i++) {
    if (vscode.window.state.focused) return true;
    await wait(50);
  }
  return vscode.window.state.focused;
}

function localKeys(workspace) {
  return (workspace?.workspaceFolders || []).filter(f => f.uri.scheme === 'file').map(f =>
    createHash('sha256').update(path.basename(f.uri.fsPath).normalize('NFC')).digest('hex'));
}

function enableFocus(vscode, context, root) {
  if (vscode.env.remoteName && vscode.env.remoteName !== 'ssh-remote') return;
  const dir = path.join(root,'Focus');
  const token = randomBytes(16).toString('hex');
  const registration = path.join(dir, token+'.window');
  const inFlight = new Set();
  let watcher, fallback, closed = false;
  function register() {
    if (closed) return;
    const keys = vscode.env.remoteName ? [] : localKeys(vscode.workspace);
    const tmp = registration+'.tmp';
    fs.writeFileSync(tmp, JSON.stringify({pid:process.pid,keys}), {mode:0o600});
    fs.renameSync(tmp,registration);
  }
  function close() {
    closed = true;
    watcher?.close();
    if (fallback) clearInterval(fallback);
    try { fs.unlinkSync(registration); } catch {}
  }
  async function check(name) {
    if (closed || !name?.startsWith(token+'.') || !/^[a-f0-9]{32}\.[a-f0-9]{32}\.request$/.test(name) || inFlight.has(name)) return;
    const request = path.join(dir, name);
    inFlight.add(name);
    try {
      // Only fresh, local clicks. No command, path or argument is read from a notification.
      const stats = fs.lstatSync(request);
      if (!stats.isFile() || stats.size !== 0 || Math.abs(Date.now()-stats.mtimeMs) > 2000) return;
      let focused = false;
      try { focused = await focusWindow(vscode); } catch {}
      fs.renameSync(request, request+(focused ? '.ok' : '.failed'));
    } catch {} // request already consumed or withdrawn by the app
    finally { inFlight.delete(name); }
  }
  function scan() {
    try { for (const entry of fs.readdirSync(dir)) void check(entry); } catch {}
  }
  function fallbackScan() {
    if (closed || fallback) return;
    watcher?.close();
    // Some hosts cannot allocate a filesystem watcher. Poll only on those hosts.
    fallback = setInterval(scan, 450);
    fallback?.unref?.();
  }
  try {
    fs.mkdirSync(dir,{recursive:true,mode:0o700});
    try {
      watcher = fs.watch(dir,{persistent:false}, (_,name) => name ? void check(name) : scan());
      watcher.on('error',fallbackScan);
    } catch { fallbackScan(); }
    register();
    context.subscriptions.push({dispose:close});
    if (!vscode.env.remoteName && vscode.workspace?.onDidChangeWorkspaceFolders) {
      context.subscriptions.push(vscode.workspace.onDidChangeWorkspaceFolders(() => {
        try { register(); } catch { close(); }
      }));
    }
    return token;
  } catch { close(); return undefined; } // Notification delivery must still work.
}
module.exports={enableFocus,focusWindow};
