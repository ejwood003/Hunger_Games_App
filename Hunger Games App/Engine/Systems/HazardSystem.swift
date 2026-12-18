import Foundation

/// Lasting arena changes: the endgame closing in, the 50th's lava, and the force field's hum.
extension GameEngine {
    static let endgameDay = 9

    // MARK: - Endgame

    func shouldStartEndgame(_ state: GameState) -> Bool {
        state.aliveCount <= GameEngine.herdThreshold
            || state.rivals.count < GameEngine.herdThreshold
            || state.day >= GameEngine.endgameDay
    }

    func startEndgame(_ state: inout GameState) {
        guard !state.herding else { return }
        state.herding = true
        state.endgameTicks = 0
        let arena = arena(state)
        if state.arena == .generated, state.flags.contains("ruleChange"), districtPartner(state) == nil {
            state.flags.remove("ruleChange")
            state.addLog("\"Attention, tributes. The earlier rule change has been revoked. Only one victor may be crowned.\"", .system)
        }
        switch arena.endgameStyle {
        case .mutts:
            let mutt = content.mutts[arena.herdMutt]?.plural.lowercased() ?? "mutts"
            state.addLog("Howls rise from every edge of the arena at once. The Gamemakers have released \(mutt), and they're closing in. The only safe ground is the Cornucopia.", .system)
        case .lava:
            state.addLog("The lava keeps climbing. Whoever is left is being driven north, toward the cliffs at the arena's edge.", .system)
        case .fireAndFlood:
            if let tree = arena.tiles(in: [.lightningTree]).first {
                state.hazards[tree] = .fire
            }
            state.addLog("Lightning strikes the great tree at twelve o'clock and the jungle goes up in flames. Smoke pours across the sky, and the water is rising.", .system)
        }
    }

    /// Spreads the endgame one step. Called every turn.
    func advanceHazards(_ state: inout GameState) {
        guard state.herding else { return }
        let arena = arena(state)
        switch arena.endgameStyle {
        case .mutts: spreadMutts(arena, &state)
        case .fireAndFlood: spreadFireAndFlood(arena, &state)
        case .lava: break
        }
        displaceFromBlockedTiles(&state)
    }

    private func spreadMutts(_ arena: ArenaDef, _ state: inout GameState) {
        state.endgameTicks += 1
        let refuge = arena.refuge
        let tiles = arena.allTiles
        let reach = tiles.map { $0.distance(to: refuge) }.max() ?? 0
        let threshold = max(1, reach - state.endgameTicks + 1)
        var closest = Int.max
        for tile in tiles where tile.distance(to: refuge) >= threshold && state.hazards[tile] == nil {
            state.hazards[tile] = .mutts
            closest = min(closest, tile.distance(to: state.player.tribute.position))
        }
        if closest <= 2, let mutt = content.mutts[arena.herdMutt] {
            state.addLog("The \(mutt.plural.lowercased()) are close now. You can hear them all around you.", .danger)
        }
    }

    private func spreadFireAndFlood(_ arena: ArenaDef, _ state: inout GameState) {
        let flammable: Set<Zone> = [.jungle, .lightningTree]
        let burning = state.hazards.filter { $0.value == .fire }.map(\.key)
        for tile in burning { state.hazards[tile] = .ash }

        var frontier = burning
        for _ in 0..<2 {
            var next: [Coord] = []
            for tile in frontier {
                for dx in -1...1 {
                    for dy in -1...1 {
                        let neighbor = Coord(x: tile.x + dx, y: tile.y + dy)
                        guard let zone = arena.zone(at: neighbor), flammable.contains(zone), state.hazards[neighbor] == nil else { continue }
                        state.hazards[neighbor] = .fire
                        next.append(neighbor)
                    }
                }
            }
            frontier = next
        }

        let unburned = arena.allTiles.contains { flammable.contains(arena.zone(at: $0)!) && state.hazards[$0] == nil }
        let stillBurning = state.hazards.values.contains(.fire)
        guard !unburned && !stillBurning else { return }

        state.endgameTicks += 1
        let center = arena.center
        let reach = arena.allTiles.map { $0.distance(to: center) }.max() ?? 0
        let level = (state.endgameTicks + 1) / 2
        let threshold = max(1, reach - level + 1)
        var flooded = false
        for tile in arena.allTiles where tile != center && tile.distance(to: center) >= threshold && state.hazards[tile] != .flood {
            state.hazards[tile] = .flood
            flooded = true
        }
        if flooded {
            state.addLog("The water rises again, swallowing more of the arena. Only the island stands clear.", .danger)
        }
    }

    // MARK: - The 50th's volcano

    func erupt(_ state: inout GameState) {
        let arena = arena(state)
        let slopes = arena.tiles(in: [.mountain, .volcano])
        guard let top = slopes.map(\.y).min() else { return }
        state.lavaLine = top
        applyLava(&state)
        let center = arena.center
        let north = arena.allTiles.filter { $0.y < center.y && isPassable($0, state) }
        for index in state.tributes.indices where state.tributes[index].isAlive && !state.tributes[index].isAlly {
            guard state.tributes[index].position.y >= center.y, let refuge = state.rng.pick(north) else { continue }
            state.tributes[index].position = refuge
        }
    }

    /// The lava rises one row overnight.
    func raiseLava(_ state: inout GameState) {
        guard let line = state.lavaLine else { return }
        state.lavaLine = max(1, line - 1)
        applyLava(&state)
        state.addLog("Overnight the lava crept another stretch north. The safe ground keeps shrinking.", .danger)
    }

