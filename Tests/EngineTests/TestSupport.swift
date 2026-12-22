import Foundation
@testable import HungerGamesCore

@MainActor
enum TestSupport {
    static let content: GameContent = {
        do {
            return try ContentLoader.load()
        } catch {
            fatalError("Content failed to load: \(error)")
        }
    }()

    static var engine: GameEngine { GameEngine(content: content) }

    static func config(_ arena: ArenaID = .games74, district: Int = 12, gender: Gender = .female, build: Int = 0,
                       difficulty: Difficulty = .career, startMode: StartMode = .games) -> SetupConfig {
        SetupConfig(arena: arena, district: district, gender: gender, name: "Tester",
                    buildID: content.builds(for: district)[build].id, difficulty: difficulty, startMode: startMode)
    }

    /// A fresh game that has already passed the bloodbath by fleeing.
    static func exploringGame(_ config: SetupConfig, seed: UInt64 = 7) -> GameState {
        let engine = engine
        var state = engine.newGame(config, seed: seed)
        engine.perform(.bloodbath(.flee), on: &state)
        return state
    }

    /// Plays with simple sensible heuristics, as a stand-in for a reasonable human, to measure balance.
    static func playSensibly(_ config: SetupConfig, seed: UInt64, maxSteps: Int = 5000) -> GameState {
        let engine = engine
        var state = engine.newGame(config, seed: seed)
        var rng = SeededRNG(seed: seed &+ 99)
        var steps = 0
        while !state.isOver && steps < maxSteps {
            steps += 1
            if let action = sensibleAction(engine, state, &rng) {
                engine.perform(action, on: &state)
            } else {
                break
            }
            state.signals = []
        }
        return state
    }

