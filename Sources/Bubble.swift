import AppKit

final class BubbleButton:NSButton {
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override var mouseDownCanMoveWindow:Bool {false}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.pointingHand)}
    override func draw(_ dirtyRect:NSRect){
        let close=title=="×"
        let ink=NSColor(calibratedRed:0.10,green:0.13,blue:0.20,alpha:1)
        let pill=NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:14,yRadius:14)
        let pressed=cell?.isHighlighted ?? false
        (pressed ? NSColor(calibratedRed:0.32,green:0.86,blue:0.83,alpha:1) : (close ? NSColor(white:0.94,alpha:1):ink)).setFill()
        pill.fill()
        let text=title as NSString
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:close ? 17:13,weight:.semibold),.foregroundColor:(close || pressed) ? ink:NSColor.white]
        let size=text.size(withAttributes:attrs)
        text.draw(at:NSPoint(x:(bounds.width-size.width)/2,y:(bounds.height-size.height)/2),withAttributes:attrs)
    }
}

final class Bubble:NSView {
    var pointsUp = false { didSet { if oldValue != pointsUp { needsDisplay=true } } }
    let go=BubbleButton(frame:NSRect(x:90,y:38,width:114,height:30))
    let closeButton=BubbleButton(frame:NSRect(x:232,y:118,width:25,height:25))
    func installButtons(){
        go.title="前往任务  ↗";closeButton.title="×"
        for button in [go,closeButton]{
            button.isBordered=false;button.setButtonType(.momentaryChange)
            addSubview(button)
        }
        closeButton.setAccessibilityLabel("关闭通知")
    }
    var speaker = "Codex App"
    var thread = ""
    var terminalMessage:String?
    var project = "MintDesk"
    private let ink = NSColor(calibratedRed:0.10,green:0.13,blue:0.20,alpha:1)
    private let teal = NSColor(calibratedRed:0.24,green:0.83,blue:0.84,alpha:1)
    static func completion(_ title:String)->(String,CGFloat) {
        let suffix="完成啦！"
        var base=title.trimmingCharacters(in:.whitespacesAndNewlines)
        while let last=base.last, "。！!.".contains(last) {base.removeLast()}
        if base.hasSuffix("完成啦"){base.removeLast(3)}
        if base.isEmpty{base="这轮任务"}
        func fits(_ text:String,_ size:CGFloat)->Bool {
            (text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.bold)]).width <= 232
        }
        for size:CGFloat in [15,14,13] where fits(base+suffix,size) {return (base+suffix,size)}
        var prefix=""
        for char in base {
            if !fits(prefix+String(char)+"…"+suffix,13){break}
            prefix.append(char)
        }
        return (prefix+"…"+suffix,13)
    }
    override var mouseDownCanMoveWindow:Bool {false}
    override func draw(_ dirtyRect:NSRect) {
        let p=NSBezierPath()
        p.move(to:NSPoint(x:44,y:33))
        p.curve(to:NSPoint(x:9,y:94),controlPoint1:NSPoint(x:18,y:35),controlPoint2:NSPoint(x:9,y:60))
        p.curve(to:NSPoint(x:53,y:155),controlPoint1:NSPoint(x:9,y:138),controlPoint2:NSPoint(x:24,y:152))
        if pointsUp {
            p.line(to:NSPoint(x:140,y:155))
            p.line(to:NSPoint(x:157,y:163))
            p.line(to:NSPoint(x:166,y:155))
            p.line(to:NSPoint(x:248,y:153))
        } else {
            p.curve(to:NSPoint(x:248,y:153),controlPoint1:NSPoint(x:104,y:160),controlPoint2:NSPoint(x:210,y:158))
        }
        p.curve(to:NSPoint(x:282,y:95),controlPoint1:NSPoint(x:274,y:150),controlPoint2:NSPoint(x:282,y:134))
        p.curve(to:NSPoint(x:244,y:33),controlPoint1:NSPoint(x:282,y:60),controlPoint2:NSPoint(x:268,y:36))
        if pointsUp {
            p.line(to:NSPoint(x:44,y:33))
        } else {
            p.line(to:NSPoint(x:197,y:30))
            p.curve(to:NSPoint(x:160,y:5),controlPoint1:NSPoint(x:189,y:16),controlPoint2:NSPoint(x:174,y:8))
            p.curve(to:NSPoint(x:171,y:30),controlPoint1:NSPoint(x:168,y:14),controlPoint2:NSPoint(x:171,y:23))
            p.curve(to:NSPoint(x:44,y:33),controlPoint1:NSPoint(x:124,y:29),controlPoint2:NSPoint(x:75,y:30))
        }
        p.close();p.lineJoinStyle = .round;p.lineWidth=3
        NSGraphicsContext.saveGraphicsState()
        let tx=NSAffineTransform();tx.translateX(by:3,yBy:-4);tx.concat()
        teal.setFill();p.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.setFill();p.fill();ink.setStroke();p.stroke()
        let style=NSMutableParagraphStyle();style.alignment = .center;style.lineBreakMode = .byTruncatingMiddle
        func line(_ text:String,_ y:CGFloat,_ size:CGFloat,_ color:NSColor){
            (text as NSString).draw(in:NSRect(x:27,y:y,width:237,height:24),withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.bold),.foregroundColor:color,.paragraphStyle:style])
        }
        line(speaker,121,12,NSColor(calibratedRed:0.02,green:0.41,blue:0.46,alpha:1))
        if let terminalMessage {
            line(terminalMessage,98,15,ink)
        } else {
            let (message,size)=Self.completion(thread)
            line(message,98,size,ink)
        }
        line(project,76,13,ink.withAlphaComponent(0.76))
    }
}
