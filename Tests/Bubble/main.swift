import AppKit
let example="核查用户反馈并梳理原因"
assert(Bubble.completion(example).0==example+"完成啦！")
assert(Bubble.completion(example+"完成啦！").0==example+"完成啦！")
assert(Bubble.completion("").0=="这轮任务完成啦！")
for name in [String(repeating:example,count:6),String(repeating:"🚀",count:60),"Fix task!",example] {
    let (label,size)=Bubble.completion(name)
    assert(label.hasSuffix("完成啦！"))
    assert((label as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.bold)]).width<=232)
}
print("PASS: suffix, fallback, duplicate, long title and emoji")
