import Foundation
import CryptoKit

/// All mutable state belongs to a single background queue.
final class LocalWatch {
    private struct Stream {
        let source: String
        let thread: String
        let project: String
        var offset: UInt64
        var partial = Data()
        var skipping = false
    }
    private let home: URL
    private let start: Date
    private let emit: (Data) -> Void
    private var files = [URL:Stream]()
    private var lastScan = Date.distantPast
    private var ready: Bool?
    private var seen = Set<String>()
    private var order = [String]()
    private let dates = ISO8601DateFormatter()
    private let fractions = ISO8601DateFormatter()
    private static let marker = Data("task_complete".utf8)
    private static let limit = 4 * 1024 * 1024

    static var defaultHome: URL {
        if let path = ProcessInfo.processInfo.environment["CODEX_HOME"], path.hasPrefix("/") {
            return URL(fileURLWithPath:path)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }

    init(home: URL = LocalWatch.defaultHome, start: Date = Date(), emit: @escaping (Data)->Void) {
        self.home = home
        self.start = start
        self.emit = emit
        fractions.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
    }

    private func send(_ value: [String:Any]) {
        if let data = try? JSONSerialization.data(withJSONObject:value) { emit(data) }
    }
    private func json(_ data: Data) -> [String:Any]? {
        (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
    }
    private func discover(_ dir: URL, depth: Int, now: Date) throws {
        let keys: Set<URLResourceKey> = [.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.contentModificationDateKey,.fileSizeKey]
        for file in try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:Array(keys)) {
            let name = file.lastPathComponent
            guard let attrs = try? file.resourceValues(forKeys:keys), attrs.isSymbolicLink != true else { continue }
            if attrs.isDirectory == true {
                if depth < 3 && name.allSatisfy({$0.isNumber}) {
                    try? discover(file,depth:depth+1,now:now)
                }
                continue
            }
            guard name.hasPrefix("rollout-"),name.hasSuffix(".jsonl"),files[file] == nil,
                  attrs.isRegularFile == true, (attrs.contentModificationDate ?? .distantPast) >= now.addingTimeInterval(-60),
                  let handle = try? FileHandle(forReadingFrom:file) else {continue}
            defer {try? handle.close()}
            guard let data = try? handle.read(upToCount:Self.limit),let end = data.firstIndex(of:10),
                  let meta = json(data.prefix(upTo:end)),meta["type"] as? String == "session_meta",
                  let p = meta["payload"] as? [String:Any],let kind = p["source"] as? String,
                  ["desktop","appServer","vscode"].contains(kind) else {continue}
            let origin = (p["originator"] as? String ?? "").lowercased()
            let desktop = kind == "desktop" || origin.contains("desktop") || origin.contains("codex app")
            guard desktop || kind == "vscode" || origin.contains("vscode") else {continue}
            let project = ((p["cwd"] as? String ?? "") as NSString).lastPathComponent
            let offset = UInt64(max(0,(attrs.fileSize ?? 0)-1048576))
            files[file] = Stream(source:desktop ? "desktop":"vscode",thread:p["id"] as? String ?? "",
                                 project:project.isEmpty ? "Codex":String(project.prefix(80)),offset:offset)
        }
    }

    // Read backwards so renamed sessions use their newest title.
    private func title(_ id:String) -> String {
        guard !id.isEmpty,let f = try? FileHandle(forReadingFrom:home.appendingPathComponent("session_index.jsonl")) else {return ""}
        defer {try? f.close()}
        guard var end = try? f.seekToEnd() else {return ""}
        var tail = Data()
        while end > 0 {
            let count = min(65536,Int(end))
            end -= UInt64(count)
            do {
                try f.seek(toOffset:end)
                guard var data = try f.read(upToCount:count) else {break}
                data.append(tail)
                let rows = data.split(separator:10,omittingEmptySubsequences:false)
                for row in rows.dropFirst(end > 0 ? 1:0).reversed() {
                    guard let obj = json(row),obj["id"] as? String == id,let name = obj["thread_name"] as? String else {continue}
                    let clean = name.components(separatedBy:.controlCharacters).joined().trimmingCharacters(in:.whitespaces)
                    if !clean.isEmpty {return String(clean.prefix(120))}
                }
                tail = Data(rows[0].prefix(Self.limit))
            } catch {break}
        }
        return ""
    }

    private func process(_ data:Data, _ stream:Stream) {
        guard data.range(of:Self.marker) != nil,let row = json(data),row["type"] as? String == "event_msg",
              let p = row["payload"] as? [String:Any],p["type"] as? String == "task_complete",
              let turn = p["turn_id"] as? String,!turn.isEmpty,
              let stamp = row["timestamp"] as? String,
              let at = fractions.date(from:stamp) ?? dates.date(from:stamp),at >= start,seen.insert(turn).inserted else {return}
        order.append(turn)
        if order.count > 4096 {seen.remove(order.removeFirst())}
        let id = SHA256.hash(data:Data(turn.utf8)).map {String(format:"%02x",$0)}.joined()
        var event:[String:Any] = ["source":stream.source,"project":stream.project,"title":title(stream.thread),
                                 "id":id,"at":at.timeIntervalSince1970*1000]
        if stream.source == "desktop" {event["threadId"] = stream.thread}
        send(event)
    }
    private func read(_ url: URL, stream: inout Stream) throws {
        let f = try FileHandle(forReadingFrom:url)
        defer {try? f.close()}
        let size = try f.seekToEnd()
        guard size >= stream.offset else {throw CocoaError(.fileReadCorruptFile)}
        try f.seek(toOffset:stream.offset)
        while stream.offset < size,let bytes = try f.read(upToCount:Int(min(65536,size-stream.offset))),!bytes.isEmpty {
            stream.offset += UInt64(bytes.count)
            var cursor = bytes.startIndex
            while cursor < bytes.endIndex {
                let end = bytes[cursor...].firstIndex(of:10) ?? bytes.endIndex
                if stream.partial.count + end-cursor > Self.limit {stream.skipping = true}
                if !stream.skipping {stream.partial.append(bytes[cursor..<end])}
                if end < bytes.endIndex {
                    if !stream.skipping {process(stream.partial,stream)}
                    stream.partial.removeAll(keepingCapacity:false)
                    stream.skipping = false
                }
                cursor = end+1
            }
        }
    }
    func tick(now:Date = Date()) {
        if now.timeIntervalSince(lastScan) >= 3 {
            lastScan = now
            let ok:Bool
            do { try discover(home.appendingPathComponent("sessions"),depth:0,now:now);ok = true }
            catch {ok = false}
            if ready != ok {ready = ok;send(["status":ok ? "ready":"missing"])}
        }
        for url in Array(files.keys) {
            guard var stream = files.removeValue(forKey:url) else {continue}
            do {
                let attrs = try FileManager.default.attributesOfItem(atPath:url.path)
                guard attrs[.type] as? FileAttributeType == .typeRegular else {continue}
                if (attrs[.size] as? NSNumber)?.uint64Value != stream.offset {try read(url,stream:&stream)}
                else if let date = attrs[.modificationDate] as? Date,now.timeIntervalSince(date)>120 {continue}
                files[url] = stream
            } catch {lastScan = .distantPast}
        }
    }
}
