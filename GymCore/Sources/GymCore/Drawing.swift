import Foundation

public struct Spot: Hashable, Sendable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static func + (a: Spot, b: Spot) -> Spot { Spot(a.x + b.x, a.y + b.y) }
    static func - (a: Spot, b: Spot) -> Spot { Spot(a.x - b.x, a.y - b.y) }
    static func * (a: Spot, k: Double) -> Spot { Spot(a.x * k, a.y * k) }
    var length: Double { (x * x + y * y).squareRoot() }
    func mixed(_ b: Spot, _ t: Double) -> Spot { self + (b - self) * t }
}

/// A drawing of an exercise: a jointed person that moves between two poses, plus the equipment.
/// Units are arbitrary, with y pointing down and the floor at about 92.
public struct Drawing: Sendable {
    /// One shape to draw, in back-to-front order.
    public struct Mark: Sendable {
        public enum Role: Sendable { case gear, far, body, weight }
        public var points: [Spot]
        /// Stroke width, or the diameter when there is a single point.
        public var width: Double
        public var role: Role
    }

    enum View { case side, front }
    enum Held { case none, barbell, dumbbell, bar, rope }
    enum Hands { case both, near }

    /// Where the hips, hands and feet are. Elbows and knees are worked out from these, so limbs never change length.
    struct Pose {
        var hip: Spot
        /// Degrees the body leans toward the way it faces. 90 is face down, -90 is on the back.
        var lean: Double
        var hand: Spot, foot: Spot, hand2: Spot, foot2: Spot
        var toe: Spot?

        func mixed(_ b: Pose, _ t: Double) -> Pose {
            Pose(hip: hip.mixed(b.hip, t), lean: lean + (b.lean - lean) * t, hand: hand.mixed(b.hand, t), foot: foot.mixed(b.foot, t),
                 hand2: hand2.mixed(b.hand2, t), foot2: foot2.mixed(b.foot2, t), toe: toe.flatMap { a in b.toe.map { a.mixed($0, t) } })
        }
    }

    var view: View = .side
    var start: Pose, end: Pose
    var held: Held = .none
    var hands: Hands = .both
    /// Where cables run from: one for both hands, or one for each.
    var anchors: [Spot] = []
    /// Machine arms that move with the hands.
    var levers: [Spot] = []
    /// Lines that never move, such as benches and walls.
    var still: [[Spot]] = []
    var backPad = false
    var barOnBody: BodyBar = .none
    var roller = false, footPlate = false
    /// Bends the elbow the other way, for arms held out to the side.
    var flipElbow = false
    var flipFarElbow: Bool?
    /// Limbs that point at the viewer look short, so they are drawn straight.
    var straightLegs = false, straightArms = false
    /// Limbs that turn at the joints, as in a raise or a curl, instead of moving the hand or foot in a line.
    var swingArms = false, swingLegs = false
    /// Shorter when the person bends toward the viewer.
    var trunk = Drawing.torso, headUp = 12.0
    /// The moment that says most about the exercise, for small still pictures.
    public internal(set) var poster = 1.0

    enum BodyBar { case none, back, front, hips }

    /// True when the position is held still.
    public var isHold: Bool { start.hip == end.hip && start.lean == end.lean && start.hand == end.hand && start.foot == end.foot && start.foot2 == end.foot2 && start.hand2 == end.hand2 }

    static let torso = 27.0, upperArm = 14.0, forearm = 13.0, thigh = 20.0, shin = 20.0

    /// The middle joint of a two-part limb. `side` picks which way it bends.
    static func joint(from root: Spot, to target: Spot, _ a: Double, _ b: Double, side: Double) -> (joint: Spot, end: Spot) {
        let line = target - root
        let reach = min(max(line.length, abs(a - b) + 0.01), a + b - 0.01)
        let unit = line.length < 0.001 ? Spot(0, 1) : line * (1 / line.length)
        let along = (a * a - b * b + reach * reach) / (2 * reach)
        let out = max(0, a * a - along * along).squareRoot()
        return (root + unit * along + Spot(-unit.y, unit.x) * (out * side), root + unit * reach)
    }

