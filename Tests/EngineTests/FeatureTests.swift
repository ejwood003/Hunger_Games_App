import Foundation
import Testing
@testable import HungerGamesCore

@MainActor
struct FeatureTests {
    let engine = TestSupport.engine

    // MARK: - Mercy

    @Test func beatenTributesWaitOnMercy() throws {
        var state = TestSupport.exploringGame(TestSupport.config(.games74, district: 12))
        let rival = try #require(state.rivals.first { $0.district != 12 })
        engine.startCombat(enemyTributes: [rival.id], canFlee: false, &state)
        guard case .combat(var combat) = state.phase else { Issue.record("No combat"); return }
        let index = try #require(combat.combatants.firstIndex { $0.id == rival.id })
        combat.combatants[index].health = 1
        state.phase = .combat(combat)
        state.player.tribute.stats[.agility] = 10
        var tries = 0
        while case .combat(let current) = state.phase, current.pendingMercy.isEmpty, tries < 30 {
            tries += 1
            engine.perform(.combat(.attack(rival.id)), on: &state)
        }
        let options = engine.options(for: state).map(\.action)
        #expect(options == [.combat(.spare(rival.id)), .combat(.finish(rival.id))])

        var spared = state
        engine.perform(.combat(.spare(rival.id)), on: &spared)
        #expect(spared.tribute(rival.id)?.isAlive == true)
        #expect(spared.tribute(rival.id)?.spared == true)

        var finished = state
        engine.perform(.combat(.finish(rival.id)), on: &finished)
        #expect(finished.tribute(rival.id)?.isAlive == false)
        #expect(finished.player.tribute.kills == state.player.tribute.kills + 1)
    }

    // MARK: - The Beast

    @Test func theBeastShrugsOffOrdinaryWeapons() {
        var state = TestSupport.exploringGame(TestSupport.config(.games75, district: 4))
        let beast = engine.beastMutt!
        engine.startCombat(enemyTributes: [], mutt: beast, muttCount: 1, canFlee: false, &state)
        for _ in 0..<5 {
            guard case .combat = state.phase else { break }
            engine.perform(.combat(.attack("\(beast.id)-0")), on: &state)
        }
        #expect(state.beastHealth == beast.health)
        #expect(!engine.options(for: state).contains { $0.action == .combat(.flee) })
    }

    @Test func beastSlayerOddsRiseWithArmor() {
        let pieces = ["beast_helm", "beast_chestplate", "beast_gauntlets", "beast_greaves"]
        var rates: [Double] = []
        for armor in 0...4 {
            var wins = 0
            let runs = 300
            for seed in 1...UInt64(runs) {
                let district = Int(seed % 12) + 1
                var state = TestSupport.exploringGame(
                    TestSupport.config(.games75, district: district, build: Int(seed % 3)), seed: seed)
                state.player.tribute.health = state.player.tribute.maxHealth
                for index in state.tributes.indices { state.tributes[index].isAlly = false }
                engine.grantItem("beast_slayer", &state, silent: true)
                if let sword = state.player.inventory.first(where: { $0.defID == "beast_slayer" }) {
                    state.player.equippedWeapon = sword.id
                }
                for piece in pieces.prefix(armor) {
                    state.player.inventory.append(InventoryItem(defID: piece))
                }
                let beast = engine.beastMutt!
                engine.startCombat(enemyTributes: [], mutt: beast, muttCount: 1, canFlee: false, &state)
                var steps = 0
                while case .combat = state.phase, steps < 200 {
                    steps += 1
                    engine.perform(.combat(.attack("\(beast.id)-0")), on: &state)
                }
                if state.phase == .gameOver(.victory(.beastSlayer)) { wins += 1 }
            }
            rates.append(Double(wins) / Double(runs))
        }
        print("Beast-Slayer win rate by armor pieces:", rates.map { String(format: "%.0f%%", $0 * 100) })
        #expect(zip(rates, rates.dropFirst()).allSatisfy { $0 <= $1 + 0.03 })
        #expect((0.03...0.2).contains(rates[0]))
        #expect(rates[4] >= 0.85)
    }

