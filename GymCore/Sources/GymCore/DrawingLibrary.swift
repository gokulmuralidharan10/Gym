import Foundation

extension Exercise {
    /// How to do it, as a drawing. Nil for exercises the person added.
    public var drawing: Drawing? { DrawingLibrary.all[id] }
}

enum DrawingLibrary {
    typealias Pose = Drawing.Pose

    /// Hands and feet given once are shared by both sides.
    private static func p(_ hx: Double, _ hy: Double, _ lean: Double, _ hand: (Double, Double), _ foot: (Double, Double),
                          hand2: (Double, Double)? = nil, foot2: (Double, Double)? = nil, toe: (Double, Double)? = nil) -> Pose {
        let h2 = hand2 ?? hand, f2 = foot2 ?? foot
        return Pose(hip: Spot(hx, hy), lean: lean, hand: Spot(hand.0, hand.1), foot: Spot(foot.0, foot.1),
                    hand2: Spot(h2.0, h2.1), foot2: Spot(f2.0, f2.1), toe: toe.map { Spot($0.0, $0.1) })
    }

    /// Seen from the front: `hand` and `foot` are distances out from the middle, mirrored on both sides.
    private static func f(_ hy: Double, _ hand: (Double, Double), foot: (Double, Double) = (7, 90)) -> Pose {
        p(50, hy, 0, (50 + hand.0, hand.1), (50 + foot.0, foot.1), hand2: (50 - hand.0, hand.1), foot2: (50 - foot.0, foot.1))
    }

    private static func fig(_ start: Pose, _ end: Pose, _ change: (inout Drawing) -> Void = { _ in }) -> Drawing {
        var drawing = Drawing(start: start, end: end)
        change(&drawing)
        return drawing
    }

    private static func line(_ points: (Double, Double)...) -> [Spot] { points.map { Spot($0.0, $0.1) } }
    private static let flatBench = [line((14, 70), (62, 70)), line((22, 70), (22, 92)), line((56, 70), (56, 92))]
    private static func seat(_ x: Double, _ y: Double) -> [[Spot]] { [line((x - 9, y + 8.5), (x + 11, y + 8.5)), line((x, y + 8.5), (x, 92))] }

