import Foundation

/// Off-screen life of the other tributes: wandering, fighting each other, and dying to the arena.
extension GameEngine {
    func simulateTributes(_ state: inout GameState) {
        moveTributes(&state)
        springTraps(&state)
        resolveOffscreenFights(&state)
        applyAttrition(&state)
        scavengeCornucopia(&state)
        refreshGuards(&state)
    }

    /// Tribute traps the player set catch the next rival who wanders onto the tile.
    func springTraps(_ state: inout GameState) {
        for trap in state.traps {
            guard let victim = state.livingNPCs.first(where: { !$0.isAlly && $0.position == trap }),
                  let index = state.index(of: victim.id) else { continue }
            state.traps.remove(trap)
            if state.rng.chance(0.55) {
                markDead(victim.id, cause: "caught in \(state.player.tribute.name)'s trap", &state)
                state.player.tribute.kills += 1
                addFavor(6, &state)
            } else {
                state.tributes[index].health = max(1, state.tributes[index].health - 15)
                state.addLog("Somewhere out there, one of your traps springs. A scream, then nothing.", .system)
            }
        }
    }

    // MARK: - Pacing

    /// How many tributes "should" be alive now so the Games end in roughly 5-8 days.
    func targetAlive(_ state: GameState) -> Double {
        let elapsed = Double(state.day - 1) + Double(state.turn) / Double(GameState.turnsPerDay)
        let afterBloodbath = Double(state.totalTributes) * 0.55
        return max(1, afterBloodbath * (1 - elapsed / 6.5))
    }

    func pace(_ state: GameState) -> Double {
        let alive = Double(state.livingNPCs.filter { !$0.isAlly }.count)
        guard alive > 0 else { return 0 }
        return max(0, (alive - targetAlive(state)) / alive)
    }

    // MARK: - Movement

    func moveTributes(_ state: inout GameState) {
        let arena = arena(state)
        let refuge = arena.refuge
        let player = state.player.tribute.position
        let guards = Set(state.cornucopiaGuards)
        let careerLeader = state.herding ? nil : state.tributes.firstIndex {
            $0.isAlive && !$0.isAlly && $0.isCareer && state.hunters[$0.id] == nil && !guards.contains($0.id)
        }
        let chasing = Set(state.pursuit?.tributeIDs ?? [])

        for index in state.tributes.indices where state.tributes[index].isAlive {
            if state.tributes[index].isAlly {
                state.tributes[index].position = player
                continue
            }
            if chasing.contains(state.tributes[index].id) || guards.contains(state.tributes[index].id) { continue }
            let current = state.tributes[index].position
            let fleeingLava = state.lavaLine.map { current.y >= $0 - 2 } ?? false
            if state.herding || fleeingLava {
                let step = current.neighbors
                    .filter { isPassable($0, state) && state.hazards[$0] != .mutts }
                    .min { $0.distance(to: refuge) < $1.distance(to: refuge) }
                if let step, step.distance(to: refuge) < current.distance(to: refuge) {
                    state.tributes[index].position = step
                }
                continue
            }
            if stepHunter(index, &state) { continue }
            if state.tributes[index].isCareer, let leader = careerLeader, leader != index {
                state.tributes[index].position = state.tributes[leader].position
                continue
            }
            let canSwim = state.arena == .games75 || state.tributes[index].proficiencies.tier(.swimming) >= .trained
            let options = current.neighbors.filter {
                guard let zone = arena.zone(at: $0), isPassable($0, state) else { return false }
                return canSwim || !zone.requiresSwimming
            }
            let wary = !state.tributes[index].isCareer && current.distance(to: player) <= 2
                && !isFriendlyToPlayer(state.tributes[index], state)
            if wary, state.rng.chance(0.35),
               let away = options.filter({ $0.distance(to: player) > current.distance(to: player) }).first {
                state.tributes[index].position = away
                continue
            }
            if state.rng.chance(0.3) { continue }
            if let next = state.rng.pick(options) { state.tributes[index].position = next }
        }
    }