    @Test func chestsHideFourArmorPiecesInTheJungle() {
        let state = engine.newGame(TestSupport.config(.games75, district: 4), seed: 5)
        #expect(state.chests.count == 4)
        let arena = engine.arena(state)
        #expect(state.chests.keys.allSatisfy { arena.zone(at: $0) == .jungle })
        #expect(state.cornucopiaStock.filter { $0 == "old_sword" }.count == 1)
    }

    // MARK: - Cornucopia

    @Test func careersGuardTheCornucopiaAfterTheBloodbath() {
        let state = TestSupport.exploringGame(TestSupport.config(.games74, district: 12))
        #expect(state.cornucopiaGuards.count == 2)
        let center = engine.arena(state).center
        #expect(state.cornucopiaGuards.allSatisfy { state.tribute($0)?.position == center && state.tribute($0)?.isCareer == true })
    }

    @Test func theOldSwordIsTheBeastSlayer() {
        var state = TestSupport.exploringGame(TestSupport.config(.games75, district: 4))
        state.cornucopiaGuards = []
        state.player.tribute.position = engine.arena(state).center
        state.phase = .cornucopia(CornucopiaVisit())
        #expect(engine.options(for: state).contains { $0.title == "Take the Old Sword" })
        engine.perform(.cornucopia(.take("old_sword")), on: &state)
        #expect(state.player.inventory.contains { $0.defID == "beast_slayer" })
        #expect(!state.cornucopiaStock.contains("old_sword"))
    }

    // MARK: - Poison Paradise

    @Test func charcoalSavesYouFromPoisonedWater() {
        var state = TestSupport.exploringGame(TestSupport.config(.games50, district: 12))
        state.player.inventory.removeAll { ["charcoal", "iodine"].contains($0.defID) }
        engine.grantItem("charcoal", &state, silent: true)
        engine.poisoned(cause: "a poisoned stream", &state)
        #expect(state.player.tribute.health > 0)
        #expect(!engine.hasItem(tagged: "charcoal", state))
        engine.poisoned(cause: "a poisoned stream", &state)
        #expect(state.player.tribute.health == 0)
    }

    @Test func poisonParadiseForbidsNightForaging() {
        var state = TestSupport.exploringGame(TestSupport.config(.games50))
        state.phase = .night(NightState(fallen: []))
        #expect(!engine.options(for: state).contains { $0.action == .night(.forage) })
    }

    @Test func poisonParadisePacksCarryCharcoal() {
        var state = engine.newGame(TestSupport.config(.games50, district: 7), seed: 11)
        engine.perform(.bloodbath(.grabNearby), on: &state)
        #expect(state.player.inventory.contains { $0.defID == "charcoal" })
    }

    // MARK: - Crafting and the aftermath

    @Test func onlySkilledHandsCraftByDay() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74))
        state.player.tribute.stats[.craftsmanship] = 5
        #expect(!engine.options(for: state).contains { if case .craft = $0.action { true } else { false } })
        state.player.tribute.stats[.craftsmanship] = 6
        engine.grantItem("rope", &state, silent: true)
        #expect(engine.options(for: state).contains { if case .craft = $0.action { true } else { false } })
        let turn = state.turn
        engine.perform(.craft(.trap, success: true), on: &state)
        #expect(state.turn == turn + 1 || state.day > 1)
        #expect(!state.traps.isEmpty)
    }

    @Test func theGamesGoOnAfterYouFall() {
        var state = TestSupport.exploringGame(TestSupport.config(.games74))
        let day = state.day
        state.player.tribute.health = 0
        engine.settle(&state)
        let aftermath = state.aftermath
        #expect(aftermath?.victorID != nil)
        #expect(state.livingNPCs.count == 1)
        #expect(state.day == day)
        #expect((aftermath?.laterDeaths.count ?? 0) > 0)
    }
}
