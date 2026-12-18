import Foundation

enum Skill: String, Codable, CaseIterable, Identifiable, CodingKeyRepresentable {
    case bow, spear, knife, sword, axe, trident, mace, blowgun, sickle, unarmed
    case snares, nets, medicine, climbing, swimming

    var id: String { rawValue }

    var isWeapon: Bool {
        switch self {
        case .snares, .nets, .medicine, .climbing, .swimming: false
        default: true
        }
    }

    var displayName: String {
        switch self {
        case .unarmed: "Unarmed"
        case .snares: "Snares & Traps"
        default: rawValue.capitalized
        }
    }
}

enum ProficiencyTier: String, Codable, CaseIterable, Comparable {
    case untrained, trained, expert

    private var rank: Int {
        switch self {
        case .untrained: 0
        case .trained: 1
        case .expert: 2
        }
    }

    static func < (lhs: ProficiencyTier, rhs: ProficiencyTier) -> Bool { lhs.rank < rhs.rank }

    var displayName: String { rawValue.capitalized }

    var damageMultiplier: Double {
        switch self {
        case .untrained: 0.8
        case .trained: 1.0
        case .expert: 1.3
        }
    }

    var accuracyBonus: Double {
        switch self {
        case .untrained: -0.10
        case .trained: 0.05
        case .expert: 0.15
        }
    }

    var fumbleChance: Double { self == .untrained ? 0.12 : 0 }

    /// Bonus added to stat checks that use this skill.
    var checkBonus: Int { rank * 2 }
}

typealias Proficiencies = [Skill: ProficiencyTier]

extension Dictionary where Key == Skill, Value == ProficiencyTier {
    func tier(_ skill: Skill) -> ProficiencyTier { self[skill] ?? .untrained }

    var bestWeaponSkill: Skill? {
        filter { $0.key.isWeapon && $0.key != .unarmed }
            .max { $0.value < $1.value }?.key
    }
}
