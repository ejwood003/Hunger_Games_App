import Foundation

struct AttackProfile {
    let damage: Int
    let accuracy: Double
    let fumble: Double
    let agility: Int
    let protection: Int
    let verb: String
}

extension GameEngine {
    // MARK: - Starting fights

    func startCombat(enemyTributes: [String], mutt: MuttDef? = nil, muttCount: Int = 0, muttHealths: [Int] = [],
                     enemyFirstStrike: Bool = false, playerFirstStrike: Bool = false, canFlee: Bool = true,
                     _ state: inout GameState) {
        state.pursuit = nil
        var combatants: [Combatant] = [Combatant(
            id: GameEngine.playerID, name: state.player.tribute.name, side: .player,
            tributeID: GameEngine.playerID, health: state.player.tribute.health, maxHealth: state.player.tribute.maxHealth
        )]
        for ally in state.allies {
            combatants.append(Combatant(id: ally.id, name: ally.name, side: .ally, tributeID: ally.id,
                                        health: ally.health, maxHealth: ally.maxHealth))
        }
        for id in enemyTributes {
            guard let index = state.index(of: id), state.tributes[index].isAlive else { continue }
            state.tributes[index].metPlayer = true
            let enemy = state.tributes[index]
            combatants.append(Combatant(id: enemy.id, name: enemy.name, side: .enemy, tributeID: enemy.id,
                                        health: enemy.health, maxHealth: enemy.maxHealth))
        }
        if let mutt {
            for n in 0..<muttCount {
                let health = n < muttHealths.count ? muttHealths[n] : mutt.health
                combatants.append(Combatant(id: "\(mutt.id)-\(n)", name: "\(mutt.name) \(n + 1)", side: .enemy,
                                            muttID: mutt.id, health: health, maxHealth: mutt.health))
            }
        }
        var combat = CombatState(combatants: combatants, canParley: mutt == nil && canFlee, canFlee: canFlee)
        state.turnsSinceEncounter = 0
        if enemyFirstStrike {
            combat.lastRound.append("They strike first!")
            enemiesAct(&combat, &state)
        }
        if playerFirstStrike, let target = combat.enemies.min(by: { $0.health < $1.health }) {
            combat.lastRound.append("You strike from hiding!")
            attack(from: GameEngine.playerID, to: target.id, bonus: 0.25, &combat, &state)
        }
        state.phase = .combat(combat)
        finishRoundIfOver(&combat, &state)
    }

    func startMuttCombat(_ mutt: MuttDef, _ state: inout GameState) {
        let count = state.rng.int(mutt.minCount...mutt.maxCount)
        state.addLog("\(count) \(count == 1 ? mutt.name : mutt.plural) attack! \(mutt.description)", .danger)
        startCombat(enemyTributes: [], mutt: mutt, muttCount: count, &state)
    }

    func startAmbush(_ state: inout GameState) {
        let here = state.player.tribute.position
        let hostiles = state.livingNPCs.filter { !$0.isAlly && !isFriendlyToPlayer($0, state) }
        guard let attacker = hostiles.first(where: \.isCareer) ?? state.rng.pick(hostiles),
              let index = state.index(of: attacker.id) else { return }
        state.tributes[index].position = here
        state.addLog("\(attacker.name) of District \(attacker.district) bursts out of hiding!", .danger)
        startCombat(enemyTributes: [attacker.id], enemyFirstStrike: true, &state)
    }

    // MARK: - Options

    func combatOptions(_ combat: CombatState, _ state: GameState) -> [ChoiceOption] {
        var options = combat.enemies.map { enemy in
            ChoiceOption(title: "Attack \(enemy.name)", detail: "\(enemy.health)/\(enemy.maxHealth) HP",
                         action: .combat(.attack(enemy.id)))
        }
        options.append(ChoiceOption(title: "Defend", detail: "Brace: harder to hit, half damage", action: .combat(.defend)))
        if combat.canFlee {
            options.append(ChoiceOption(title: "Flee", detail: "Agility", action: .combat(.flee)))
        }
        if combat.canParley {
            options.append(ChoiceOption(title: "Talk them down", detail: "Charisma", action: .combat(.parley)))
        }
        var offered = Set<String>()
        for row in inventoryRows(state) where row.def.category == .medicine || row.def.hasTag("net") {
            guard offered.insert(row.def.id).inserted else { continue }
            let detail = row.def.hasTag("net") ? "Entangle an enemy" : "Heal \(row.def.heal ?? 0)"
            options.append(ChoiceOption(title: "Use \(row.def.name)", detail: detail, action: .combat(.useItem(row.item.id))))
        }
        return options
    }

