import Foundation

enum StatKind: String, CodingKey, CaseIterable, Identifiable, Codable {
    case strength, agility, endurance, charisma, stealth
    case perception, survival, intelligence, willpower, craftsmanship

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }

    var abbreviation: String {
        switch self {
        case .strength: "STR"
        case .agility: "AGI"
        case .endurance: "END"
        case .charisma: "CHA"
        case .stealth: "STL"
        case .perception: "PER"
        case .survival: "SUR"
        case .intelligence: "INT"
        case .willpower: "WIL"
        case .craftsmanship: "CRF"
        }
    }

    var summary: String {
        switch self {
        case .strength: "Melee damage and how much you can carry."
        case .agility: "Turn order, dodging, and escaping fights."
        case .endurance: "Maximum health and how slowly hunger and thirst drain."
        case .charisma: "Alliances, sponsor favor, and talking your way out of fights."
        case .stealth: "Fewer random encounters and first-strike ambushes."
        case .perception: "Spotting traps and tributes first, and ranged accuracy."
        case .survival: "Foraging, finding water, and telling food from poison."
        case .intelligence: "Reading arena hazards and unlocking clever options."
        case .willpower: "Resisting fear and hallucinations, fighting on when hurt."
        case .craftsmanship: "Snares, shelters, improvised weapons, and repairs."
        }
    }
}

/// Ten stats on a 1-10 scale. Encoded as `{"strength": 5, ...}`; missing keys default to 1.
struct Stats: Codable, Equatable, Hashable {
    static let minValue = 1
    static let maxValue = 10

    private var values: [Int]

    init(_ pairs: [StatKind: Int] = [:]) {
        values = StatKind.allCases.map { pairs[$0] ?? Stats.minValue }
    }

    subscript(kind: StatKind) -> Int {
        get { values[StatKind.allCases.firstIndex(of: kind)!] }
        set { values[StatKind.allCases.firstIndex(of: kind)!] = min(Stats.maxValue, max(Stats.minValue, newValue)) }
    }

    var total: Int { values.reduce(0, +) }

    /// Spreads `points` one at a time across the lowest stats (used for the 75th's victor bonus).
    func boosted(by points: Int) -> Stats {
        var copy = self
        var remaining = points
        while remaining > 0 {
            guard let lowest = StatKind.allCases
                .filter({ copy[$0] < Stats.maxValue })
                .min(by: { copy[$0] < copy[$1] }) else { break }
            copy[lowest] += 1
            remaining -= 1
        }
        return copy
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StatKind.self)
        var pairs: [StatKind: Int] = [:]
        for kind in StatKind.allCases {
            pairs[kind] = try container.decodeIfPresent(Int.self, forKey: kind) ?? Stats.minValue
        }
        self.init(pairs)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StatKind.self)
        for kind in StatKind.allCases {
            try container.encode(self[kind], forKey: kind)
        }
    }
}
