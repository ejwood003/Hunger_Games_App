import Foundation

extension GameEngine {
    static let herdThreshold = 4

    /// Called whenever the player is free to act: starts herding and offers the special finales.
    func checkEndgame(_ state: inout GameState) {
        if !state.herding && shouldStartEndgame(state) {
            startEndgame(&state)
        }

        let others = state.livingNPCs
        guard !others.isEmpty else { return }
        let player = state.player.tribute

        if others.count == 1, state.arena == .games74 || state.arena == .generated, state.flags.contains("ruleChange"),
           others[0].district == player.district, !state.flags.contains("berriesOffered") {
            state.flags.insert("berriesOffered")
            offerFinale(.berries, opponents: [others[0].id], &state)
            state.addLog("\"Attention, tributes. The earlier revision has been revoked. Only one winner may be crowned.\" You and \(others[0].name) stare at each other across the clearing.", .system)
        } else if others.count == 1, state.arena == .games50, state.flags.contains("forcefieldTrick"),
                  !state.flags.contains("forceFieldOffered") {
            state.flags.insert("forceFieldOffered")
            offerFinale(.forceField, opponents: [others[0].id], &state)
            state.addLog("It's down to you and \(others[0].name), who stalks you to the cliff's edge with an axe in hand. You remember the pebble that flew back.", .system)
        } else if others.allSatisfy(\.isAlly) {
            offerFinale(.finalAllies, opponents: others.map(\.id), &state)
            state.addLog("Everyone else is dead. Only you and your allies remain, and only one of you can go home.", .system)
        }
    }

    func offerFinale(_ kind: FinaleKind, opponents: [String], _ state: inout GameState) {
        for id in opponents {
            if let index = state.index(of: id) { state.tributes[index].position = state.player.tribute.position }
        }
        state.phase = .finale(FinaleState(kind: kind, opponentIDs: opponents))
    }

    func finaleOptions(_ finale: FinaleState, _ state: GameState) -> [ChoiceOption] {
        switch finale.kind {
        case .berries:
            return [
                ChoiceOption(title: "Hold out the nightlock", detail: hasItem(tagged: "nightlock", state) ? "Call the Capitol's bluff" : "You need nightlock berries",
                             enabled: hasItem(tagged: "nightlock", state), action: .finale(.berries)),
                ChoiceOption(title: "Fight", detail: "Only one can go home", action: .finale(.fight)),
            ]
        case .forceField:
            return [
                ChoiceOption(title: "Lure them to the cliff edge", detail: "Agility", action: .finale(.lureToEdge)),
                ChoiceOption(title: "Fight", action: .finale(.fight)),
            ]
        case .finalAllies:
            return [
                ChoiceOption(title: "Fight", detail: "End it now", action: .finale(.fight)),
                ChoiceOption(title: "Walk away", detail: "Break the alliance and leave", action: .finale(.walkAway)),
            ]
        }
    }

    func resolveFinale(_ action: FinaleAction, _ state: inout GameState) {
        guard case .finale(let finale) = state.phase else { return }
        state.phase = .exploring
        for id in finale.opponentIDs {
            if let index = state.index(of: id) { state.tributes[index].isAlly = false }
        }

        switch action {
        case .berries:
            guard finale.kind == .berries, hasItem(tagged: "nightlock", state) else {
                state.phase = .finale(finale)
                return
            }
            let partner = state.tribute(finale.opponentIDs[0])?.name ?? "your partner"
            state.addLog("You pour the nightlock into your palm and into \(partner)'s. \"On three.\" The berries are at your lips.", .system)
            declareVictory(.berries, &state)
        case .lureToEdge:
            guard let opponent = finale.opponentIDs.first.flatMap({ state.tribute($0) }) else { return }
            if roll(Check(stat: .agility, difficulty: 12), &state).success {
                state.addLog("You throw yourself flat at the edge. \(opponent.name)'s axe sails over you, out into nothing, and comes spinning back.", .success)
                markDead(opponent.id, cause: "an axe thrown back by the force field", &state)
                state.player.tribute.kills += 1
                declareVictory(.forceField, &state)
            } else {
                state.addLog("\(opponent.name) doesn't take the bait.", .danger)
                startCombat(enemyTributes: [opponent.id], enemyFirstStrike: true, &state)
            }
        case .fight:
            startCombat(enemyTributes: finale.opponentIDs, &state)
        case .walkAway:
            state.addLog("You turn your back on them. Nobody moves to stop you, not yet.")
            moveAway(finale.opponentIDs, &state)
        }
    }

    // MARK: - Sudden death

    func checkSuddenDeath(_ state: inout GameState) -> Bool {
        guard state.flags.contains("suddenDeath") else { return false }
        let hostiles = state.livingNPCs.filter { !$0.isAlly }
        guard !hostiles.isEmpty else { return false }
        pullNearestHostile(toward: state.player.tribute.position, &state)
        let here = state.player.tribute.position
        let group = Array(state.livingNPCs.filter { !$0.isAlly && $0.position == here }.prefix(3))
        guard !group.isEmpty else { return false }
        state.addLog("The arena itself seems to shrink. There's nowhere left to hide.", .danger)
        for tribute in group {
            if let index = state.index(of: tribute.id) { state.tributes[index].metPlayer = true }
        }
        startCombat(enemyTributes: group.map(\.id), canFlee: false, &state)
        return true
    }
}
