import Foundation

/// Poison Paradise: everything beautiful kills.
extension GameEngine {
    static let poisonWaterDifficulty = 8
    static let flowerDifficulty = 8
    static let flowerChance = 0.10

    /// A failed poison check: a charcoal tablet saves you, or nothing does.
    func poisoned(cause: String, _ state: inout GameState) {
        if hasItem(tagged: "charcoal", state) {
            removeFirst(tagged: "charcoal", &state)
            state.addLog("You crush a charcoal tablet between your teeth and swallow the grit. The burning stops spreading. You'll live.", .success)
            return
        }
        state.addLog("Your heart stutters. There's nothing in your pack that can stop this.", .danger)
        damagePlayer(state.player.tribute.health, cause: cause, &state)
    }

    /// Walking through meadow or forest, now and then you brush something lovely and deadly.
    func brushPoisonFlowers(_ state: inout GameState) -> Bool {
        guard state.arena == .games50, state.lastFlowerDay != state.day,
              let zone = arena(state).zone(at: state.player.tribute.position), zone == .meadow || zone == .forest,
              state.rng.chance(Self.flowerChance) else { return false }
        state.lastFlowerDay = state.day
        state.addLog("A cluster of lilac flowers sways toward you, petals sticky and glistening.", .danger)
        if roll(Check(stat: .agility, difficulty: Self.flowerDifficulty), &state).success {
            state.addLog("You twist away before a single petal touches skin.", .success)
        } else {
            state.addLog("A petal brushes your wrist. The skin goes white, then numb.", .danger)
            poisoned(cause: "poisoned flowers", &state)
        }
        return true
    }
}