    static func sensibleAction(_ engine: GameEngine, _ state: GameState, _ rng: inout SeededRNG) -> PlayerAction? {
        let options = engine.options(for: state).filter(\.enabled)
        let player = state.player
        let health = Double(player.tribute.health) / Double(player.tribute.maxHealth)
        let rows = engine.inventoryRows(state)
        func has(_ action: PlayerAction) -> Bool { options.contains { $0.action == action } }

        switch state.phase {
        case .exploring, .night:
            if health < 0.6, let med = rows.first(where: { $0.def.category == .medicine }) { return .useItem(med.item.id) }
            if player.hunger < 45, let food = rows.first(where: { $0.def.category == .food }) { return .useItem(food.item.id) }
            if player.thirst < 45, let water = rows.first(where: { $0.def.category == .water }) { return .useItem(water.item.id) }
            if player.has(.poisoned) || player.has(.bleeding),
               let cure = rows.first(where: { $0.def.cures == true }) { return .useItem(cure.item.id) }
        default: break
        }

        switch state.phase {
        case .prelude(.training(let day)):
            guard let training = state.training, training.path != nil else { return options.first?.action }
            if has(.prelude(0)) { return .prelude(0) }
            let target = TrainingStation.allCases.first { engine.isStationOpen($0, day: day, state) }?.coord ?? training.position
            let step = Direction.allCases
                .filter { TrainingState.contains(training.position.moved($0)) }
                .min { training.position.moved($0).distance(to: target) < training.position.moved($1).distance(to: target) }
            return step.map { .move($0) }
        case .prelude:
            return options.first?.action
        case .cornucopia(let visit):
            if has(.cornucopia(.take("old_sword"))) { return .cornucopia(.take("old_sword")) }
            if visit.taken < 2, let take = options.first(where: {
                if case .cornucopia(.take) = $0.action { return true } else { return false }
            }) { return take.action }
            return .cornucopia(.leave)
        case .bloodbath:
            return has(.bloodbath(.joinCareers)) ? .bloodbath(.joinCareers) : .bloodbath(.grabNearby)
        case .exploring:
            if has(.rigWire) { return .rigWire }
            if has(.cornucopia(.enter)) && !state.cornucopiaStock.isEmpty && rng.chance(0.5) { return .cornucopia(.enter) }
            let arena = engine.arena(state)
            let here = player.tribute.position
            let refuge = arena.refuge
            let moves = Direction.allCases.filter { engine.isPassable(here.moved($0), state) && state.hazards[here.moved($0)] != .fire }
            let nearLava = state.lavaLine.map { here.y >= $0 - 2 } ?? false
            let inDanger = state.hazards[here] != nil || nearLava
            if state.pursuit != nil, let away = rng.pick(moves) { return .move(away) }
            if !inDanger && engine.canDrink(state) && player.thirst < 75 { return .drink }
            if !inDanger && health < 0.45 { return .rest }
            if state.herding || inDanger {
                if let toward = moves.min(by: { here.moved($0).distance(to: refuge) < here.moved($1).distance(to: refuge) }),
                   here.distance(to: refuge) > 0 { return .move(toward) }
                return health < 0.6 ? .rest : .search
            }
            if player.hunger < 50 && rng.chance(0.5) { return .search }
            if player.thirst < 50, let water = moves.first(where: { arena.zone(at: here.moved($0))?.isWater == true && engine.arena(state).freshWater }) {
                return .move(water)
            }
            let fresh = moves.filter { !player.visited.contains(here.moved($0)) }
            if let pick = rng.pick(fresh.isEmpty ? moves : fresh) { return .move(pick) }
            return .search
        case .event:
            return (options.first { $0.detail?.contains("+") == true && !$0.title.hasPrefix("Turn") } ?? options.first)?.action
        case .encounter(let encounter):
            if let ally = options.first(where: { $0.action == .encounter(.proposeAlliance) }),
               ally.detail == "They'll trust you" || player.tribute.stats[.charisma] >= 7 { return ally.action }
            if encounter.playerSpottedFirst { return health > 0.6 ? .encounter(.ambush) : .encounter(.slipAway) }
            return has(.encounter(.proposeAlliance)) ? .encounter(.proposeAlliance) : .encounter(.backAway)
        case .combat(let combat):
            if let downed = combat.pendingMercy.first { return .combat(.finish(downed)) }
            if health < 0.35, let heal = rows.first(where: { $0.def.heal != nil }) { return .combat(.useItem(heal.item.id)) }
            if health < 0.25 && combat.canFlee { return .combat(.flee) }
            if let weakest = combat.enemies.min(by: { $0.health < $1.health }) { return .combat(.attack(weakest.id)) }
            return options.first?.action
        case .night:
            if health < 0.7 { return state.allies.isEmpty ? .night(.craftShelter) : .night(.sleep) }
            if engine.equippedWeapon(state) == nil { return .night(.craftSpear) }
            if player.hunger < 60 { return .night(.craftSnare) }
            return state.allies.isEmpty ? .night(.watch) : .night(.sleep)
        case .finale:
            for preferred in [PlayerAction.finale(.berries), .finale(.lureToEdge), .finale(.fight)] where has(preferred) {
                return preferred
            }
            return options.first?.action
        case .gameOver:
            return nil
        }
    }

    /// Plays random legal moves until the game ends. Returns the final state and number of actions taken.
    static func playRandomly(_ config: SetupConfig, seed: UInt64, maxSteps: Int = 5000) -> (GameState, Int) {
        let engine = engine
        var state = engine.newGame(config, seed: seed)
        var chooser = SeededRNG(seed: seed &* 31 &+ 1)
        var steps = 0
        while !state.isOver && steps < maxSteps {
            steps += 1
            if chooser.chance(0.15), state.player.tribute.health < state.player.tribute.maxHealth / 2 || state.player.hunger < 40 || state.player.thirst < 40,
               let consumable = engine.inventoryRows(state).first(where: { $0.def.isConsumable }) {
                engine.perform(.useItem(consumable.item.id), on: &state)
                continue
            }
            let options = engine.options(for: state).filter(\.enabled)
            guard let pick = chooser.pick(options) else { break }
            engine.perform(pick.action, on: &state)
            state.signals = []
        }
        return (state, steps)
    }
}
