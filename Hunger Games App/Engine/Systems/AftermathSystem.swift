import Foundation

/// When the player falls, the Games go on without them. Fast-forward to a victor so the ending can show how it played out.
extension GameEngine {
    static let aftermathDayLimit = GameState.dayCap + 4

    func concludeGames(_ state: inout GameState) {
        let log = state.log
        let signals = state.signals
        let (day, turn) = (state.day, state.turn)
        let deadBefore = Set(state.tributes.filter { !$0.isAlive }.map(\.id))
        var order: [String] = []
        func recordDeaths() {
            for tribute in state.tributes where !tribute.isAlive && !deadBefore.contains(tribute.id) && !order.contains(tribute.id) {
                order.append(tribute.id)
            }
        }
        for index in state.tributes.indices { state.tributes[index].isAlly = false }
        state.pursuit = nil
        state.hunters = [:]

        while state.livingNPCs.count > 1 {
            state.turn += 1
            if state.turn >= GameState.turnsPerDay {
                state.day += 1
                state.turn = 0
                state.fallenToday = []
                if state.day > GameState.dayCap { state.herding = true }
            }
            simulateTributes(&state)
            recordDeaths()
            if state.day > Self.aftermathDayLimit { finalDuel(&state) }
            recordDeaths()
        }

        let finalDay = state.day
        state.log = log
        state.signals = signals
        (state.day, state.turn) = (day, turn)
        state.aftermath = Aftermath(victorID: state.livingNPCs.first?.id, laterDeaths: order, finalDay: finalDay)
    }

    /// If the arena won't finish them, the Gamemakers will: the two strongest meet and one walks away.
    private func finalDuel(_ state: inout GameState) {
        let living = state.livingNPCs.sorted { $0.fate + Double($0.health) / 200 > $1.fate + Double($1.health) / 200 }
        guard living.count > 1, let winner = living.first else { return }
        let loser = living[1]
        markDead(loser.id, cause: "killed by \(winner.name) in the final fight", quiet: true, &state)
    }
}
