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
        canon.forEach { usedNames.insert($0.name) }

        for district in District.all {
            for gender in Gender.allCases {
                var queue = canon.filter { $0.district == district && $0.gender == gender }
                for slot in 0..<config.arena.tributesPerSlot {
                    let isPlayerSlot = district == config.district && gender == config.gender && slot == 0
                    let canonDef = queue.isEmpty ? nil : queue.removeFirst()
                    if isPlayerSlot { continue }
                    if let def = canonDef, let build = content.build(def.buildID) {
                        let stats = build.stats.boosted(by: rivalBoost)
                        var tribute = Tribute(
                            id: def.id, name: def.name, district: district, gender: gender, buildID: build.id,
                            stats: stats, proficiencies: build.proficiencies,
                            health: Tribute.maxHealth(for: stats), maxHealth: Tribute.maxHealth(for: stats),
                            position: start, weaponID: def.weapon, fate: def.fate, isCanon: true
                        )
                        tribute.gives = def.gives ?? []
                        tribute.revealsClock = def.revealsClock ?? false
                        tributes.append(tribute)
                    } else {
                        let builds = content.builds(for: district)
                        guard let build = rng.pick(builds) else { continue }
                        let pool = (gender == .female ? content.names.female : content.names.male).filter { !usedNames.contains($0) }
                        let name = rng.pick(pool) ?? "Tribute \(district)-\(tributes.count)"
                        usedNames.insert(name)
                        let stats = build.stats.boosted(by: rivalBoost)
                        let baseFate = District.isCareer(district) ? 0.6 : 0.35
                        tributes.append(Tribute(
                            id: "d\(district)-\(gender.rawValue)-\(slot)", name: name, district: district, gender: gender,
                            buildID: build.id, stats: stats, proficiencies: build.proficiencies,
                            health: Tribute.maxHealth(for: stats), maxHealth: Tribute.maxHealth(for: stats),
                            position: start, fate: baseFate + rng.double(-0.1...0.15), isCanon: false
                        ))
                    }
                }
            }
        }

        var player = PlayerState(tribute: playerTribute)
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

        if config.startMode == .reaping {
            state.day = 0
            enterPrelude(.reaping, &state)
        } else {
            beginBloodbath(&state)
        }
        return state
    }
}