    /// Where the limbs on one side attach. `side` is 1 for the near side and -1 for the far side.
    private func root(_ pose: Pose, _ side: Double) -> (shoulder: Spot, hip: Spot) {
        let angle = pose.lean * .pi / 180
        let up = Spot(sin(angle), -cos(angle)), front = Spot(cos(angle), sin(angle)) * (view == .front ? side : 0)
        return (pose.hip + up * trunk + front * 8, pose.hip + front * 4.5)
    }

    private func limb(_ pose: Pose, _ t: Double, _ root: (Pose) -> Spot, _ tip: KeyPath<Pose, Spot>, _ a: Double, _ b: Double,
                      side: Double, straight: Bool, swing: Bool) -> (joint: Spot, end: Spot) {
        let from = root(pose)
        if straight { return (from.mixed(pose[keyPath: tip], 0.5), pose[keyPath: tip]) }
        guard swing else { return Self.joint(from: from, to: pose[keyPath: tip], a, b, side: side) }
        let first = Self.joint(from: root(start), to: start[keyPath: tip], a, b, side: side), last = Self.joint(from: root(end), to: end[keyPath: tip], a, b, side: side)
        func turned(_ one: Spot, _ two: Spot, _ length: Double) -> Spot {
            let from = atan2(one.y, one.x)
            let turn = remainder(atan2(two.y, two.x) - from, 2 * .pi)
            return Spot(cos(from + turn * t), sin(from + turn * t)) * length
        }
        let joint = from + turned(first.joint - root(start), last.joint - root(end), a)
        return (joint, joint + turned(first.end - first.joint, last.end - last.joint, b))
    }

