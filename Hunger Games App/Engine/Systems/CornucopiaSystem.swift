import Foundation

/// The golden horn after the bloodbath: a finite pile of supplies, two Career guards, and a rising chance of company.
extension GameEngine {
    static let guardThreshold = 9
    static let cornucopiaEncounterStep = 0.15

    // MARK: - Stock

    func stockCornucopia(_ state: inout GameState) {
        var stock: [String] = []
        for id in arena(state).cornucopiaLoot {
            let copies: Int = switch content.item(id)?.category {
            case .food, .water: 3
            case .medicine: 2
            default: 1
            }
            stock += Array(repeating: id, count: copies)
        }
        if state.arena == .games50 {
            stock += Array(repeating: "charcoal", count: 4) + ["water_flask", "water_flask", "bread"]
        }
        if state.arena == .games75 { stock.append("old_sword") }
        state.cornucopiaStock = stock
    }

    /// Takes one copy of an item out of the pile, if it's there.
    @discardableResult
    func takeFromStock(_ id: String, _ state: inout GameState) -> Bool {
        guard let index = state.cornucopiaStock.firstIndex(of: id) else { return false }
        state.cornucopiaStock.remove(at: index)
        return true
    }

    /// The bloodbath strips the pile. The Old Sword is too plain for anyone to bother with.
    func lootCornucopiaInBloodbath(_ state: inout GameState) {
        let takeable = state.cornucopiaStock.indices.filter { state.cornucopiaStock[$0] != "old_sword" }
        let taken = Set(state.rng.shuffled(takeable).prefix(takeable.count * 2 / 5))
        state.cornucopiaStock = state.cornucopiaStock.enumerated().filter { !taken.contains($0.offset) }.map(\.element)
    }

    /// Tributes passing the horn help themselves now and then.
    func scavengeCornucopia(_ state: inout GameState) {
        let center = arena(state).center
        let visitors = state.livingNPCs.filter { !$0.isAlly && $0.position == center && !state.cornucopiaGuards.contains($0.id) }
        for _ in visitors where state.rng.chance(0.25) {
            let takeable = state.cornucopiaStock.indices.filter { state.cornucopiaStock[$0] != "old_sword" }
            guard let index = state.rng.pick(takeable) else { return }
            state.cornucopiaStock.remove(at: index)
        }
    }

    // MARK: - Guards

    /// Keeps two Careers posted at the horn while nine or more tributes live.
    func refreshGuards(_ state: inout GameState) {
        guard state.aliveCount >= Self.guardThreshold, !state.herding else {
            state.cornucopiaGuards = []
            return
        }
        let chasing = Set(state.pursuit?.tributeIDs ?? [])
        let current = state
        state.cornucopiaGuards.removeAll { id in
            guard let tribute = current.tribute(id) else { return true }
            return !tribute.isAlive || tribute.isAlly
        }
        let candidates = state.livingNPCs.filter {
            $0.isCareer && !$0.isAlly && !state.cornucopiaGuards.contains($0.id)
                && !chasing.contains($0.id) && state.hunters[$0.id] == nil
        }
        for career in state.rng.shuffled(candidates) where state.cornucopiaGuards.count < 2 {
            state.cornucopiaGuards.append(career.id)
        }
        let center = arena(state).center
        for id in state.cornucopiaGuards {
            if let index = state.index(of: id) { state.tributes[index].position = center }
        }
    }

    func isGuard(_ id: String, _ state: GameState) -> Bool { state.cornucopiaGuards.contains(id) }

    /// Guards who would stop the player: none if the player runs with the Careers.
    func hostileGuards(_ state: GameState) -> [Tribute] {
        state.cornucopiaGuards.compactMap { state.tribute($0) }.filter { $0.isAlive && !isFriendlyToPlayer($0, state) }
    }

    // MARK: - Options

    func cornucopiaEntryOptions(_ state: GameState) -> [ChoiceOption] {
        guard state.player.tribute.position == arena(state).center else { return [] }
        let guards = hostileGuards(state)
        if guards.isEmpty {
            return [ChoiceOption(title: "Enter the Cornucopia", detail: stockSummary(state), action: .cornucopia(.enter))]
        }
        let names = groupDescription(guards)
        return [
            ChoiceOption(title: "Sneak into the Cornucopia", detail: "Stealth · \(names) stand guard", action: .cornucopia(.sneakIn)),
            ChoiceOption(title: "Fight the guards", detail: names, action: .cornucopia(.fightGuards)),
        ]
    }

