import Foundation

enum District {
    static let all = Array(1...12)
    static let careers: Set<Int> = [1, 2, 4]

    static func isCareer(_ district: Int) -> Bool { careers.contains(district) }

    static func industry(_ district: Int) -> String {
        switch district {
        case 1: "Luxury"
        case 2: "Masonry & Peacekeepers"
        case 3: "Technology"
        case 4: "Fishing"
        case 5: "Power"
        case 6: "Transportation"
        case 7: "Lumber"
        case 8: "Textiles"
        case 9: "Grain"
        case 10: "Livestock"
        case 11: "Agriculture"
        case 12: "Coal Mining"
        default: "Unknown"
        }
    }

    static func name(_ district: Int) -> String { "District \(district)" }
}

enum Gender: String, Codable, CaseIterable, Identifiable {
    case female, male

    var id: String { rawValue }
    var displayName: String { self == .female ? "Girl" : "Boy" }
    var subject: String { self == .female ? "she" : "he" }
    var object: String { self == .female ? "her" : "him" }
    var possessive: String { self == .female ? "her" : "his" }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case tribute, career, victor

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }

    var summary: String {
        switch self {
        case .tribute: "Gentler checks, slower hunger, fewer ambushes."
        case .career: "The Games as intended."
        case .victor: "Tougher rivals, harsher arena, faster drain."
        }
    }

    /// Added to the difficulty of every stat check.
    var checkPenalty: Int {
        switch self {
        case .tribute: -1
        case .career: 0
        case .victor: 2
        }
    }

    var drainMultiplier: Double {
        switch self {
        case .tribute: 0.75
        case .career: 1.0
        case .victor: 1.3
        }
    }

    var encounterMultiplier: Double {
        switch self {
        case .tribute: 0.8
        case .career: 1.0
        case .victor: 1.2
        }
    }

    /// Bonus build points for AI tributes.
    var rivalBonus: Int {
        switch self {
        case .tribute: 0
        case .career: 2
        case .victor: 5
        }
    }
}
