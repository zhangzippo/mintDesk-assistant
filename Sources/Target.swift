import AppKit
import ApplicationServices

enum Target {
    case codex(UUID?)
    case code(String, ssh: Bool, token: String?)
    case preview

    static func matches(_ title:String,project:String)->Bool {
        let label=title.trimmingCharacters(in:.whitespacesAndNewlines)
        let name=project.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty else{return false}
        if label==name{return true}
        if ["workspace","Terminal","Codex"].contains(name){return false}
        let escaped=NSRegularExpression.escapedPattern(for:name)
        // VS Code can append a remote label, change separators and mark dirty editors.
        let boundary=#"(?:\s+[—–|·-]\s+)"#
        let pattern=#"(?:^|"# + boundary + #")(?:[●•]\s*)?"# + escaped
            + #"(?:\s+\[SSH:[^\]]+\])?(?:$|"# + boundary + ")"
        return label.range(of:pattern,options:.regularExpression) != nil
    }
    // Only invoked by an explicit click. Never access the editor or terminal contents.
    @MainActor func focus() async -> String? {
        switch self {
        case .preview:return nil
        case .codex(let thread):
            if let id=thread,let url=URL(string:"codex://threads/"+id.uuidString.lowercased()),NSWorkspace.shared.open(url){return nil}
            if let app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.openai.codex").first,app.activate(){return nil}
            return "未找到 Codex 窗口"
        case .code(let project,let ssh,let token):
            let apps=NSRunningApplication.runningApplications(withBundleIdentifier:"com.microsoft.VSCode")
            guard !apps.isEmpty else{return "VS Code 未运行"}
            let result=await WindowFocus().request(project:project,ssh:ssh,token:token)
            guard !Task.isCancelled else{return nil}
            switch result {
            case .focused: return nil
            case .ambiguous: return "存在同名窗口 · "+project
            case .failed:
                // Do not switch a different, similarly named window on a late acknowledgement.
                return "VS Code 未确认切换，请从薄荷菜单重试"
            case .unavailable: break
            }
            if ssh && token != nil { return "原窗口已关闭或重载，请查看最新通知" }
            // Compatibility with Local 0.1 and local projects outside an open root.
            let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
            guard AXIsProcessTrustedWithOptions(options) else{return "请在系统设置的辅助功能中允许薄荷，然后从菜单重试"}
            func value(_ element:AXUIElement,_ key:String)->CFTypeRef? {
                var raw:CFTypeRef?
                guard AXUIElementCopyAttributeValue(element,key as CFString,&raw) == .success else{return nil}
                return raw
            }
            var matches=[(NSRunningApplication,AXUIElement,AXUIElement)]()
            for app in apps {
                let ax=AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(ax,0.5)
                let windows=value(ax,kAXWindowsAttribute) as? [AXUIElement] ?? []
                for window in windows where Self.matches(value(window,kAXTitleAttribute) as? String ?? "",project:project) {
                    matches.append((app,ax,window))
                }
            }
            guard matches.count==1,let (app,ax,window)=matches.first else{return matches.isEmpty ? "未找到对应窗口 · "+project:"存在同名窗口 · "+project}
            if app.isHidden { app.unhide() }
            if value(window,kAXMinimizedAttribute) as? Bool == true {
                AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
            }
            for attempt in 0..<12 {
                if Task.isCancelled{return nil}
                if attempt==0 || attempt==4 {
                    AXUIElementSetAttributeValue(window,kAXMainAttribute as CFString,kCFBooleanTrue)
                    AXUIElementPerformAction(window,kAXRaiseAction as CFString)
                    app.activate()
                    AXUIElementSetAttributeValue(ax,kAXFocusedWindowAttribute as CFString,window)
                }
                try? await Task.sleep(nanoseconds:80_000_000)
                if app.isActive,let focused=value(ax,kAXFocusedWindowAttribute),
                   CFEqual(focused,window) {return nil}
            }
            return "无法切换窗口 · "+project
        }
    }
}

struct Notice {
    let client:String
    let project:String
    let title:String
    let terminal:String?
    let target:Target
}

struct NoticeQueue {
    private var backlog=[Notice]()
    private(set) var current:Notice?
    private var deadline:TimeInterval=0
    private var pausedAt:TimeInterval?
    mutating func enqueue(_ n:Notice){backlog.append(n)}
    mutating func advance(at time:TimeInterval)->Notice? {
        guard current==nil,!backlog.isEmpty else{return nil}
        current=backlog.removeFirst()
        deadline=time+10
        pausedAt=nil
        return current
    }
    mutating func extend(at time:TimeInterval){deadline=time+10;pausedAt=nil}
    mutating func clear(){current=nil;pausedAt=nil}
    mutating func expired(at time:TimeInterval,hover:Bool)->Bool {
        guard current != nil else{return false}
        if hover {
            if pausedAt==nil{pausedAt=time}
            return false
        }
        if let p=pausedAt{deadline+=time-p;pausedAt=nil}
        return time>=deadline
    }
}