    private func stockSummary(_ state: GameState) -> String {
        state.cornucopiaStock.isEmpty ? "Picked clean" : "\(state.cornucopiaStock.count) things left in the pile"
    }

    func cornucopiaOptions(_ visit: CornucopiaVisit, _ state: GameState) -> [ChoiceOption] {
        var seen: [String] = []
        for id in state.cornucopiaStock where !seen.contains(id) { seen.append(id) }
        let room = carryCapacity(state) - currentWeight(state)
        var options = seen.compactMap { id -> ChoiceOption? in
            guard let def = content.item(id) else { return nil }
            let count = state.cornucopiaStock.filter { $0 == id }.count
            let fits = def.carryBonus != nil || def.weight <= room
            let detail = [count > 1 ? "\(count) left" : nil, String(format: "%.1f kg", def.weight), fits ? nil : "too heavy"]
                .compactMap { $0 }.joined(separator: " · ")
            return ChoiceOption(title: "Take the \(def.name)", detail: detail, enabled: fits, action: .cornucopia(.take(id)))
        }
        options.append(ChoiceOption(title: "Leave the Cornucopia", detail: "The longer you stay, the likelier company", action: .cornucopia(.leave)))
        return options
    }

    // MARK: - Resolution

    func resolveCornucopia(_ action: CornucopiaAction, _ state: inout GameState) {
        switch action {
        case .enter:
            guard case .exploring = state.phase, hostileGuards(state).isEmpty,
                  state.player.tribute.position == arena(state).center else { return }
            state.addLog("You slip into the mouth of the golden horn. Crates, packs, and weapons lie in the shadows, picked over but not empty.")
            advanceTime(&state)
            state.phase = .cornucopia(CornucopiaVisit())
            leaveIfNightfall(&state)

        case .sneakIn:
            guard case .exploring = state.phase else { return }
            let guards = hostileGuards(state)
            if roll(Check(stat: .stealth, difficulty: 12), &state).success {
                state.addLog("You wait until \(groupDescription(guards)) look the other way, then slide into the horn on your belly.", .success)
                advanceTime(&state)
                state.phase = .cornucopia(CornucopiaVisit())
                leaveIfNightfall(&state)
            } else {
                state.addLog("Gravel shifts under your hand. \(groupDescription(guards)) spin around!", .danger)
                startCombat(enemyTributes: guards.map(\.id), enemyFirstStrike: true, &state)
            }

        case .fightGuards:
            guard case .exploring = state.phase else { return }
            let guards = hostileGuards(state)
            state.addLog("You walk straight at the Cornucopia's guards. \(groupDescription(guards)) grin and raise their weapons.", .danger)
            startCombat(enemyTributes: guards.map(\.id), &state)

        case .take(let id):
            guard case .cornucopia(var visit) = state.phase, state.cornucopiaStock.contains(id) else { return }
            if id == "old_sword" {
                guard grantItem("beast_slayer", &state, silent: true) else { return }
                takeFromStock(id, &state)
                state.addLog("You drag a plain, heavy sword out from under the tarps. When you wipe the grime off the blade, letters appear along it: BEAST-SLAYER.", .success)
            } else {
                guard grantItem(id, &state) else { return }
                takeFromStock(id, &state)
            }
            visit.taken += 1
            state.phase = .cornucopia(visit)
            rollCornucopiaCompany(visit, &state)

        case .leave:
            guard case .cornucopia = state.phase else { return }
            state.addLog("You slip back out into the open.")
            state.phase = .exploring
        }
    }

    /// Night falls on whoever's still rummaging; they're back outside for it.
    private func leaveIfNightfall(_ state: inout GameState) {
        if state.turn >= GameState.turnsPerDay, case .cornucopia = state.phase {
            state.addLog("The light is failing. You slip back out of the horn.")
            state.phase = .exploring
        }
    }

    private func rollCornucopiaCompany(_ visit: CornucopiaVisit, _ state: inout GameState) {
        let chance = Self.cornucopiaEncounterStep * Double(visit.taken) * state.config.difficulty.encounterMultiplier
        guard state.rng.chance(chance) else { return }
        let center = arena(state).center
        let others = state.livingNPCs.filter { !$0.isAlly && !isGuard($0.id, state) }
        guard let visitor = others.min(by: { $0.position.distance(to: center) < $1.position.distance(to: center) }),
              let index = state.index(of: visitor.id) else { return }
        state.tributes[index].position = center
        state.addLog("Footsteps on the metal. Someone else has come to the Cornucopia.", .danger)
        state.phase = .exploring
        beginEncounter([state.tributes[index]], &state)
    }
}
