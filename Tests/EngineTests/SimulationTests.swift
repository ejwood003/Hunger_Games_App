import Foundation
import Testing
@testable import HungerGamesCore

/// Plays many complete games with random choices to catch dead ends, crashes, and pacing problems.
@MainActor
struct SimulationTests {
    @Test(arguments: ArenaID.allCases)
    func randomGamesAlwaysFinish(arena: ArenaID) {
        guard TestSupport.content.availableArenas.contains(arena) else { return }
        var victories = 0
        var days: [Int] = []
        var endings: [String: Int] = [:]
        let runs = 120
        for seed in 1...UInt64(runs) {
            let district = Int(seed % 12) + 1
            let config = TestSupport.config(arena, district: district, gender: seed % 2 == 0 ? .male : .female,
                                            build: Int(seed % 3), difficulty: Difficulty.allCases[Int(seed % 3)])
            let (state, steps) = TestSupport.playRandomly(config, seed: seed)
            if !state.isOver {
                Issue.record("Seed \(seed) stuck after \(steps) steps on day \(state.day): \(String(describing: state.phase).prefix(60))")
            }
            if state.day > GameState.dayCap + 4 {
                Issue.record("Seed \(seed) ran \(state.day) days; rivals \(state.rivals.count) allies \(state.allies.count) flags \(state.flags.sorted())")
            }
            if case .gameOver(let ending) = state.phase {
                switch ending {
                case .victory(let kind):
                    victories += 1
                    endings[kind.rawValue, default: 0] += 1
                case .death(let cause, _):
                    endings["death: \(cause)", default: 0] += 1
                }
            }
            days.append(state.day)
        }
        let averageDays = Double(days.reduce(0, +)) / Double(days.count)
        print("[\(arena.rawValue)] random-play victories \(victories)/\(runs), avg day reached \(String(format: "%.1f", averageDays))")
        print("[\(arena.rawValue)] endings: \(endings.sorted { $0.value > $1.value }.prefix(10))")
    }

    @Test(arguments: ArenaID.allCases)
    func sensiblePlayersWinSometimes(arena: ArenaID) {
        guard TestSupport.content.availableArenas.contains(arena) else { return }
        let runs = 200
        var wins = 0
        var endings: [String: Int] = [:]
        var days = 0
        var byDifficulty: [Difficulty: (Int, Int)] = [:]
        for seed in 1...UInt64(runs) {
            let difficulty = Difficulty.allCases[Int(seed % 3)]
            let config = TestSupport.config(arena, district: Int(seed % 12) + 1, gender: seed % 2 == 0 ? .male : .female,
                                            build: Int((seed / 12) % 3), difficulty: difficulty,
                                            startMode: seed % 4 == 0 ? .reaping : .games)
            let state = TestSupport.playSensibly(config, seed: seed)
            if !state.isOver {
                let phase = String(describing: state.phase).prefix(60)
                Issue.record("Seed \(seed) stuck on day \(state.day): \(phase) rivals \(state.rivals.count) allies \(state.allies.count) flags \(state.flags.sorted()) hp \(state.player.tribute.health)")
            }
            if state.day > GameState.dayCap + 1 {
                Issue.record("Seed \(seed) went past day 11: day \(state.day), rivals \(state.rivals.count)")
            }
            days += state.day
            var record = byDifficulty[difficulty] ?? (0, 0)
            record.1 += 1
            if case .gameOver(let ending) = state.phase {
                switch ending {
                case .victory(let kind):
                    wins += 1
                    record.0 += 1
                    endings[kind.rawValue, default: 0] += 1
                case .death(let cause, _):
                    endings["death: \(cause)", default: 0] += 1
                }
            }
            byDifficulty[difficulty] = record
        }
        print("[\(arena.rawValue)] sensible-play wins \(wins)/\(runs), avg final day \(String(format: "%.1f", Double(days) / Double(runs)))")
        print("[\(arena.rawValue)] by difficulty: \(byDifficulty.map { "\($0.key.rawValue) \($0.value.0)/\($0.value.1)" }.sorted())")
        print("[\(arena.rawValue)] endings: \(endings.sorted { $0.value > $1.value }.prefix(12))")
        #expect(wins > runs / 20, "Sensible play almost never wins")
    }

    @Test func npcPacingEndsTheGamesWithinTheDayCap() {
        let engine = TestSupport.engine
        for seed in 1...UInt64(20) {
            var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 5), seed: seed)
            state.player.tribute.position = Coord(x: 0, y: 5)
            // Off-screen deaths should thin the field to the herding threshold; herding finishes the rest.
            while state.livingNPCs.count >= GameEngine.herdThreshold && state.day < 12 {
                for _ in 0..<GameState.turnsPerDay { engine.simulateTributes(&state); state.turn += 1 }
                state.turn = 0
                state.day += 1
            }
            #expect(state.day <= 9, "Seed \(seed): \(state.livingNPCs.count) NPCs still alive on day \(state.day)")
        }
    }
}
