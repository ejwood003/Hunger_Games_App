import Foundation

struct InventoryRow: Identifiable {
    let item: InventoryItem
    let def: ItemDef
    let equipped: Bool

    var id: UUID { item.id }
}

extension GameEngine {
    // MARK: - Queries

    func def(_ item: InventoryItem) -> ItemDef? { content.item(item.defID) }

    func inventoryRows(_ state: GameState) -> [InventoryRow] {
        state.player.inventory.compactMap { item in
            guard let def = def(item) else { return nil }
            return InventoryRow(item: item, def: def, equipped: isEquipped(item.id, state))
        }
    }

    func isEquipped(_ id: UUID, _ state: GameState) -> Bool {
        state.player.equippedWeapon == id || state.player.clothing.values.contains(id)
    }

    func hasItem(tagged tag: String, _ state: GameState) -> Bool {
        state.player.inventory.contains { def($0)?.hasTag(tag) == true }
    }

    func equippedWeapon(_ state: GameState) -> ItemDef? {
        guard let id = state.player.equippedWeapon,
              let item = state.player.inventory.first(where: { $0.id == id }) else { return nil }
        return def(item)
    }

    func clothingTotal(_ keyPath: KeyPath<ItemDef, Int?>, _ state: GameState) -> Int {
        state.player.clothing.values.reduce(0) { sum, id in
            guard let item = state.player.inventory.first(where: { $0.id == id }) else { return sum }
            return sum + (def(item)?[keyPath: keyPath] ?? 0)
        }
    }

    func carryCapacity(_ state: GameState) -> Double {
        let bonus = state.player.inventory.reduce(0.0) { $0 + (def($1)?.carryBonus ?? 0) }
        return 8 + Double(state.player.tribute.stats[.strength]) * 1.5 + bonus
    }

    func currentWeight(_ state: GameState) -> Double {
        state.player.inventory.reduce(0.0) { $0 + (def($1)?.weight ?? 0) }
    }

    // MARK: - Mutations

    /// Adds an item if it fits, auto-equipping into empty weapon or clothing slots.
    @discardableResult
    func grantItem(_ defID: String, _ state: inout GameState, silent: Bool = false) -> Bool {
        guard let def = content.item(defID) else { return false }
        if def.carryBonus == nil && currentWeight(state) + def.weight > carryCapacity(state) {
            if !silent { state.addLog("You can't carry the \(def.name). Your pack is too heavy, so you leave it.", .system) }
            return false
        }
        let item = InventoryItem(defID: defID)
        state.player.inventory.append(item)
        if def.category == .weapon && betterWeapon(def, than: equippedWeapon(state), state) {
            state.player.equippedWeapon = item.id
        }
        if let slot = def.slot, state.player.clothing[slot] == nil {
            state.player.clothing[slot] = item.id
        }
        if !silent { state.addLog("You take the \(def.name).", .success) }
        return true
    }

    func betterWeapon(_ candidate: ItemDef, than current: ItemDef?, _ state: GameState) -> Bool {
        guard let current else { return true }
        let profs = state.player.tribute.proficiencies
        func score(_ item: ItemDef) -> Double {
            Double(item.damage ?? 0) * profs.tier(item.skill ?? .unarmed).damageMultiplier
        }
        return score(candidate) > score(current)
    }

    func removeItem(_ id: UUID, _ state: inout GameState) {
        state.player.inventory.removeAll { $0.id == id }
        if state.player.equippedWeapon == id { state.player.equippedWeapon = nil }
        for (slot, itemID) in state.player.clothing where itemID == id {
            state.player.clothing[slot] = nil
        }
    }

    func removeFirst(tagged tag: String, _ state: inout GameState) {
        if let item = state.player.inventory.first(where: { def($0)?.hasTag(tag) == true }) {
            removeItem(item.id, &state)
        }
    }

    /// Eats, drinks, or applies an item. Returns false if the item can't be used.
    @discardableResult
    func consume(_ id: UUID, _ state: inout GameState) -> Bool {
        guard let item = state.player.inventory.first(where: { $0.id == id }), let def = def(item) else { return false }
        if def.hasTag("nightlock") {
            state.addLog("Nightlock kills before it reaches your stomach. You put the berries away.", .system)
            return false
        }
        guard def.isConsumable else { return false }
        var parts: [String] = []
        if let nutrition = def.nutrition {
            state.player.hunger = min(100, state.player.hunger + nutrition)
            parts.append("hunger +\(nutrition)")
        }
        if let hydration = def.hydration {
            state.player.thirst = min(100, state.player.thirst + hydration)
            parts.append("thirst +\(hydration)")
        }
        if let heal = def.heal {
            let multiplier: Double = switch state.player.tribute.proficiencies.tier(.medicine) {
            case .untrained: 1.0
            case .trained: 1.25
            case .expert: 1.5
            }
            let amount = Int(Double(heal) * multiplier)
            healPlayer(amount, &state)
            parts.append("health +\(amount)")
        }
        if def.cures == true {
            state.player.statuses.removeAll()
            parts.append("cured")
        }
        removeItem(id, &state)
        state.addLog("You use the \(def.name) (\(parts.joined(separator: ", "))).", .success)
        return true
    }

    func useItem(_ id: UUID, _ state: inout GameState) {
        switch state.phase {
        case .exploring, .night: consume(id, &state)
        default: break
        }
    }

    func equip(_ id: UUID, _ state: inout GameState) {
        guard let item = state.player.inventory.first(where: { $0.id == id }), let def = def(item) else { return }
        if def.category == .weapon {
            state.player.equippedWeapon = id
        } else if let slot = def.slot {
            state.player.clothing[slot] = id
        }
    }

    func unequip(_ id: UUID, _ state: inout GameState) {
        if state.player.equippedWeapon == id { state.player.equippedWeapon = nil }
        for (slot, itemID) in state.player.clothing where itemID == id {
            state.player.clothing[slot] = nil
        }
    }

    func drop(_ id: UUID, _ state: inout GameState) {
        guard let item = state.player.inventory.first(where: { $0.id == id }), let def = def(item) else { return }
        removeItem(id, &state)
        state.addLog("You leave the \(def.name) behind.", .system)
    }

    func shareFood(with allyID: String, _ state: inout GameState) {
        guard let index = state.index(of: allyID), state.tributes[index].isAlly, state.tributes[index].isAlive,
              let food = state.player.inventory.first(where: { def($0)?.category == .food && def($0)?.hasTag("nightlock") != true }),
              let foodDef = def(food) else { return }
        removeItem(food.id, &state)
        state.tributes[index].trust = min(100, state.tributes[index].trust + 15)
        state.tributes[index].health = min(state.tributes[index].maxHealth, state.tributes[index].health + 10)
        state.addLog("You split your \(foodDef.name) with \(state.tributes[index].name). \(state.tributes[index].gender.subject.capitalized) gives you a grateful nod.", .success)
    }

    func canShareFood(_ state: GameState) -> Bool {
        state.player.inventory.contains { def($0)?.category == .food && def($0)?.hasTag("nightlock") != true }
    }
}
