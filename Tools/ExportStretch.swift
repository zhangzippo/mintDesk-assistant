import Foundation
import AVFoundation
import AppKit
precondition(CommandLine.arguments.count == 3, "usage: ExportStretch original.mp4 output-directory")
let url=URL(fileURLWithPath:CommandLine.arguments[1])
let src=AVURLAsset(url:url)
let track=src.tracks(withMediaType:.video).first!
let reader=try AVAssetReader(asset:src)
let out=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
out.alwaysCopiesSampleData=false
reader.add(out)
precondition(track.naturalSize == CGSize(width:1920,height:1080) && track.nominalFrameRate == 60)
reader.timeRange=CMTimeRange(start:CMTime(value:454,timescale:60),end:src.duration)
let dest=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
guard reader.startReading() else{throw reader.error!}
var count=0
while let sample=out.copyNextSampleBuffer() {
    let n=Int((CMSampleBufferGetPresentationTimeStamp(sample).seconds * 60).rounded())
    if n>564 {break}
    if !(454...464 ~= n || 467...546 ~= n || 561...564 ~= n) {continue}
    try autoreleasepool {
        let buffer=CMSampleBufferGetImageBuffer(sample)!
        CVPixelBufferLockBaseAddress(buffer,.readOnly)
        defer{CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
        let width=CVPixelBufferGetWidth(buffer)
        let height=CVPixelBufferGetHeight(buffer)
        let row=CVPixelBufferGetBytesPerRow(buffer)
        let ctx=CGContext(data:CVPixelBufferGetBaseAddress(buffer),width:width,height:height,bitsPerComponent:8,bytesPerRow:row,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let im=ctx.makeImage()!
        let crop=im.cropping(to:CGRect(x:800,y:0,width:1120,height:762))!
        let data=NSBitmapImageRep(cgImage:crop).representation(using:.png,properties:[:])!
        try data.write(to:dest.appendingPathComponent("\(n).png"))
        count+=1
    }
}
if let error=reader.error{throw error}
precondition(count == 95)
print(count,"images")
