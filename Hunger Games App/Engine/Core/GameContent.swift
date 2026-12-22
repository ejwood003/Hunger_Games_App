import Foundation

struct GameContent {
    let builds: [TributeBuild]
    let items: [String: ItemDef]
    let arenas: [ArenaID: ArenaDef]
    let canon: [ArenaID: [CanonTributeDef]]
    let events: [EventDef]
    let mutts: [String: MuttDef]
    let names: NamePool
    let mentors: MentorRoster

    /// Canon arenas ship as content files; generated arenas are built at runtime.
    var availableArenas: [ArenaID] { ArenaID.allCases.filter { arenas[$0] != nil || !$0.isCanon } }

    func mentor(_ name: String) -> MentorDef? { mentors.mentors.first { $0.name == name } }

    /// The mentors a district can choose from in a canon arena. Generated arenas roll their own (see `rollMentors`).
    func canonMentors(_ arena: ArenaID, district: Int) -> [MentorDef] {
        (mentors.games[arena.contentKey]?[String(district)] ?? []).compactMap(mentor)
    }

    func mentorPool(district: Int) -> [MentorDef] { mentors.mentors.filter { $0.district == district } }

    func builds(for district: Int) -> [TributeBuild] { builds.filter { $0.district == district } }
    func build(_ id: String) -> TributeBuild? { builds.first { $0.id == id } }
    func item(_ id: String) -> ItemDef? { items[id] }
    func event(_ id: String) -> EventDef? { events.first { $0.id == id } }
    func arena(_ id: ArenaID) -> ArenaDef { arenas[id]! }

    /// Weapon handed to AI tributes who favor a skill.
    func signatureWeapon(for skill: Skill) -> String? {
        let preferred: [Skill: String] = [
            .bow: "bow", .spear: "spear", .knife: "throwing_knives", .sword: "sword", .axe: "axe",
            .trident: "trident", .mace: "mace", .blowgun: "blowgun", .sickle: "sickle",
        ]
        return preferred[skill].flatMap { items[$0] == nil ? nil : $0 }
    }
}

enum ContentError: Error, CustomStringConvertible {
    case missingFile(String)
    case decoding(String, Error)

    var description: String {
        switch self {
        case .missingFile(let name): "Missing content file \(name).json"
        case .decoding(let name, let error): "Could not decode \(name).json: \(error)"
        }
    }
}

enum ContentLoader {
    static var defaultBundle: Bundle {
        #if SWIFT_PACKAGE
        Bundle.module
        #else
        Bundle.main
        #endif
    }

    static func load(from bundle: Bundle = defaultBundle) throws -> GameContent {
        func url(_ name: String) -> URL? {
            bundle.url(forResource: name, withExtension: "json")
                ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Content")
        }
        func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
            guard let fileURL = url(name) else { throw ContentError.missingFile(name) }
            do {
                return try JSONDecoder().decode(T.self, from: Data(contentsOf: fileURL))
            } catch {
                throw ContentError.decoding(name, error)
            }
        }
        func decodeIfPresent<T: Decodable>(_ type: T.Type, _ name: String) throws -> T? {
            url(name) == nil ? nil : try decode(type, name)
        }

        var arenas: [ArenaID: ArenaDef] = [:]
        var canon: [ArenaID: [CanonTributeDef]] = [:]
        var events = try decode([EventDef].self, "events_common")
        for id in ArenaID.allCases {
            events += try decodeIfPresent([EventDef].self, "events_\(id.contentKey)") ?? []
            guard let arena = try decodeIfPresent(ArenaDef.self, "arena_\(id.contentKey)") else { continue }
            arenas[id] = arena
            canon[id] = try decodeIfPresent([CanonTributeDef].self, "tributes_\(id.contentKey)") ?? []
        }

        let items = try decode([ItemDef].self, "items")
        let mutts = try decode([MuttDef].self, "mutts")
        return GameContent(
            builds: try decode([TributeBuild].self, "builds"),
            items: Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) }),
            arenas: arenas,
            canon: canon,
            events: events,
            mutts: Dictionary(uniqueKeysWithValues: mutts.map { ($0.id, $0) }),
            names: try decode(NamePool.self, "names"),
            mentors: try decode(MentorRoster.self, "mentors")
        )
    }
}
