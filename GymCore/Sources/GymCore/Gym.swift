import Foundation

/// Parts of a gym floor. Used to cut down on walking back and forth.
public enum GymArea: String, Codable, CaseIterable, Sendable, Identifiable {
    case racks, dumbbells, cables, machines, floor
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .racks: "Barbells and racks"
        case .dumbbells: "Dumbbells and benches"
        case .cables: "Cables"
        case .machines: "Machines"
        case .floor: "Floor space"
        }
    }
}

/// The barcode a gym scans at the door, kept as its contents so it can be drawn sharply.
public struct GymPass: Codable, Hashable, Sendable {
    public enum Format: String, Codable, Sendable { case qr, aztec, pdf417, code128 }
    public var contents: String
    public var format: Format
    public init(contents: String, format: Format) { self.contents = contents; self.format = format }
}

public struct Gym: Codable, Hashable, Sendable {
    public var name: String
    /// Areas in the order the person walks past them.
    public var route: [GymArea]
    public var pass: GymPass?
    public init(name: String = "", route: [GymArea] = GymArea.allCases, pass: GymPass? = nil) {
        self.name = name; self.route = route; self.pass = pass
    }
}

extension Exercise {
    /// Where this is done. Nil for added exercises, which could be anywhere.
    public var area: GymArea? {
        if isCustom { return nil }
        // These use a cable, but on a station of their own.
        if ["lat-pulldown", "cable-row"].contains(id) || needs.contains(.machines) { return .machines }
        if needs.contains(.barbell) { return .racks }
        if needs.contains(.cables) { return .cables }
        if needs.contains(.dumbbells) { return .dumbbells }
        return .floor
    }
}

extension Profile {
    /// Whether the equipment is there and the person has not ruled this exercise out.
    public func canDo(_ exercise: Exercise) -> Bool {
        exercise.isAvailable(with: equipment) && unavailable?.contains(exercise.id) != true
    }
}
