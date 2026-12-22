import Foundation
import Testing
@testable import HungerGamesCore

@MainActor
struct EngineTests {
    let engine = TestSupport.engine

    @Test(arguments: [(ArenaID.games74, 24), (.games50, 48), (.games75, 24)])
    func rosterSizeMatchesTheGames(arena: ArenaID, expected: Int) {
        guard TestSupport.content.arenas[arena] != nil else { return }
        let state = engine.newGame(TestSupport.config(arena), seed: 1)
        #expect(state.totalTributes == expected)
        #expect(state.tributes.count == expected - 1)
    }

    @Test func playerReplacesTheirCanonSlot() {
        let state = engine.newGame(TestSupport.config(.games74, district: 12, gender: .female), seed: 1)
        #expect(!state.tributes.contains { $0.id == "katniss" })
        #expect(state.tributes.contains { $0.id == "peeta" })
        #expect(state.tributes.contains { $0.id == "cato" })
    }

    @Test func playerStartsInArenaOutfit() {
        let state = engine.newGame(TestSupport.config(.games74), seed: 1)
        #expect(state.player.clothing[.body] != nil)
        #expect(engine.clothingTotal(\.warmth, state) >= 4)
    }

    @Test func bloodbathKillsSomeTributesAndStartsDayOne() {
        let state = TestSupport.exploringGame(TestSupport.config())
        #expect(state.livingNPCs.count < state.tributes.count)
        #expect(state.day == 1)
        #expect(state.player.tribute.position != engine.arena(state).center)
    }

    @Test func walkingIntoTheForceFieldHurtsAndBlocks() {
        var state = TestSupport.exploringGame(TestSupport.config())
        let arena = engine.arena(state)
        let edge = arena.allTiles.first { tile in Direction.allCases.contains { !arena.contains(tile.moved($0)) } }!
        let outward = Direction.allCases.first { !arena.contains(edge.moved($0)) }!
        state.player.tribute.position = edge
        state.tributes.indices.forEach { state.tributes[$0].position = arena.center }
        let health = state.player.tribute.health
        engine.perform(.move(outward), on: &state)
        #expect(state.player.tribute.position == edge)
        #expect(state.player.tribute.health < health)
        #expect(state.player.knownEdges.contains(edge.moved(outward)))
    }

    @Test func nightFallsAfterSixTurns() {
        var state = TestSupport.exploringGame(TestSupport.config())
        state.tributes.indices.forEach { state.tributes[$0].isAlive = $0 < 3 }
        state.tributes.indices.forEach { state.tributes[$0].position = Coord(x: 0, y: 5) }
        var guardSteps = 0
        while guardSteps < 100 && !state.isOver {
            if case .night = state.phase { break }
            guardSteps += 1
            switch state.phase {
            case .exploring: engine.perform(.rest, on: &state)
            default:
                if let option = engine.options(for: state).first(where: \.enabled) {
                    engine.perform(option.action, on: &state)
                }
            }
        }
        if case .night = state.phase {
            engine.perform(.night(.watch), on: &state)
            #expect(state.day == 2)
        } else if !state.isOver {
            Issue.record("Expected night, got \(state.phase)")
        }
    }

    @Test func hungerAndThirstDrainEachTurn() {
        var state = TestSupport.exploringGame(TestSupport.config())
        let before = (state.player.hunger, state.player.thirst)
        engine.advanceTime(&state)
        #expect(state.player.hunger < before.0)
        #expect(state.player.thirst < before.1)
    }

    @Test func carryCapacityRejectsHeavyLoot() {
        var state = TestSupport.exploringGame(TestSupport.config())
        var granted = 0
        for _ in 0..<20 where engine.grantItem("mace", &state, silent: true) { granted += 1 }
        #expect(granted < 20)
        #expect(engine.currentWeight(state) <= engine.carryCapacity(state))
    }

