import Foundation

/// Meeting other tributes: detection, hostility, and alliances.
extension GameEngine {
    func isFriendlyToPlayer(_ tribute: Tribute, _ state: GameState) -> Bool {
        tribute.isAlly
            || tribute.district == state.player.tribute.district
            || (state.player.inCareerPack && tribute.isCareer)
    }

    func isHostile(_ tribute: Tribute, _ state: inout GameState) -> Bool {
        if tribute.isAlly { return false }
        if state.herding && state.rivals.count <= 2 { return true }
        if isFriendlyToPlayer(tribute, state) { return false }
        if tribute.isCareer || state.aliveCount <= 4 { return true }
        return state.rng.chance(0.3 + Double(tribute.kills) * 0.1)
    }

    func groupDescription(_ tributes: [Tribute]) -> String {
        let names = tributes.map { "\($0.name) (D\($0.district))" }
        switch names.count {
        case 0: return "someone"
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names.last!
        }
    }

    // MARK: - Detection

    func checkTributeEncounter(_ state: inout GameState) -> Bool {
        let here = state.player.tribute.position
        let present = state.livingNPCs.filter { !$0.isAlly && $0.position == here && !isGuard($0.id, state) }
        guard !present.isEmpty else { return false }

        let stealth = Double(effectiveStat(.stealth, state))
        let chance = max(0.35, (0.9 - stealth * 0.04) * state.config.difficulty.encounterMultiplier)
        guard state.rng.chance(chance) else {
            if roll(Check(stat: .perception, difficulty: 9), &state).success {
                state.addLog("You freeze. \(groupDescription(Array(present.prefix(3)))) pass\(present.count == 1 ? "es" : "") within a stone's throw without seeing you.", .system)
            }
            return false
        }
        let careers = present.filter { $0.isCareer && !isFriendlyToPlayer($0, state) }
        let group = Array((careers.isEmpty ? present : careers).prefix(2))
        beginEncounter(group, &state)
        return true
    }

    func beginEncounter(_ group: [Tribute], _ state: inout GameState) {
        for tribute in group {
            if let index = state.index(of: tribute.id) { state.tributes[index].metPlayer = true }
        }
        state.turnsSinceEncounter = 0
        let npcPerception = group.map { $0.stats[.perception] }.max() ?? 5
        let playerScore = state.rng.d10() + effectiveStat(.perception, state) + effectiveStat(.stealth, state) / 2
        let npcScore = state.rng.d10() + npcPerception + 2
        let playerFirst = playerScore >= npcScore
        var hostile = false
        for tribute in group where isHostile(tribute, &state) { hostile = true }
        let who = groupDescription(group)
        let ids = group.map(\.id)

        if !playerFirst && hostile {
            state.addLog("\(who) spot\(group.count == 1 ? "s" : "") you first and attack\(group.count == 1 ? "s" : "")!", .danger)
            startCombat(enemyTributes: ids, enemyFirstStrike: true, &state)
            return
        }
        if playerFirst {
            state.addLog("You spot \(who) before \(group.count == 1 ? group[0].gender.subject : "they") see\(group.count == 1 ? "s" : "") you.", .system)
        } else {
            state.addLog("\(who) see\(group.count == 1 ? "s" : "") you and raise\(group.count == 1 ? "s" : "") empty hands. \"Wait. Let's talk.\"", .system)
        }
        state.phase = .encounter(EncounterState(tributeIDs: ids, playerSpottedFirst: playerFirst, hostile: hostile))
    }

    // MARK: - Options

    func encounterOptions(_ encounter: EncounterState, _ state: GameState) -> [ChoiceOption] {
        let group = encounter.tributeIDs.compactMap { state.tribute($0) }
        let roomForAllies = state.allies.count + group.count <= GameState.maxAllies
        let trusted = group.allSatisfy { isFriendlyToPlayer($0, state) }
        let alliance = ChoiceOption(
            title: group.count == 1 ? "Propose an alliance" : "Propose an alliance with them",
            detail: !roomForAllies ? "Your party is full" : (trusted ? "They'll trust you" : "Charisma"),
            enabled: roomForAllies,
            action: .encounter(.proposeAlliance)
        )
        if encounter.playerSpottedFirst {
            return [
                ChoiceOption(title: "Ambush", detail: "Strike first from hiding", action: .encounter(.ambush)),
                alliance,
                ChoiceOption(title: "Slip away", detail: "Stealth", action: .encounter(.slipAway)),
            ]
        }
        return [
            alliance,
            ChoiceOption(title: "Attack", action: .encounter(.attack)),
            ChoiceOption(title: "Back away slowly", action: .encounter(.backAway)),
        ]
    }

