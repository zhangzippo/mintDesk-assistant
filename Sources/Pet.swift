import AppKit
import QuartzCore

final class PetPanel: NSPanel {
    // The idle ears are 33–36 pt below the top of the animation canvas.
    static let restingHeight: CGFloat = 212
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        guard let area = screen?.visibleFrame else { return frameRect }
        var r = frameRect
        r.origin.y = min(r.minY,area.maxY - Self.restingHeight)
        return r
    }
    func movePet(to point: CGPoint, screen: NSScreen?) {
        var rect = frame
        rect.origin = point
        setFrameOrigin(constrainFrameRect(rect,to:screen).origin)
    }
}

final class Pet: NSView {
    private var art: PetArt!
    private let worker = DispatchQueue(label:"mint.frames",qos:.userInitiated)
    private let sprite = CALayer()
    private let accents = Accents()
    // Crop of (164,55,320,512) at 2x, anchored at the original bottom edge.
    private let cropped = CGRect(x:82,y:0,width:160,height:256)
    private var ready = [Int:CGImage]()
    private var next = 1, current = 0, generation = 0, delivered = 0
    private var start: CFTimeInterval?
    private var link: CADisplayLink?
    private(set) var motion: Motion?
    private var sequence = [Int]()
    private var idleTimer: Timer?
    private var idleIndex = 0
    private var origin = NSPoint.zero, down = NSPoint.zero
    private var pressedHead: Bool?, dragged = false, nextPaws = true
    private var tracking: NSTrackingArea?
    static let canvas = CGRect(x:0,y:0,width:294,height:283.5)
    private(set) var ownsCursor = false
    var notifying = false
    var onFinish: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:.zero, options:[.activeAlways,.inVisibleRect,.mouseMoved,
            .mouseEnteredAndExited,.cursorUpdate], owner:self, userInfo:nil)
        addTrackingArea(area)
        tracking = area
    }
    // A one-pixel sample in unflipped AppKit coordinates. Using the displayed
    // image accounts for the idle crop, hair motion and extended hands.
    static func opaque(_ point: CGPoint, in frame: CGRect, image: CGImage) -> Bool {
        guard frame.contains(point) else { return false }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let x = floor((point.x-frame.minX)*w/frame.width)
        let y = floor((point.y-frame.minY)*h/frame.height)
        var rgba: UInt32 = 0
        return withUnsafeMutablePointer(to:&rgba) { pixel in
            guard let ctx = CGContext(data:pixel,width:1,height:1,bitsPerComponent:8,
                bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),
                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image,in:CGRect(x:-x,y:-y,width:w,height:h))
            return UInt32(bigEndian:pixel.pointee) & 0xff >= 48
        }
    }
    func containsCharacter(_ p: NSPoint) -> Bool {
        guard bounds.contains(p), sprite.frame.contains(p),
              let contents = sprite.presentation()?.contents ?? sprite.contents,
              CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { return false }
        return Self.opaque(p,in:sprite.frame,image:contents as! CGImage)
    }
    func refreshHover() {
        // Nonactivating panels can miss mouseEntered while another app is frontmost.
        if !dragged { refreshCursor() }
    }
    private func refreshCursor() {
        guard let window, window.isVisible else { releaseCursor(); return }
        let p = convert(window.mouseLocationOutsideOfEventStream,from:nil)
        if dragged {
            NSCursor.closedHand.set()
        } else if containsCharacter(p),
                  NSWindow.windowNumber(at:NSEvent.mouseLocation,belowWindowWithWindowNumber:0) == window.windowNumber {
            NSCursor.pointingHand.set()
        } else {
            releaseCursor()
            return
        }
        if !ownsCursor {
            ownsCursor = true
            window.invalidateCursorRects(for:self)
            highlight(true)
        }
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        if ownsCursor { addCursorRect(bounds, cursor:dragged ? .closedHand : .pointingHand) }
    }
    private func highlight(_ enabled: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        sprite.shadowColor = NSColor(srgbRed:0.08,green:0.92,blue:0.8,alpha:1).cgColor
        sprite.shadowOffset = .zero
        sprite.shadowRadius = 5
        sprite.shadowOpacity = enabled ? 0.95 : 0
        CATransaction.commit()
    }
    private func releaseCursor() {
        guard ownsCursor else { return }
        ownsCursor = false
        window?.invalidateCursorRects(for:self)
        highlight(false)
        if NSCursor.current == .pointingHand || NSCursor.current == .closedHand { NSCursor.arrow.set() }
    }
    override func mouseEntered(with event:NSEvent) { refreshCursor() }
    override func mouseMoved(with event:NSEvent) { refreshCursor() }
    override func cursorUpdate(with event:NSEvent) { refreshCursor() }
    override func mouseExited(with event:NSEvent) { if !dragged { releaseCursor() } }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        guard containsCharacter(p) else { return }
        pressedHead = p.y >= 174
        origin = window?.frame.origin ?? .zero
        down = NSEvent.mouseLocation
        dragged = false
    }
    override func mouseDragged(with event:NSEvent) {
        guard pressedHead != nil else { return }
        let p = NSEvent.mouseLocation
        let dx = p.x-down.x, dy = p.y-down.y
        if !dragged && Motion.isDrag(hypot(dx,dy)) { dragged = true; window?.invalidateCursorRects(for:self) }
        if dragged {
            let proposed = NSPoint(x:origin.x+dx,y:origin.y+dy)
            if let panel = window as? PetPanel {
                panel.movePet(to:proposed,screen:NSScreen.screens.first { $0.frame.contains(p) } ?? panel.screen)
            }
            refreshCursor()
        }
    }
    override func mouseUp(with event:NSEvent) {
        guard let head = pressedHead else { return }
        pressedHead = nil
        if !dragged && !notifying && (motion == nil || motion!.isIdle) {
            interact(head ? .pat : nextPaws ? .paws : .stretch)
            if !head { nextPaws.toggle() }
        }
        dragged = false
        window?.invalidateCursorRects(for:self)
        refreshCursor()
    }
    func interact(_ kind: Motion = .stretch) {
        guard !notifying, motion == nil || motion!.isIdle else { return }
        var lead = [Int]()
        if let motion, motion.isIdle, motion != .breath {
            let rewind = Array(sequence.prefix(current+1).reversed())
            let finish = Array(sequence.dropFirst(current))
            let path = rewind.count < finish.count ? rewind : finish
            // Skip held poses and return to neutral within a quarter second.
            var poses = [Int]()
            for frame in path where poses.last != frame { poses.append(frame) }
            lead = stride(from:0,to:poses.count,by:max(1,(poses.count+14)/15)).map { poses[$0] }
        }
        play(kind,lead:lead)
    }
    private func show(_ img: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = img
        CATransaction.commit()
    }
    func prepare(root: URL = Bundle.main.resourceURL!) {
        art = PetArt(root:root)
        wantsLayer = true
        sprite.contentsGravity = .resizeAspect
        layer?.addSublayer(sprite)
        resume()
    }
    func resume() {
        stop()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.frame = cropped
        sprite.contents = art.breathing[0]
        let breath = CAKeyframeAnimation(keyPath:"contents")
        // Blink near exhalation, where the head is back at the resting height.
        breath.values = (0..<120).map { n -> CGImage in
            if (111..<119).contains(n) { return art.lids[Motion.blinkCycle[n-111]] }
            return art.breathing[Motion.breathFrame(n)]
        }
        breath.calculationMode = .discrete
        breath.duration = 4
        breath.repeatCount = .infinity
        sprite.add(breath,forKey:"breathing")
        CATransaction.commit()
        let delay = idleIndex == 0 ? 8.0 : Double(Int.random(in:3...4)*4)
        idleTimer = Timer.scheduledTimer(withTimeInterval:delay,repeats:false) { [weak self] _ in
            guard let self, self.window?.isVisible == true, self.motion == nil else { return }
            if self.notifying || self.pressedHead != nil { self.resume(); return }
            let kind = Motion.idleCycle[self.idleIndex % Motion.idleCycle.count]
            self.idleIndex += 1
            self.play(kind)
        }
    }
    func play(_ kind: Motion, lead: [Int] = []) {
        stop()
        motion = kind
        sequence = lead + kind.sequence(count:art.body.ranges.count)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.frame = kind == .breath ? cropped : bounds
        sprite.contents = art.decode(sequence[0])
        if let layer { accents.install(kind,in:layer) }
        CATransaction.commit()
        delivered = 1
        prefetch()
        let dl = displayLink(target:self,selector:#selector(frame(_:)))
        dl.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:60,preferred:60)
        link = dl
        dl.add(to:.main,forMode:.common)
    }
    func stop() {
        idleTimer?.invalidate()
        idleTimer = nil
        sprite.removeAnimation(forKey:"breathing")
        accents.clear()
        link?.invalidate()
        link = nil
        generation += 1
        ready.removeAll()
        current = 0
        next = 1
        start = nil
        motion = nil
    }
    func hide() {
        stop()
        pressedHead = nil
        dragged = false
        releaseCursor()
        window?.orderOut(nil)
    }
    private func prefetch() {
        let ticket = generation
        while next <= current+12 && next < sequence.count {
            let i = next, idx = sequence[i]
            next += 1
            if idx == sequence[i-1] { continue }
            worker.async { [art = art!] in
                autoreleasepool {
                    let image = art.decode(idx)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.generation == ticket, let image else { return }
                        if i > self.current { self.ready[i] = image }
                        else if self.sequence[self.current] == idx {
                            self.show(image)
                            self.delivered += 1
                        }
                    }
                }
            }
        }
    }
    @objc private func frame(_ dl: CADisplayLink) {
        guard let motion else { return }
        guard let start else { self.start = dl.targetTimestamp; return }
        let i = Int(((dl.targetTimestamp-start)*60).rounded())
        if i >= sequence.count {
            let stats = "submitted=\(delivered) total=\(sequence.count) seconds=\(dl.targetTimestamp-start)"
            UserDefaults.standard.set(stats,forKey:motion == .notify ? "lastPlayback" : "last_\(motion.rawValue)")
            resume()
            onFinish?()
            return
        }
        guard i > current else { return }
        for n in (current+1)...i {
            if let img = ready.removeValue(forKey:n) { show(img); delivered += 1 }
        }
        current = i
        accents.update(i)
        next = max(next,i+1)
        prefetch()
    }
}
