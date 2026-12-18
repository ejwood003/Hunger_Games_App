import Foundation

/// Builds a random non-canon arena from a seed: an irregular blob of the existing terrain types,
/// one endgame mutt, and a few Gamemaker gimmicks scheduled through the Games.
enum ArenaGenerator {
    static let size = 13
    static let endgameMutts = ["wolf_mutts", "lizard_mutts", "monkey_mutts", "boar_mutts", "spider_mutts"]
    static let gimmicks = ["gx_firestorm", "gx_flood", "gx_freeze", "gx_fog", "gx_quake", "gx_lava", "gx_feast", "gx_rulechange"]

    private static let biomes: [(Character, Zone)] = [
        ("F", .forest), ("D", .deepForest), ("P", .plain), ("W", .field),
        ("R", .rocks), ("M", .meadow), ("J", .jungle),
    ]

    static func generate(seed: UInt64) -> (arena: ArenaDef, schedule: [ScheduledEvent]) {
        var rng = SeededRNG(seed: seed)
        let center = Coord(x: size / 2, y: size / 2)

        // An irregular outline: the radius wobbles smoothly around the compass.
        let samples = (0..<8).map { _ in rng.double(5.6...7.2) }
        func radius(at angle: Double) -> Double {
            let position = (angle + .pi) / (2 * .pi) * Double(samples.count)
            let i = Int(position) % samples.count
            let t = position - Double(Int(position))
            return samples[i] * (1 - t) + samples[(i + 1) % samples.count] * t
        }
        var inside = Set<Coord>()
        for y in 0..<size {
            for x in 0..<size {
                let dx = Double(x - center.x), dy = Double(y - center.y)
                if (dx * dx + dy * dy).squareRoot() <= radius(at: atan2(dy, dx)) {
                    inside.insert(Coord(x: x, y: y))
                }
            }
        }

        // Voronoi biomes from a handful of seeds.
        let tiles = Array(inside).sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        let palette = rng.shuffled(biomes)
        let seeds = (0..<5).map { index in (rng.pick(tiles) ?? center, palette[index % palette.count].0) }
        var grid = [[Character]](repeating: [Character](repeating: ".", count: size), count: size)
        for tile in tiles {
            let nearest = seeds.min { $0.0.distance(to: tile) < $1.0.distance(to: tile) }!
            grid[tile.y][tile.x] = nearest.1
        }
        for tile in tiles where tile.distance(to: center) == 1 {
            grid[tile.y][tile.x] = "P"
        }

        // A lake off-center, and a stream running from it toward the edge.
        let lakeSites = tiles.filter { (3...4).contains($0.distance(to: center)) }
        if let lake = rng.pick(lakeSites) {
            for tile in [lake] + rng.shuffled(lake.neighbors.filter { inside.contains($0) && $0.distance(to: center) > 2 }).prefix(2) {
                grid[tile.y][tile.x] = "L"
            }
            let away = Direction.allCases.max { lake.moved($0).distance(to: center) < lake.moved($1).distance(to: center) }!
            var cursor = lake.moved(away)
            while inside.contains(cursor) {
                if grid[cursor.y][cursor.x] != "L" { grid[cursor.y][cursor.x] = "S" }
                cursor = cursor.moved(away)
            }
        }
        grid[center.y][center.x] = "C"

        let canonYears: Set<Int> = [10, 74]
        let years = Array(1...99).filter { (year: Int) -> Bool in year % 25 != 0 && !canonYears.contains(year) }
        let year = rng.pick(years) ?? 61
        let herdMutt = rng.pick(endgameMutts) ?? "wolf_mutts"
        var legend = ["C": Zone.cornucopia, "L": .lake, "S": .stream]
        for (symbol, zone) in biomes { legend[String(symbol)] = zone }
        let dominant = biomes.max { a, b in
            tiles.filter { grid[$0.y][$0.x] == a.0 }.count < tiles.filter { grid[$0.y][$0.x] == b.0 }.count
        }!.1

        let arena = ArenaDef(
            id: .generated,
            name: "The \(dominant.displayName) Arena",
            summary: "An arena no one has seen before: \(summaryTerrain(grid, tiles)) around a golden Cornucopia, and a lake glinting off to one side. Something is waiting for the end of the Games.",
            rows: grid.map { String($0) },
            legend: legend,
            nightCold: rng.int(2...4),
            freshWater: true,
            startingOutfit: ["jacket_74", "boots_74"],
            cornucopiaLoot: [
                "bow", "spear", "sword", "throwing_knives", "knife", "axe", "mace", "net", "trident",
                "sleeping_bag", "medkit", "iodine", "bread", "dried_beef", "water_flask", "rope", "leather_vest",
            ],
            herdMutt: herdMutt,
            mentors: nil,
            endgame: .mutts,
            title: "The \(ordinal(year)) Hunger Games"
        )

        let picked = rng.shuffled(gimmicks).prefix(rng.int(2...3))
        let days = rng.shuffled(Array(2...8)).prefix(picked.count).sorted()
        let schedule = zip(picked, days).map { ScheduledEvent(eventID: $0, day: $1, turn: rng.int(1...4)) }
        return (arena, schedule)
    }

    private static func summaryTerrain(_ grid: [[Character]], _ tiles: [Coord]) -> String {
        let counts = biomes.map { biome in (biome.1, tiles.filter { grid[$0.y][$0.x] == biome.0 }.count) }
        let names = counts.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(3).map { $0.0.displayName.lowercased() }
        switch names.count {
        case 0: return "open ground"
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names.last!
        }
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }

    /// Short, typeable seed code shown on the ending screen.
    static func code(for seed: UInt64) -> String { String(seed, radix: 36).uppercased() }

    static func seed(from code: String) -> UInt64? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : UInt64(trimmed.lowercased(), radix: 36)
    }
}
