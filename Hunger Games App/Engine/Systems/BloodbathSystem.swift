import Foundation

extension GameEngine {
    func bloodbathOptions(_ state: GameState) -> [ChoiceOption] {
        var options = [
            ChoiceOption(title: "Sprint for the Cornucopia", detail: "Agility · best loot, likely fight", action: .bloodbath(.runIn)),
            ChoiceOption(title: "Grab something nearby", detail: "Agility · a pack at the edge of the field", action: .bloodbath(.grabNearby)),
            ChoiceOption(title: "Run for cover", detail: "Safe, but empty-handed", action: .bloodbath(.flee)),
        ]
        if state.player.tribute.isCareer && state.tributes.contains(where: \.isCareer) {
            options.insert(ChoiceOption(title: "Join the Careers", detail: "Claim the Cornucopia with Districts 1, 2, and 4",
                                        action: .bloodbath(.joinCareers)), at: 0)
        }
        return options
    }

    func resolveBloodbath(_ choice: BloodbathChoice, _ state: inout GameState) {
        guard case .bloodbath = state.phase else { return }
        state.phase = .exploring
        state.signals.append(.cannon)
        state.addLog("The gong sounds.", .system)

        if choice == .joinCareers {
            state.player.inCareerPack = true
        }
        resolveNPCBloodbath(&state)
        lootCornucopiaInBloodbath(&state)
        defer { refreshGuards(&state) }
        let arena = arena(state)
        let center = arena.center

        switch choice {
        case .joinCareers:
            state.addLog("You run straight for the golden horn alongside the Careers, cutting down anyone who gets in the way.")
            claimCornucopiaLoot(best: true, &state)
            let careers = state.livingNPCs.filter(\.isCareer).prefix(GameState.maxAllies)
            for career in careers { joinParty(career.id, &state) }
            addFavor(5, &state)

        case .runIn:
            state.addLog("You sprint for the Cornucopia as blades flash all around you.")
            if roll(Check(stat: .agility, difficulty: 12), &state).success {
                claimCornucopiaLoot(best: true, &state)
                addFavor(6, &state)
                if let rival = state.rng.pick(state.livingNPCs.filter { !isFriendlyToPlayer($0, state) && $0.position == center }),
                   state.rng.chance(0.5) {
                    state.addLog("\(rival.name) of District \(rival.district) blocks your escape!", .danger)
                    startCombat(enemyTributes: [rival.id], &state)
                } else {
                    escapeFromCornucopia(steps: 1, &state)
                }
            } else {
                damagePlayer(15, cause: "the bloodbath", &state)
                claimCornucopiaLoot(best: false, &state)
                let careers = state.livingNPCs.filter { $0.isCareer && !isFriendlyToPlayer($0, state) }
                if let attacker = state.rng.pick(careers) ?? state.rng.pick(state.livingNPCs.filter { !isFriendlyToPlayer($0, state) }) {
                    state.addLog("A blade opens your arm. \(attacker.name) of District \(attacker.district) comes for you!", .danger)
                    if let index = state.index(of: attacker.id) { state.tributes[index].position = center }
                    startCombat(enemyTributes: [attacker.id], enemyFirstStrike: true, &state)
                } else {
                    escapeFromCornucopia(steps: 1, &state)
                }
            }

        case .grabNearby:
            if roll(Check(stat: .agility, difficulty: 10), &state).success {
                state.addLog("You snatch an orange backpack from the grass and keep running.", .success)
                for item in ["backpack_small", "crackers", "water_flask"] + poisonParadiseRations(state) { grantItem(item, &state) }
            } else {
                damagePlayer(8, cause: "the bloodbath", &state)
                state.addLog("You fight another tribute for a pack and come away with a scrap of it and a cut on your cheek.", .danger)
                grantItem("crackers", &state)
            }
            escapeFromCornucopia(steps: 1, &state)

        case .flee:
            if !roll(Check(stat: .agility, difficulty: 7), &state).success {
                damagePlayer(10, cause: "a thrown knife", &state)
                state.addLog("A knife thuds into your pack, then your shoulder, as you run.", .danger)
            } else {
                state.addLog("You turn your back on the Cornucopia and run for the tree line.")
            }
            escapeFromCornucopia(steps: 2, &state)

        case .freeze:
            state.addLog("You're still frozen on your plate when the others are already running. You bolt for cover a heartbeat too late.", .danger)
            if !roll(Check(stat: .agility, difficulty: 10), &state).success {
                damagePlayer(15, cause: "a thrown knife", &state)
                state.addLog("A knife catches you in the back as you run.", .danger)
            }
            escapeFromCornucopia(steps: 1, &state)
        }
    }

    /// Everything in Poison Paradise is poison, so every pack carries clean water, food, and a charcoal tablet.
    func poisonParadiseRations(_ state: GameState) -> [String] {
        state.arena == .games50 ? ["water_flask", "bread", "charcoal"] : []
    }

    func claimCornucopiaLoot(best: Bool, _ state: inout GameState) {
        let loot = state.cornucopiaStock.filter { $0 != "old_sword" }
        let profs = state.player.tribute.proficiencies
        let weapons = loot.filter { content.item($0)?.category == .weapon }
        let favored = weapons.max {
            profs.tier(content.item($0)?.skill ?? .unarmed) < profs.tier(content.item($1)?.skill ?? .unarmed)
        }
        var claimed: [String] = []
        if best {
            if let favored { claimed.append(favored) }
            claimed.append("backpack_large")
            let extras = state.rng.shuffled(loot.filter { content.item($0)?.category != .weapon && $0 != "backpack_large" })
            claimed += extras.prefix(2)
        } else if let any = state.rng.pick(loot) {
            claimed.append(any)
        }
        for item in claimed + poisonParadiseRations(state) where grantItem(item, &state) {
            takeFromStock(item, &state)
        }
    }

    func escapeFromCornucopia(steps: Int, _ state: inout GameState) {
        let arena = arena(state)
        let canSwim = hasItem(tagged: "float", state)
        var position = state.player.tribute.position
        for _ in 0..<steps {
            let outward = position.neighbors.filter {
                guard let zone = arena.zone(at: $0), canSwim || !zone.requiresSwimming else { return false }
                return $0.distance(to: arena.center) > position.distance(to: arena.center)
            }
            position = state.rng.pick(outward) ?? randomNeighbor(of: position, &state, avoidWater: !canSwim)
        }
        state.player.tribute.position = position
        for ally in state.allies {
            if let index = state.index(of: ally.id) { state.tributes[index].position = position }
        }
        state.player.visited.insert(position)
        revealAround(position, radius: 1, &state)
        state.anchor = position
    }
}
