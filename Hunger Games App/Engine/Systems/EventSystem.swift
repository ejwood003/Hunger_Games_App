import Foundation

extension GameEngine {
    func eligibleEvents(kind: EventKind, zone: Zone?, _ state: GameState, forced: Bool = false) -> [EventDef] {
        content.events.filter { event in
            event.kind == kind
                && event.applies(to: state.arena)
                && (event.forced ?? false) == forced
                && (zone == nil || event.zones == nil || event.zones!.contains(zone!))
                && !(event.once == true && state.firedEvents.contains(event.id))
                && state.day >= (event.minDay ?? 1)
                && meets(event.requires, state)
        }
    }

    // MARK: - Firing

    func fire(_ event: EventDef, _ state: inout GameState) {
        state.firedEvents.insert(event.id)
        if let global = event.global {
            if let announce = global.announce { state.addLog(announce, .system) }
            if let flag = global.flag {
                state.flags.insert(flag)
                switch flag {
                case "eruption": erupt(&state)
                case "lavaField": spawnLavaField(&state)
                default: break
                }
            }
            if let deaths = global.npcDeaths, deaths > 0 {
                killRandomNPCs(deaths, cause: global.cause ?? event.causeOfDeath, creditPlayer: false, &state)
            }
            if global.flag == "eruption", let line = state.lavaLine,
               state.player.tribute.position.y < line - 2 {
                return
            }
            if let zones = global.zones {
                let zone = arena(state).zone(at: state.player.tribute.position)
                guard let zone, zones.contains(zone) else { return }
            }
        }
        let choices = event.choices ?? []
        if choices.isEmpty {
            if event.global?.announce != event.text { state.addLog(event.text) }
            return
        }
        state.addLog("\(event.title). \(event.text)")
        state.phase = .event(event.id)
    }

    func fireDueSetpiece(_ state: inout GameState) -> Bool {
        let due = content.events.first { event in
            event.kind == .setpiece && event.applies(to: state.arena)
                && !state.firedEvents.contains(event.id)
                && (state.day > (event.day ?? 1) || (state.day == (event.day ?? 1) && state.turn >= (event.turn ?? 0)))
                && meets(event.requires, state)
        }
        if let due {
            fire(due, &state)
            return true
        }
        let scheduled = state.schedule.first { entry in
            !state.firedEvents.contains(entry.eventID)
                && (state.day > entry.day || (state.day == entry.day && state.turn >= entry.turn))
        }
        guard let scheduled, let event = content.event(scheduled.eventID) else { return false }
        fire(event, &state)
        return true
    }

    func relocatePlayer(to destination: Coord, _ state: inout GameState) {
        state.player.tribute.position = destination
        for ally in state.allies {
            if let index = state.index(of: ally.id) { state.tributes[index].position = destination }
        }
        state.player.visited.insert(destination)
        state.player.revealed.insert(destination)
    }

    func checkBoredom(_ state: inout GameState) -> Bool {
        guard state.stillTurns >= 6 || state.turnsSinceEncounter >= 10 else { return false }
        state.stillTurns = 0
        state.turnsSinceEncounter = 0
        let zone = arena(state).zone(at: state.player.tribute.position)
        guard let event = state.rng.weightedPick(eligibleEvents(kind: .gamemaker, zone: zone, state), weight: { $0.weight ?? 1 }) else {
            return false
        }
        state.addLog("The Gamemakers have decided things are getting dull.", .system)
        pullNearestHostile(toward: state.player.tribute.position, &state)
        fire(event, &state)
        return true
    }

    // MARK: - Clock (75th)

    func activeClockHours(_ state: GameState) -> [Int] {
        [state.hour, state.hour + 1].map { $0 % 12 == 0 ? 12 : $0 % 12 }
    }

