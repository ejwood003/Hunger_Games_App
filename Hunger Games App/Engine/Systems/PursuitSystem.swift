import Foundation

/// Enemies that chase you after you break away, Careers who hunt you, and glimpses of tributes nearby.
extension GameEngine {
    static let hunterPatience = 4

    // MARK: - Pursuit

    /// Called when the player escapes a fight; whoever is still standing gives chase.
    func beginPursuit(after combat: CombatState, _ state: inout GameState) {
        let playerAgility = effectiveStat(.agility, state)
        let tributes = combat.enemies.filter { $0.health * 2 >= $0.maxHealth }.compactMap(\.tributeID)
        let agility = combat.enemies.map { profile(for: $0, state).agility }.max() ?? 5
        if !tributes.isEmpty {
            let extra = min(2, max(0, (agility - playerAgility + 1) / 2))
            state.pursuit = Pursuit(tributeIDs: tributes, tilesLeft: 2 + extra, agility: agility)
        } else if combat.enemies.allSatisfy({ $0.tributeID == nil }), let muttID = combat.enemies.first?.muttID {
            let healths = combat.enemies.filter { $0.muttID == muttID }.map(\.health)
            state.pursuit = Pursuit(muttID: muttID, muttHealths: healths,
                                    tilesLeft: agility > playerAgility ? 2 : 1, agility: agility)
        }
    }

    /// Hostile tributes you backed away from follow you for a couple of tiles.
    func beginPursuit(of ids: [String], _ state: inout GameState) {
        let group = ids.compactMap { state.tribute($0) }.filter(\.isAlive)
        guard !group.isEmpty else { return }
        state.pursuit = Pursuit(tributeIDs: group.map(\.id), tilesLeft: 2,
                                agility: group.map { $0.stats[.agility] }.max() ?? 5)
    }

    func pursuerNames(_ state: GameState, startOfSentence: Bool = true) -> String {
        guard let pursuit = state.pursuit else { return "" }
        if let muttID = pursuit.muttID {
            return "\(startOfSentence ? "The" : "the") \(content.mutts[muttID]?.plural.lowercased() ?? "mutts")"
        }
        return groupDescription(pursuit.tributeIDs.compactMap { state.tribute($0) })
    }

    /// Advances an active chase after the player's turn. Returns true if the pursuers caught up.
    func tickPursuit(moved: Bool, from previous: Coord, _ state: inout GameState) -> Bool {
        guard var pursuit = state.pursuit, case .exploring = state.phase else { return false }
        pursuit.tributeIDs = pursuit.tributeIDs.filter { state.tribute($0)?.isAlive == true }
        guard pursuit.isMutts || !pursuit.tributeIDs.isEmpty else {
            state.pursuit = nil
            return false
        }
        let who = pursuerNames(state)
        let plural = pursuit.isMutts || pursuit.tributeIDs.count > 1
        for id in pursuit.tributeIDs {
            if let index = state.index(of: id) { state.tributes[index].position = moved ? previous : state.player.tribute.position }
        }

        let escapeScore = state.rng.d10() + effectiveStat(.agility, state) + effectiveStat(.stealth, state) / 3 + 6
        let chaseScore = state.rng.d10() + pursuit.agility
        if !moved || chaseScore > escapeScore {
            state.addLog(moved
                ? "\(who) \(plural ? "run" : "runs") you down!"
                : "You stopped. \(who) \(plural ? "catch" : "catches") up with you!", .danger)
            resumeChaseFight(pursuit, &state)
            return true
        }

        pursuit.tilesLeft -= 1
        if pursuit.tilesLeft <= 0 {
            state.addLog("You double back, cut through cover, and listen. Nothing. You've lost \(pursuerNames(state, startOfSentence: false)).", .success)
            state.pursuit = nil
        } else {
            state.pursuit = pursuit
            state.addLog("\(who) \(plural ? "are" : "is") still on your trail, just behind you.", .danger)
        }
        return false
    }

    private func resumeChaseFight(_ pursuit: Pursuit, _ state: inout GameState) {
        state.pursuit = nil
        let here = state.player.tribute.position
        for id in pursuit.tributeIDs {
            if let index = state.index(of: id) { state.tributes[index].position = here }
        }
        if let muttID = pursuit.muttID, let mutt = content.mutts[muttID] {
            startCombat(enemyTributes: [], mutt: mutt, muttCount: pursuit.muttHealths.count,
                        muttHealths: pursuit.muttHealths, enemyFirstStrike: true, &state)
        } else {
            startCombat(enemyTributes: pursuit.tributeIDs, enemyFirstStrike: true, &state)
        }
    }

