import Foundation
import Testing
@testable import HungerGamesCore

@MainActor
struct StatsTests {
    @Test func boostSpreadsAcrossLowestStats() {
        let stats = Stats([.strength: 10, .agility: 2, .endurance: 2])
        let boosted = stats.boosted(by: 5)
        #expect(boosted.total == stats.total + 5)
        #expect(boosted[.strength] == 10)
    }

    @Test func statsClampToRange() {
        var stats = Stats()
        stats[.charisma] = 14
        #expect(stats[.charisma] == 10)
        stats[.charisma] = -3
        #expect(stats[.charisma] == 1)
    }

    @Test func statsRoundTripThroughJSON() throws {
        let stats = Stats([.strength: 7, .willpower: 4])
        let data = try JSONEncoder().encode(stats)
        #expect(try JSONDecoder().decode(Stats.self, from: data) == stats)
    }

    @Test func rngIsDeterministic() {
        var a = SeededRNG(seed: 42)
        var b = SeededRNG(seed: 42)
        #expect((0..<20).map { _ in a.d10() } == (0..<20).map { _ in b.d10() })
    }
}
