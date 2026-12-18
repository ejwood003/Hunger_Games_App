import Foundation

struct Coord: Codable, Hashable {
    var x: Int
    var y: Int

    func moved(_ direction: Direction) -> Coord {
        Coord(x: x + direction.dx, y: y + direction.dy)
    }

    func distance(to other: Coord) -> Int {
        abs(x - other.x) + abs(y - other.y)
    }

    var neighbors: [Coord] { Direction.allCases.map { moved($0) } }
}

enum Direction: String, Codable, CaseIterable, Identifiable {
    case north, south, east, west

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }

    var dx: Int {
        switch self {
        case .east: 1
        case .west: -1
        default: 0
        }
    }

    var dy: Int {
        switch self {
        case .south: 1
        case .north: -1
        default: 0
        }
    }
}

enum Zone: String, Codable, CaseIterable {
    case cornucopia, plain, forest, deepForest, lake, stream, field, rocks
    case meadow, mountain, volcano, cliff
    case island, water, beach, jungle, lightningTree, hedge

    var displayName: String {
        switch self {
        case .hedge: "Hedge Maze"
        case .deepForest: "Deep Forest"
        case .field: "Wheat Field"
        case .rocks: "Rocky Hills"
        case .water: "Saltwater"
        case .lightningTree: "Lightning Tree"
        case .island: "Cornucopia Island"
        default: rawValue.capitalized
        }
    }

    var isWater: Bool { self == .lake || self == .stream || self == .water }

    /// Deep water you must swim through.
    var requiresSwimming: Bool { self == .lake || self == .water }

    /// Added to stealth while standing here.
    var cover: Int {
        switch self {
        case .forest, .jungle, .field: 1
        case .deepForest, .rocks, .hedge: 2
        case .cornucopia, .plain, .meadow, .island, .water, .beach: -1
        default: 0
        }
    }

    /// Chance that entering the tile triggers a random event.
    var eventChance: Double {
        switch self {
        case .cornucopia, .island: 0.45
        case .plain, .meadow, .beach: 0.30
        case .forest, .jungle, .field, .stream: 0.35
        case .deepForest, .rocks, .mountain, .lightningTree: 0.40
        case .volcano, .cliff, .hedge: 0.5
        case .lake, .water: 0.25
        }
    }
}

enum ArenaID: String, Codable, CaseIterable, Identifiable {
    case games74, games50, games75, generated

    var id: String { rawValue }

    /// Canon Games number. Generated arenas roll their own number into `ArenaDef.title`.
    var number: Int {
        switch self {
        case .games74: 74
        case .games50: 50
        case .games75: 75
        case .generated: 0
        }
    }

    var title: String { self == .generated ? "A Non-Canon Hunger Games" : "The \(number)th Hunger Games" }

    var arenaName: String {
        switch self {
        case .games74: "The Forest"
        case .games50: "The Meadow"
        case .games75: "The Clock"
        case .generated: "Non-Canon Arena"
        }
    }

    var sizeLabel: String {
        switch self {
        case .games74: "Large"
        case .games50: "Medium"
        case .games75: "Small"
        case .generated: "Large"
        }
    }

    var isCanon: Bool { self != .generated }

    /// Suffix of this arena's content files, e.g. `events_74`.
    var contentKey: String { isCanon ? String(number) : rawValue }

    var tributesPerSlot: Int { self == .games50 ? 2 : 1 }

    var isQuarterQuell: Bool { self == .games50 || self == .games75 }

    var isVictorField: Bool { self == .games75 }

    var victorBonus: Int { isVictorField ? 5 : 0 }

    var tagline: String {
        switch self {
        case .games74: "Woods, a lake, and a wheat field. 24 tributes. The year a girl from 12 volunteered."
        case .games50: "The Second Quarter Quell: a poisonous paradise and twice the tributes. 48 enter."
        case .games75: "The Third Quarter Quell: a clock of horrors, and every tribute is a victor."
        case .generated: "A randomly built arena with its own mutts and Gamemaker tricks. 24 tributes, one victor."
        }
    }
}

struct ArenaDef: Codable, Identifiable, Equatable {
    let id: ArenaID
    let name: String
    let summary: String
    /// One string per row. Each character maps to a zone through `legend`; anything unmapped is outside the force field.
    let rows: [String]
    let legend: [String: Zone]
    /// Warmth needed to avoid cold damage at night.
    let nightCold: Int
    let freshWater: Bool
    let startingOutfit: [String]
    let cornucopiaLoot: [String]
    let herdMutt: String
    /// Mentor names by district number, for sponsor notes.
    let mentors: [String: String]?
    var endgame: EndgameStyle? = nil
    /// Overrides the Games title, for generated arenas.
    var title: String? = nil

    var endgameStyle: EndgameStyle { endgame ?? .mutts }

    /// Where the endgame drives everyone: the Cornucopia, or the cliff when lava rises from the south.
    var refuge: Coord {
        guard endgameStyle == .lava else { return center }
        return tiles(in: [.cliff]).min { abs($0.x - center.x) < abs($1.x - center.x) } ?? center
    }

    var height: Int { rows.count }
    var width: Int { rows.map(\.count).max() ?? 0 }

    func zone(at coord: Coord) -> Zone? {
        guard coord.y >= 0, coord.y < rows.count else { return nil }
        let row = Array(rows[coord.y])
        guard coord.x >= 0, coord.x < row.count else { return nil }
        return legend[String(row[coord.x])]
    }

    func contains(_ coord: Coord) -> Bool { zone(at: coord) != nil }

    var allTiles: [Coord] {
        (0..<height).flatMap { y in (0..<width).map { Coord(x: $0, y: y) } }.filter(contains)
    }

    var center: Coord {
        allTiles.first { zone(at: $0) == .cornucopia || zone(at: $0) == .island }
            ?? Coord(x: width / 2, y: height / 2)
    }

    func tiles(in zones: Set<Zone>) -> [Coord] {
        allTiles.filter { zones.contains(zone(at: $0)!) }
    }

    /// Clock-face hour (1-12) for a tile, measured clockwise from north around the center. Only meaningful in the 75th.
    func clockHour(at coord: Coord) -> Int? {
        guard id == .games75, coord != center else { return nil }
        let dx = Double(coord.x - center.x)
        let dy = Double(coord.y - center.y)
        var degrees = atan2(dx, -dy) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        let hour = Int((degrees / 30).rounded()) % 12
        return hour == 0 ? 12 : hour
    }
}
