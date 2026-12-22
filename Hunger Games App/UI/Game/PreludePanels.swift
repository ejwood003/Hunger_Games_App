import SwiftUI

// MARK: - Training Center

/// The Training Center floor, laid out like the arena: a minimap of stations, the direction pad, and the arena's buttons.
struct TrainingControls: View {
    let session: GameSession
    let state: GameState
    let day: Int

    @State private var practicing = false

    private var training: TrainingState { state.training ?? TrainingState() }
    private var station: TrainingStation? { TrainingStation.at(training.position) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Training: Day \(day)").font(Theme.heading)
            HStack(alignment: .center, spacing: 16) {
                TrainingMap(engine: session.engine, state: state, day: day)
                    .frame(width: 132, height: 132)
                TrainingPad(training: training) { session.send(.move($0)) }
            }
            .frame(maxWidth: .infinity)

            if let station {
                let open = session.engine.isStationOpen(station, day: day, state)
                Button { session.send(.prelude(0)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(open ? "Train here: \(station.title)" : station.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.text)
                        Text(open ? "Spend the day at this station" : (training.used.contains(station) ? "Already trained here" : "Not on today's plan"))
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(ChoiceButtonStyle())
                .disabled(!open)
            }

            HStack(spacing: 8) {
                ForEach([TrainingButton.search, .drink, .rest, .craft], id: \.self) { button in
                    chip(button)
                }
            }
        }
        .sheet(isPresented: $practicing) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Practice").font(Theme.heading)
                CraftingMeterView(bandWidth: session.engine.craftBandWidth(state)) { success in
                    session.send(.craft(.practice, success: success))
                    practicing = false
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(Theme.background)
            .foregroundStyle(Theme.text)
            .presentationDetents([.medium])
        }
    }

    private func chip(_ button: TrainingButton) -> some View {
        let taught = session.engine.isTaught(button, state)
        return Button {
            switch button {
            case .search: session.send(.search)
            case .drink: session.send(.drink)
            case .rest: session.send(.rest)
            case .craft: practicing = true
            case .fight: break
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol(button)).font(.title3)
                Text(taught ? button.rawValue.capitalized : "Learn at \(button.station.title)")
                    .font(.caption2.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelRaised))
            .foregroundStyle(taught ? Theme.text : Theme.muted)
        }
        .buttonStyle(.plain)
        .disabled(!taught)
        .opacity(taught ? 1 : 0.5)
    }

    private func symbol(_ button: TrainingButton) -> String {
        switch button {
        case .search: "magnifyingglass"
        case .drink: "drop.fill"
        case .rest: "bed.double.fill"
        case .craft: "hammer.fill"
        case .fight: "figure.fencing"
        }
    }
}

private struct TrainingMap: View {
    let engine: GameEngine
    let state: GameState
    let day: Int

    @State private var glow = false

    var body: some View {
        let training = state.training ?? TrainingState()
        GeometryReader { proxy in
            let cell = min(proxy.size.width, proxy.size.height) / CGFloat(TrainingState.size)
            ZStack(alignment: .topLeading) {
                ForEach(0..<TrainingState.size, id: \.self) { y in
                    ForEach(0..<TrainingState.size, id: \.self) { x in
                        tile(Coord(x: x, y: y), training: training)
                            .frame(width: cell - 2, height: cell - 2)
                            .position(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
                    }
                }
                Circle()
                    .fill(.white)
                    .overlay(Circle().stroke(.black, lineWidth: 1.5))
                    .frame(width: cell * 0.45, height: cell * 0.45)
                    .position(x: (CGFloat(training.position.x) + 0.5) * cell, y: (CGFloat(training.position.y) + 0.5) * cell)
                    .animation(.snappy, value: training.position)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { glow = true } }
        .accessibilityLabel("Training Center map")
    }

    @ViewBuilder
    private func tile(_ coord: Coord, training: TrainingState) -> some View {
        if let station = TrainingStation.at(coord) {
            let open = engine.isStationOpen(station, day: day, state)
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.color(for: station).opacity(open ? 1 : 0.3))
                .overlay {
                    Image(systemName: Theme.symbol(for: station))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black.opacity(open ? 0.7 : 0.4))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Theme.gold, lineWidth: open && training.path == .mentor ? (glow ? 3 : 1) : 0)
                }
                .shadow(color: open && training.path == .mentor ? Theme.gold.opacity(glow ? 0.9 : 0.2) : .clear, radius: 6)
        } else {
            RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.06))
        }
    }
}

