import Foundation

/// Daytime crafting for skilled hands. The UI's meter mini-game decides `success`.
extension GameEngine {
    static let daytimeCraftMinimum = 6
    static let snareDelay = 2

    func canCraft(_ state: GameState) -> Bool {
        state.player.tribute.stats[.craftsmanship] >= Self.daytimeCraftMinimum
    }

    func canMake(_ recipe: CraftRecipe, _ state: GameState) -> Bool {
        switch recipe {
        case .snare: (hasItem(tagged: "rope", state) || hasItem(tagged: "wire", state)) && state.snareReadyAt == nil
        case .trap: hasItem(tagged: "rope", state) || hasItem(tagged: "wire", state)
        case .spear: hasItem(tagged: "blade", state)
        case .practice: true
        }
    }

    /// Width of the meter's target band, 0...1. Higher Craftsmanship, wider band.
    func craftBandWidth(_ state: GameState) -> Double {
        let skill = Double(state.player.tribute.stats[.craftsmanship])
        return min(0.45, 0.12 + skill * 0.03)
    }
    func craft(_ recipe: CraftRecipe, success: Bool, _ state: inout GameState) {
        guard recipe != .practice, canCraft(state), canMake(recipe, state) else { return }
        let here = state.player.tribute.position
        if !success {
            state.addLog(failureLine(recipe), .system)
            advanceTime(&state)
            resolveTile(moved: false, &state)
            return
        }
        switch recipe {
        case .snare:
            state.snareReadyAt = state.absoluteTurn + Self.snareDelay + 1
            state.addLog("You bend a sapling down and tie off a running noose over a game trail. Give it a few hours.", .success)
        case .trap:
            if hasItem(tagged: "rope", state) { removeFirst(tagged: "rope", &state) } else { removeFirst(tagged: "wire", &state) }
            state.traps.insert(here)
            state.addLog("You string a tripline at ankle height and weight a deadfall above it. Whoever walks through here next won't walk far.", .success)
        case .spear:
            grantItem("crafted_spear", &state, silent: true)
            state.addLog("You shave a straight branch to a point with your blade, harden the tip over embers, and bind the grip. It's a real spear now.", .success)
        case .practice:
            break
        }
        advanceTime(&state)
        resolveTile(moved: false, &state)
    }

    private func failureLine(_ recipe: CraftRecipe) -> String {
        switch recipe {
        case .snare: "The noose keeps slipping. By the time you give up, the light has moved on."
        case .trap: "The deadfall collapses on your own hand. You'll have to try again."
        case .spear: "The shaft splits along the grain. Back to looking for a straight branch."
        case .practice: ""
        }
    }

    /// A daytime snare pays out once it's had time to work.
    func collectSnare(_ state: inout GameState) {
        guard let ready = state.snareReadyAt, state.absoluteTurn >= ready else { return }
        state.snareReadyAt = nil
        if grantItem("cooked_rabbit", &state, silent: true) {
            state.addLog("Your snare has done its work: a rabbit, already skinned and roasted over a quick, smokeless fire.", .success)
        }
    }
}