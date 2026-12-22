import Foundation

enum ItemCategory: String, Codable {
    case weapon, food, water, medicine, tool, clothing, armor, misc
}

enum ClothingSlot: String, Codable, CaseIterable, CodingKeyRepresentable {
    case head, body, feet, accessory

    var displayName: String { rawValue.capitalized }
}

struct ItemDef: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let description: String
    let category: ItemCategory
    let weight: Double
    var tags: [String]? = nil

    // Weapons
    var skill: Skill? = nil
    var damage: Int? = nil
    var ranged: Bool? = nil

    // Consumables
    var nutrition: Int? = nil
    var hydration: Int? = nil
    var heal: Int? = nil
    var cures: Bool? = nil

    // Clothing
    var slot: ClothingSlot? = nil
    var warmth: Int? = nil
    var protection: Int? = nil
    var stealth: Int? = nil

    // Beast Armor: worn whenever carried, and soaks the Beast's blows.
    var beastWard: Int? = nil

    // Containers
    var carryBonus: Double? = nil

    /// Categories double as tags, so requirements can ask for any "food".
    func hasTag(_ tag: String) -> Bool { tags?.contains(tag) ?? false || category.rawValue == tag }

    var isConsumable: Bool {
        category == .food || category == .water || category == .medicine
    }
}

struct InventoryItem: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    let defID: String
}
