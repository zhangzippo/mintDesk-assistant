import AppKit

final class Agent:NSObject,NSApplicationDelegate,NSMenuDelegate {
    let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let panel=PetPanel(contentRect:NSRect(x:0,y:0,width:294,height:241),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let pet=Pet(frame:NSRect(x:22,y:0,width:250,height:241))
    let noticePanel=NSPanel(contentRect:NSRect(x:0,y:0,width:294,height:166),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let card=Bubble(frame:NSRect(x:0,y:0,width:294,height:166))
    func placeNotice() {
        guard let area = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let above = panel.frame.minY + 224
        let size = noticePanel.frame.size
        let below = above + size.height > area.maxY
        card.pointsUp = below
        let y = below ? panel.frame.minY - size.height : above
        let origin = NSPoint(x:max(area.minX,min(panel.frame.minX,area.maxX-size.width)),
                             y:max(area.minY,min(y,area.maxY-size.height)))
        if origin != noticePanel.frame.origin { noticePanel.setFrameOrigin(origin) }
    }
    let menu=NSMenu()
    private var listener: DispatchSourceTimer?
    let inbox=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MintDesk/Inbox")
    var status="正在连接",remote="等待远程连接",mute=false,hidden=false
    var seen=Set<String>(), queue=NoticeQueue()
    var recent:Notice?,focusError:String?
    var hoverEnabled=false
    var focusTask:Task<Void,Never>?
    var localInfo="等待检查",checkingLocal=false
    var launchObserver:NSObjectProtocol?
    @objc func checkLocal(){
        guard !checkingLocal else{return}
        guard let cli=LocalExtension.codeCLI(),let resources=Bundle.main.resourceURL else{
            localInfo="未找到 VS Code";return
        }
        checkingLocal=true
        localInfo="检查中…"
        DispatchQueue.global(qos:.utility).async {
            let result=LocalExtension.synchronize(cli:cli,resources:resources)
            DispatchQueue.main.async {self.localInfo=result;self.checkingLocal=false}
        }
    }
    var uptime:TimeInterval {ProcessInfo.processInfo.systemUptime}
    var last="尚无完成事件"
    var now:TimeInterval { Date().timeIntervalSince1970 }
    func applicationDidFinishLaunching(_ n:Notification){
        item.button?.title="薄荷";item.menu=menu;menu.delegate=self
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.level = .floating
        panel.hasShadow=false;panel.hidesOnDeactivate=false;panel.isMovableByWindowBackground=false
        panel.acceptsMouseMovedEvents=true
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        pet.bounds = Pet.canvas
        panel.contentView!.addSubview(pet)
        noticePanel.isOpaque=false;noticePanel.backgroundColor = .clear
        noticePanel.level = .floating;noticePanel.hasShadow=false
        noticePanel.hidesOnDeactivate=false;noticePanel.isMovableByWindowBackground=false
        noticePanel.collectionBehavior=panel.collectionBehavior
        noticePanel.contentView!.addSubview(card)
        NotificationCenter.default.addObserver(self,selector:#selector(petMoved),name:NSWindow.didMoveNotification,object:panel)
        card.installButtons()
        card.go.target=self;card.go.action=#selector(openCurrent)
        card.closeButton.target=self;card.closeButton.action=#selector(dismiss)
        card.isHidden=true
        pet.onFinish = { [weak self] in
            guard let self, self.hidden, self.queue.current == nil else {return}
            self.pet.hide()
        }
        reset();pet.prepare();panel.orderFrontRegardless()
        Timer.scheduledTimer(withTimeInterval:0.05,repeats:true){[weak self] _ in
            guard let s=self else{return}
            s.pet.refreshHover()
            let pointer=s.card.convert(s.noticePanel.mouseLocationOutsideOfEventStream,from:nil)
            let inside=s.card.bounds.contains(pointer)
            if !inside{s.hoverEnabled=true}
            if s.queue.expired(at:s.uptime,hover:!s.card.go.isEnabled || (s.hoverEnabled && inside)){s.dismiss()}
        }
        checkLocal()
        launchObserver=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didLaunchApplicationNotification,object:nil,queue:.main){[weak self] event in
            guard let app=event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier==LocalExtension.codeID else{return}
            self?.checkLocal()
        }
        startLocal()
        readRemote()
        if CommandLine.arguments.contains("--preview"){test()}
        else if queue.current == nil {pet.play(CommandLine.arguments.contains("--stretch") ? .stretch : .greet)}
        Timer.scheduledTimer(withTimeInterval:1,repeats:true){[weak self] _ in self?.readRemote()}
    }
    @objc func petMoved(_ note:Notification) {
        if !card.isHidden { placeNotice() }
    }
    func startLocal(){
        let watch = LocalWatch { [weak self] data in
            DispatchQueue.main.async { self?.accept(data,false) }
        }
        let timer = DispatchSource.makeTimerSource(queue:DispatchQueue(label:"mint.local",qos:.utility))
        timer.schedule(deadline:.now(),repeating:.milliseconds(1200),leeway:.milliseconds(100))
        timer.setEventHandler { autoreleasepool { watch.tick() } }
        listener = timer
        timer.resume()
    }
    func readRemote(){
        remote="等待远程连接"
        guard let paths=try? FileManager.default.contentsOfDirectory(at:inbox,includingPropertiesForKeys:nil) else{return}
        let sorted=paths.sorted{ a,b in
            let x=(try? a.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let y=(try? b.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return x<y
        }
        for url in sorted where url.pathExtension=="json" {
            guard let data=try? Data(contentsOf:url) else{continue}
            accept(data,true)
            if url.lastPathComponent != "status.json" && url.lastPathComponent.range(of:"^[0-9a-f]{64}\\.json$",options:.regularExpression) != nil {try? FileManager.default.removeItem(at:url)}
        }
    }
    func accept(_ data:Data,_ ssh:Bool){
        guard let d=try? JSONSerialization.jsonObject(with:data) as? [String:Any] else{return}
        let age=now - ((d["at"] as? Double) ?? 0)/1000
        if let state=d["status"] as? String{
            let info=state=="ready" ? "监听中":"未找到会话目录"
            if !ssh{status=info}else if age<45{remote=info}
            return
        }
        guard let id=d["id"] as? String,let name=d["project"] as? String,age<300,seen.insert(id).inserted else{return}
        let client=ssh ? "VSCode SSH":((d["source"] as? String)=="desktop" ? "Codex App":"VS Code")
        let parts=name.split(separator:"\n",maxSplits:1)
        let project=String(parts.first ?? "Codex")
        let title=ssh ? (parts.count==2 ? String(parts[1]):""):(d["title"] as? String ?? "")
        let terminal:String?
        switch ssh ? title : "" {
        case "\u{1F}sting:grade": terminal="任务评分结束"
        case "\u{1F}sting:run": terminal="任务试跑结束"
        default: terminal=nil
        }
        let target:Target = client=="Codex App" ? .codex((d["threadId"] as? String).flatMap(UUID.init(uuidString:))) : .code(project,ssh:ssh,token:ssh ? d["windowToken"] as? String : nil)
        queue.enqueue(Notice(client:client,project:project,title:title,terminal:terminal,target:target))
        advance()
    }
    @objc func dismiss(){
        guard queue.current != nil else{return}
        if !card.go.isEnabled {focusTask?.cancel();card.go.isEnabled=true}
        card.isHidden=true
        noticePanel.orderOut(nil)
        queue.clear()
        pet.notifying=false
        if hidden{pet.hide()}
        advance()
    }
    @objc func openCurrent(){
        guard let n=queue.current,card.go.isEnabled else{return}
        if case .preview=n.target{dismiss();return}
        focus(n,fromCard:true)
    }
    func focus(_ n:Notice,fromCard:Bool=false){
        guard card.go.isEnabled else{return}
        focusTask?.cancel()
        if fromCard {
            card.go.isEnabled=false
            card.go.title="切换中…"
        }
        focusTask=Task { @MainActor [weak self] in
            guard !Task.isCancelled,let self else{return}
            let error=await n.target.focus()
            guard !Task.isCancelled else{return}
            self.focusError=error
            if fromCard { self.card.go.isEnabled=true }
            if let error {
                self.recent=n
                if fromCard {
                    self.card.speaker="切换未完成"
                    self.card.terminalMessage=error
                    self.card.toolTip=error
                    self.card.go.title="重试  ↗"
                    self.card.needsDisplay=true
                    self.queue.extend(at:self.uptime)
                }
                NSSound.beep()
            } else if fromCard {
                self.recent=n
                self.dismiss()
            }
        }
    }
    @objc func reopen(){if let n=recent{focus(n)}}
    func advance(){
        guard let n=queue.advance(at:uptime) else{return}
        let (client,name,thread,terminal)=(n.client,n.project,n.title,n.terminal)
        last=[client,name,terminal ?? thread].filter{!$0.isEmpty}.joined(separator:" · ")
        if case .preview=n.target {card.go.title="知道啦"} else {
            card.go.title="前往任务  ↗"
            if focusError==nil {recent=n}
        }
        card.speaker=client
        card.project=name.components(separatedBy:.newlines).joined(separator:" ")
        card.terminalMessage=terminal
        card.thread=terminal == nil ? thread : ""
        card.toolTip=[client,terminal ?? thread,name].filter{!$0.isEmpty}.joined(separator:" · ")
        card.needsDisplay=true
        placeNotice()
        // A pointer left on the previous button must not pause the next notice.
        hoverEnabled = !card.bounds.contains(card.convert(noticePanel.mouseLocationOutsideOfEventStream,from:nil))
        pet.notifying=true
        card.isHidden=false;panel.orderFrontRegardless();noticePanel.orderFrontRegardless();pet.play(.celebrate)
        if !mute {NSSound(named:"Glass")?.play()}
    }
    func menuNeedsUpdate(_ m:NSMenu){
        m.removeAllItems()
        func row(_ label:String,_ action:Selector?=nil){
            let r=m.addItem(withTitle:label,action:action,keyEquivalent:"");r.target=self
        }
        row("Codex App  ·  "+status);row("MintDesk Local  ·  "+localInfo);row("VSCode SSH  ·  "+remote);row("最近  ·  "+String(last.prefix(100)))
        if let info=focusError{row(info)}
        if let n=recent{row("前往任务 · "+String((n.terminal ?? (n.title.isEmpty ? n.project:n.title)).prefix(25)),#selector(reopen))}
        m.addItem(.separator())
        if !checkingLocal {row("检查并更新 Local 扩展",#selector(checkLocal))}
        let previews=NSMenu(title:"试播动作")
        previews.autoenablesItems=false
        for motion in Motion.allCases {
            let title=String(format:"%02d  ",motion.previewNumber)+motion.title
            let option=previews.addItem(withTitle:title,action:#selector(previewMotion(_:)),keyEquivalent:"")
            option.target=self
            option.representedObject=motion.rawValue
            option.isEnabled=queue.current == nil
        }
        let preview=m.addItem(withTitle:previews.title,action:nil,keyEquivalent:"")
        preview.submenu=previews
        row("试播通知",#selector(test));row(hidden ? "常驻显示":"仅通知时显示",#selector(toggle))
        row(mute ? "开启提示音":"静音",#selector(sound));row("回到右下角",#selector(reset))
        m.addItem(.separator());row("退出薄荷",#selector(quit))
    }
    @objc func reset(){if let b=NSScreen.main?.visibleFrame{panel.setFrameOrigin(NSPoint(x:b.maxX-294,y:b.minY))}}
    @objc func test(){queue.enqueue(Notice(client:"薄荷",project:"MintDesk",title:"通知预览",terminal:nil,target:.preview));advance()}
    @objc func previewMotion(_ sender:NSMenuItem) {
        guard queue.current == nil,let raw=sender.representedObject as? String,
              let motion=Motion(rawValue:raw) else{return}
        panel.orderFrontRegardless()
        pet.play(motion)
    }
    @objc func toggle(){
        hidden.toggle()
        guard queue.current == nil else{return}
        if hidden {pet.hide()} else {panel.orderFrontRegardless();pet.play(.greet)}
    }
    @objc func sound(){mute.toggle()}
    @objc func quit(){NSApp.terminate(nil)}
    func applicationWillTerminate(_ n:Notification){listener?.cancel()}
}
let app=NSApplication.shared
let agent=Agent()
app.setActivationPolicy(.accessory)
app.delegate=agent
app.run()