    func fireClockHazard(_ state: inout GameState) -> Bool {
        guard state.arena == .games75 else { return false }
        let arena = arena(state)
        let here = state.player.tribute.position
        guard let zone = arena.zone(at: here), [.beach, .jungle, .lightningTree].contains(zone),
              let hour = arena.clockHour(at: here), activeClockHours(state).contains(hour) else { return false }
        if hour == Self.beastHour { return fireBeast(&state) }
        let key = "clock-\(state.day)-\(state.turn)"
        guard !state.firedEvents.contains(key),
              let event = content.events.first(where: { $0.kind == .clock && $0.hour == hour && $0.applies(to: .games75) }) else {
            return false
        }
        state.firedEvents.insert(key)
        state.clockHazardsSeen += 1
        if state.clockHazardsSeen >= 2 && !state.flags.contains("clockUnderstood")
            && roll(Check(stat: .intelligence, difficulty: 11), &state).success {
            state.flags.insert("clockUnderstood")
            state.addLog("Tick, tock. The horrors move around the arena hour by hour, wedge by wedge. It's a clock!", .success)
            hintAtChest(&state)
        }
        fire(event, &state)
        return true
    }

    // MARK: - Choices

    func eventOptions(_ id: String, _ state: GameState) -> [ChoiceOption] {
        guard let event = content.event(id), let choices = event.choices, !choices.isEmpty else {
            return [ChoiceOption(title: "Continue", action: .eventChoice(-1))]
        }
        return choices.enumerated().map { index, choice in
            let met = meets(choice.requires, state)
            var detail: [String] = []
            if let req = choice.requires { detail.append(requirementLabel(req)) }
            if let check = choice.check { detail.append(checkLabel(check)) }
            return ChoiceOption(
                title: choice.text,
                detail: detail.isEmpty ? nil : detail.joined(separator: " · "),
                enabled: met,
                action: .eventChoice(index)
            )
        }
    }

    func resolveEventChoice(_ index: Int, _ state: inout GameState) {
        guard case .event(let id) = state.phase else { return }
        state.phase = .exploring
        guard let event = content.event(id), let choices = event.choices, choices.indices.contains(index) else { return }
        let choice = choices[index]
        guard meets(choice.requires, state) else {
            state.phase = .event(id)
            return
        }
        state.addLog("› \(choice.text)", .system)
        var outcome = choice.success
        if let check = choice.check, !roll(check, &state).success {
            outcome = choice.failure ?? Outcome(text: "It doesn't work.")
        }
        apply(outcome, cause: event.causeOfDeath, &state)
    }

    func apply(_ outcome: Outcome, cause: String = "the arena", _ state: inout GameState) {
        let good = (outcome.health ?? 0) >= 0 && outcome.status == nil && outcome.mutt == nil && outcome.ambush != true
        state.addLog(outcome.text, good ? .narration : .danger)
        if let health = outcome.health {
            if health < 0 { damagePlayer(-health, cause: cause, &state) } else { healPlayer(health, &state) }
        }
        if let hunger = outcome.hunger { state.player.hunger = min(100, max(0, state.player.hunger + hunger)) }
        if let thirst = outcome.thirst { state.player.thirst = min(100, max(0, state.player.thirst + thirst)) }
        if let tag = outcome.consumeTag { removeFirst(tagged: tag, &state) }
        for item in outcome.items ?? [] { grantItem(item, &state) }
        if let favor = outcome.sponsor { addFavor(favor, &state) }
        if outcome.cure == true { state.player.statuses.removeAll() }
        if let status = outcome.status { addStatus(status, turns: outcome.statusTurns ?? 3, &state) }
        if let flag = outcome.flag, state.flags.insert(flag).inserted, flag == "clockUnderstood" {
            hintAtChest(&state)
        }
        if outcome.reveal == true { revealAround(state.player.tribute.position, radius: 2, &state) }
        if let kills = outcome.killNearby, kills > 0 {
            killRandomNPCs(kills, cause: "\(state.player.tribute.name)'s trap", creditPlayer: true, &state)
        }
        if outcome.flee == true {
            relocatePlayer(to: randomNeighbor(of: state.player.tribute.position, &state), &state)
        }
        if outcome.towardCenter == true {
            let refuge = arena(state).refuge
            let here = state.player.tribute.position
            if let step = here.neighbors.filter({ isPassable($0, state) }).min(by: { $0.distance(to: refuge) < $1.distance(to: refuge) }),
               step.distance(to: refuge) < here.distance(to: refuge) {
                relocatePlayer(to: step, &state)
            }
        }
        guard state.player.tribute.health > 0 else { return }
        if let muttID = outcome.mutt, let mutt = content.mutts[muttID] {
            startMuttCombat(mutt, &state)
        } else if outcome.ambush == true {
            startAmbush(&state)
        }
    }
}
