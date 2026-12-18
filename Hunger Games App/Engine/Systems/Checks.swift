import Foundation

struct CheckResult {
    let success: Bool
    let total: Int
    let target: Int
    var margin: Int { total - target }
}

extension GameEngine {
    /// Player stat after clothing, terrain, and status effects.
    func effectiveStat(_ kind: StatKind, _ state: GameState) -> Int {
        var value = state.player.tribute.stats[kind]
        switch kind {
        case .stealth:
            value += clothingTotal(\.stealth, state)
            value += arena(state).zone(at: state.player.tribute.position)?.cover ?? 0
        case .perception, .intelligence:
            if state.player.has(.hallucinating) { value -= 2 }
        case .agility:
            if currentWeight(state) > carryCapacity(state) { value -= 2 }
        default:
            break
        }
        return value
    }

    /// d10 + stat + skill bonus against the check's difficulty (shifted by game difficulty).
    func roll(_ check: Check, _ state: inout GameState) -> CheckResult {
        let skillBonus = check.skill.map { state.player.tribute.proficiencies.tier($0).checkBonus } ?? 0
        let total = state.rng.d10() + effectiveStat(check.stat, state) + skillBonus
        let target = check.difficulty + state.config.difficulty.checkPenalty
        return CheckResult(success: total >= target, total: total, target: target)
    }

    func meets(_ requirement: Requirement?, _ state: GameState) -> Bool {
        guard let req = requirement else { return true }
        if let stat = req.stat, effectiveStat(stat, state) < (req.min ?? 0) { return false }
        if let skill = req.skill, state.player.tribute.proficiencies.tier(skill) < (req.tier ?? .trained) { return false }
        if let tag = req.itemTag, !hasItem(tagged: tag, state) { return false }
        if let flag = req.flag, !state.flags.contains(flag) { return false }
        if let career = req.career, District.isCareer(state.player.tribute.district) != career { return false }
        return true
    }

    func requirementLabel(_ req: Requirement) -> String {
        var parts: [String] = []
        if let stat = req.stat { parts.append("\(stat.displayName) \(req.min ?? 0)+") }
        if let skill = req.skill { parts.append("\((req.tier ?? .trained).displayName) \(skill.displayName)") }
        if let tag = req.itemTag { parts.append("needs \(tag)") }
        if req.career == true { parts.append("Career") }
        return parts.joined(separator: ", ")
    }

    func checkLabel(_ check: Check) -> String {
        if let skill = check.skill { return "\(check.stat.displayName) + \(skill.displayName)" }
        return "\(check.stat.displayName) check"
    }

    func damagePlayer(_ amount: Int, cause: String, _ state: inout GameState) {
        guard amount > 0 else { return }
        state.player.tribute.health = max(0, state.player.tribute.health - amount)
        state.lastHarm = cause
        state.signals.append(.hit)
    }

    func healPlayer(_ amount: Int, _ state: inout GameState) {
        let tribute = state.player.tribute
        state.player.tribute.health = min(tribute.maxHealth, tribute.health + max(0, amount))
    }

    func addStatus(_ kind: StatusKind, turns: Int, _ state: inout GameState) {
        if let index = state.player.statuses.firstIndex(where: { $0.kind == kind }) {
            state.player.statuses[index].turns = max(state.player.statuses[index].turns, turns)
        } else {
            state.player.statuses.append(StatusEffect(kind: kind, turns: turns))
        }
    }

    func addFavor(_ amount: Int, _ state: inout GameState) {
        state.player.sponsorFavor = min(100, max(0, state.player.sponsorFavor + amount))
    }

    func revealAround(_ coord: Coord, radius: Int, _ state: inout GameState) {
        let arena = arena(state)
        for tile in arena.allTiles where tile.distance(to: coord) <= radius {
            state.player.revealed.insert(tile)
        }
    }

    func randomNeighbor(of coord: Coord, _ state: inout GameState, avoidWater: Bool = true) -> Coord {
        let arena = arena(state)
        let avoid = avoidWater && state.arena != .games75
        let candidates = coord.neighbors.filter {
            guard let zone = arena.zone(at: $0), state.hazards[$0]?.isImpassable != true else { return false }
            return !(avoid && zone.requiresSwimming)
        }
        let safe = candidates.filter { state.hazards[$0] == nil }
        return state.rng.pick(safe.isEmpty ? candidates : safe) ?? coord
    }
}
