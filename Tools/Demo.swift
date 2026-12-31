import AppKit

// Original placeholder art for builds without a private asset pack.
let out = URL(fileURLWithPath:CommandLine.arguments[1])
func draw(_ index:Int, cropped:Bool, blink:Bool) -> Data {
    let w = cropped ? 320:588, h = cropped ? 512:567
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    let t = NSAffineTransform()
    if cropped {t.translateX(by:-164,yBy:0)}
    t.translateX(by:0,yBy:CGFloat(index%8))
    t.concat()
    let ink = NSColor(srgbRed:0.08,green:0.18,blue:0.24,alpha:1)
    let mint = NSColor(srgbRed:0.32,green:0.83,blue:0.71,alpha:1)
    let light = NSColor(srgbRed:0.92,green:1,blue:0.94,alpha:1)
    func oval(_ x:Int,_ y:Int,_ a:Int,_ b:Int,_ color:NSColor) {
        color.setFill()
        NSBezierPath(ovalIn:NSRect(x:x,y:y,width:a,height:b)).fill()
    }
    if index == 159 {
        let path = NSBezierPath()
        path.move(to:NSPoint(x:285,y:185));path.line(to:NSPoint(x:58,y:450))
        path.lineWidth=32;path.lineCapStyle = .round;ink.setStroke();path.stroke()
        oval(24,416,68,68,mint)
    }
    oval(223,-18,170,306,ink)
    oval(234,-14,148,292,mint)
    oval(256,22,104,156,light)
    for x in [220,335] {
        let ear = NSBezierPath()
        ear.move(to:NSPoint(x:x,y:412));ear.line(to:NSPoint(x:x+16,y:496))
        ear.line(to:NSPoint(x:x+65,y:439));ear.close();ink.setFill();ear.fill()
    }
    oval(204,232,208,230,ink)
    oval(214,242,188,210,mint)
    oval(226,252,164,133,light)
    for x in [257,335] {oval(x,330,22,blink ? 4:30,ink)}
    oval(301,308,14,9,ink)
    oval(248,282,26,12,.systemPink);oval(343,282,26,12,.systemPink)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using:.png,properties:[:])!
}
func write(_ name:String,_ count:Int,cropped:Bool=false) throws {
    var data = Data(), cache = [Int:Data]()
    for i in 0..<count {
        let key = i == 159 ? i : Int((3.5-3.5*cos(Double(i)*0.12)).rounded())
        let closed = name == "Details" && (2...4).contains(i)
        let k = closed ? -1:key
        if cache[k] == nil {cache[k] = draw(key,cropped:cropped,blink:closed)}
        let bytes = cache[k]!
        var size = UInt32(bytes.count).littleEndian
        withUnsafeBytes(of:&size){data.append(contentsOf:$0)}
        data.append(bytes)
    }
    try data.write(to:out.appendingPathComponent(name+".frames"))
}
try write("Mint",599)
try write("Details",53)
try write("Breath",40,cropped:true)
