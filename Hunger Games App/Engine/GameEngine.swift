import Foundation

enum BloodbathChoice: String, Hashable {
    case runIn, grabNearby, flee, joinCareers
    /// The countdown ran out before the player chose.
    case freeze
}

enum EncounterAction: String, Hashable {
    case ambush, attack, proposeAlliance, slipAway, backAway
}

enum CombatAction: Hashable {
    case attack(String)
    case defend
    case flee
    case useItem(UUID)
    case parley
    /// After beating a tribute down: let them go, or finish them.
    case spare(String)
    case finish(String)
}

enum CornucopiaAction: Hashable {
    case enter, sneakIn, fightGuards, take(String), leave
}

enum NightAction: String, Hashable, CaseIterable {
    case sleep, watch, craftSnare, craftShelter, craftSpear, forage
}

enum FinaleAction: String, Hashable {
    case fight, berries, lureToEdge, walkAway
}

enum PlayerAction: Hashable {
    case move(Direction)
    case search, drink, rest, rigWire
    /// The crafting meter's result comes from the mini-game.
    case craft(CraftRecipe, success: Bool)
    case cornucopia(CornucopiaAction)
    case prelude(Int)
    case bloodbath(BloodbathChoice)
    case eventChoice(Int)
    case encounter(EncounterAction)
    case combat(CombatAction)
    case night(NightAction)
    case finale(FinaleAction)
    // Free actions from the sidebar; they don't spend a turn.
    case useItem(UUID)
    case equip(UUID)
    case unequip(UUID)
    case drop(UUID)
    case shareFood(String)
}

struct ChoiceOption: Identifiable, Hashable {
    let title: String
    var detail: String? = nil
    var enabled = true
    let action: PlayerAction

    var id: String { "\(title)|\(action)" }
}

/// All game rules. Pure Swift with no UI dependencies; every mutation goes through `perform`.
struct GameEngine {
    let content: GameContent

    func arena(_ state: GameState) -> ArenaDef { state.customArena ?? content.arena(state.arena) }

    /// True if a tile is inside the arena and not blocked by lava or ash.
    func isPassable(_ coord: Coord, _ state: GameState) -> Bool {
        arena(state).contains(coord) && state.hazards[coord]?.isImpassable != true
    }

    // MARK: - Dispatch

    func perform(_ action: PlayerAction, on state: inout GameState) {
        guard !state.isOver else { return }
        if case .prelude(let stage) = state.phase, performInTraining(action, stage, &state) {
            settle(&state)
            return
        }
        switch action {
        case .move(let direction): if case .exploring = state.phase { move(direction, &state) }
        case .search: if case .exploring = state.phase { search(&state) }
        case .drink: if case .exploring = state.phase { drink(&state) }
        case .rest: if case .exploring = state.phase { rest(&state) }
        case .rigWire: if case .exploring = state.phase { rigWire(&state) }
        case .craft(let recipe, let success): if case .exploring = state.phase { craft(recipe, success: success, &state) }
        case .cornucopia(let choice): resolveCornucopia(choice, &state)
        case .prelude(let index): resolvePrelude(index, &state)
        case .bloodbath(let choice): resolveBloodbath(choice, &state)
        case .eventChoice(let index): resolveEventChoice(index, &state)
        case .encounter(let choice): resolveEncounter(choice, &state)
        case .combat(let choice): resolveCombat(choice, &state)
        case .night(let choice): resolveNight(choice, &state)
        case .finale(let choice): resolveFinale(choice, &state)
        case .useItem(let id): useItem(id, &state)
        case .equip(let id): equip(id, &state)
        case .unequip(let id): unequip(id, &state)
        case .drop(let id): drop(id, &state)
        case .shareFood(let allyID): shareFood(with: allyID, &state)
        }
        settle(&state)
    }

    /// Choices for the current phase. Sidebar inventory actions are separate (see `inventoryActions`).
    func options(for state: GameState) -> [ChoiceOption] {
        switch state.phase {
        case .prelude(let stage): preludeOptions(stage, state)
        case .bloodbath: bloodbathOptions(state)
        case .exploring: exploringOptions(state)
        case .event(let id): eventOptions(id, state)
        case .encounter(let encounter): encounterOptions(encounter, state)
        case .combat(let combat): combatOptions(combat, state)
        case .cornucopia(let visit): cornucopiaOptions(visit, state)
        case .night: nightOptions(state)
        case .finale(let finale): finaleOptions(finale, state)
        case .gameOver: []
        }
    }

    func exploringOptions(_ state: GameState) -> [ChoiceOption] {
        var options = Direction.allCases.map { ChoiceOption(title: $0.displayName, action: .move($0)) }
        options.append(ChoiceOption(title: "Search", detail: "Forage the area (Survival)", action: .search))
        options.append(ChoiceOption(title: "Drink", detail: drinkDetail(state), enabled: canDrink(state), action: .drink))
        options.append(ChoiceOption(title: "Rest", detail: "Recover a little health", action: .rest))
        if canCraft(state) {
            options.append(ChoiceOption(title: "Craft", detail: "Snares, traps, and spears (Craftsmanship)",
                                        enabled: CraftRecipe.arena.contains { canMake($0, state) },
                                        action: .craft(.practice, success: false)))
        }
        if canRigWire(state) {
            options.append(ChoiceOption(title: "Rig the wire to the lightning tree", detail: "Intelligence", action: .rigWire))
        }
        options += cornucopiaEntryOptions(state)
        return options
    }

    // MARK: - Settling

    /// Runs after every action: deaths, victory, finales, and nightfall.
    func settle(_ state: inout GameState) {
        if state.isOver { return }
        if !state.player.tribute.isAlive || state.player.tribute.health <= 0 {
            state.player.tribute.health = 0
            state.player.tribute.isAlive = false
            state.player.tribute.deathDay = state.day
            state.player.tribute.causeOfDeath = state.lastHarm
            let placement = state.livingNPCs.count + 1
            state.addLog("You have fallen to \(state.lastHarm). Your cannon sounds.", .cannon)
            state.signals.append(.death)
            state.phase = .gameOver(.death(cause: state.lastHarm, placement: placement))
            concludeGames(&state)
            return
        }
        if state.livingNPCs.isEmpty {
            declareVictory(.lastStanding, &state)
            return
        }
        guard case .exploring = state.phase else { return }
        checkEndgame(&state)
        guard case .exploring = state.phase else { return }
        if state.turn >= GameState.turnsPerDay {
            startNight(&state)
        }
    }

    func declareVictory(_ kind: VictoryKind, _ state: inout GameState) {
        let line: String
        switch kind {
        case .lastStanding:
            line = "Trumpets blare. \"Ladies and gentlemen, I present the victor of \(state.title)!\""
        case .berries:
            line = "\"Stop! Stop!\" Claudius Templesmith shouts. \"Ladies and gentlemen, I present the victors of \(state.title)!\""
        case .forceField:
            line = "The axe sails back over the edge and finds its mark. The Capitol is stunned, and furious, at the trick."
        case .arenaBreak:
            line = "Lightning races down the wire and the sky shatters. A hovercraft's claw closes around you. The Games are over, and the rebellion has begun."
        case .beastSlayer:
            line = "You have slain the Beast, the Capitol respects your strength and has elected you new President of Panem."
        }
        state.addLog(line, .success)
        state.signals.append(.victory)
        state.phase = .gameOver(.victory(kind))
    }
}