    // MARK: - Rounds

    func resolveCombat(_ action: CombatAction, _ state: inout GameState) {
        guard case .combat(var combat) = state.phase else { return }
        combat.lastRound = []
        if let index = combat.combatants.firstIndex(where: { $0.side == .player }) {
            combat.combatants[index].defending = false
        }

        switch action {
        case .attack(let target):
            guard combat.enemies.contains(where: { $0.id == target }) else { return }
            attack(from: GameEngine.playerID, to: target, bonus: 0, &combat, &state)
        case .defend:
            if let index = combat.combatants.firstIndex(where: { $0.side == .player }) {
                combat.combatants[index].defending = true
            }
            combat.lastRound.append("You raise your guard.")
        case .flee:
            guard combat.canFlee else { return }
            if attemptFlee(&combat, &state) { return }
        case .useItem(let id):
            useCombatItem(id, &combat, &state)
        case .parley:
            if attemptParley(&combat, &state) { return }
        }

        if finishRoundIfOver(&combat, &state) { return }
        alliesAct(&combat, &state)
        if finishRoundIfOver(&combat, &state) { return }
        enemiesAct(&combat, &state)
        combat.round += 1
        state.phase = .combat(combat)
        finishRoundIfOver(&combat, &state)
    }

    func profile(for combatant: Combatant, _ state: GameState) -> AttackProfile {
        if let muttID = combatant.muttID, let mutt = content.mutts[muttID] {
            return AttackProfile(damage: mutt.damage, accuracy: mutt.accuracy, fumble: 0,
                                 agility: mutt.agility, protection: 0, verb: "savages")
        }
        let isPlayer = combatant.side == .player
        guard let tribute = state.tribute(combatant.tributeID ?? "") else {
            return AttackProfile(damage: 3, accuracy: 0.5, fumble: 0, agility: 5, protection: 0, verb: "hits")
        }
        let weapon = isPlayer ? equippedWeapon(state) : tribute.weaponID.flatMap { content.item($0) }
        let skill = weapon?.skill ?? .unarmed
        let tier = tribute.proficiencies.tier(skill)
        let ranged = weapon?.ranged ?? false
        let stats = tribute.stats
        let statBonus = ranged ? stats[.perception] / 2 : stats[.strength] / 2
        var accuracy = (isPlayer ? 0.64 : 0.57) + tier.accuracyBonus
        if ranged { accuracy += Double(stats[.perception] - 5) * 0.03 }
        if Double(combatant.health) < Double(combatant.maxHealth) * 0.3 {
            accuracy -= Double(max(0, 7 - stats[.willpower])) * 0.03
        }
        if isPlayer && state.player.has(.hallucinating) { accuracy -= 0.15 }
        let protection = isPlayer ? clothingTotal(\.protection, state) : (tribute.isCareer ? 1 : 0)
        return AttackProfile(
            damage: Int(Double((weapon?.damage ?? 3) + statBonus) * tier.damageMultiplier),
            accuracy: accuracy,
            fumble: weapon == nil ? 0 : tier.fumbleChance,
            agility: isPlayer ? effectiveStat(.agility, state) : stats[.agility],
            protection: protection,
            verb: weapon.map { ranged ? "hits with the \($0.name.lowercased()):" : "strikes with the \($0.name.lowercased()):" } ?? "lands a blow on"
        )
    }

