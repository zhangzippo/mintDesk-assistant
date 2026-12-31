import json,zipfile,pathlib

def add(z,name,file):
 info=zipfile.ZipInfo(name)
 info.compress_type=zipfile.ZIP_DEFLATED
 z.writestr(info,file.read_bytes())

for folder,kind in [('remote','workspace'),('local','ui')]:
 name='mintdesk-'+folder
 cmd='mintdesk.receive' if folder=='local' else 'mintdesk.testRemote'
 c={'commands':[{'command':cmd,'title':'MintDesk: '+('接收通知' if folder=='local' else '测试远程通知')}]}
 if folder=='local':c['menus']={'commandPalette':[{'command':cmd,'when':'false'}]}
 version='0.4.0' if folder=='remote' else '0.3.0'
 if folder=='remote':
  c['commands'].append(dict(command='mintdesk.remoteVersion',title='MintDesk: 查询 Remote 版本'))
  c['menus']={'commandPalette':[dict(command='mintdesk.remoteVersion',when='false')]}
 else:
  c['commands'].append(dict(command='mintdesk.checkRemote',title='MintDesk: 检查并更新 Remote',enablement='remoteName == ssh-remote && isWorkspaceTrusted'))
  c['menus']['commandPalette'].append(dict(command='mintdesk.checkRemote',when='remoteName == ssh-remote'))
  c['configuration']={'title':'MintDesk','properties':{'mintdesk.autoInstallRemote':{'type':'boolean','scope':'application','default':True,'description':'连接受信任的 SSH 窗口时自动安装或升级 MintDesk Remote。'}}}
 if folder=='remote':c['configuration']={'title':'MintDesk','properties':{'mintdesk.taskName':{'type':'string','default':'','scope':'window','description':'远程任务名，留空时从窗口标题获取。'}}}
 engine='^1.93.0' if folder=='remote' else '^1.85.0'
 p=dict(name=name,displayName='MintDesk '+folder.title(),version=version,publisher='mintdesk',engines=dict(vscode=engine),extensionKind=[kind],activationEvents=['onStartupFinished','onCommand:'+cmd],main='./extension.js',contributes=c)
 if folder=='local':
  import hashlib
  remote=pathlib.Path('dist/mintdesk-remote.vsix')
  p['bundledRemote']=dict(version=json.loads(pathlib.Path('remote/package.json').read_text())['version'],sha256=hashlib.sha256(remote.read_bytes()).hexdigest())
 pathlib.Path(folder,'package.json').write_text(json.dumps(p,ensure_ascii=False,indent=2))
 with zipfile.ZipFile('dist/'+name+'.vsix','w',8) as z:
  for f in sorted(pathlib.Path(folder).glob('*.*')):
   if f.suffix=='.js' or f.name=='package.json': add(z,'extension/'+f.name,f)
  if folder=='local': add(z,'extension/mintdesk-remote.vsix',remote)
  z.writestr(zipfile.ZipInfo('[Content_Types].xml'),'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="vsix" ContentType="application/octet-stream"/><Default Extension="json" ContentType="application/json"/><Default Extension="js" ContentType="application/javascript"/><Default Extension="vsixmanifest" ContentType="text/xml"/></Types>')
  z.writestr(zipfile.ZipInfo('extension.vsixmanifest'),f'''<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011"><Metadata><Identity Language="en-US" Id="{name}" Version="{version}" Publisher="mintdesk"/><DisplayName>MintDesk {folder}</DisplayName><Description>MintDesk notifications</Description><Properties><Property Id="Microsoft.VisualStudio.Code.Engine" Value="{engine}"/><Property Id="Microsoft.VisualStudio.Code.ExtensionKind" Value="{kind}"/></Properties></Metadata><Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation><Dependencies/><Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/></Assets></PackageManifest>''')
