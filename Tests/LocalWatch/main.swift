import Foundation
let fm=FileManager.default
let home=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer {try? fm.removeItem(at:home)}
let folder=home.appendingPathComponent("sessions/2026/12/30")
let now=Date()
let iso=ISO8601DateFormatter()
iso.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
let stamp=iso.string(from:now.addingTimeInterval(1))
var records=[[String:Any]]()
let watch=LocalWatch(home:home,start:now){ data in
    precondition(!String(decoding:data,as:UTF8.self).contains("secret"))
    records.append(try! JSONSerialization.jsonObject(with:data) as! [String:Any])
}
watch.tick(now:now)
precondition(records.last?["status"] as? String == "missing")
try fm.createDirectory(at:folder,withIntermediateDirectories:true)
let index=home.appendingPathComponent("session_index.jsonl")
try Data(("{\"id\":\"key\",\"thread_name\":\"old\"}\n{\"id\":\"key\",\"thread_name\":\"新标题\"}\n"+String(repeating:" ",count:65514)+"\n{").utf8).write(to:index)
func event(_ id:String,_ t:String=stamp)->String {
    "{\"type\":\"event_msg\",\"timestamp\":\"\(t)\",\"payload\":{\"type\":\"task_complete\",\"turn_id\":\"\(id)\",\"last_agent_message\":\"secret\"}}\n"
}
func create(_ source:String,_ body:String)throws->URL {
    let url=folder.appendingPathComponent("rollout-"+source+".jsonl")
    let meta="{\"type\":\"session_meta\",\"payload\":{\"id\":\"key\",\"source\":\"\(source)\",\"cwd\":\"/tmp/project\"}}\n"
    try Data((meta+body).utf8).write(to:url)
    return url
}
let file=try create("desktop",event("old","2020-01-01T00:00:00Z")+event("abort").replacingOccurrences(of:"task_complete",with:"turn_aborted")+event("first")+event("first")+String(event("second").dropLast(5)))
_=try create("vscode",event("third"))
_=try create("subagent",event("fourth"))
watch.tick(now:now.addingTimeInterval(4))
precondition(records.count==4 && records[1]["status"] as? String=="ready")
let events=records.dropFirst(2)
precondition(events.allSatisfy{$0["title"] as? String=="新标题" && $0["project"] as? String=="project"})
precondition(events.first{$0["source"] as? String=="desktop"}?["threadId"] as? String=="key")
precondition(events.first{$0["source"] as? String=="vscode"}?["threadId"]==nil)
let h=try FileHandle(forWritingTo:file)
try h.seekToEnd()
try h.write(contentsOf:Data(event("second").suffix(5).utf8))
try h.close()
watch.tick(now:now.addingTimeInterval(5))
watch.tick(now:now.addingTimeInterval(9))
precondition(records.count==5)
print("PASS native listener: missing/ready, desktop, VS Code, titles, history, abort, subagent, deduplication, partial lines and privacy")
