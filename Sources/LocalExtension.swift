import AppKit

/// Manages only MintDesk Local in the default local VS Code profile.
enum LocalExtension {
    static let codeID = "com.microsoft.VSCode"
    static let extensionID = "mintdesk.mintdesk-local"
    private enum Failure:Error { case cli, timeout, malformed }

    static func codeCLI()->URL? {
        let workspace=NSWorkspace.shared
        let urls=[NSRunningApplication.runningApplications(withBundleIdentifier:codeID).first?.bundleURL,
                  workspace.urlForApplication(withBundleIdentifier:codeID),
                  URL(fileURLWithPath:"/Applications/Visual Studio Code.app"),
                  FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Visual Studio Code.app")]
        for case let url? in urls {
            guard Bundle(url:url)?.bundleIdentifier==codeID else {continue}
            let cli=url.appendingPathComponent("Contents/Resources/app/bin/code")
            if FileManager.default.isExecutableFile(atPath:cli.path){return cli}
        }
        return nil
    }

    private static func invoke(_ cli:URL,_ args:[String]) throws -> String {
        let process=Process()
        process.executableURL=cli
        process.arguments=args
        var env=ProcessInfo.processInfo.environment
        // Do not inherit SSH routing when MintDesk is launched from a terminal.
        for key in ["VSCODE_IPC_HOOK_CLI","VSCODE_IPC_HOOK","NODE_OPTIONS","NODE_REPL_EXTERNAL_MODULE","BASH_ENV","ENV"]{
            env.removeValue(forKey:key)
        }
        env["PATH"]="/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment=env
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        guard FileManager.default.createFile(atPath:file.path,contents:nil,attributes:[.posixPermissions:0o600]) else{throw Failure.cli}
        defer {try? FileManager.default.removeItem(at:file)}
        let output=try FileHandle(forWritingTo:file)
        defer {try? output.close()}
        process.standardInput=FileHandle.nullDevice
        process.standardOutput=output
        process.standardError=FileHandle.nullDevice
        let done=DispatchSemaphore(value:0)
        process.terminationHandler={_ in done.signal()}
        try process.run()
        if done.wait(timeout:.now()+45) == .timedOut {
            if process.isRunning{process.terminate()}
            throw Failure.timeout
        }
        guard process.terminationStatus==0 else{throw Failure.cli}
        return try String(contentsOf:file,encoding:.utf8)
    }

    private static func installed(_ cli:URL)throws->String? {
        let listing=try invoke(cli,["--list-extensions","--show-versions"])
        for line in listing.split(whereSeparator:{$0.isNewline}){
            let parts=line.trimmingCharacters(in:.whitespaces).split(separator:"@",maxSplits:1)
            guard parts.first?.lowercased()==extensionID else{continue}
            guard parts.count==2 else{throw Failure.malformed}
            return String(parts[1])
        }
        return nil
    }

    static func synchronize(cli:URL,resources:URL)->String {
        let vsix=resources.appendingPathComponent("mintdesk-local.vsix")
        guard FileManager.default.isReadableFile(atPath:vsix.path),
              let version=try? String(contentsOf:resources.appendingPathComponent("local-version"),encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines),
              !version.isEmpty else{return "内置安装包缺失"}
        var installing=false
        do {
            let old=try installed(cli)
            if let old=old,old.compare(version,options:.numeric) != .orderedAscending {
                return "已安装 "+old
            }
            installing=true
            // Never downgrade or uninstall. Supply only the signed app's bundled VSIX.
            _=try invoke(cli,["--install-extension",vsix.path])
            guard let actual=try installed(cli), actual.compare(version,options:.numeric) != .orderedAscending else{
                return "安装未确认，请重新检查"
            }
            return (old==nil ? "已安装 ":"已升级 ")+actual+" · 必要时重载窗口"
        } catch Failure.timeout {return "检查超时，请重试"}
        catch {return installing ? "安装失败，请重试":"检查失败，请重试"}
    }
}