    private func applyLava(_ state: inout GameState) {
        guard let line = state.lavaLine else { return }
        for tile in arena(state).allTiles where tile.y >= line {
            state.hazards[tile] = .lava
        }
        displaceFromBlockedTiles(&state)
    }

    /// Generated arenas: a stretch of ground near the edge splits open into a lava field for the rest of the Games.
    func spawnLavaField(_ state: inout GameState) {
        let arena = arena(state)
        let center = arena.center
        let reach = arena.allTiles.map { $0.distance(to: center) }.max() ?? 0
        let here = state.player.tribute.position
        let edge = arena.allTiles.filter { $0.distance(to: center) >= reach - 2 && $0.distance(to: here) >= 2 }
        guard let origin = state.rng.pick(edge) else { return }
        var field: Set<Coord> = [origin]
        var frontier = [origin]
        let size = state.rng.int(5...8)
        while field.count < size, let tile = frontier.popLast() {
            for neighbor in state.rng.shuffled(tile.neighbors) where field.count < size {
                guard arena.contains(neighbor), neighbor.distance(to: center) >= reach - 3, !field.contains(neighbor) else { continue }
                field.insert(neighbor)
                frontier.insert(neighbor, at: 0)
            }
        }
        for tile in field { state.hazards[tile] = .lava }
        displaceFromBlockedTiles(&state)
        state.addLog("To the \(compass(from: here, to: origin)), the ground splits open and lava wells up, swallowing a stretch of the arena.", .danger)
    }

    /// Anyone standing on a tile that just became impassable is driven off it, or dies trying.
    func displaceFromBlockedTiles(_ state: inout GameState) {
        let here = state.player.tribute.position
        if let hazard = state.hazards[here], hazard.isImpassable, let safe = nearestPassable(to: here, state) {
            relocatePlayer(to: safe, &state)
            damagePlayer(hazard == .lava ? 15 : 10, cause: hazard == .lava ? "the lava" : "the fire", &state)
            state.addLog(hazard == .lava
                ? "The ground under you turns to glowing slag. You scramble north with your boots smoking."
                : "Burning branches crash down around you. You stagger clear, scorched.", .danger)
        }
        for index in state.tributes.indices where state.tributes[index].isAlive && !state.tributes[index].isAlly {
            let position = state.tributes[index].position
            guard let hazard = state.hazards[position], hazard.isImpassable else { continue }
            if state.rng.chance(0.35) || nearestPassable(to: position, state) == nil {
                markDead(state.tributes[index].id, cause: hazard == .lava ? "the lava" : "the fire", &state)
            } else if let safe = nearestPassable(to: position, state) {
                state.tributes[index].position = safe
            }
        }
    }

    func nearestPassable(to coord: Coord, _ state: GameState) -> Coord? {
        let arena = arena(state)
        return arena.allTiles
            .filter { isPassable($0, state) }
            .min { ($0.distance(to: coord), $0.distance(to: arena.refuge)) < ($1.distance(to: coord), $1.distance(to: arena.refuge)) }
    }

    // MARK: - Standing in danger

    /// Hurts or confronts the player for standing on a hazard tile. Returns true if something happened.
    func applyTileHazard(_ state: inout GameState) -> Bool {
        let here = state.player.tribute.position
        switch state.hazards[here] {
        case .mutts:
            let mutt = arena(state).herdMutt
            guard let event = content.events.first(where: { $0.kind == .herd && $0.mutt == mutt }) else { return false }
            fire(event, &state)
            return true
        case .fire:
            damagePlayer(15, cause: "the fire", &state)
            state.addLog("Flames roar around you. Your clothes are smoldering. Get out!", .danger)
            return true
        case .flood:
            let floats = hasItem(tagged: "float", state)
            damagePlayer(floats ? 3 : 6, cause: "the rising water", &state)
            state.addLog(floats
                ? "The waves slap at you as you float. The cold is sapping your strength."
                : "The waves batter you as you swim. Your arms are giving out.", .danger)
            return false
        case .lava, .ash, nil:
            return false
        }
    }

    /// Extra chance an AI tribute dies this turn because of the tile it's on.
    func hazardDeathChance(at coord: Coord, _ state: GameState) -> Double {
        switch state.hazards[coord] {
        case .mutts: 0.3
        case .fire: 0.45
        case .flood: 0.15
        default: 0
        }
    }

    func hazardCause(at coord: Coord, _ state: GameState) -> String {
        switch state.hazards[coord] {
        case .mutts: content.mutts[arena(state).herdMutt]?.plural.lowercased() ?? "the mutts"
        case .fire: "the fire"
        case .flood: "drowning"
        default: "the arena"
        }
    }

    // MARK: - Force field

    func forceFieldDirections(at coord: Coord, _ state: GameState) -> [Direction] {
        let arena = arena(state)
        return Direction.allCases.filter { !arena.contains(coord.moved($0)) }
    }

    func announceHum(_ state: inout GameState) {
        let directions = forceFieldDirections(at: state.player.tribute.position, state).map(\.rawValue)
        guard !directions.isEmpty else { return }
        let list = directions.count == 1
            ? directions[0]
            : directions.dropLast().joined(separator: ", ") + " and " + directions.last!
        state.addLog("You hear an electric humming sound coming from the \(list).", .system)
    }
}