    static let all: [String: Drawing] = {
        var t: [String: Drawing] = [:]

        // Squat
        t["back-squat"] = fig(p(50, 50, 6, (47, 26), (50, 90)), p(39, 71, 36, (51, 49), (50, 90))) { $0.barOnBody = .back; $0.flipElbow = true }
        t["front-squat"] = fig(p(50, 50, 2, (58, 24), (50, 90)), p(39, 71, 18, (56, 46), (50, 90))) { $0.barOnBody = .front }
        t["goblet-squat"] = fig(p(50, 50, 2, (61, 33), (50, 90)), p(39, 72, 22, (60, 54), (50, 90))) { $0.held = .dumbbell }
        t["bodyweight-squat"] = fig(p(50, 50, 0, (52, 50), (50, 90)), p(38, 71, 32, (78, 46), (50, 90)))
        t["leg-press"] = fig(p(38, 72, -50, (42, 78), (65, 44)), p(38, 72, -50, (42, 78), (55, 54))) {
            $0.backPad = true; $0.footPlate = true; $0.still = [line((30, 84), (50, 84)), line((40, 84), (40, 92))]
        }

        // Hinge
        t["deadlift"] = fig(p(36, 66, 60, (58, 79), (52, 90)), p(50, 50, 0, (54, 50), (50, 90))) { $0.held = .barbell }
        t["romanian-deadlift"] = fig(p(50, 50, 0, (54, 50), (50, 90)), p(37, 53, 74, (60, 71), (49, 90))) { $0.held = .barbell }
        t["dumbbell-rdl"] = fig(p(50, 50, 0, (54, 50), (50, 90)), p(37, 53, 74, (60, 71), (49, 90))) { $0.held = .dumbbell }
        t["hip-thrust"] = fig(p(46, 79, -52, (54, 70), (72, 90)), p(52, 62, -90, (54, 54), (72, 90))) {
            $0.barOnBody = .hips; $0.still = [line((10, 70), (28, 70)), line((14, 70), (14, 92)), line((26, 70), (26, 92))]
        }
        t["glute-bridge"] = fig(p(49, 85, -90, (47, 90), (68, 90)), p(47, 73, -114, (47, 90), (68, 90)))
        t["cable-pull-through"] = fig(p(40, 54, 68, (46, 66), (49, 90)), p(50, 50, -2, (54, 52), (50, 90))) { $0.held = .rope; $0.anchors = [Spot(6, 82)] }

        // Lunge
        t["bulgarian-split-squat"] = fig(p(46, 53, 5, (49, 53), (60, 90), foot2: (20, 66)), p(46, 70, 14, (54, 71), (60, 90), foot2: (20, 66))) {
            $0.held = .dumbbell; $0.still = [line((6, 72), (24, 72)), line((10, 72), (10, 92)), line((22, 72), (22, 92))]
        }
        t["walking-lunge"] = fig(p(44, 50, 0, (46, 50), (44, 90)), p(45, 69, 4, (48, 69), (64, 90), foot2: (24, 86))) { $0.held = .dumbbell }
        t["reverse-lunge"] = fig(p(60, 50, 0, (62, 50), (60, 90)), p(46, 69, 6, (58, 56), (62, 90), foot2: (24, 86)))

        // Press
        t["bench-press"] = fig(p(57, 61, -90, (32, 34), (76, 90)), p(57, 61, -90, (35, 50), (76, 90))) { $0.held = .barbell; $0.still = flatBench }
        t["dumbbell-bench"] = fig(p(57, 61, -90, (32, 34), (76, 90)), p(57, 61, -90, (36, 52), (76, 90))) { $0.held = .dumbbell; $0.still = flatBench }
        t["incline-bench"] = fig(p(52, 70, -52, (34, 27), (72, 90)), p(52, 70, -52, (43, 43), (72, 90))) { $0.held = .barbell; $0.backPad = true; $0.still = seat(52, 70) }
        t["incline-dumbbell-bench"] = fig(p(52, 70, -52, (34, 27), (72, 90)), p(52, 70, -52, (43, 45), (72, 90))) { $0.held = .dumbbell; $0.backPad = true; $0.still = seat(52, 70) }
        t["machine-chest-press"] = fig(p(42, 64, -4, (52, 46), (62, 90)), p(42, 64, -4, (67, 42), (62, 90))) { $0.held = .bar; $0.backPad = true; $0.levers = [Spot(64, 8)]; $0.still = seat(42, 64) }
        t["dumbbell-floor-press"] = fig(p(52, 84, -90, (27, 58), (70, 90)), p(52, 84, -90, (33, 72), (70, 90))) { $0.held = .dumbbell }
        t["push-up"] = fig(p(51, 71.7, 68.8, (77, 89), (14, 86)), p(53.8, 81, 86, (77, 89), (14, 86)))
        t["close-grip-push-up"] = fig(p(51, 71.7, 68.8, (72, 89), (14, 86)), p(53.8, 81, 86, (70, 89), (14, 86)))
        t["overhead-press"] = fig(p(50, 50, 0, (57, 24), (50, 90)), p(50, 50, 0, (51, -4), (50, 90))) { $0.held = .barbell }
        t["dumbbell-shoulder-press"] = fig(f(50, (24, 11)), f(50, (9, -4))) { $0.view = .front; $0.held = .dumbbell; $0.flipElbow = true }
        t["machine-shoulder-press"] = fig(p(45, 64, -3, (54, 34), (64, 90)), p(45, 64, -3, (49, 11), (64, 90))) { $0.held = .bar; $0.backPad = true; $0.levers = [Spot(82, 34)]; $0.still = seat(45, 64) }
        t["pike-push-up"] = fig(p(46, 47, 136, (76, 90), (34, 85)), p(51, 55, 138, (77, 90), (34, 85)))

        // Pull
        t["barbell-row"] = fig(p(37, 54, 66, (61, 70), (48, 90)), p(37, 54, 66, (52, 58), (48, 90))) { $0.held = .barbell }
        t["dumbbell-row"] = fig(p(37, 53, 74, (62, 72), (46, 90), hand2: (72, 70)), p(37, 53, 74, (52, 57), (46, 90), hand2: (72, 70))) {
            $0.held = .dumbbell; $0.hands = .near; $0.still = [line((62, 75), (92, 75)), line((68, 75), (68, 92)), line((88, 75), (88, 92))]
        }
        t["cable-row"] = fig(p(38, 76, 8, (68, 56), (72, 78)), p(38, 76, -4, (48, 62), (72, 78))) { $0.held = .bar; $0.anchors = [Spot(96, 60)]; $0.still = [line((26, 84.5), (50, 84.5)), line((38, 84.5), (38, 92)), line((80, 66), (80, 92))] }
        t["machine-row"] = fig(p(40, 66, 6, (69, 45), (58, 90)), p(40, 66, 6, (52, 51), (58, 90))) { $0.held = .bar; $0.levers = [Spot(80, 14)]; $0.still = seat(40, 66) + [line((55, 38), (55, 58))] }
        t["superman-pull"] = fig(p(44, 85, 79, (97, 76), (4, 83)), p(44, 85, 76, (78, 82), (4, 83))) { $0.flipElbow = false }
        t["pull-up"] = fig(f(58, (15, 5), foot: (4, 97)), f(40, (15, 5), foot: (4, 79))) { $0.view = .front; $0.still = [line((18, 5), (82, 5))]; $0.flipElbow = true }
        t["chin-up"] = fig(p(51, 59, 0, (54, 5), (45, 96)), p(47, 45, -4, (54, 5), (39, 82))) { $0.held = .bar }
        t["lat-pulldown"] = fig(p(42, 64, -4, (52, 13), (60, 90)), p(42, 64, -10, (52, 40), (60, 90))) { $0.held = .bar; $0.anchors = [Spot(52, -8)]; $0.still = seat(42, 64) + [line((52, 53), (64, 53))] }
        t["dumbbell-pullover"] = fig(p(57, 61, -90, (34, 34), (76, 90)), p(57, 61, -90, (4, 54), (76, 90))) { $0.held = .dumbbell; $0.still = flatBench; $0.swingArms = true }

        // Chest, shoulders
        t["cable-fly"] = fig(f(50, (32, 24)), f(50, (3, 36))) { $0.view = .front; $0.held = .rope; $0.anchors = [Spot(100, 6), Spot(0, 6)]; $0.straightArms = true }
        t["machine-fly"] = fig(f(62, (33, 34), foot: (9, 90)), f(62, (4, 38), foot: (9, 90))) { $0.view = .front; $0.held = .rope; $0.levers = [Spot(74, 6), Spot(26, 6)]; $0.straightLegs = true; $0.still = [line((34, 70), (66, 70)), line((26, 6), (74, 6))]; $0.straightArms = true }
        t["dumbbell-fly"] = fig(f(66, (5, 13), foot: (13, 90)), f(66, (34, 34), foot: (13, 90))) { $0.view = .front; $0.held = .dumbbell; $0.straightLegs = true; $0.still = [line((36, 72), (64, 72)), line((50, 72), (50, 92))]; $0.swingArms = true }
        t["lateral-raise"] = fig(f(50, (12, 49)), f(50, (34, 21))) { $0.view = .front; $0.held = .dumbbell; $0.swingArms = true }
        t["cable-lateral-raise"] = fig(p(50, 50, 0, (50, 47), (57, 90), hand2: (37, 46), foot2: (43, 90)), p(50, 50, 0, (84, 22), (57, 90), hand2: (37, 46), foot2: (43, 90))) { $0.view = .front; $0.held = .rope; $0.hands = .near; $0.anchors = [Spot(12, 88)]; $0.swingArms = true }
        t["leaning-cable-raise"] = fig(p(46, 52, 16, (58, 51), (36, 90), hand2: (22, 34), foot2: (30, 90)), p(46, 52, 16, (87, 32), (36, 90), hand2: (22, 34), foot2: (30, 90))) { $0.view = .front; $0.held = .rope; $0.hands = .near; $0.anchors = [Spot(20, 86)]; $0.still = [line((20, 4), (20, 92))]; $0.swingArms = true }
        t["face-pull"] = fig(p(46, 50, -4, (70, 15), (46, 90)), p(46, 50, -8, (56, 13), (46, 90))) { $0.held = .rope; $0.anchors = [Spot(98, 10)]; $0.flipElbow = true }
        t["rear-delt-fly"] = fig(f(52, (10, 62)), f(52, (34, 32))) { $0.view = .front; $0.held = .dumbbell; $0.trunk = 14; $0.headUp = 8; $0.swingArms = true }
        t["machine-rear-delt"] = fig(f(62, (5, 34), foot: (9, 90)), f(62, (34, 36), foot: (9, 90))) { $0.view = .front; $0.held = .rope; $0.levers = [Spot(56, 4), Spot(44, 4)]; $0.straightLegs = true; $0.still = [line((34, 70), (66, 70)), line((44, 4), (56, 4))]; $0.straightArms = true }

        // Arms
        t["barbell-curl"] = fig(p(50, 50, 0, (54, 50), (50, 90)), p(50, 50, 0, (60, 27), (50, 90))) { $0.held = .barbell; $0.swingArms = true }
        t["dumbbell-curl"] = fig(p(50, 50, 0, (54, 50), (50, 90)), p(50, 50, 0, (60, 27), (50, 90))) { $0.held = .dumbbell; $0.swingArms = true }
        t["cable-curl"] = fig(p(46, 50, 0, (53, 48), (46, 90)), p(46, 50, 0, (57, 27), (46, 90))) { $0.held = .bar; $0.anchors = [Spot(78, 88)]; $0.swingArms = true }
        t["rope-hammer-curl"] = fig(p(46, 50, 0, (53, 48), (46, 90)), p(46, 50, 0, (57, 27), (46, 90))) { $0.held = .rope; $0.anchors = [Spot(78, 88)]; $0.swingArms = true }
        t["reverse-cable-curl"] = fig(p(46, 50, 0, (53, 48), (46, 90)), p(46, 50, 0, (59, 30), (46, 90))) { $0.held = .bar; $0.anchors = [Spot(78, 88)]; $0.swingArms = true }
        t["preacher-machine"] = fig(p(36, 64, 14, (66, 54), (54, 90)), p(36, 64, 14, (55, 33), (54, 90))) { $0.held = .bar; $0.levers = [Spot(57, 53)]; $0.still = seat(36, 64) + [line((46, 52), (59, 62)), line((56, 62), (56, 92))]; $0.swingArms = true }
        t["triceps-pushdown"] = fig(p(46, 50, 6, (60, 33), (46, 90)), p(46, 50, 6, (55, 49), (46, 90))) { $0.held = .bar; $0.anchors = [Spot(64, -6)]; $0.swingArms = true }
        t["overhead-triceps"] = fig(p(50, 50, 0, (40, 11), (50, 90)), p(50, 50, 0, (50, -4), (50, 90))) { $0.held = .dumbbell; $0.swingArms = true }
        t["rope-overhead-triceps"] = fig(p(46, 52, 24, (46, 14), (60, 90), foot2: (32, 90)), p(46, 52, 24, (78, 10), (60, 90), foot2: (32, 90))) { $0.held = .rope; $0.anchors = [Spot(2, 20)]; $0.swingArms = true }
        t["cross-body-triceps"] = fig(p(50, 50, 0, (46, 33), (57, 90), hand2: (37, 46), foot2: (43, 90)), p(50, 50, 0, (76, 43), (57, 90), hand2: (37, 46), foot2: (43, 90))) { $0.view = .front; $0.held = .rope; $0.hands = .near; $0.anchors = [Spot(6, 2)]; $0.swingArms = true }

        // Legs
        t["leg-extension"] = fig(p(40, 60, -8, (42, 66), (60, 80)), p(40, 60, -8, (42, 66), (79, 56))) { $0.backPad = true; $0.roller = true; $0.still = seat(40, 60); $0.swingLegs = true }
        t["leg-curl"] = fig(p(50, 60, 90, (88, 72), (11, 60)), p(50, 60, 90, (88, 72), (30, 41))) { $0.roller = true; $0.still = [line((34, 68), (86, 68)), line((40, 68), (40, 92)), line((80, 68), (80, 92))]; $0.swingLegs = true }
        t["machine-calf-raise"] = fig(p(48, 51, 0, (57, 27), (48, 91), toe: (57, 88)), p(48, 42, 0, (57, 18), (48, 82), toe: (57, 88))) { $0.levers = [Spot(88, 30)]; $0.still = [line((53, 92), (66, 92)), line((88, 10), (88, 92))]; $0.held = .bar }
        t["dumbbell-calf-raise"] = fig(p(48, 51, 0, (50, 51), (48, 91), toe: (57, 88)), p(48, 42, 0, (50, 42), (48, 82), toe: (57, 88))) { $0.held = .dumbbell; $0.still = [line((53, 92), (68, 92))] }
        t["calf-raise"] = fig(p(48, 50, 0, (68, 34), (48, 90), toe: (56, 91)), p(48, 42, 0, (68, 26), (48, 82), toe: (56, 91))) { $0.still = [line((73, 4), (73, 92))] }

        // Core
        let plank = p(49.4, 78, 79.7, (90, 89), (10, 86))
        t["plank"] = fig(plank, plank)
        let side = p(48, 76, 74, (88, 89), (10, 88), hand2: (74, 42))
        t["side-plank"] = fig(side, side)
        let hollow = p(48, 85, -76, (-3, 68), (86, 73))
        t["hollow-hold"] = fig(hollow, hollow)
        t["dead-bug"] = fig(p(52, 85, -90, (27, 58), (72, 65)), p(52, 85, -90, (27, 58), (91, 80), hand2: (-1, 80), foot2: (72, 65))) { $0.swingArms = true; $0.swingLegs = true }
        t["bird-dog"] = fig(p(42, 64, 90, (69, 91), (22, 84)), p(42, 64, 90, (69, 91), (3, 62), hand2: (95, 60), foot2: (22, 84))) { $0.swingArms = true; $0.swingLegs = true }
        t["bicycle-crunch"] = fig(p(50, 85, -66, (17, 67), (66, 64), foot2: (89, 76)), p(50, 85, -66, (17, 67), (89, 76), foot2: (66, 64)))
        t["crunch"] = fig(p(50, 85, -90, (13, 78), (70, 90)), p(50, 85, -64, (17, 66), (70, 90)))
        t["reverse-crunch"] = fig(p(50, 85, -90, (48, 90), (72, 66)), p(48, 77, -106, (48, 90), (52, 48)))
        t["leg-raise"] = fig(p(48, 85, -90, (46, 90), (88, 82)), p(48, 85, -90, (46, 90), (54, 46))) { $0.swingLegs = true }
        t["hanging-knee-raise"] = fig(p(50, 57, 0, (51, 3), (47, 96)), p(48, 57, -6, (51, 3), (66, 73))) { $0.held = .bar }
        t["russian-twist"] = fig(p(44, 83, -36, (55, 64), (76, 84)), p(44, 83, -36, (38, 82), (76, 84)))
        t["flutter-kicks"] = fig(p(48, 85, -84, (46, 90), (87, 70), foot2: (88, 83)), p(48, 85, -84, (46, 90), (88, 83), foot2: (87, 70)))
        t["mountain-climbers"] = fig(p(51, 70, 70, (77, 89), (14, 86), foot2: (54, 85)), p(51, 70, 70, (77, 89), (54, 85), foot2: (14, 86)))
        t["toe-touches"] = fig(p(54, 85, -90, (42, 64), (56, 45)), p(54, 85, -58, (54, 54), (56, 45)))
        t["cable-crunch"] = fig(p(40, 67, 8, (54, 32), (20, 87)), p(38, 68, 72, (74, 66), (20, 87))) { $0.held = .rope; $0.anchors = [Spot(66, -6)] }
        // These are easier to recognise from where they start.
        for id in ["deadlift", "cable-pull-through", "cable-fly", "machine-fly", "bench-press", "push-up", "close-grip-push-up", "triceps-pushdown", "pull-up"] { t[id]?.poster = 0 }
        return t
    }()
}