    func resolveEncounter(_ action: EncounterAction, _ state: inout GameState) {
        guard case .encounter(let encounter) = state.phase else { return }
        let ids = encounter.tributeIDs
        state.phase = .exploring
        switch action {
        case .ambush:
            startCombat(enemyTributes: ids, playerFirstStrike: true, &state)
        case .attack:
            startCombat(enemyTributes: ids, &state)
        case .proposeAlliance:
            attemptAlliance(encounter, &state)
        case .slipAway:
            if roll(Check(stat: .stealth, difficulty: 10), &state).success {
                state.addLog("You melt back into cover and leave them behind.", .success)
            } else if encounter.hostile && state.rng.chance(0.5) {
                state.addLog("A branch cracks under your foot. They whirl toward you!", .danger)
                startCombat(enemyTributes: ids, enemyFirstStrike: true, &state)
            } else if encounter.hostile {
                state.addLog("A branch cracks under your foot. You bolt before they can close in, but they're coming after you.", .danger)
                beginPursuit(of: ids, &state)
            } else {
                state.addLog("A branch cracks under your foot. They've seen you.", .system)
                state.phase = .encounter(EncounterState(tributeIDs: ids, playerSpottedFirst: false, hostile: false))
            }
        case .backAway:
            if encounter.hostile && state.rng.chance(0.3) {
                state.addLog("They don't let you go.", .danger)
                startCombat(enemyTributes: ids, &state)
            } else if encounter.hostile && state.rng.chance(0.6) {
                state.addLog("You back away, but they follow, keeping pace through the trees.", .danger)
                beginPursuit(of: ids, &state)
            } else {
                state.addLog("You back away, step by careful step, until the trees swallow them.")
                moveAway(ids, &state)
            }
        }
    }

    func attemptAlliance(_ encounter: EncounterState, _ state: inout GameState) {
        let group = encounter.tributeIDs.compactMap { state.tribute($0) }
        guard state.allies.count + group.count <= GameState.maxAllies else { return }
        let trusted = group.allSatisfy { isFriendlyToPlayer($0, state) }
        var success = trusted
        if !success {
            let difficulty = 11 + (encounter.hostile ? 3 : 0) + (group.contains(where: \.isCareer) ? 4 : 0) + (group.count - 1) * 2
            success = roll(Check(stat: .charisma, difficulty: difficulty), &state).success
        }
        guard success else {
            if encounter.hostile {
                state.addLog("\(groupDescription(group)) answer\(group.count == 1 ? "s" : "") with a weapon.", .danger)
                startCombat(enemyTributes: encounter.tributeIDs, &state)
            } else {
                state.addLog("\(groupDescription(group)) shake\(group.count == 1 ? "s" : "") their heads and slip away.")
                moveAway(encounter.tributeIDs, &state)
            }
            return
        }
        for tribute in group { joinParty(tribute.id, &state) }
        addFavor(3, &state)
    }

    func joinParty(_ id: String, _ state: inout GameState) {
        guard let index = state.index(of: id) else { return }
        let tribute = state.tributes[index]
        state.tributes[index].isAlly = true
        state.tributes[index].metPlayer = true
        state.tributes[index].trust = tribute.district == state.player.tribute.district ? 80 : 55
        state.tributes[index].position = state.player.tribute.position
        state.addLog("\(tribute.name) of District \(tribute.district) joins you. Allies, for now.", .success)
        for item in tribute.gives { grantItem(item, &state) }
        state.tributes[index].gives = []
        if tribute.revealsClock && !state.flags.contains("clockUnderstood") {
            state.flags.insert("clockUnderstood")
            state.addLog("\"Tick, tock,\" \(tribute.name) murmurs. \"It's a clock.\" The hazards move hour by hour around the arena.", .success)
            hintAtChest(&state)
        }
    }

    func moveAway(_ ids: [String], _ state: inout GameState) {
        for id in ids {
            guard let index = state.index(of: id) else { continue }
            state.tributes[index].position = randomNeighbor(of: state.player.tribute.position, &state)
        }
    }

    // MARK: - Trust

    /// Nightly trust drift and possible betrayal. Returns the ID of an ally who attacks, if any.
    func updateAllyTrust(_ state: inout GameState) -> String? {
        let charismaDrift = (state.player.tribute.stats[.charisma] - 5) / 2
        var attacker: String?
        for ally in state.allies {
            guard let index = state.index(of: ally.id) else { continue }
            var trust = ally.trust + charismaDrift
            if state.aliveCount <= 6 { trust -= 4 }
            state.tributes[index].trust = min(100, max(0, trust))
            guard trust < 35, state.aliveCount <= 8, state.rng.chance(0.35) else { continue }
            state.tributes[index].isAlly = false
            if attacker == nil && state.rng.chance(0.5) {
                attacker = ally.id
                state.addLog("\(ally.name) has been watching you all night, and now makes a move.", .danger)
            } else {
                if let item = state.rng.pick(state.player.inventory.filter { !isEquipped($0.id, state) }),
                   let def = def(item) {
                    removeItem(item.id, &state)
                    state.addLog("You wake to find \(ally.name) gone, along with your \(def.name).", .danger)
                } else {
                    state.addLog("You wake to find \(ally.name) gone. The alliance is over.", .danger)
                }
                state.tributes[index].position = randomNeighbor(of: state.player.tribute.position, &state)
            }
        }
        return attacker
    }
}
