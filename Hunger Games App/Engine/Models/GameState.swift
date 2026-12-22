import Foundation

struct SetupConfig: Codable, Equatable {
    var arena: ArenaID = .games74
    var district: Int = 12
    var gender: Gender = .female
    var name: String = ""
    var buildID: String = ""
    var difficulty: Difficulty = .career
    var startMode: StartMode = .games
    /// Seed for a generated arena; nil rolls a new one.
    var arenaSeed: UInt64? = nil
    /// The canon tribute whose place you take (the 50th lets you choose).
    var replacedTributeID: String? = nil
}

enum Side: String, Codable {
    case player, ally, enemy
}

struct Combatant: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let side: Side
    var tributeID: String?
    var muttID: String?
    var health: Int
    let maxHealth: Int
    var defending = false
    var entangled = 0
    var fled = false

    var isActive: Bool { health > 0 && !fled }
}

struct CombatState: Codable, Equatable {
    var combatants: [Combatant]
    var round = 1
    var canParley: Bool
    var canFlee = true
    var lastRound: [String] = []
    /// Tributes the player has beaten down, waiting on mercy or a killing blow.
    var pendingMercy: [String] = []
    /// A Training Center bout against a dummy: nothing here can hurt you.
    var practice = false

    var enemies: [Combatant] { combatants.filter { $0.side == .enemy && $0.isActive } }
    var allies: [Combatant] { combatants.filter { $0.side == .ally && $0.isActive } }
}

struct EncounterState: Codable, Equatable {
    var tributeIDs: [String]
    var playerSpottedFirst: Bool
    var hostile: Bool
}

struct NightState: Codable, Equatable {
    var fallen: [String]
    var gift: String?
    var note: String?
}

enum FinaleKind: String, Codable {
    case berries, forceField, finalAllies
}

struct FinaleState: Codable, Equatable {
    let kind: FinaleKind
    let opponentIDs: [String]
}

enum VictoryKind: String, Codable {
    case lastStanding, berries, forceField, arenaBreak, beastSlayer

    var title: String {
        switch self {
        case .lastStanding: "Victor"
        case .berries: "The Star-Crossed Victors"
        case .forceField: "The Force-Field Trick"
        case .arenaBreak: "The Arena Breaks"
        case .beastSlayer: "President of Panem"
        }
    }
}

enum Ending: Codable, Equatable {
    case victory(VictoryKind)
    case death(cause: String, placement: Int)

    var isVictory: Bool {
        if case .victory = self { return true }
        return false
    }
}

enum Phase: Codable, Equatable {
    case prelude(PreludeStage)
    case bloodbath
    case exploring
    case event(String)
    case encounter(EncounterState)
    case combat(CombatState)
    case cornucopia(CornucopiaVisit)
    case night(NightState)
    case finale(FinaleState)
    case gameOver(Ending)
}

enum LogStyle: String, Codable {
    case narration, danger, success, system, cannon, sponsor
}

struct LogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    let day: Int
    let text: String
    let style: LogStyle
}

enum Signal: String, Codable {
    case cannon, parachute, anthem, hit, victory, death
}

struct GameState: Codable, Equatable {
    static let turnsPerDay = 6
    static let dayCap = 10
    static let maxAllies = 3

    let config: SetupConfig
    var rng: SeededRNG
    var day = 1
    var turn = 0
    var phase: Phase = .bloodbath
    var player: PlayerState
    var tributes: [Tribute]
    var log: [LogEntry] = []
    var flags: Set<String> = []
    var firedEvents: Set<String> = []
    var fallenToday: [String] = []
    var signals: [Signal] = []
    var turnsSinceEncounter = 0
    var stillTurns = 0
    var anchor: Coord
    var herding = false
    var shelterTonight = false
    var snareSet = false
    var clockHazardsSeen = 0
    var totalTributes: Int
    var lastHarm = "the arena"
    /// Lasting tile changes: endgame mutts, lava, fire, ash, floodwater.
    var hazards: [Coord: TileHazard] = [:]
    var endgameTicks = 0
    /// Rows at or below this line are lava (the 50th).
    var lavaLine: Int?
    var pursuit: Pursuit?
    /// Careers tracking the player, with turns left before they give up.
    var hunters: [String: Int] = [:]
    /// The map of a generated arena, which isn't in the bundled content.
    var customArena: ArenaDef?
    var schedule: [ScheduledEvent] = []
    var trainingScore: Int?

    // Mentors
    var mentorOptions: [String] = []
    var mentor: String?
    var training: TrainingState?

    // The Cornucopia
    var cornucopiaStock: [String] = []
    /// Careers posted at the Cornucopia while nine or more tributes live.
    var cornucopiaGuards: [String] = []

    // Crafting
    /// Absolute turn (`day * turnsPerDay + turn`) when a daytime snare comes good.
    var snareReadyAt: Int?
    var traps: Set<Coord> = []

    // Poison Paradise
    var lastFlowerDay = 0

    // The Beast (75th)
    /// Hidden chests and the armor piece inside each.
    var chests: [Coord: String] = [:]
    var beastHealth: Int?

    var aftermath: Aftermath?

    var arena: ArenaID { config.arena }
    var absoluteTurn: Int { day * GameState.turnsPerDay + turn }
    var title: String { customArena?.title ?? config.arena.title }
    var endgameStarted: Bool { herding }

    /// 24-hour clock: day turns run 6:00 to 16:00 in two-hour steps.
    var hour: Int { 6 + turn * 2 }

    var timeOfDay: String {
        if case .night = phase { return "Night" }
        switch turn {
        case 0, 1: return "Morning"
        case 2, 3: return "Midday"
        default: return "Afternoon"
        }
    }

    var livingNPCs: [Tribute] { tributes.filter(\.isAlive) }
    var rivals: [Tribute] { tributes.filter { $0.isAlive && !$0.isAlly } }
    var allies: [Tribute] { tributes.filter { $0.isAlive && $0.isAlly } }
    var aliveCount: Int { livingNPCs.count + (player.tribute.isAlive ? 1 : 0) }

    var isOver: Bool {
        if case .gameOver = phase { return true }
        return false
    }

    func tribute(_ id: String) -> Tribute? {
        id == player.tribute.id ? player.tribute : tributes.first { $0.id == id }
    }

    func index(of id: String) -> Int? { tributes.firstIndex { $0.id == id } }

    mutating func addLog(_ text: String, _ style: LogStyle = .narration) {
        log.append(LogEntry(day: day, text: text, style: style))
        if log.count > 2000 { log.removeFirst(log.count - 2000) }
    }
}
