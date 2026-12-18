import Foundation

/// One auto-saved run at a time. Deleted when the run ends (permadeath).
struct SaveManager {
    let fileURL: URL

    init(directory: URL? = nil) {
        let base = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("HungerGames", isDirectory: true)
        fileURL = base.appendingPathComponent("current-run.json")
    }

    var hasSave: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    func save(_ state: GameState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(state)
        try data.write(to: fileURL, options: .atomic)
    }

    func load() throws -> GameState? {
        guard hasSave else { return nil }
        return try JSONDecoder().decode(GameState.self, from: Data(contentsOf: fileURL))
    }

    func delete() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
