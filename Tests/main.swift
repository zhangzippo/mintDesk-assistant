import Foundation
let count = 599
let motions = Motion.allCases
assert(motions.count == 12 && Set(motions.map(\.title)).count == motions.count)
assert(Set(Motion.idleCycle) == [.ears, .nod, .sway, .doze])
assert(motions.map(\.previewNumber) == Array(1...9) + [11,12,13])
assert(Motion(rawValue:"shift") == nil)
let durations = [246,105,350,279,37,51,371,291,240,227,363,599]
for (index,motion) in motions.enumerated() {
    let seq = motion.sequence(count:count)
    assert(seq.count == durations[index])
    assert(!seq.isEmpty && seq.allSatisfy { 0..<(count+Motion.detailCount+40) ~= $0 })
    if motion == .breath {
        assert(seq.count == 240 && Set(seq).count == 40)
        assert(seq.first == seq.last && seq.min() == count + Motion.detailCount)
    } else if motion == .notify {
        assert(seq == Array(0..<count))
    } else {
        assert(seq.last == 0 && seq.max()! < count+Motion.detailCount)
    }
    switch motion {
    case .greet: assert(seq.contains(160))
    case .nod: assert(seq.max() == 14)
    case .paws: assert(seq.contains(334) && seq.contains(367))
    case .pat: assert(seq.contains(310) && seq.contains(317))
    case .ears: assert(seq.contains(count+5) && seq.contains(count+22))
    case .blink: assert(seq.filter{$0 == count+4}.count == 12)
    case .doze: assert(seq.contains(98))
    case .celebrate: assert(seq.contains(395) && seq.contains(416))
    case .stretch: assert(seq.contains(416))
    default: break
    }
    print(String(format:"%02d  %@  %.2fs  %d frames",motion.previewNumber,motion.title,Double(seq.count)/60,seq.count))
}
assert(Motion.isDrag(4) && !Motion.isDrag(3.99))
