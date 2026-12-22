import Foundation
import Testing
@testable import HungerGamesCore

@MainActor
struct ContentTests {
    let content = TestSupport.content

    @Test func everyDistrictHasThreeBalancedBuilds() {
        #expect(content.builds.count == 36)
        for district in District.all {
            let builds = content.builds(for: district)
            #expect(builds.count == 3, "District \(district) has \(builds.count) builds")
            for build in builds {
                #expect(build.stats.total == 55, "\(build.id) spends \(build.stats.total) points")
                for stat in StatKind.allCases {
                    #expect((1...10).contains(build.stats[stat]), "\(build.id) \(stat) out of range")
                }
                #expect((2...3).contains(build.proficiencies.count), "\(build.id) has \(build.proficiencies.count) proficiencies")
            }
        }
        #expect(Set(content.builds.map(\.id)).count == content.builds.count)
    }

    @Test func everyReferencedItemExists() {
        var referenced: Set<String> = [
            "backpack_small", "backpack_large", "crackers", "water_flask", "improvised_spear", "cooked_rabbit",
            "roots", "berries", "groosling_egg", "medkit", "bandages", "bread", "dried_beef", "spile",
        ]
        for arena in content.arenas.values {
            referenced.formUnion(arena.startingOutfit)
            referenced.formUnion(arena.cornucopiaLoot)
        }
        for tributes in content.canon.values {
            for tribute in tributes {
                if let weapon = tribute.weapon { referenced.insert(weapon) }
                referenced.formUnion(tribute.gives ?? [])
            }
        }
        for event in content.events {
            for choice in event.choices ?? [] {
                referenced.formUnion(choice.success.items ?? [])
                referenced.formUnion(choice.failure?.items ?? [])
            }
        }
        for skill in Skill.allCases where skill.isWeapon && skill != .unarmed {
            #expect(content.signatureWeapon(for: skill) != nil, "No signature weapon for \(skill)")
        }
        for id in referenced {
            #expect(content.item(id) != nil, "Missing item \(id)")
        }
    }

    @Test func eventReferencesAreValid() {
        #expect(Set(content.events.map(\.id)).count == content.events.count, "Duplicate event IDs")
        for event in content.events {
            for choice in event.choices ?? [] {
                for outcome in [choice.success] + (choice.failure.map { [$0] } ?? []) {
                    if let mutt = outcome.mutt { #expect(content.mutts[mutt] != nil, "\(event.id) references \(mutt)") }
                }
            }
        }
        for arena in content.arenas.values {
            #expect(content.mutts[arena.herdMutt] != nil)
        }
    }

    @Test func canonTributesReferenceRealBuildsAndUniqueSlots() {
        for (arena, tributes) in content.canon {
            for tribute in tributes {
                #expect(content.build(tribute.buildID) != nil, "\(tribute.id) uses unknown build")
            }
            for district in District.all {
                for gender in Gender.allCases {
                    let count = tributes.filter { $0.district == district && $0.gender == gender }.count
                    #expect(count <= arena.tributesPerSlot, "\(arena) D\(district) \(gender) has \(count) canon tributes")
                }
            }
        }
    }

    @Test func arenasAreFullyConnected() {
        for arena in content.arenas.values {
            let zone = arena.zone(at: arena.center)
            #expect(zone == .cornucopia || zone == .island, "\(arena.id) center is \(String(describing: zone))")
            var seen: Set<Coord> = [arena.center]
            var frontier = [arena.center]
            while let next = frontier.popLast() {
                for neighbor in next.neighbors where arena.contains(neighbor) && !seen.contains(neighbor) {
                    seen.insert(neighbor)
                    frontier.append(neighbor)
                }
            }
            #expect(seen.count == arena.allTiles.count, "\(arena.id) has unreachable tiles")
        }
    }

    @Test func arenaSizesMatchTheDesign() {
        let sizes = content.arenas.mapValues(\.allTiles.count)
        if let forest = sizes[.games74], let meadow = sizes[.games50] { #expect(forest > meadow) }
        if let forest = sizes[.games74], let clock = sizes[.games75] { #expect(forest > clock) }
        #expect(ArenaID.games50.sizeLabel == ArenaID.games75.sizeLabel)
    }

    @Test func everyEndgameMuttHasAHerdEvent() {
        #expect(content.availableArenas == ArenaID.allCases)
        let mutts = content.arenas.values.filter { $0.endgameStyle == .mutts }.map(\.herdMutt) + ArenaGenerator.endgameMutts
        for mutt in mutts {
            #expect(content.mutts[mutt] != nil, "\(mutt) is not a mutt")
            #expect(content.events.contains { $0.kind == .herd && $0.mutt == mutt }, "\(mutt) has no herd event")
        }
    }

    @Test func gimmicksExistForGeneratedArenas() {
        for id in ArenaGenerator.gimmicks {
            let event = content.event(id)
            #expect(event?.kind == .gimmick, "\(id) missing")
        }
    }

    @Test func generatedArenasAreConnectedAndLarge() {
        for seed in 1...UInt64(60) {
            let (arena, schedule) = ArenaGenerator.generate(seed: seed)
            #expect(arena.zone(at: arena.center) == .cornucopia)
            #expect((105...169).contains(arena.allTiles.count), "Seed \(seed) has \(arena.allTiles.count) tiles")
            #expect((2...3).contains(schedule.count))
            var seen: Set<Coord> = [arena.center]
            var frontier = [arena.center]
            while let next = frontier.popLast() {
                for neighbor in next.neighbors where arena.contains(neighbor) && !seen.contains(neighbor) {
                    seen.insert(neighbor)
                    frontier.append(neighbor)
                }
            }
            #expect(seen.count == arena.allTiles.count, "Seed \(seed) has unreachable tiles")
        }
    }

    @Test func seedCodesRoundTrip() {
        for seed: UInt64 in [1, 42, 2_176_782_335] {
            #expect(ArenaGenerator.seed(from: ArenaGenerator.code(for: seed)) == seed)
        }
    }

    @Test func everyClockHourHasAHazard() {
        let hours = Set(content.events.filter { $0.kind == .clock }.compactMap(\.hour))
        #expect(hours == Set(1...12).subtracting([GameEngine.beastHour]))
        #expect(content.mutts[GameEngine.beastID] != nil)
    }
}