    // MARK: - Hunting Careers

    /// Careers within two tiles may notice the player and start tracking them.
    func updateHunters(_ state: inout GameState) {
        let here = state.player.tribute.position
        let candidates = state.livingNPCs.filter {
            $0.isCareer && state.hunters[$0.id] == nil && (1...2).contains($0.position.distance(to: here))
                && !isFriendlyToPlayer($0, state) && !isGuard($0.id, state)
        }
        guard let spotter = candidates.min(by: { $0.position.distance(to: here) < $1.position.distance(to: here) }) else { return }
        // In a cramped arena the Careers are always close; scale noticing so small maps aren't a constant hunt.
        let roominess = min(1, Double(arena(state).allTiles.count) / 100)
        let marked = (state.trainingScore ?? 0) >= 9 && !state.player.tribute.isCareer ? 2 : 0
        let notice = state.rng.d10() + spotter.stats[.perception] + marked
        guard state.rng.chance(roominess), notice > state.rng.d10() + effectiveStat(.stealth, state) + 9 else { return }
        let pack = candidates.filter { $0.position.distance(to: spotter.position) <= 1 }
        for tribute in pack { state.hunters[tribute.id] = GameEngine.hunterPatience }
        if roll(Check(stat: .perception, difficulty: 10), &state).success {
            let who = pack.count == 1 ? "\(spotter.name) of District \(spotter.district)" : groupDescription(pack)
            let verb = pack.count == 1 ? "\(spotter.gender.subject)'s seen you. \(spotter.gender.subject.capitalized)'s" : "they've seen you. They're"
            state.addLog("You glimpse \(who) to the \(compass(from: here, to: spotter.position)), and \(verb) coming.", .danger)
        }
    }

    /// Moves hunters one step toward the player. Called from the tribute simulation.
    func stepHunter(_ index: Int, _ state: inout GameState) -> Bool {
        let id = state.tributes[index].id
        guard let patience = state.hunters[id] else { return false }
        let target = state.player.tribute.position
        let current = state.tributes[index].position
        if patience <= 0 || current.distance(to: target) > 5 {
            state.hunters[id] = nil
            return false
        }
        state.hunters[id] = patience - 1
        if let step = current.neighbors.filter({ isPassable($0, state) }).min(by: { $0.distance(to: target) < $1.distance(to: target) }),
           step.distance(to: target) < current.distance(to: target) {
            state.tributes[index].position = step
        }
        return true
    }

    /// A hunter has reached the player's tile.
    func checkHunters(_ state: inout GameState) -> Bool {
        let here = state.player.tribute.position
        let arrived = state.livingNPCs.filter { state.hunters[$0.id] != nil && !$0.isAlly && $0.position == here }
        guard !arrived.isEmpty else { return false }
        let group = Array(arrived.prefix(2))
        for tribute in group {
            state.hunters[tribute.id] = nil
            if let index = state.index(of: tribute.id) { state.tributes[index].metPlayer = true }
        }
        let who = groupDescription(group)
        if roll(Check(stat: .perception, difficulty: 9), &state).success {
            state.addLog("You hear them coming just in time: \(who), tracking you.", .system)
            state.phase = .encounter(EncounterState(tributeIDs: group.map(\.id), playerSpottedFirst: true, hostile: true))
        } else {
            state.addLog("\(who) tracked you down!", .danger)
            startCombat(enemyTributes: group.map(\.id), enemyFirstStrike: true, &state)
        }
        return true
    }

    // MARK: - Sightings

    func glimpseNearbyTributes(_ state: inout GameState) {
        let here = state.player.tribute.position
        let nearby = state.livingNPCs.filter { !$0.isAlly && (1...2).contains($0.position.distance(to: here)) }
        guard let someone = nearby.min(by: { $0.position.distance(to: here) < $1.position.distance(to: here) }),
              state.rng.chance(0.6),
              roll(Check(stat: .perception, difficulty: 8 + someone.position.distance(to: here)), &state).success else { return }
        state.addLog("You glimpse movement to the \(compass(from: here, to: someone.position)): \(someone.name) of District \(someone.district).", .system)
    }

    func compass(from: Coord, to: Coord) -> String {
        let dx = to.x - from.x, dy = to.y - from.y
        let ns = dy < 0 ? "north" : (dy > 0 ? "south" : "")
        let ew = dx > 0 ? "east" : (dx < 0 ? "west" : "")
        if abs(dx) > 2 * abs(dy) { return ew }
        if abs(dy) > 2 * abs(dx) { return ns }
        return ns + ew
    }
}
