import Foundation

/// A lasting change to a tile once the arena turns on the tributes.
enum TileHazard: String, Codable {
    /// Endgame mutts roam here. Passable, but they attack anyone who lingers.
    case mutts
    /// Lava from the volcano. Impassable.
    case lava
    /// Burning now. Passable, but it burns.
    case fire
    /// Burned out. Impassable.
    case ash
    /// Risen water. Swimmable, but it batters you.
    case flood

    var isImpassable: Bool { self == .lava || self == .ash }

    var displayName: String {
        switch self {
        case .mutts: "Mutts"
        case .lava: "Lava"
        case .fire: "Fire"
        case .ash: "Ash"
        case .flood: "Flooded"
        }
    }

    var blockedMessage: String {
        switch self {
        case .lava: "The slopes are rivers of lava."
        case .ash: "Nothing but smoldering ash and falling trees that way."
        default: ""
        }
    }
}

/// How an arena closes in on the last tributes.
enum EndgameStyle: String, Codable {
    /// The herd mutt spreads inward one ring per turn until only the Cornucopia is safe.
    case mutts
    /// The volcano erupts on day 4 and the lava rises one row a day toward the cliff.
    case lava
    /// Lightning sets the jungle ablaze, then the water rises until only the island is left.
    case fireAndFlood
}

/// Enemies chasing the player after they broke away.
struct Pursuit: Codable, Equatable {
    var tributeIDs: [String] = []
    var muttID: String?
    var muttHealths: [Int] = []
    var tilesLeft: Int
    var agility: Int

    var isMutts: Bool { muttID != nil }
}

/// A Gamemaker gimmick rolled for a generated arena.
struct ScheduledEvent: Codable, Equatable {
    let eventID: String
    let day: Int
    let turn: Int
}

enum StartMode: String, Codable, CaseIterable, Identifiable {
    case reaping, games

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reaping: "At the Reaping"
        case .games: "At the Games"
        }
    }

    var summary: String {
        switch self {
        case .reaping: "Hear your name called, train in the Capitol, face Caesar Flickerman, and earn an edge before the gong."
        case .games: "Your plate rises into the arena. Sixty seconds on the clock."
        }
    }
}

/// Chapters of the Reaping mode, played before the Bloodbath.
enum PreludeStage: Codable, Equatable {
    case reaping
    /// On the train: pick one of your district's mentors.
    case mentor
    /// Learn about alliances and sponsors, or go it alone.
    case train
    case allianceTutorial(step: Int)
    /// Walking the Training Center floor.
    case training(day: Int)
    /// Working a station for the day.
    case station(day: Int, TrainingStation)
    /// Plan what to show the Gamemakers.
    case showcase
    case privateSession
    /// The training score card.
    case score
    case interview
    /// The sponsor meter sliding to its new value.
    case sponsorReveal(before: Int, after: Int)
    case launch
}
