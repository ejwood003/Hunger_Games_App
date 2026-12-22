import Foundation

/// The 75th's six o'clock wedge: a Beast that only the Beast-Slayer can wound, and the armor hidden in the jungle.
extension GameEngine {
    static let beastID = "the_beast"
    static let beastHour = 6
    static let beastbaneMultiplier = 2.5
    static let chestDifficulty = 13

    var beastMutt: MuttDef? { content.mutts[Self.beastID] }

    /// Beast Armor is worn the moment it's carried.
    func armorTotal(_ keyPath: KeyPath<ItemDef, Int?>, _ state: GameState) -> Int {
        state.player.inventory.reduce(0) { sum, item in
            guard let def = def(item), def.category == .armor else { return sum }
            return sum + (def[keyPath: keyPath] ?? 0)
        }
    }

    func armorPieces(_ state: GameState) -> [ItemDef] {
        state.player.inventory.compactMap { def($0) }.filter { $0.category == .armor }
    }

    func isBeastAlive(_ state: GameState) -> Bool {
        state.arena == .games75 && (state.beastHealth ?? 0) > 0
    }

    /// True for a land tile in the six o'clock wedge while the six o'clock hour is running.
    func isBeastAwake(at coord: Coord, _ state: GameState) -> Bool {
        guard isBeastAlive(state) else { return false }
        return isBeastWedge(coord, state) && activeClockHours(state).contains(Self.beastHour)
    }

    func isBeastWedge(_ coord: Coord, _ state: GameState) -> Bool {
        let arena = arena(state)
        guard let zone = arena.zone(at: coord), [.beach, .jungle, .lightningTree].contains(zone) else { return false }
        return arena.clockHour(at: coord) == Self.beastHour
    }

    // MARK: - The fight

    /// Called from the clock: the Beast finds anyone standing in its wedge at six. There's no running from it.
    func fireBeast(_ state: inout GameState) -> Bool {
        let here = state.player.tribute.position
        guard isBeastAwake(at: here, state), let beast = beastMutt else { return false }
        let key = "beast-\(state.day)-\(state.turn)"
        guard !state.firedEvents.contains(key) else { return false }
        state.firedEvents.insert(key)
        let wounded = (state.beastHealth ?? beast.health) < beast.health
        state.addLog(wounded
            ? "The Beast is back. The wound you gave it has only made it angrier, and the trees split apart as it comes for you."
            : "The ground shakes. Something the size of a hovercraft shoulders through the trees: all hide and horn and teeth. The Beast has found you. There is no outrunning it.", .danger)
        startCombat(enemyTributes: [], mutt: beast, muttCount: 1, muttHealths: [state.beastHealth ?? beast.health],
                    canFlee: false, &state)
        return true
    }

    func recordBeastHealth(_ combat: CombatState, _ state: inout GameState) {
        guard let beast = combat.combatants.first(where: { $0.muttID == Self.beastID }) else { return }
        state.beastHealth = beast.health
    }

    // MARK: - Warnings

    /// From four o'clock on, the six o'clock wedge sounds wrong. Sharp ears catch it from next door.
    func warnOfBeast(_ state: inout GameState) {
        guard isBeastAlive(state), case .exploring = state.phase else { return }
        let hours = activeClockHours(state)
        guard hours.contains(4) || hours.contains(5) else { return }
        let here = state.player.tribute.position
        let key = "beastWarning-\(state.day)"
        guard !state.firedEvents.contains(key) else { return }
        if isBeastWedge(here, state) {
            state.firedEvents.insert(key)
            state.addLog("Something enormous is breathing in the trees.", .danger)
        } else if let hour = arena(state).clockHour(at: here), [5, 7].contains(hour),
                  arena(state).zone(at: here) != .water,
                  roll(Check(stat: .perception, difficulty: 10), &state).success {
            state.firedEvents.insert(key)
            state.addLog("From the six o'clock wedge, a long, slow breath, like a bellows the size of a house. Something enormous is breathing in the trees.", .danger)
        }
    }

    // MARK: - Chests

    /// Searching the exact tile, with sharp enough eyes, turns up the chest.
    func searchForChest(_ state: inout GameState) -> Bool {
        let here = state.player.tribute.position
        guard let piece = state.chests[here], let def = content.item(piece) else { return false }
        guard roll(Check(stat: .perception, difficulty: Self.chestDifficulty), &state).success else { return false }
        guard grantItem(piece, &state, silent: true) else {
            state.addLog("Under the roots you find an iron-banded chest holding the \(def.name). It's too heavy to add to your load.", .system)
            return true
        }
        state.chests[here] = nil
        state.addLog("Your fingers catch on iron under the leaf litter: a chest, its lid stamped with a horned skull. Inside is the \(def.name). You buckle it on. It's heavy, and it was made for one fight.", .success)
        return true
    }

    /// Once the clock makes sense, the pattern of the jungle does too.
    func hintAtChest(_ state: inout GameState) {
        let here = state.player.tribute.position
        guard let nearest = state.chests.keys.min(by: { $0.distance(to: here) < $1.distance(to: here) }) else { return }
        state.addLog("And something else: the jungle isn't random. Iron glints between the roots, off to the \(compass(from: here, to: nearest)). Whatever's buried out there was put there on purpose.", .system)
    }
}

extension GameState {
    /// The training weapon the player picked for a practice bout.
    var combatWeaponOverride: String? { training?.practiceWeapon }
}