    func attack(from attackerID: String, to targetID: String, bonus: Double,
                _ combat: inout CombatState, _ state: inout GameState) {
        guard let a = combat.combatants.firstIndex(where: { $0.id == attackerID }),
              let t = combat.combatants.firstIndex(where: { $0.id == targetID }) else { return }
        let attacker = profile(for: combat.combatants[a], state)
        let defender = profile(for: combat.combatants[t], state)
        let attackerName = combat.combatants[a].side == .player ? "You" : combat.combatants[a].name
        let targetName = combat.combatants[t].side == .player ? "you" : combat.combatants[t].name

        if state.rng.chance(attacker.fumble) {
            combat.lastRound.append("\(attackerName) fumble\(attackerName == "You" ? "" : "s") the weapon and miss\(attackerName == "You" ? "" : "es") badly.")
            return
        }
        var hitChance = attacker.accuracy + bonus + Double(attacker.agility - defender.agility) * 0.03
        if combat.combatants[t].defending { hitChance -= 0.15 }
        guard state.rng.chance(min(0.95, max(0.1, hitChance))) else {
            combat.lastRound.append("\(attackerName) \(attackerName == "You" ? "miss" : "misses") \(targetName).")
            return
        }
        var damage = Int(Double(attacker.damage) * state.rng.double(0.8...1.2)) - defender.protection
        if combat.combatants[t].defending { damage /= 2 }
        damage = max(1, damage)
        combat.combatants[t].health = max(0, combat.combatants[t].health - damage)
        let verb = attackerName == "You" ? playerVerb(attacker.verb) : attacker.verb
        combat.lastRound.append("\(attackerName) \(verb) \(targetName) for \(damage).")
        if combat.combatants[t].side == .player {
            state.lastHarm = combat.combatants[a].muttID != nil
                ? (content.mutts[combat.combatants[a].muttID!]?.plural.lowercased() ?? "mutts")
                : combat.combatants[a].name
            state.signals.append(.hit)
        }
        if combat.combatants[t].health == 0 {
            combat.lastRound.append(combat.combatants[t].side == .player ? "You collapse." : "\(combat.combatants[t].name) goes down.")
            if let tributeID = combat.combatants[t].tributeID, tributeID != GameEngine.playerID {
                let killer = combat.combatants[a].side == .player ? state.player.tribute.name : combat.combatants[a].name
                markDead(tributeID, cause: "killed by \(killer)", &state)
                if combat.combatants[a].side == .player { creditKill(tributeID, &state) }
            }
        }
    }

    /// "strikes with" reads as "strike with" after "You".
    private func playerVerb(_ verb: String) -> String {
        for (third, second) in [("strikes", "strike"), ("hits", "hit"), ("lands", "land"), ("savages", "savage")] where verb.hasPrefix(third) {
            return second + verb.dropFirst(third.count)
        }
        return verb
    }

    func creditKill(_ victimID: String, _ state: inout GameState) {
        guard let victim = state.tribute(victimID) else { return }
        state.player.tribute.kills += 1
        addFavor(8, &state)
        for ally in state.allies where ally.district == victim.district {
            if let index = state.index(of: ally.id) { state.tributes[index].trust -= 30 }
        }
        if let weapon = victim.weaponID {
            grantItem(weapon, &state)
        }
    }

    func alliesAct(_ combat: inout CombatState, _ state: inout GameState) {
        for ally in combat.allies {
            guard let target = state.rng.pick(combat.enemies) else { return }
            attack(from: ally.id, to: target.id, bonus: 0, &combat, &state)
        }
    }

    func enemiesAct(_ combat: inout CombatState, _ state: inout GameState) {
        for enemy in combat.enemies {
            guard let index = combat.combatants.firstIndex(where: { $0.id == enemy.id }) else { continue }
            if combat.combatants[index].entangled > 0 {
                combat.combatants[index].entangled -= 1
                combat.lastRound.append("\(enemy.name) thrashes in the net.")
                continue
            }
            if combat.canFlee && enemy.tributeID != nil && enemy.health < enemy.maxHealth / 4 && state.rng.chance(0.4) {
                combat.combatants[index].fled = true
                combat.lastRound.append("\(enemy.name) breaks away and flees!")
                continue
            }
            let targets = combat.combatants.filter { $0.side != .enemy && $0.isActive }
            guard let target = state.rng.weightedPick(targets, weight: { $0.side == .player ? 2 : 1 }) else { return }
            attack(from: enemy.id, to: target.id, bonus: 0, &combat, &state)
            if state.player.tribute.health == 0 { return }
            syncHealth(combat, &state)
        }
    }

    func useCombatItem(_ id: UUID, _ combat: inout CombatState, _ state: inout GameState) {
        guard let item = state.player.inventory.first(where: { $0.id == id }), let def = def(item) else { return }
        if def.hasTag("net"), let target = combat.enemies.first,
           let index = combat.combatants.firstIndex(where: { $0.id == target.id }) {
            let turns = state.player.tribute.proficiencies.tier(.nets) == .expert ? 3 : 2
            combat.combatants[index].entangled = turns
            removeItem(id, &state)
            combat.lastRound.append("You cast the net over \(target.name)!")
            return
        }
        syncHealth(combat, &state)
        if consume(id, &state), let player = combat.combatants.firstIndex(where: { $0.side == .player }) {
            combat.combatants[player].health = state.player.tribute.health
            combat.lastRound.append("You use the \(def.name).")
        }
    }

