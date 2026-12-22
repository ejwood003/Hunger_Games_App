import Foundation

extension GameEngine {
    static let playerID = "player"

    /// Arena seeds stay under six base-36 characters so they're easy to share.
    static let arenaSeedSpace: UInt64 = 2_176_782_336

    func newGame(_ config: SetupConfig, seed: UInt64) -> GameState {
        var config = config
        var rng = SeededRNG(seed: seed)
        var generated: (arena: ArenaDef, schedule: [ScheduledEvent])?
        if config.arena == .generated {
            let arenaSeed = config.arenaSeed ?? (seed % Self.arenaSeedSpace)
            config.arenaSeed = arenaSeed
            generated = ArenaGenerator.generate(seed: arenaSeed)
        }
        let arena = generated?.arena ?? content.arena(config.arena)
        let start = arena.center
        let rivalBoost = config.arena.victorBonus + config.difficulty.rivalBonus
        var usedNames = Set<String>()
        var tributes: [Tribute] = []

        let playerBuild = content.build(config.buildID) ?? content.builds(for: config.district)[0]
        let playerStats = playerBuild.stats.boosted(by: config.arena.victorBonus)
        let playerName = config.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Tribute" : config.name
        usedNames.insert(playerName)
        let playerTribute = Tribute(
            id: Self.playerID, name: playerName, district: config.district, gender: config.gender,
            buildID: playerBuild.id, stats: playerStats, proficiencies: playerBuild.proficiencies,
            health: Tribute.maxHealth(for: playerStats, isPlayer: true),
            maxHealth: Tribute.maxHealth(for: playerStats, isPlayer: true),
            position: start, fate: 1, isCanon: false, metPlayer: true
        )

        let canon = content.canon[config.arena] ?? []
        canon.compactMap(\.name).forEach { usedNames.insert($0) }
        func randomName(_ gender: Gender) -> String {
            let pool = (gender == .female ? content.names.female : content.names.male).filter { !usedNames.contains($0) }
            let name = rng.pick(pool) ?? "Tribute \(tributes.count + 1)"
            usedNames.insert(name)
            return name
        }
        func randomAge(_ range: AgeRange?) -> Int {
            let range = range ?? .reapingAge
            return rng.int(range.low...range.high)
        }

        for district in District.all {
            for gender in Gender.allCases {
                var queue = canon.filter { $0.district == district && $0.gender == gender }
                if district == config.district && gender == config.gender {
                    let replaced = queue.firstIndex { $0.id == config.replacedTributeID } ?? (queue.isEmpty ? nil : 0)
                    if let replaced { queue.remove(at: replaced) }
                }
                let isPlayerSlot = district == config.district && gender == config.gender
                let slots = config.arena.tributesPerSlot - (isPlayerSlot ? 1 : 0)
                for slot in 0..<slots {
                    let canonDef = queue.isEmpty ? nil : queue.removeFirst()
                    if let def = canonDef, let build = content.build(def.buildID) {
                        let stats = build.stats.boosted(by: rivalBoost)
                        var tribute = Tribute(
                            id: def.id, name: def.name ?? randomName(gender), district: district, gender: gender, buildID: build.id,
                            stats: stats, proficiencies: build.proficiencies,
                            health: Tribute.maxHealth(for: stats), maxHealth: Tribute.maxHealth(for: stats),
                            position: start, weaponID: def.weapon, fate: def.fate, isCanon: def.name != nil
                        )
                        tribute.gives = def.gives ?? []
                        tribute.revealsClock = def.revealsClock ?? false
                        tribute.age = randomAge(def.age)
                        tributes.append(tribute)
                    } else {
                        let builds = content.builds(for: district)
                        guard let build = rng.pick(builds) else { continue }
                        let stats = build.stats.boosted(by: rivalBoost)
                        let baseFate = District.isCareer(district) ? 0.6 : 0.35
                        var tribute = Tribute(
                            id: "d\(district)-\(gender.rawValue)-\(slot)", name: randomName(gender), district: district, gender: gender,
                            buildID: build.id, stats: stats, proficiencies: build.proficiencies,
                            health: Tribute.maxHealth(for: stats), maxHealth: Tribute.maxHealth(for: stats),
                            position: start, fate: baseFate + rng.double(-0.1...0.15), isCanon: false
                        )
                        tribute.age = randomAge(nil)
                        tributes.append(tribute)
                    }
                }
            }
        }

        var player = PlayerState(tribute: playerTribute)
        player.tribute.age = config.arena.isVictorField ? rng.int(20...45) : rng.int(12...18)
        player.sponsorFavor = playerStats[.charisma] * 3
        player.visited = [start]

        var state = GameState(
            config: config, rng: rng, player: player, tributes: tributes,
            anchor: start, totalTributes: tributes.count + 1
        )
        state.customArena = generated?.arena
        state.schedule = generated?.schedule ?? []
        for itemID in arena.startingOutfit {
            _ = grantItem(itemID, &state, silent: true)
        }
        revealAround(start, radius: 1, &state)
        state.mentorOptions = rollMentors(config, &state.rng)
        stockCornucopia(&state)
        if config.arena == .games75 { hideChests(&state) }

        if config.startMode == .reaping {
            state.day = 0
            enterPrelude(.reaping, &state)
        } else {
            beginBloodbath(&state)
        }
        return state
    }

    /// Canon arenas use the books' pairings. Generated arenas draw two victors from the district's pool, except District 12.
    func rollMentors(_ config: SetupConfig, _ rng: inout SeededRNG) -> [String] {
        if config.arena.isCanon {
            return content.canonMentors(config.arena, district: config.district).map(\.name)
        }
        if config.district == 12 { return ["Haymitch Abernathy"] }
        return rng.shuffled(content.mentorPool(district: config.district)).prefix(2).map(\.name)
    }

    /// Four pieces of Beast Armor, each in its own chest somewhere in the jungle.
    func hideChests(_ state: inout GameState) {
        let jungle = state.rng.shuffled(arena(state).tiles(in: [.jungle]))
        let pieces = ["beast_helm", "beast_chestplate", "beast_gauntlets", "beast_greaves"]
        for (tile, piece) in zip(jungle, pieces) { state.chests[tile] = piece }
        state.beastHealth = content.mutts["the_beast"]?.health
    }
}
