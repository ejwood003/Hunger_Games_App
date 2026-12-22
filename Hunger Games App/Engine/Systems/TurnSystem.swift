import Foundation

extension GameEngine {
    // MARK: - Explore actions

    func move(_ direction: Direction, _ state: inout GameState) {
        let arena = arena(state)
        let from = state.player.tribute.position
        let target = from.moved(direction)

        if let hazard = state.hazards[target], hazard.isImpassable {
            state.addLog(hazard.blockedMessage, .danger)
            return
        }
        guard let zone = arena.zone(at: target) else {
            hitForceField(at: target, &state)
            advanceTime(&state)
            resolveTile(moved: false, &state)
            return
        }

        if zone.requiresSwimming && !hasItem(tagged: "float", state) {
            let result = roll(Check(stat: .endurance, skill: .swimming, difficulty: 10), &state)
            if !result.success {
                damagePlayer(8, cause: "drowning", &state)
                state.addLog("You wade into the \(zone.displayName.lowercased()), but the water drags at you. Choking, you claw your way back to shore.", .danger)
                advanceTime(&state)
                resolveTile(moved: false, &state)
                return
            }
            state.addLog("You swim out across the \(zone.displayName.lowercased()).")
        }

        state.player.tribute.position = target
        for ally in state.allies {
            if let index = state.index(of: ally.id) { state.tributes[index].position = target }
        }
        state.addLog("You head \(direction.rawValue) into the \(zone.displayName.lowercased()).")
        advanceTime(&state)
        resolveTile(moved: true, from: from, &state)
    }

    func hitForceField(at coord: Coord, _ state: inout GameState) {
        let firstTime = !state.player.knownEdges.contains(coord)
        state.player.knownEdges.insert(coord)
        state.flags.insert("forcefieldTouched")
        damagePlayer(10, cause: "the force field", &state)
        state.addLog(firstTime
            ? "The air shimmers like heat haze. You walk straight into it. A jolt hurls you backward, your skin smoking. The force field: the edge of the arena."
            : "The force field crackles as you brush against it again.", .danger)
        if state.arena == .games50 && !state.flags.contains("forcefieldTrick") {
            if roll(Check(stat: .intelligence, difficulty: 11), &state).success {
                state.flags.insert("forcefieldTrick")
                state.addLog("A pebble you kicked over the edge comes flying back at you. The force field throws things back. You file that away.", .success)
            }
        }
    }

    func search(_ state: inout GameState) {
        state.addLog("You search the area for anything useful.")
        advanceTime(&state)
        resolveTile(moved: false, &state)
        guard case .exploring = state.phase else { return }
        if searchForChest(&state) { return }
        let zone = arena(state).zone(at: state.player.tribute.position)!
        let pool = eligibleEvents(kind: .forage, zone: zone, state)
        if let event = state.rng.weightedPick(pool, weight: { $0.weight ?? 1 }) {
            fire(event, &state)
        } else {
            state.addLog("You turn up nothing but dirt and nerves.")
        }
    }

    func canDrink(_ state: GameState) -> Bool {
        let arena = arena(state)
        guard let zone = arena.zone(at: state.player.tribute.position) else { return false }
        if zone.isWater { return arena.freshWater }
        if !arena.freshWater { return hasItem(tagged: "spile", state) && (zone == .jungle || zone == .lightningTree) }
        return state.player.tribute.position.neighbors.contains { arena.zone(at: $0)?.isWater == true }
    }

    func drinkDetail(_ state: GameState) -> String {
        if canDrink(state) { return "Refill your thirst" }
        return arena(state).freshWater ? "Find a lake or stream" : "The water is salt. Find a way to tap the trees"
    }

    func drink(_ state: inout GameState) {
        guard canDrink(state) else { return }
        let zone = arena(state).zone(at: state.player.tribute.position)!
        if !arena(state).freshWater {
            state.addLog("You hammer the spile into a tree trunk. Fresh water trickles out and you drink until your stomach aches.", .success)
        } else if state.arena == .games50 {
            if hasItem(tagged: "purify", state) {
                state.addLog("You drop iodine into the water and wait the long minutes before you drink. It tastes of metal, and nothing worse.", .success)
            } else if roll(Check(stat: .survival, difficulty: Self.poisonWaterDifficulty), &state).success {
                state.addLog("The stream sparkles, and the banks are too quiet: no insects, no tracks. You dig a seep hole a few feet back and let the sand filter it. It tastes clean.", .success)
            } else {
                state.addLog("The water is cold and sweet. Too sweet. Your throat starts to burn.", .danger)
                poisoned(cause: "a poisoned stream", &state)
                guard state.player.tribute.health > 0 else { return }
            }
        } else if zone == .lake && !hasItem(tagged: "purify", state)
                    && !roll(Check(stat: .survival, difficulty: 8), &state).success {
            addStatus(.poisoned, turns: 2, &state)
            state.addLog("You gulp the water untreated. Your stomach cramps soon after.", .danger)
        } else {
            state.addLog("You drink deeply. Cold, clean water.", .success)
        }
        state.player.thirst = 100
        advanceTime(&state)
        resolveTile(moved: false, &state)
    }

