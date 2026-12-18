import Foundation
import Observation

/// Owns the current run for the UI: forwards actions to the engine, auto-saves, and reports signals.
@Observable
final class GameSession {
    let engine: GameEngine
    private(set) var state: GameState?
    private(set) var hasSavedRun: Bool
    private let saves: SaveManager

    @ObservationIgnored var onSignals: ([Signal]) -> Void = { _ in }

    init(content: GameContent, saves: SaveManager = SaveManager()) {
        engine = GameEngine(content: content)
        self.saves = saves
        hasSavedRun = saves.hasSave
    }

    var content: GameContent { engine.content }

    var options: [ChoiceOption] {
        state.map { engine.options(for: $0) } ?? []
    }

    func start(_ config: SetupConfig, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        state = engine.newGame(config, seed: seed)
        persist()
    }

    func resume() {
        state = (try? saves.load()) ?? nil
        if state == nil {
            saves.delete()
            hasSavedRun = false
        }
    }

    func send(_ action: PlayerAction) {
        guard var current = state else { return }
        engine.perform(action, on: &current)
        let signals = current.signals
        current.signals = []
        state = current
        if !signals.isEmpty { onSignals(signals) }
        persist()
    }

    /// Leaves the arena view; an unfinished run stays saved.
    func returnToTitle() {
        state = nil
        hasSavedRun = saves.hasSave
    }

    func abandonRun() {
        saves.delete()
        state = nil
        hasSavedRun = false
    }

    private func persist() {
        guard let state else { return }
        if state.isOver {
            saves.delete()
        } else {
            try? saves.save(state)
        }
        hasSavedRun = saves.hasSave
    }
}