private struct TrainingPad: View {
    let training: TrainingState
    let move: (Direction) -> Void

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                button(.north)
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
            }
            GridRow {
                button(.west)
                VStack(spacing: 2) {
                    Image(systemName: "figure.walk").font(.title3).foregroundStyle(Theme.gold)
                    Text(TrainingStation.at(training.position)?.title ?? "Gym floor")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 40)
                button(.east)
            }
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                button(.south)
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
            }
        }
        .frame(maxWidth: 260)
    }

    private func button(_ direction: Direction) -> some View {
        let target = training.position.moved(direction)
        let inside = TrainingState.contains(target)
        return Button { move(direction) } label: {
            VStack(spacing: 2) {
                Image(systemName: "arrow.\(direction == .north ? "up" : direction == .south ? "down" : direction == .east ? "right" : "left")")
                    .font(.headline)
                Text(inside ? (TrainingStation.at(target)?.title ?? "Floor") : "Wall")
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(TrainingStation.at(target).map(Theme.color(for:)) ?? Theme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .disabled(!inside)
        .opacity(inside ? 1 : 0.4)
        .accessibilityLabel("Walk \(direction.displayName)")
    }
}

/// The crafting station: the trainer hands you the meter.
struct CraftingStationPanel: View {
    let session: GameSession
    let state: GameState

    @State private var started = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The Crafting Station").font(Theme.heading)
            if started {
                CraftingMeterView(bandWidth: session.engine.craftBandWidth(state)) { success in
                    session.send(.craft(.practice, success: success))
                }
            } else {
                Button { started = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Try the crafting meter").font(.body.weight(.medium)).foregroundStyle(Theme.text)
                        Text("Craftsmanship widens the band").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(ChoiceButtonStyle())
            }
        }
    }
}

// MARK: - Scores and sponsors

/// Caesar reads the scores: the number ticks up to yours.
struct ScoreCard: View {
    let state: GameState
    let send: (PlayerAction) -> Void

    @State private var shown = 0

    var body: some View {
        let score = state.trainingScore ?? 0
        VStack(spacing: 12) {
            Text("TRAINING SCORE")
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundStyle(Theme.gold)
            Text("\(state.player.tribute.name) · District \(state.player.tribute.district)")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Text("\(shown)")
                .font(.system(size: 88, weight: .bold, design: .serif).monospacedDigit())
                .foregroundStyle(shown >= 9 ? Theme.gold : Theme.text)
                .contentTransition(.numericText(value: Double(shown)))
                .frame(maxWidth: .infinity)
            Text("out of 12").font(.caption).foregroundStyle(Theme.muted)
            Button("Continue") { send(.prelude(0)) }
                .buttonStyle(PrimaryButtonStyle())
                .opacity(shown == score ? 1 : 0.4)
                .disabled(shown != score)
        }
        .task {
            for value in 0...score {
                try? await Task.sleep(for: .milliseconds(value == 0 ? 400 : 160))
                withAnimation(.snappy) { shown = value }
            }
        }
    }
}

/// The sponsors' board after the interview: the favor bar slides to its new value.
struct SponsorMeter: View {
    let before: Int
    let after: Int
    let send: (PlayerAction) -> Void

    @State private var value: Int?

    var body: some View {
        let change = after - before
        let tint = change >= 0 ? Theme.leaf : Theme.blood
        VStack(alignment: .leading, spacing: 14) {
            Text("The Sponsors").font(Theme.heading)
            HStack {
                Image(systemName: "gift.fill").foregroundStyle(Theme.color(for: .sponsor))
                MeterBar(value: Double(value ?? before) / 100, tint: Theme.gold, height: 14)
                Text("\(value ?? before)")
                    .font(.headline.monospacedDigit())
                    .contentTransition(.numericText(value: Double(value ?? before)))
                    .frame(width: 40, alignment: .trailing)
            }
            Text(change >= 0 ? "+\(change) favor" : "\(change) favor")
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
                .opacity(value == nil ? 0 : 1)
            Text("High favor brings silver parachutes in the arena.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Button("Continue") { send(.prelude(0)) }
                .buttonStyle(PrimaryButtonStyle())
        }
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeInOut(duration: 1.2)) { value = after }
        }
    }
}

// MARK: - Launch

/// The glass tube: tap to launch, ride the plate up into the light, then the countdown.
struct LaunchPanel: View {
    let send: (PlayerAction) -> Void

    @State private var rising = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color.white.opacity(rising ? 0.85 : 0.1), .clear], startPoint: .top, endPoint: .center)
                    .clipShape(Capsule())
                Capsule()
                    .stroke(Color.cyan.opacity(0.5), lineWidth: 2)
                    .background(Capsule().fill(Color.cyan.opacity(0.06)))
                VStack(spacing: 2) {
                    Image(systemName: "figure.stand")
                        .font(.system(size: 40))
                        .foregroundStyle(Theme.gold)
                    Capsule().fill(Color.gray).frame(width: 50, height: 6)
                }
                .padding(.bottom, 12)
                .offset(y: rising ? -150 : 0)
                .opacity(rising ? 0 : 1)
            }
            .frame(width: 90, height: 220)
            .frame(maxWidth: .infinity)
            Button("Launch into the arena") {
                withAnimation(.easeIn(duration: 2.2)) { rising = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(2300))
                    send(.prelude(0))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(rising)
        }
    }
}
