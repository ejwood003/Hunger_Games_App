import Foundation

struct TributeBuild: Codable, Identifiable, Equatable {
    let id: String
    let district: Int
    let name: String
    let summary: String
    let stats: Stats
    let proficiencies: Proficiencies
}

struct CanonTributeDef: Codable, Identifiable {
    let id: String
    /// Unnamed canon tributes get a random name from the pool each game.
    var name: String? = nil
    let district: Int
    let gender: Gender
    let buildID: String
    var weapon: String? = nil
    /// 0...1 bias toward surviving; canon victors and late finishers sit near the top.
    let fate: Double
    var age: AgeRange? = nil
    var bio: String? = nil
    var gives: [String]? = nil
    var revealsClock: Bool? = nil
}

/// An exact age (`17`) or a range (`[40, 49]`) in content files.
struct AgeRange: Codable, Equatable {
    let low: Int
    let high: Int

    init(_ low: Int, _ high: Int) {
        self.low = low
        self.high = high
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let exact = try? container.decode(Int.self) {
            self.init(exact, exact)
        } else {
            let pair = try container.decode([Int].self)
            self.init(pair.first ?? 12, pair.last ?? 18)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if low == high { try container.encode(low) } else { try container.encode([low, high]) }
    }

    static let reapingAge = AgeRange(12, 18)
}

/// What choosing a mentor gives you on the train.
struct MentorPerk: Codable, Equatable {
    var stat: StatKind? = nil
    var favor: Int? = nil
    var weapon: Skill? = nil
    /// "medicine": medicine gifts more likely. "often": gifts arrive more often.
    var gifts: String? = nil
}

struct MentorDef: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let district: Int
    let victory: String
    let perk: MentorPerk
}

struct MentorRoster: Codable {
    let mentors: [MentorDef]
    /// Canon pairings by content key ("50", "74", "75"), then district.
    let games: [String: [String: [String]]]
}

struct MuttDef: Codable, Identifiable {
    let id: String
    let name: String
    let plural: String
    let health: Int
    let damage: Int
    let accuracy: Double
    let agility: Int
    let minCount: Int
    let maxCount: Int
    let description: String
}

struct NamePool: Codable {
    let female: [String]
    let male: [String]
}

enum EventKind: String, Codable {
    /// Random zone events rolled when you enter a tile.
    case encounter
    /// Rolled by the Search action.
    case forage
    /// Scheduled canon set pieces.
    case setpiece
    /// Fired when the player stalls.
    case gamemaker
    /// 75th only: fired when you stand in the active clock wedge.
    case clock
    /// Endgame: fired when the player stands on a tile overrun by the arena's endgame mutt.
    case herd
    /// Generated arenas: Gamemaker tricks rolled into the schedule at random times.
    case gimmick
}

struct Requirement: Codable, Equatable {
    var stat: StatKind? = nil
    var min: Int? = nil
    var skill: Skill? = nil
    var tier: ProficiencyTier? = nil
    var itemTag: String? = nil
    var flag: String? = nil
    var career: Bool? = nil
}

struct Check: Codable, Equatable {
    let stat: StatKind
    var skill: Skill? = nil
    let difficulty: Int
}

struct Outcome: Codable, Equatable {
    let text: String
    var health: Int? = nil
    var hunger: Int? = nil
    var thirst: Int? = nil
    var items: [String]? = nil
    var consumeTag: String? = nil
    var sponsor: Int? = nil
    var status: StatusKind? = nil
    var statusTurns: Int? = nil
    var cure: Bool? = nil
    var mutt: String? = nil
    var ambush: Bool? = nil
    var flee: Bool? = nil
    var towardCenter: Bool? = nil
    var flag: String? = nil
    var reveal: Bool? = nil
    var killNearby: Int? = nil
}

struct EventChoice: Codable, Equatable {
    let text: String
    var requires: Requirement? = nil
    var check: Check? = nil
    let success: Outcome
    var failure: Outcome? = nil
}

struct GlobalEffect: Codable, Equatable {
    var announce: String? = nil
    var flag: String? = nil
    var npcDeaths: Int? = nil
    var cause: String? = nil
    /// The player only faces the event's choices if standing in one of these zones.
    var zones: [Zone]? = nil
}

struct EventDef: Codable, Identifiable, Equatable {
    let id: String
    let kind: EventKind
    var arenas: [ArenaID]? = nil
    var zones: [Zone]? = nil
    var weight: Double? = nil
    var once: Bool? = nil
    /// Fires automatically on entering a matching tile instead of rolling.
    var forced: Bool? = nil
    var day: Int? = nil
    var turn: Int? = nil
    var minDay: Int? = nil
    var hour: Int? = nil
    /// Herd events: which endgame mutt this event is for.
    var mutt: String? = nil
    var requires: Requirement? = nil
    let title: String
    let text: String
    var choices: [EventChoice]? = nil
    var global: GlobalEffect? = nil

    func applies(to arena: ArenaID) -> Bool { arenas?.contains(arena) ?? true }

    /// How a death from this event reads: "Ten O'Clock: The Wave" becomes "the wave".
    var causeOfDeath: String {
        (title.components(separatedBy: ": ").last ?? title).lowercased()
    }
}
