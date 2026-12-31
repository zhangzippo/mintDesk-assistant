import AppKit
let root = URL(fileURLWithPath:"dist/MintDesk.app/Contents/Resources", isDirectory:true)
let art = PetArt(root:root)
for index in 0..<(599+Motion.detailCount+40) {
    autoreleasepool {
        guard let image = art.decode(index) else {fatalError("decode failed at \(index)")}
        if index < 599+Motion.detailCount {
            assert(image.width == 588 && image.height == 567)
        } else {
            assert(image.width == 320 && image.height == 512)
        }
    }
}
let full = CGRect(x:0,y:0,width:294,height:283.5)
let crop = CGRect(x:82,y:0,width:160,height:256)
for (image, frame) in [(art.poster, full), (art.breathing[0],crop), (art.lids[4],crop)] {
    for point in [CGPoint(x:155,y:195),CGPoint(x:151,y:117),CGPoint(x:136,y:12),CGPoint(x:119,y:228)] {
        assert(Pet.opaque(point,in:frame,image:image),"missed body at \(point)")
    }
    for point in [CGPoint(x:7,y:115),CGPoint(x:94,y:192),CGPoint(x:230,y:240),CGPoint(x:150,y:272)] {
        assert(!Pet.opaque(point,in:frame,image:image),"empty hit at \(point)")
    }
}
let hand = CGPoint(x:29,y:225)
assert(Pet.opaque(hand,in:full,image:art.decode(159)!))
assert(!Pet.opaque(hand,in:full,image:art.poster))
let rootLayer = CALayer()
let accents = Accents()
for motion in Motion.allCases {
    accents.install(motion,in:rootLayer)
    let count = rootLayer.sublayers?.count ?? 0
    assert(count == (motion == .celebrate ? 9 : motion == .doze ? 4 : motion == .pat ? 2 : 0))
    if count > 0 {
        accents.update(motion == .pat ? 85 : 145)
        assert(rootLayer.sublayers!.contains{!$0.isHidden})
    }
    accents.clear()
    assert(rootLayer.sublayers?.isEmpty ?? true)
}
print("PASS: 692 decoded images, full and cropped cursor hits, empty margins, raised hand and accent cleanup")
