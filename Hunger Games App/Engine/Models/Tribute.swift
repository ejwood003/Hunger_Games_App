import Foundation

struct Tribute: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    let district: Int
    let gender: Gender
    let buildID: String
    var stats: Stats
    var proficiencies: Proficiencies
    var health: Int
    var maxHealth: Int
    var position: Coord
    var isAlive = true
    var weaponID: String?
    var kills = 0
    var fate: Double
    var isCanon: Bool
    var isAlly = false
    var trust = 50
    var gives: [String] = []
    var revealsClock = false
    var deathDay: Int?
    var causeOfDeath: String?
    var metPlayer = false
    var age = 16
    /// Spared by the player once; they remember it.
    var spared = false

    var isCareer: Bool { District.isCareer(district) }

    static func maxHealth(for stats: Stats, isPlayer: Bool = false) -> Int {
        isPlayer ? 60 + stats[.endurance] * 6 : 40 + stats[.endurance] * 5
    }
}

enum StatusKind: String, Codable {
    case poisoned, hallucinating, bleeding

    var displayName: String { rawValue.capitalized }

    var summary: String {
        switch self {
        case .poisoned: "Losing health each turn until cured."
        case .hallucinating: "Perception and Intelligence reduced."
        case .bleeding: "Losing health each turn until bandaged."
        }
    }
}

struct StatusEffect: Codable, Equatable {
    let kind: StatusKind
    var turns: Int
}

struct PlayerState: Codable, Equatable {
    var tribute: Tribute
    var hunger = 100
    var thirst = 100
    var inventory: [InventoryItem] = []
    var equippedWeapon: UUID?
    var clothing: [ClothingSlot: UUID] = [:]
    var statuses: [StatusEffect] = []
    var sponsorFavor = 0
    var visited: Set<Coord> = []
    var revealed: Set<Coord> = []
    var knownEdges: Set<Coord> = []
    var inCareerPack = false

    func has(_ status: StatusKind) -> Bool { statuses.contains { $0.kind == status } }
}