    func attemptFlee(_ combat: inout CombatState, _ state: inout GameState) -> Bool {
        let fastest = combat.enemies.map { profile(for: $0, state).agility }.max() ?? 0
        let chance = min(0.9, max(0.15, 0.45 + Double(effectiveStat(.agility, state) - fastest) * 0.06))
        guard state.rng.chance(chance) else {
            combat.lastRound.append("You try to break away but can't shake them.")
            return false
        }
        syncHealth(combat, &state)
        let origin = state.player.tribute.position
        let destination = randomNeighbor(of: origin, &state)
        state.player.tribute.position = destination
        state.player.visited.insert(destination)
        state.player.revealed.insert(destination)
        for ally in state.allies {
            if let index = state.index(of: ally.id) {
                state.tributes[index].position = destination
                state.tributes[index].trust -= 5
            }
        }
        scatterEnemies(combat, &state)
        if !combat.lastRound.isEmpty { state.addLog(combat.lastRound.joined(separator: " ")) }
        beginPursuit(after: combat, &state)
        if let pursuit = state.pursuit {
            for id in pursuit.tributeIDs {
                if let index = state.index(of: id) { state.tributes[index].position = origin }
            }
            state.addLog("You break away and run, but \(pursuerNames(state, startOfSentence: false)) \(pursuit.isMutts || pursuit.tributeIDs.count > 1 ? "are" : "is") right behind you!", .danger)
        } else {
            state.addLog("You run until your lungs burn. You've escaped, for now.", .system)
        }
        state.phase = .exploring
        return true
    }

    func attemptParley(_ combat: inout CombatState, _ state: inout GameState) -> Bool {
        let hasCareer = combat.enemies.contains { state.tribute($0.tributeID ?? "")?.isCareer == true }
        let result = roll(Check(stat: .charisma, difficulty: 12 + (hasCareer ? 3 : 0) + combat.round - 1), &state)
        guard result.success else {
            combat.lastRound.append("Your words fall on deaf ears.")
            combat.canParley = false
            return false
        }
        syncHealth(combat, &state)
        addFavor(4, &state)
        scatterEnemies(combat, &state)
        state.addLog(combat.lastRound.joined(separator: " "))
        state.addLog("Something you say lands. They lower their weapons and back away into the trees.", .success)
        state.phase = .exploring
        return true
    }

    /// Ends combat if one side is gone. Returns true when the fight is over.
    @discardableResult
    func finishRoundIfOver(_ combat: inout CombatState, _ state: inout GameState) -> Bool {
        syncHealth(combat, &state)
        state.phase = .combat(combat)
        if state.player.tribute.health <= 0 {
            state.addLog(combat.lastRound.joined(separator: " "), .danger)
            return true
        }
        guard combat.enemies.isEmpty else { return false }
        if !combat.lastRound.isEmpty { state.addLog(combat.lastRound.joined(separator: " ")) }
        scatterEnemies(combat, &state)
        let killedMutts = combat.combatants.filter { $0.muttID != nil && $0.health == 0 }.count
        if killedMutts > 0 { addFavor(3 * killedMutts, &state) }
        state.addLog("The fight is over. You're still breathing.", .success)
        state.phase = .exploring
        return true
    }

    func syncHealth(_ combat: CombatState, _ state: inout GameState) {
        for combatant in combat.combatants {
            guard let id = combatant.tributeID else { continue }
            if id == GameEngine.playerID {
                state.player.tribute.health = combatant.health
            } else if let index = state.index(of: id), state.tributes[index].isAlive {
                state.tributes[index].health = max(1, combatant.health)
            }
        }
    }

    /// Fled or surviving enemies scatter to a neighboring tile.
    func scatterEnemies(_ combat: CombatState, _ state: inout GameState) {
        for combatant in combat.combatants where combatant.side == .enemy && combatant.health > 0 {
            guard let id = combatant.tributeID, let index = state.index(of: id) else { continue }
            state.tributes[index].position = randomNeighbor(of: state.player.tribute.position, &state)
        }
    }
}