    /// - Parameter t: 0 is the start, 1 is the far end of the movement.
    public func marks(at t: Double) -> [Mark] {
        let pose = start.mixed(end, t)
        let angle = pose.lean * .pi / 180
        let up = Spot(sin(angle), -cos(angle)), front = Spot(cos(angle), sin(angle))
        let isFront = view == .front
        let neck = pose.hip + up * trunk
        let near = root(pose, 1), far = root(pose, -1)
        let elbow = flipElbow ? -1.0 : 1.0, farElbow = (flipFarElbow ?? flipElbow) ? -1.0 : 1.0
        // Seen from the front both sides mirror each other; from the side they bend alike.
        let nearRoot: (Pose) -> (shoulder: Spot, hip: Spot) = { root($0, 1) }, farRoot: (Pose) -> (shoulder: Spot, hip: Spot) = { root($0, -1) }
        let nearArm = limb(pose, t, { nearRoot($0).shoulder }, \.hand, Self.upperArm, Self.forearm, side: isFront ? -elbow : elbow, straight: straightArms, swing: swingArms)
        let farArm = limb(pose, t, { farRoot($0).shoulder }, \.hand2, Self.upperArm, Self.forearm, side: farElbow, straight: straightArms, swing: swingArms)
        let nearLeg = limb(pose, t, { nearRoot($0).hip }, \.foot, Self.thigh, Self.shin, side: -1, straight: straightLegs, swing: swingLegs)
        let farLeg = limb(pose, t, { farRoot($0).hip }, \.foot2, Self.thigh, Self.shin, side: isFront ? 1 : -1, straight: straightLegs, swing: swingLegs)

        func toe(_ leg: (joint: Spot, end: Spot), _ out: Double) -> Spot {
            if let toe = pose.toe { return toe }
            if isFront { return leg.end + Spot(3 * out, 2) }
            // Flat on the floor, or in line with the ankle in the air, and in between while landing.
            let line = leg.end - leg.joint
            let inAir = Spot(line.y, -line.x) * (6.5 / max(line.length, 0.01))
            return leg.end + inAir.mixed(Spot(7, 1), min(1, max(0, (leg.end.y - 86) / 2.5)))
        }

        var marks: [Mark] = []
        func add(_ role: Mark.Role, _ width: Double, _ points: Spot...) { marks.append(Mark(points: points, width: width, role: role)) }

        for line in still { marks.append(Mark(points: line, width: 3.5, role: .gear)) }
        if backPad {
            let rest = start.lean * .pi / 180
            let u = Spot(sin(rest), -cos(rest)), back = Spot(-cos(rest), -sin(rest))
            add(.gear, 4.5, start.hip + back * 8.5, start.hip + u * (Self.torso + 5) + back * 8.5)
        }
        let grips = hands == .both ? [nearArm.end, farArm.end] : [nearArm.end]
        for (index, anchor) in anchors.enumerated() { add(.gear, 1.4, anchor, anchors.count == 1 && hands == .both ? nearArm.end : grips[min(index, grips.count - 1)]) }
        for (index, lever) in levers.enumerated() { add(.gear, 3, lever, grips[min(index, grips.count - 1)]) }
        if footPlate {
            let line = nearLeg.end - near.hip, side = Spot(-line.y, line.x) * (10 / max(line.length, 0.01)), at = nearLeg.end + line * (4 / max(line.length, 0.01))
            add(.weight, 5, at - side, at + side)
        }

        let farRole: Mark.Role = isFront ? .body : .far
        add(farRole, 7.5, far.hip, farLeg.joint)
        add(farRole, 6.2, farLeg.joint, farLeg.end)
        add(farRole, 4.6, farLeg.end, toe(farLeg, -1))
        if held == .dumbbell && hands == .both && !isFront { dumbbell(at: farArm.end, &marks, .far) }
        add(farRole, 6, far.shoulder, farArm.joint)
        add(farRole, 5, farArm.joint, farArm.end)
        if isFront {
            add(.body, 9, near.shoulder, far.shoulder)
            add(.body, 13, neck + up * -4, pose.hip + up * 3)
            add(.body, 9, near.hip, far.hip)
        } else {
            add(.body, 11.5, neck + up * -1, pose.hip)
        }
        add(.body, 13.5, neck + up * headUp)
        add(.body, 7.5, near.hip, nearLeg.joint)
        add(.body, 6.2, nearLeg.joint, nearLeg.end)
        add(.body, 4.6, nearLeg.end, toe(nearLeg, 1))
        if roller { add(.weight, 7, nearLeg.end + (toe(nearLeg, 1) - nearLeg.end) * 0.75) }
        switch barOnBody {
        case .none: break
        case .back: plate(at: neck - front * 6 + up * 1, &marks)
        case .front: plate(at: neck + front * 7 + up * 1, &marks)
        case .hips: plate(at: pose.hip + front * 8, &marks)
        }
        let arms: () -> [Mark] = { [Mark(points: [near.shoulder, nearArm.joint], width: 6, role: .body), Mark(points: [nearArm.joint, nearArm.end], width: 5, role: .body)] }
        switch held {
        case .none: marks += arms()
        case .barbell where !isFront:
            plate(at: nearArm.end, &marks)
            marks += arms()
        case .barbell,
             .bar where isFront:
            let mid = nearArm.end.mixed(farArm.end, 0.5), half = (nearArm.end - farArm.end).length / 2 + (held == .barbell ? 13 : 5)
            marks += arms()
            add(.weight, 2.4, mid - Spot(half, 0), mid + Spot(half, 0))
        case .bar:
            marks += arms()
            add(.weight, 6, nearArm.end)
        case .rope:
            marks += arms()
            for grip in grips { add(.weight, 3.6, grip - Spot(0, 4), grip + Spot(0, 4)) }
        case .dumbbell:
            marks += arms()
            for grip in isFront ? grips : [nearArm.end] { dumbbell(at: grip, &marks, .weight) }
        }
        return marks
    }

    private func plate(at spot: Spot, _ marks: inout [Mark]) {
        marks.append(Mark(points: [spot], width: 20, role: .weight))
        marks.append(Mark(points: [spot], width: 5, role: .gear))
    }

    private func dumbbell(at spot: Spot, _ marks: inout [Mark], _ role: Mark.Role) {
        marks.append(Mark(points: [spot - Spot(5.5, 0), spot + Spot(5.5, 0)], width: 2.4, role: role))
        for side in [-5.0, 5.0] { marks.append(Mark(points: [spot + Spot(side, -2.6), spot + Spot(side, 2.6)], width: 4, role: role)) }
    }

    /// The area both poses need, so the picture does not jump while it moves.
    public var bounds: (min: Spot, max: Spot) {
        var low = Spot(.infinity, .infinity), high = Spot(-.infinity, -.infinity)
        for t in [0, 0.25, 0.5, 0.75, 1] {
            for mark in marks(at: t) { for point in mark.points {
                low = Spot(min(low.x, point.x - mark.width / 2), min(low.y, point.y - mark.width / 2))
                high = Spot(max(high.x, point.x + mark.width / 2), max(high.y, point.y + mark.width / 2))
            } }
        }
        return (low, high)
    }
}
