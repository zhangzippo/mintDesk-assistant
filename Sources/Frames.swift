import Foundation
import ImageIO

// Length-prefixed, independently compressed frames. Only the lookahead is decoded.
final class Frames {
    let data:Data
    let ranges:[Range<Int>]
    init(url:URL) {
        let bytes=try! Data(contentsOf:url,options:.mappedIfSafe)
        var index=[Range<Int>](), p=0
        while p+4<=bytes.count {
            let length=bytes.withUnsafeBytes{Int(UInt32(littleEndian:$0.loadUnaligned(fromByteOffset:p,as:UInt32.self)))}
            p+=4
            precondition(length>0 && length<=bytes.count-p)
            index.append(p..<(p+length)); p+=length
        }
        precondition(p==bytes.count && !index.isEmpty)
        ranges=index;data=bytes
    }
    func decode(_ i:Int)->CGImage? {
        guard let s=CGImageSourceCreateWithData(data.subdata(in:ranges[i]) as CFData,nil) else{return nil}
        return CGImageSourceCreateImageAtIndex(s,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
    }
}

/// The idle loop is already in memory. Fetch only the next few full-size poses.
final class PetArt {
    let body: Frames
    let details: Frames
    let breathing: [CGImage]
    let lids: [CGImage]
    let poster: CGImage
    init(root: URL) {
        body = Frames(url: root.appendingPathComponent("Mint.frames"))
        details = Frames(url: root.appendingPathComponent("Details.frames"))
        let breath = Frames(url: root.appendingPathComponent("Breath.frames"))
        precondition(body.ranges.count == 599 && details.ranges.count == Motion.detailCount)
        poster = body.decode(0)!
        breathing = breath.ranges.indices.compactMap { breath.decode($0) }
        let source = details
        lids = (0..<5).compactMap { source.decode($0)?.cropping(to:CGRect(x:164,y:55,width:320,height:512)) }
        precondition(breathing.count == 40 && lids.count == 5)
    }
    func decode(_ index: Int) -> CGImage? {
        if index == 0 { return poster }
        let i = index - body.ranges.count
        if i < 0 { return body.decode(index) }
        if i < Motion.detailCount { return details.decode(i) }
        return breathing[i-Motion.detailCount]
    }
}