    @Test func sameDistrictTributesAlwaysAlly() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 12, gender: .female))
        guard let peeta = state.index(of: "peeta") else { return }
        state.tributes[peeta].isAlive = true
        let encounter = EncounterState(tributeIDs: ["peeta"], playerSpottedFirst: true, hostile: false)
        state.phase = .encounter(encounter)
        engine.perform(.encounter(.proposeAlliance), on: &state)
        #expect(state.tributes[peeta].isAlly)
    }

    @Test func combatEndsWhenTheEnemyDies() {
        var state = TestSupport.exploringGame(TestSupport.config())
        guard let foe = state.livingNPCs.first(where: { !$0.isAlly && $0.district != 12 }), let index = state.index(of: foe.id) else { return }
        state.tributes[index].health = 1
        state.tributes[index].position = state.player.tribute.position
        engine.startCombat(enemyTributes: [foe.id], &state)
        var rounds = 0
        while case .combat(let combat) = state.phase, rounds < 50 {
            rounds += 1
            guard let target = combat.enemies.first else { break }
            engine.perform(.combat(.attack(target.id)), on: &state)
        }
        if case .combat = state.phase { Issue.record("Combat never ended") }
    }

    @Test func savesRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let saves = SaveManager(directory: directory)
        let state = TestSupport.exploringGame(TestSupport.config())
        try saves.save(state)
        #expect(try saves.load() == state)
        saves.delete()
        #expect(!saves.hasSave)
    }

    @Test func berriesEndingWithDistrictPartner() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 12, gender: .female))
        for index in state.tributes.indices where state.tributes[index].id != "peeta" {
            state.tributes[index].isAlive = false
        }
        guard let peeta = state.index(of: "peeta") else { Issue.record("No Peeta"); return }
        state.tributes[peeta].isAlive = true
        state.tributes[peeta].position = Coord(x: 0, y: 0)
        state.flags.insert("ruleChange")
        engine.grantItem("nightlock", &state, silent: true)
        state.turn = 0
        engine.settle(&state)
        guard case .finale(let finale) = state.phase else { Issue.record("Expected finale, got \(state.phase)"); return }
        #expect(finale.kind == .berries)
        engine.perform(.finale(.berries), on: &state)
        #expect(state.phase == .gameOver(.victory(.berries)))
    }

    @Test func forceFieldTrickEndsThe50th() {
        var victories = 0
        for seed in UInt64(1)...10 {
            var state = TestSupport.exploringGame(TestSupport.config(.games50, district: 12, gender: .male), seed: seed)
            #expect(!state.tributes.contains { $0.id == "haymitch50" })
            for (n, index) in state.tributes.indices.enumerated() { state.tributes[index].isAlive = n == 0 }
            state.player.tribute.stats[.agility] = 9
            state.flags.insert("forcefieldTrick")
            state.turn = 0
            engine.settle(&state)
            guard case .finale(let finale) = state.phase else { Issue.record("Expected finale, got \(state.phase)"); return }
            #expect(finale.kind == .forceField)
            engine.perform(.finale(.lureToEdge), on: &state)
            if state.phase == .gameOver(.victory(.forceField)) { victories += 1 }
        }
        #expect(victories >= 5)
    }

    @Test func cliffEventTeachesTheForceFieldTrick() throws {
        var state = TestSupport.exploringGame(TestSupport.config(.games50))
        state.player.tribute.stats[.intelligence] = 10
        let cliff = try #require(TestSupport.content.event("e50_cliff"))
        engine.fire(cliff, &state)
        engine.perform(.eventChoice(0), on: &state)
        #expect(state.flags.contains("forcefieldTrick"))
    }

    @Test func wiringTheLightningTreeBreaksThe75th() throws {
        var state = TestSupport.exploringGame(TestSupport.config(.games75, district: 3))
        let arena = engine.arena(state)
        let tree = try #require(arena.tiles(in: [.lightningTree]).first)
        #expect(arena.clockHour(at: tree) == 12)
        #expect(!engine.canRigWire(state))

        state.player.tribute.position = tree
        state.player.tribute.stats[.intelligence] = 10
        engine.grantItem("wire_coil", &state, silent: true)
        state.flags.insert("clockUnderstood")
        state.phase = .exploring
        #expect(engine.options(for: state).contains { $0.action == .rigWire })
        engine.perform(.rigWire, on: &state)
        #expect(state.phase == .gameOver(.victory(.arenaBreak)))
    }

    @Test func victorsGetTheQuellBonus() {
        let state = engine.newGame(TestSupport.config(.games75, district: 12), seed: 3)
        let build = TestSupport.content.build(state.player.tribute.buildID)!
        #expect(state.player.tribute.stats.total == build.stats.total + ArenaID.games75.victorBonus)
        #expect(state.tributes.contains { $0.id == "beetee" })
    }

    @Test func lastTributeStandingWins() {
        var state = TestSupport.exploringGame(TestSupport.config())
        state.tributes.indices.forEach { state.tributes[$0].isAlive = false }
        engine.settle(&state)
        #expect(state.phase == .gameOver(.victory(.lastStanding)))
    }

    @Test func herdingStartsAtFourTributes() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 3))
        for (n, index) in state.tributes.indices.enumerated() { state.tributes[index].isAlive = n < 3 }
        engine.settle(&state)
        #expect(state.herding)
    }

    @Test func endgameStartsOnDayNine() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 3))
        state.day = 9
        engine.settle(&state)
        #expect(state.herding)
    }

    // MARK: - Rosters

    @Test func the50thHasItsCanonCareers() {
        let state = engine.newGame(TestSupport.config(.games50, district: 12), seed: 1)
        let ids = Set(state.tributes.map(\.id))
        #expect(ids.isSuperset(of: ["silka", "panache", "maritte"]))
        #expect(!state.tributes.contains { $0.name == "Lucretia Gold" || $0.name == "Marius Stone" })
    }

    @Test func generatedArenasHave24TributesAndReplayFromTheirSeed() {
        var config = TestSupport.config(.generated)
        let first = engine.newGame(config, seed: 11)
        #expect(first.totalTributes == 24)
        #expect(first.customArena != nil)
        config.arenaSeed = first.config.arenaSeed
        let replay = engine.newGame(config, seed: 999)
        #expect(replay.customArena == first.customArena)
        #expect(replay.schedule == first.schedule)
    }

    // MARK: - Map and force field

    @Test func edgeTilesHumWithTheForceFieldDirection() {
        var state = TestSupport.exploringGame(TestSupport.config())
        let arena = engine.arena(state)
        let edge = arena.allTiles.first { tile in
            Direction.allCases.contains { !arena.contains(tile.moved($0)) }
                && Direction.allCases.contains { arena.contains(tile.moved($0)) }
        }!
        let back = Direction.allCases.first { arena.contains(edge.moved($0)) }!
        state.tributes.indices.forEach { state.tributes[$0].isAlive = $0 < 4; state.tributes[$0].position = arena.center }
        state.player.tribute.position = edge.moved(back)
        let opposite: Direction = switch back {
        case .north: .south
        case .south: .north
        case .east: .west
        case .west: .east
        }
        engine.perform(.move(opposite), on: &state)
        let hum = state.log.last { $0.text.hasPrefix("You hear an electric humming sound coming from the") }
        #expect(hum != nil)
        let expected = engine.forceFieldDirections(at: edge, state).map(\.rawValue)
        for direction in expected { #expect(hum?.text.contains(direction) == true) }
    }

    // MARK: - Bloodbath countdown

    @Test func freezingOnThePlateStillGetsYouOut() {
        let engine = engine
        var state = engine.newGame(TestSupport.config(), seed: 5)
        engine.perform(.bloodbath(.freeze), on: &state)
        #expect(state.day == 1)
        #expect(state.player.tribute.position != engine.arena(state).center)
    }

    // MARK: - Pursuit

    @Test func fleeingTributesGiveChaseAndCatchYouIfYouStop() {
        var caught = 0
        for seed in UInt64(1)...20 {
            var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 3), seed: seed)
            guard let foe = state.livingNPCs.first(where: { !$0.isAlly && $0.isCareer }) else { continue }
            let index = state.index(of: foe.id)!
            state.tributes[index].position = state.player.tribute.position
            state.player.tribute.stats[.agility] = 10
            engine.startCombat(enemyTributes: [foe.id], &state)
            for _ in 0..<10 {
                guard case .combat = state.phase else { break }
                engine.perform(.combat(.flee), on: &state)
            }
            guard state.phase == .exploring, state.pursuit != nil else { continue }
            #expect(state.log.contains { $0.text.contains("right behind you") })
            engine.perform(.rest, on: &state)
            if case .combat = state.phase { caught += 1 }
        }
        #expect(caught > 0)
    }

    // MARK: - Endgame hazards

    @Test func wolvesOverrunEverythingButTheCornucopia() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 3))
        engine.startEndgame(&state)
        for _ in 0..<20 { engine.advanceHazards(&state) }
        let arena = engine.arena(state)
        #expect(state.hazards[arena.center] == nil)
        #expect(arena.allTiles.filter { $0 != arena.center }.allSatisfy { state.hazards[$0] == .mutts })
    }

    @Test func standingAmongTheWolvesForcesAChoice() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 3))
        state.hazards[state.player.tribute.position] = .mutts
        engine.resolveTile(moved: false, &state)
        #expect(state.phase == .event("herd_wolf_mutts"))
    }

    @Test func theVolcanoEruptsOnDayFourAndTheLavaRises() {
        var state = TestSupport.exploringGame(TestSupport.config(.games50, district: 3))
        let arena = engine.arena(state)
        state.player.tribute.position = Coord(x: 4, y: 3)
        state.day = 4
        state.turn = 2
        let volcano = TestSupport.content.event("s50_volcano")!
        #expect(volcano.day == 4)
        engine.fire(volcano, &state)
        #expect(state.lavaLine == 10)
        #expect(arena.tiles(in: [.mountain, .volcano]).allSatisfy { state.hazards[$0] == .lava })
        #expect(!state.livingNPCs.contains { $0.position.y >= arena.center.y && !$0.isAlly })

        state.player.tribute.position = Coord(x: 4, y: 9)
        state.phase = .exploring
        let turn = state.turn
        engine.perform(.move(.south), on: &state)
        #expect(state.player.tribute.position == Coord(x: 4, y: 9))
        #expect(state.turn == turn)
        #expect(state.log.last?.text == "The slopes are rivers of lava.")

        for _ in 5...11 { engine.raiseLava(&state) }
        #expect(state.lavaLine == 3)
        #expect(arena.allTiles.filter { $0.y < 3 }.allSatisfy { engine.isPassable($0, state) })
        #expect(arena.allTiles.filter { $0.y >= 3 }.allSatisfy { !engine.isPassable($0, state) })
        #expect(arena.refuge.y == 0)
    }

    @Test func lightningBurnsTheJungleAndClosesTheWireWindow() throws {
        var state = TestSupport.exploringGame(TestSupport.config(.games75, district: 3))
        let arena = engine.arena(state)
        let tree = try #require(arena.tiles(in: [.lightningTree]).first)
        state.player.tribute.position = arena.center
        engine.startEndgame(&state)
        #expect(state.hazards[tree] == .fire)

        state.player.tribute.position = tree
        engine.grantItem("wire_coil", &state, silent: true)
        state.flags.insert("clockUnderstood")
        #expect(engine.canRigWire(state))

        state.player.tribute.position = arena.center
        engine.advanceHazards(&state)
        #expect(state.hazards[tree] == .ash)
        state.player.tribute.position = tree
        #expect(!engine.canRigWire(state))

        for _ in 0..<20 { engine.advanceHazards(&state) }
        #expect(arena.tiles(in: [.jungle]).allSatisfy { state.hazards[$0] == .ash || state.hazards[$0] == .flood })
        #expect(state.hazards[arena.center] == nil)
        #expect(arena.tiles(in: [.beach]).allSatisfy { state.hazards[$0] == .flood })
    }

    // MARK: - Reaping mode

    @Test func reapingModePlaysThroughToTheBloodbath() {
        var state = engine.newGame(TestSupport.config(.games74, district: 11, startMode: .reaping), seed: 4)
        #expect(state.phase == .prelude(.reaping))
        #expect(state.day == 0)
        let statsBefore = state.player.tribute.stats.total
        var rng = SeededRNG(seed: 1)
        var steps = 0
        while isPrelude(state.phase) || isPracticeBout(state.phase), steps < 200 {
            steps += 1
            guard let action = TestSupport.sensibleAction(engine, state, &rng) else { break }
            engine.perform(action, on: &state)
        }
        #expect(state.phase == .bloodbath)
        #expect(state.day == 1)
        #expect(state.mentor == "Chaff" || state.mentor == "Seeder")
        #expect(state.training == nil)
        #expect(state.trainingScore.map { (1...12).contains($0) } == true)
        // Mentor perk plus Survival and Crafting days; Weapons raises a skill instead.
        #expect(state.player.tribute.stats.total - statsBefore <= 3)
    }

    private func isPrelude(_ phase: Phase) -> Bool {
        if case .prelude = phase { return true }
        return false
    }

    private func isPracticeBout(_ phase: Phase) -> Bool {
        if case .combat(let combat) = phase { return combat.practice }
        return false
    }

    @Test func mentorPathTrainsSurvivalCraftingThenWeapons() {
        var state = engine.newGame(TestSupport.config(.games74, district: 12, startMode: .reaping), seed: 9)
        #expect(state.mentorOptions == ["Haymitch Abernathy"])
        var rng = SeededRNG(seed: 2)
        var stations: [TrainingStation] = []
        var sawMercy = false
        var steps = 0
        while state.phase != .bloodbath, steps < 300 {
            steps += 1
            if case .prelude(.station(_, let station)) = state.phase, stations.last != station { stations.append(station) }
            if case .combat(let combat) = state.phase, !combat.pendingMercy.isEmpty { sawMercy = true }
            guard let action = TestSupport.sensibleAction(engine, state, &rng) else { break }
            engine.perform(action, on: &state)
        }
        #expect(stations == [.survival, .crafting, .weapons])
        #expect(sawMercy)
        #expect(state.phase == .bloodbath)
    }

    @Test func buttonsStayGreyUntilTaught() {
        var state = engine.newGame(TestSupport.config(.games74, startMode: .reaping), seed: 3)
        state.training = TrainingState(path: .own)
        state.phase = .prelude(.training(day: 1))
        #expect(!engine.isTaught(.drink, state))
        state.training?.position = TrainingStation.survival.coord
        engine.perform(.prelude(0), on: &state)
        #expect(state.phase == .prelude(.station(day: 1, .survival)))
        engine.perform(.drink, on: &state)
        #expect(engine.isTaught(.drink, state))
        #expect(state.phase == .prelude(.training(day: 2)))
        #expect(!engine.isStationOpen(.survival, day: 2, state))
    }
}
