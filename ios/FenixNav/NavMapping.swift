import GoogleNavigation

/// Maps Google Navigation SDK step data to the compact watch protocol (docs/protocol.md).
enum NavMapping {
    // maneuver base codes
    static let STRAIGHT = 1, TURN = 2, SLIGHT = 3, SHARP = 4, UTURN = 5, FORK = 6,
               RAMP_OFF = 7, RAMP_ON = 8, MERGE = 9, ROUNDABOUT = 10, DEST = 11, FERRY = 12, DEPART = 13

    struct Man {
        var m = 1, sd = 0, ra = 0, rs = 0, cw = 0
    }

    static func maneuver(_ x: GMSNavigationManeuver) -> Man {
        let R = 0, L = 1
        switch x {
        case .depart: return Man(m: DEPART)
        case .destination, .destinationLeft, .destinationRight: return Man(m: DEST)
        case .straight, .nameChange, .unknown: return Man(m: STRAIGHT)

        case .turnLeft: return Man(m: TURN, sd: L)
        case .turnRight: return Man(m: TURN, sd: R)
        case .turnKeepLeft: return Man(m: FORK, sd: L)
        case .turnKeepRight: return Man(m: FORK, sd: R)
        case .turnSlightLeft: return Man(m: SLIGHT, sd: L)
        case .turnSlightRight: return Man(m: SLIGHT, sd: R)
        case .turnSharpLeft: return Man(m: SHARP, sd: L)
        case .turnSharpRight: return Man(m: SHARP, sd: R)
        case .turnUTurnClockwise: return Man(m: UTURN, sd: R)
        case .turnUTurnCounterClockwise: return Man(m: UTURN, sd: L)

        case .mergeUnspecified, .mergeRight: return Man(m: MERGE, sd: R)
        case .mergeLeft: return Man(m: MERGE, sd: L)
        case .forkLeft: return Man(m: FORK, sd: L)
        case .forkRight: return Man(m: FORK, sd: R)

        case .onRampUnspecified, .onRampRight, .onRampKeepRight, .onRampSlightRight, .onRampSharpRight,
             .onRampUTurnClockwise:
            return Man(m: RAMP_ON, sd: R)
        case .onRampLeft, .onRampKeepLeft, .onRampSlightLeft, .onRampSharpLeft, .onRampUTurnCounterClockwise:
            return Man(m: RAMP_ON, sd: L)

        case .offRampUnspecified, .offRampRight, .offRampKeepRight, .offRampSlightRight, .offRampSharpRight,
             .offRampUTurnClockwise:
            return Man(m: RAMP_OFF, sd: R)
        case .offRampLeft, .offRampKeepLeft, .offRampSlightLeft, .offRampSharpLeft, .offRampUTurnCounterClockwise:
            return Man(m: RAMP_OFF, sd: L)

        // roundabouts: ra/rs = exit direction, cw = clockwise (left-hand traffic)
        case .roundaboutCounterClockwise, .roundaboutStraightCounterClockwise, .roundaboutExitCounterClockwise:
            return Man(m: ROUNDABOUT, ra: STRAIGHT)
        case .roundaboutClockwise, .roundaboutStraightClockwise, .roundaboutExitClockwise:
            return Man(m: ROUNDABOUT, ra: STRAIGHT, cw: 1)
        case .roundaboutLeftCounterClockwise: return Man(m: ROUNDABOUT, ra: TURN, rs: L)
        case .roundaboutLeftClockwise: return Man(m: ROUNDABOUT, ra: TURN, rs: L, cw: 1)
        case .roundaboutRightCounterClockwise: return Man(m: ROUNDABOUT, ra: TURN, rs: R)
        case .roundaboutRightClockwise: return Man(m: ROUNDABOUT, ra: TURN, rs: R, cw: 1)
        case .roundaboutSlightLeftCounterClockwise: return Man(m: ROUNDABOUT, ra: SLIGHT, rs: L)
        case .roundaboutSlightLeftClockwise: return Man(m: ROUNDABOUT, ra: SLIGHT, rs: L, cw: 1)
        case .roundaboutSlightRightCounterClockwise: return Man(m: ROUNDABOUT, ra: SLIGHT, rs: R)
        case .roundaboutSlightRightClockwise: return Man(m: ROUNDABOUT, ra: SLIGHT, rs: R, cw: 1)
        case .roundaboutSharpLeftCounterClockwise: return Man(m: ROUNDABOUT, ra: SHARP, rs: L)
        case .roundaboutSharpLeftClockwise: return Man(m: ROUNDABOUT, ra: SHARP, rs: L, cw: 1)
        case .roundaboutSharpRightCounterClockwise: return Man(m: ROUNDABOUT, ra: SHARP, rs: R)
        case .roundaboutSharpRightClockwise: return Man(m: ROUNDABOUT, ra: SHARP, rs: R, cw: 1)
        case .roundaboutUTurnCounterClockwise: return Man(m: ROUNDABOUT, ra: UTURN, rs: L)
        case .roundaboutUTurnClockwise: return Man(m: ROUNDABOUT, ra: UTURN, rs: R, cw: 1)

        case .ferryBoat, .ferryTrain: return Man(m: FERRY)
        @unknown default: return Man(m: STRAIGHT)
        }
    }

    /// One string per lane, e.g. "sR" = straight or right, right recommended.
    static func lanes(_ lanes: [GMSNavigationLane]?) -> [String] {
        guard let lanes else { return [] }
        return lanes.map { lane in
            lane.laneDirections.map { d -> String in
                let c: String
                switch d.laneShape {
                case .slightLeft: c = "a"
                case .slightRight: c = "b"
                case .normalLeft: c = "l"
                case .normalRight: c = "r"
                case .sharpLeft: c = "x"
                case .sharpRight: c = "y"
                case .uTurnLeft: c = "u"
                case .uTurnRight: c = "v"
                default: c = "s"
                }
                return d.recommended ? c.uppercased() : c
            }.joined()
        }
    }

    /// 0 none/unknown, 1 light, 2 medium, 3 heavy
    static func traffic(_ c: GMSNavigationDelayCategory) -> Int {
        switch c {
        case .light: return 1
        case .medium: return 2
        case .heavy: return 3
        default: return 0
        }
    }
}