    // MARK: - Fights

    func isFriendly(_ a: Tribute, _ b: Tribute) -> Bool {
        a.district == b.district || (a.isCareer && b.isCareer)
    }

    func power(of tribute: Tribute, _ state: inout GameState) -> Double {
        let weapon = tribute.weaponID.flatMap { content.item($0) }
        let tier = tribute.proficiencies.tier(weapon?.skill ?? .unarmed)
        let weaponPower = Double(weapon?.damage ?? 3) * tier.damageMultiplier
        let base = Double(tribute.stats[.strength] + tribute.stats[.agility]) + weaponPower
        let health = Double(tribute.health) / Double(max(1, tribute.maxHealth))
        return base * (0.5 + tribute.fate) * (0.5 + health / 2) * state.rng.double(0.6...1.4)
    }

    func resolveOffscreenFights(_ state: inout GameState) {
        let pace = pace(state)
        let groups = Dictionary(grouping: state.tributes.indices.filter {
            state.tributes[$0].isAlive && !state.tributes[$0].isAlly
        }) { state.tributes[$0].position }

        for (_, members) in groups where members.count >= 2 {
            for i in members.indices {
                for j in members.indices where j > i {
                    let a = members[i], b = members[j]
                    guard state.tributes[a].isAlive, state.tributes[b].isAlive,
                          state.herding || !isFriendly(state.tributes[a], state.tributes[b]) else { continue }
                    let aggression = state.tributes[a].isCareer || state.tributes[b].isCareer ? 0.55 : 0.3
                    guard state.rng.chance(aggression + pace) else { continue }
                    duel(a, b, &state)
                }
            }
        }
    }

    func duel(_ a: Int, _ b: Int, _ state: inout GameState) {
        let powerA = power(of: state.tributes[a], &state)
        let powerB = power(of: state.tributes[b], &state)
        let (winner, loser) = powerA >= powerB ? (a, b) : (b, a)
        state.tributes[winner].kills += 1
        state.tributes[winner].health = max(5, state.tributes[winner].health - state.rng.int(4...20))
        if state.tributes[winner].weaponID == nil {
            state.tributes[winner].weaponID = state.tributes[loser].weaponID
        }
        markDead(state.tributes[loser].id, cause: "killed by \(state.tributes[winner].name)", &state)
    }

    // MARK: - Attrition

    func applyAttrition(_ state: inout GameState) {
        let pace = pace(state)
        let causes = attritionCauses(state)
        let activeHours = state.arena == .games75 ? activeClockHours(state) : []
        let arena = arena(state)

        for index in state.tributes.indices where state.tributes[index].isAlive && !state.tributes[index].isAlly {
            let tribute = state.tributes[index]
            var chance = (0.004 + pace * 0.22) * (1.4 - tribute.fate)
            if state.flags.contains("suddenDeath") {
                chance += 0.03 * Double(state.day - GameState.dayCap)
            }
            if let hour = arena.clockHour(at: tribute.position), activeHours.contains(hour) {
                chance += 0.06 * (1.2 - tribute.fate)
            }
            let hazardChance = hazardDeathChance(at: tribute.position, state)
            if isBeastAwake(at: tribute.position, state), state.rng.chance(0.8) {
                markDead(tribute.id, cause: "torn apart by The Beast", &state)
            } else if hazardChance > 0, state.rng.chance(hazardChance) {
                markDead(tribute.id, cause: hazardCause(at: tribute.position, state), &state)
            } else if state.rng.chance(chance) {
                markDead(tribute.id, cause: state.rng.pick(causes) ?? "the arena", &state)
            } else if tribute.health < tribute.maxHealth {
                state.tributes[index].health = min(tribute.maxHealth, tribute.health + 2)
            }
        }
    }

