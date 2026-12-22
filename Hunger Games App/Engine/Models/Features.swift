import Foundation

// MARK: - Training Center

/// The stations on the Training Center floor, each on its own tile of a 5×5 gym.
enum TrainingStation: String, Codable, CaseIterable, Identifiable {
    case survival, crafting, weapons, plants, camouflage, climbing, careers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .survival: "Survival"
        case .crafting: "Crafting"
        case .weapons: "Weapons"
        case .plants: "Edible Plants"
        case .camouflage: "Camouflage"
        case .climbing: "Climbing"
        case .careers: "Watch the Careers"
        }
    }

    var coord: Coord {
        switch self {
        case .plants: Coord(x: 0, y: 0)
        case .survival: Coord(x: 2, y: 0)
        case .crafting: Coord(x: 4, y: 0)
        case .camouflage: Coord(x: 0, y: 2)
        case .weapons: Coord(x: 4, y: 2)
        case .climbing: Coord(x: 0, y: 4)
        case .careers: Coord(x: 4, y: 4)
        }
    }

    /// +1 to this stat for a day here. Weapons raises a weapon skill instead.
    var stat: StatKind? {
        switch self {
        case .survival, .plants: .survival
        case .crafting: .craftsmanship
        case .weapons: nil
        case .camouflage: .stealth
        case .climbing: .agility
        case .careers: .perception
        }
    }

    /// The arena button this station teaches, if any.
    var teaches: TrainingButton? {
        switch self {
        case .survival: .drink
        case .crafting: .craft
        case .weapons: .fight
        case .plants: .search
        case .camouflage: .rest
        case .climbing, .careers: nil
        }
    }

    static func at(_ coord: Coord) -> TrainingStation? { allCases.first { $0.coord == coord } }

    /// Following your mentor: one forced station a day.
    static func mentorPlan(day: Int) -> TrainingStation {
        switch day {
        case 1: .survival
        case 2: .crafting
        default: .weapons
        }
    }
}

/// Arena buttons that stay greyed out in training until a station teaches them.
enum TrainingButton: String, Codable, CaseIterable {
    case drink, search, rest, craft, fight

    var station: TrainingStation {
        switch self {
        case .drink: .survival
        case .search: .plants
        case .rest: .camouflage
        case .craft: .crafting
        case .fight: .weapons
        }
    }
}

enum TrainingPath: String, Codable {
    case mentor, own
}

struct TrainingState: Codable, Equatable {
    static let size = 5
    static let entrance = Coord(x: 2, y: 4)

    var day = 1
    var position = TrainingState.entrance
    var path: TrainingPath?
    var taught: Set<TrainingButton> = []
    var used: Set<TrainingStation> = []
    /// The training weapon picked for the dummy bout.
    var practiceWeapon: String?

    static func contains(_ coord: Coord) -> Bool {
        (0..<size).contains(coord.x) && (0..<size).contains(coord.y)
    }
}

// MARK: - Crafting

/// What the daytime Craft button can make. `practice` is the Training Center demo.
enum CraftRecipe: String, Codable, CaseIterable, Identifiable {
    case snare, trap, spear, practice

    var id: String { rawValue }

    static let arena: [CraftRecipe] = [.snare, .trap, .spear]

    var title: String {
        switch self {
        case .snare: "Food snare"
        case .trap: "Tribute trap"
        case .spear: "Spear"
        case .practice: "Practice"
        }
    }

    var summary: String {
        switch self {
        case .snare: "Catches food a few hours later. Needs rope or wire."
        case .trap: "Hurts the next tribute who walks onto this tile. Uses up rope or wire."
        case .spear: "Lash a blade to a pole for a better spear. Needs a blade."
        case .practice: "Get a feel for the meter."
        }
    }
}

// MARK: - Cornucopia

struct CornucopiaVisit: Codable, Equatable {
    /// Items taken so far this visit; each raises the odds someone walks in on you.
    var taken = 0
}

// MARK: - After the player falls

/// How the Games played out once the player was gone.
struct Aftermath: Codable, Equatable {
    let victorID: String?
    /// IDs of tributes who died after the player, in order.
    let laterDeaths: [String]
    let finalDay: Int
}
