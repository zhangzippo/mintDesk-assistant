import Foundation

enum Motion: String, CaseIterable {
    // Case order is also the order of the numbered preview menu.
    case greet, nod, paws, pat, ears, blink, doze, celebrate
    case breath, sway, stretch, notify

    // Keep saved selections and menu numbers stable after retiring 10.
    var previewNumber: Int {
        switch self {
        case .greet: return 1
        case .nod: return 2
        case .paws: return 3
        case .pat: return 4
        case .ears: return 5
        case .blink: return 6
        case .doze: return 7
        case .celebrate: return 8
        case .breath: return 9
        case .sway: return 11
        case .stretch: return 12
        case .notify: return 13
        }
    }
    var title: String {
        switch self {
        case .greet: return "托掌迎宾"
        case .nod: return "闭眼点头"
        case .paws: return "双爪左右摆"
        case .pat: return "摸头笑"
        case .ears: return "猫耳抖动"
        case .blink: return "眨眼"
        case .doze: return "打瞌睡"
        case .celebrate: return "任务完成庆祝"
        case .breath: return "待机呼吸"
        case .sway: return "闭眼轻晃"
        case .stretch: return "伸懒腰"
        case .notify: return "原版完整动画"
        }
    }
    static let idleCycle: [Motion] = [.ears, .nod, .sway, .ears, .doze]
    var isIdle: Bool { Self.idleCycle.contains(self) || self == .breath || self == .blink }
    static func isDrag(_ distance: CGFloat) -> Bool { distance >= 4 }
    static func breathFrame(_ tick: Int) -> Int {
        Int((19.5 * (1 - cos(Double(tick) * .pi / 60))).rounded())
    }
    // Details.frames starts with five eyelid positions, then 18 ear positions,
    // then three 10-frame bridges (see Tools/expressions.py).
    static let detailCount = 53
    static let blinkCycle = [0, 2, 4, 4, 4, 3, 1, 0]
    func sequence(count: Int) -> [Int] {
        let end = count - 1
        func ease(_ a: Int, _ b: Int, _ steps: Int) -> [Int] {
            (0..<steps).map { n in
                let t = Double(n) / Double(steps)
                return a + Int((Double(b-a) * t*t*(3-2*t)).rounded())
            }
        }
        func bridge(_ start: Int) -> [Int] { Array((count+start)..<(count+start+10)) }
        func hold(_ i: Int, _ ticks: Int) -> [Int] { Array(repeating: i, count: ticks) }
        // Common wind-up to frame 144, before the hand opens.
        func lift() -> [Int] { [0] + bridge(23) + Array(127...144) }
        // Slow the short transition clips without blending adjacent silhouettes.
        // Longer movements below are sampled directly on the slower clock.
        func relaxed(_ poses: [Int]) -> [Int] {
            (0..<((poses.count*3+1)/2)).map { poses[$0*2/3] }
        }
        var seq = [Int]()
        switch self {
        case .greet:
            let rise = relaxed(lift()) + ease(145, 158, 34)
            seq = rise + ease(158, 163, 46) + ease(163, 158, 43) + rise.reversed()
        case .nod:
            seq = ease(0, 14, 40) + hold(14, 14) + ease(14, 0, 50)
        case .paws:
            let raise = relaxed(lift() + bridge(43) + Array(326..<333))
            seq = raise + ease(333, 364, 56) + ease(364, 334, 48)
            seq += ease(334, 367, 51) + ease(367, 333, 56) + raise.reversed()
        case .pat:
            let reach = relaxed(lift() + bridge(33))
            seq = reach + ease(310, 303, 29) + ease(303, 314, 40)
            seq += ease(314, 308, 22) + ease(308, 317, 39)
            seq += ease(317, 310, 30) + reach.reversed()
        case .ears:
            for i in 5..<23 { seq += hold(count+i, 2) }
        case .blink:
            for _ in 0..<2 {
                seq += hold(0, 9)
                for i in Self.blinkCycle { seq += hold(count+i, 2) }
            }
        case .doze:
            seq = ease(0, 26, 49) + ease(26, 93, 90)
            seq += ease(93, 84, 60) + ease(84, 98, 70)
            seq += ease(98, 40, 55) + ease(40, 0, 46)
        case .celebrate:
            // Gather the paws, spring up, then linger on the open-arm smile.
            seq = lift() + bridge(43) + Array(326...405)
            seq += ease(406, 444, 65) + Array(444...465)
            seq += Array(stride(from: 466, to: 540, by: 3)) + Array(540...end)
        case .breath:
            return (0..<240).map { count + Self.detailCount + Self.breathFrame($0/2) }
        case .sway:
            seq = ease(0, 53, 110) + ease(53, 0, 116)
        case .stretch:
            seq = ease(end, 416, 148) + ease(416, 433, 58) + ease(433, end, 156)
        case .notify: return Array(0..<count)
        }
        return seq + [0]
    }
}