    func attritionCauses(_ state: GameState) -> [String] {
        switch state.arena {
        case .games74: ["the firestorm", "an infected wound", "tracker jackers", "the cold", "a fall from a tree", "dehydration"]
        case .games50: ["poisoned flowers", "the carnivorous squirrels", "the candy-pink birds", "poison butterflies", "a poisoned stream", "the volcano"]
        case .games75: ["the poison fog", "the monkey mutts", "the tidal wave", "the lightning", "the blood rain", "the jabberjays' madness", "the sinking sand", "the insects"]
        case .generated:
            ["an infected wound", "dehydration", "a fall", "the cold", "a poisoned stream"]
                + (content.mutts[arena(state).herdMutt].map { [$0.plural.lowercased()] } ?? [])
        }
    }

    // MARK: - Deaths

    func markDead(_ id: String, cause: String, quiet: Bool = false, _ state: inout GameState) {
        guard let index = state.index(of: id), state.tributes[index].isAlive else { return }
        state.tributes[index].isAlive = false
        state.tributes[index].health = 0
        state.tributes[index].deathDay = state.day
        state.tributes[index].causeOfDeath = cause
        state.fallenToday.append(id)
        let tribute = state.tributes[index]
        if quiet { return }
        state.signals.append(.cannon)
        if tribute.isAlly {
            state.addLog("BOOM. Your ally \(tribute.name) is dead, \(cause).", .cannon)
        } else if tribute.metPlayer {
            state.addLog("BOOM. A cannon fires. You'll learn tonight it was \(tribute.name).", .cannon)
        } else {
            state.addLog("BOOM. A cannon fires somewhere in the arena.", .cannon)
        }
    }

    func killRandomNPCs(_ count: Int, cause: String, creditPlayer: Bool, _ state: inout GameState) {
        for _ in 0..<count {
            let candidates = state.livingNPCs.filter { !$0.isAlly }
            guard let victim = state.rng.weightedPick(candidates, weight: { 1.2 - $0.fate }) else { return }
            markDead(victim.id, cause: cause, &state)
            if creditPlayer {
                state.player.tribute.kills += 1
                addFavor(6, &state)
            }
        }
    }

    /// Moves the nearest hostile tribute onto the player's tile (Gamemaker meddling, sudden death).
    func pullNearestHostile(toward coord: Coord, _ state: inout GameState) {
        let candidates = state.tributes.indices.filter { state.tributes[$0].isAlive && !state.tributes[$0].isAlly }
        guard let nearest = candidates.min(by: {
            state.tributes[$0].position.distance(to: coord) < state.tributes[$1].position.distance(to: coord)
        }) else { return }
        state.tributes[nearest].position = coord
    }

    // MARK: - Bloodbath

    func resolveNPCBloodbath(_ state: inout GameState) {
        let arena = arena(state)
        let killers = state.tributes.filter(\.isCareer).map(\.name)
        for index in state.tributes.indices where !state.tributes[index].isAlly {
            let tribute = state.tributes[index]
            let deathChance = (tribute.isCareer ? 0.25 : 0.6) * (1 - tribute.fate)
            if state.rng.chance(deathChance) {
                let killer = state.rng.pick(killers.filter { $0 != tribute.name }) ?? "another tribute"
                markDead(tribute.id, cause: "killed by \(killer) in the bloodbath", quiet: true, &state)
                continue
            }
            if state.tributes[index].weaponID == nil,
               tribute.isCareer || state.rng.chance(0.35),
               let skill = tribute.proficiencies.bestWeaponSkill {
                state.tributes[index].weaponID = content.signatureWeapon(for: skill)
            }
            if !tribute.isCareer {
                var position = tribute.position
                for _ in 0..<state.rng.int(1...3) {
                    let floats = state.arena == .games75
                    let next = position.neighbors.filter { arena.zone(at: $0).map { floats || !$0.requiresSwimming } ?? false }
                    position = state.rng.pick(next) ?? position
                }
                state.tributes[index].position = position
            }
        }
        state.signals.append(.cannon)
        state.addLog("By the time the dust settles, \(state.fallenToday.count) cannons have fired.", .cannon)
    }
}