    func rest(_ state: inout GameState) {
        let amount = 6 + state.player.tribute.stats[.endurance] / 2
        healPlayer(amount, &state)
        state.addLog("You rest, ears straining at every sound. (+\(amount) health)")
        advanceTime(&state)
        resolveTile(moved: false, &state)
    }

    // MARK: - Time

    func advanceTime(_ state: inout GameState) {
        state.turn += 1
        drainNeeds(&state)
        tickStatuses(&state)
        advanceHazards(&state)
        simulateTributes(&state)

        let here = state.player.tribute.position
        if here.distance(to: state.anchor) <= 1 {
            state.stillTurns += 1
        } else {
            state.anchor = here
            state.stillTurns = 0
        }
        state.turnsSinceEncounter += 1
    }

    func drainNeeds(_ state: inout GameState) {
        let endurance = Double(state.player.tribute.stats[.endurance])
        let factor = state.config.difficulty.drainMultiplier * (1.25 - endurance * 0.05)
        state.player.hunger = max(0, state.player.hunger - Int((4.0 * factor).rounded()))
        state.player.thirst = max(0, state.player.thirst - Int((5.0 * factor).rounded()))
        if state.player.hunger == 0 {
            damagePlayer(4, cause: "starvation", &state)
            state.addLog("Hunger gnaws at you. You're getting weaker.", .danger)
        }
        if state.player.thirst == 0 {
            damagePlayer(6, cause: "dehydration", &state)
            state.addLog("Your tongue is swollen with thirst. You need water.", .danger)
        }
    }

    func tickStatuses(_ state: inout GameState) {
        for status in state.player.statuses {
            switch status.kind {
            case .poisoned: damagePlayer(4, cause: "poison", &state)
            case .bleeding: damagePlayer(3, cause: "blood loss", &state)
            case .hallucinating: break
            }
        }
        state.player.statuses = state.player.statuses.compactMap {
            var status = $0
            status.turns -= 1
            return status.turns > 0 ? status : nil
        }
    }

    // MARK: - Tile resolution

    /// Decides what happens on the player's tile this turn. At most one thing triggers.
    func resolveTile(moved: Bool, from previous: Coord? = nil, _ state: inout GameState) {
        let arena = arena(state)
        let here = state.player.tribute.position
        let wasVisited = state.player.visited.contains(here)
        state.player.visited.insert(here)
        state.player.revealed.insert(here)
        if effectiveStat(.perception, state) >= 7 { revealAround(here, radius: 1, &state) }
        guard state.player.tribute.health > 0 else { return }
        if moved { announceHum(&state) }

        if tickPursuit(moved: moved, from: previous ?? here, &state) { return }
        if applyTileHazard(&state) { return }
        guard state.player.tribute.health > 0 else { return }
        if moved && brushPoisonFlowers(&state) { return }
        if fireDueSetpiece(&state) { return }
        if fireClockHazard(&state) { return }
        warnOfBeast(&state)
        collectSnare(&state)
        let zone = arena.zone(at: here)!
        if let forced = eligibleEvents(kind: .encounter, zone: zone, state, forced: true).first {
            fire(forced, &state)
            return
        }
        if checkSuddenDeath(&state) { return }
        if checkHunters(&state) { return }
        updateHunters(&state)
        if checkTributeEncounter(&state) { return }
        if checkBoredom(&state) { return }

        if moved {
            let visitedFactor = wasVisited ? 0.4 : 1.0
            let chance = zone.eventChance * visitedFactor * state.config.difficulty.encounterMultiplier
            if state.rng.chance(chance),
               let event = state.rng.weightedPick(eligibleEvents(kind: .encounter, zone: zone, state), weight: { $0.weight ?? 1 }) {
                fire(event, &state)
                return
            }
        }
        glimpseNearbyTributes(&state)
    }

    // MARK: - 75th special

    func canRigWire(_ state: GameState) -> Bool {
        state.arena == .games75
            && arena(state).zone(at: state.player.tribute.position) == .lightningTree
            && state.hazards[state.player.tribute.position] != .ash
            && hasItem(tagged: "wire", state)
            && state.flags.contains("clockUnderstood")
    }

    func rigWire(_ state: inout GameState) {
        guard canRigWire(state) else { return }
        let beeteeHelps = state.allies.contains { $0.revealsClock }
        state.addLog("You uncoil the wire from the lightning tree down toward the water and wait for the stroke of twelve.")
        if beeteeHelps || roll(Check(stat: .intelligence, difficulty: 11), &state).success {
            declareVictory(.arenaBreak, &state)
        } else {
            damagePlayer(20, cause: "the lightning", &state)
            state.addLog("The wire jerks loose at the worst moment. The current throws you across the clearing.", .danger)
            advanceTime(&state)
        }
    }
}
