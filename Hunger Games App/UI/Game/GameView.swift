import SwiftUI

struct GameView: View {
    let session: GameSession
    let onNewGame: () -> Void

    @State private var showingSidebar = false
    @State private var showingRoster = false
    @State private var showingHistory = false

    var body: some View {
        if let state = session.state {
            GeometryReader { proxy in
                let wide = proxy.size.width >= 820
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        StatusHeader(state: state, showsSidebarButton: !wide,
                                     onSidebar: { withAnimation(.snappy) { showingSidebar = true } },
                                     onRoster: { showingRoster = true },
                                     onHistory: { showingHistory = true })
                        if case .bloodbath = state.phase {
                            BloodbathStage(state: state, options: session.options, send: session.send)
                        } else {
                            StoryPage(entries: state.log, day: state.day)
                            PhasePanel(session: session, state: state, maxHeight: proxy.size.height * 0.62, onNewGame: onNewGame)
                        }
                    }
                    if wide {
                        Divider().overlay(Color.white.opacity(0.08))
                        SidebarView(session: session, state: state)
                            .frame(width: 340)
                    }
                }
                .overlay {
                    if !wide && showingSidebar {
                        drawer(width: min(360, proxy.size.width * 0.88), state: state)
                    }
                }
            }
            .background(Theme.background)
            .sheet(isPresented: $showingRoster) { RosterSheet(state: state) }
            .sheet(isPresented: $showingHistory) { HistorySheet(entries: state.log) }
        }
    }

    private func drawer(width: CGFloat, state: GameState) -> some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { withAnimation(.snappy) { showingSidebar = false } }
                .transition(.opacity)
            SidebarView(session: session, state: state) {
                withAnimation(.snappy) { showingSidebar = false }
            }
            .frame(width: width)
            .background(Theme.panel.ignoresSafeArea())
            .transition(.move(edge: .trailing))
        }
    }
}

// MARK: - Header

private struct StatusHeader: View {
    let state: GameState
    let showsSidebarButton: Bool
    let onSidebar: () -> Void
    let onRoster: () -> Void
    let onHistory: () -> Void

    var body: some View {
        let player = state.player
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.day == 0 ? "The Capitol" : "Day \(state.day) · \(state.timeOfDay)")
                        .font(.headline)
                    Text(state.customArena?.name ?? state.arena.arenaName)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button(action: onHistory) {
                    Image(systemName: "book.pages")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("History")
                Button(action: onRoster) {
                    Label("\(state.aliveCount) remain", systemImage: "person.3.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.gold)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Show every tribute")
                if showsSidebarButton {
                    Button(action: onSidebar) {
                        Image(systemName: "backpack.fill")
                            .font(.title3)
                            .frame(width: 40, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tribute, inventory, and stats")
                }
            }
            HStack(spacing: 12) {
                VitalBar(symbol: "heart.fill", value: player.tribute.health, max: player.tribute.maxHealth, tint: Theme.blood)
                VitalBar(symbol: "fork.knife", value: player.hunger, max: 100, tint: Theme.ember)
                VitalBar(symbol: "drop.fill", value: player.thirst, max: 100, tint: Theme.sky)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.panel.ignoresSafeArea(edges: .top))
    }
}

struct VitalBar: View {
    let symbol: String
    let value: Int
    let max: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 16)
            MeterBar(value: Double(value) / Double(Swift.max(1, max)), tint: tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) of \(max)")
    }
}

// MARK: - Phase panel

/// Sizes its single child to the child's ideal height, but never taller than `cap`.
private struct CappedHeight: Layout {
    let cap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? ideal.width, height: min(ideal.height, cap))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct PhasePanel: View {
    let session: GameSession
    let state: GameState
    let maxHeight: CGFloat
    let onNewGame: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.gold.opacity(0.2)).frame(height: 1)
            CappedHeight(cap: maxHeight) {
                ScrollView { padded }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(Theme.panel.ignoresSafeArea(edges: .bottom))
    }

    private var padded: some View {
        content
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch state.phase {
        case .prelude(let stage):
            prelude(stage)
        case .bloodbath:
            EmptyView()
        case .cornucopia:
            ChoiceList(title: "Inside the Cornucopia",
                       subtitle: "\(state.cornucopiaStock.count) things left. Taking costs no time, but every item raises the odds someone walks in.",
                       options: session.options, send: session.send)
        case .exploring:
            ExploreControls(session: session, state: state)
        case .event(let id):
            ChoiceList(title: session.content.event(id)?.title ?? "Something happens", subtitle: nil, options: session.options, send: session.send)
        case .encounter(let encounter):
            ChoiceList(title: encounter.hostile ? "Tributes!" : "Another tribute",
                       subtitle: encounterSubtitle(encounter),
                       options: session.options, send: session.send)
        case .combat(let combat):
            CombatPanel(combat: combat, options: session.options, send: session.send)
        case .night(let night):
            NightPanel(state: state, night: night, options: session.options, send: session.send)
        case .finale(let finale):
            ChoiceList(title: finaleTitle(finale.kind), subtitle: nil, options: session.options, send: session.send)
        case .gameOver(let ending):
            EndingPanel(state: state, ending: ending, onNewGame: onNewGame, onTitle: session.returnToTitle)
        }
    }

    @ViewBuilder
    private func prelude(_ stage: PreludeStage) -> some View {
        switch stage {
        case .training(let day) where state.training?.path != nil:
            TrainingControls(session: session, state: state, day: day)
        case .station(_, .crafting):
            CraftingStationPanel(session: session, state: state)
        case .score:
            ScoreCard(state: state, send: session.send)
        case .sponsorReveal(let before, let after):
            SponsorMeter(before: before, after: after, send: session.send)
        case .launch:
            LaunchPanel(send: session.send)
        default:
            ChoiceList(title: stage.title, subtitle: nil, options: session.options, send: session.send)
        }
    }

    private func encounterSubtitle(_ encounter: EncounterState) -> String {
        let group = encounter.tributeIDs.compactMap { state.tribute($0) }
        let who = session.engine.groupDescription(group)
        return encounter.playerSpottedFirst ? "You spot \(who) before they see you." : "\(who) \(group.count == 1 ? "has" : "have") seen you."
    }

    private func finaleTitle(_ kind: FinaleKind) -> String {
        switch kind {
        case .berries: "Only one victor"
        case .forceField: "The cliff's edge"
        case .finalAllies: "The alliance ends here"
        }
    }
}

/// The last ten seconds on the plate. The count sits in the middle of the story; the plans wait below.
/// Tapping a plan locks it in and it resolves on the gong. If nothing is chosen in time, the tribute freezes.
private struct BloodbathStage: View {
    static let seconds = 10

    let state: GameState
    let options: [ChoiceOption]
    let send: (PlayerAction) -> Void

    @State private var remaining = BloodbathStage.seconds
    @State private var plan: PlayerAction?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                StoryPage(entries: state.log, day: state.day)
                    .opacity(0.35)
                    .allowsHitTesting(false)
                VStack(spacing: 4) {
                    Text("\(remaining)")
                        .font(.system(size: 120, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(remaining <= 3 ? Theme.blood : Theme.gold)
                        .contentTransition(.numericText(countsDown: true))
                        .shadow(color: .black, radius: 12)
                        .accessibilityLabel("\(remaining) seconds")
                    Text(plan == nil ? "Choose your plan before the gong." : "Plan locked in. Wait for the gong.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .shadow(color: .black, radius: 6)
                }
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: 0) {
                Rectangle().fill(Theme.gold.opacity(0.2)).frame(height: 1)
                choices
                    .padding(16)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
            }
            .background(Theme.panel.ignoresSafeArea(edges: .bottom))
        }
        .task {
            while remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                withAnimation { remaining -= 1 }
            }
            send(plan ?? .bloodbath(.freeze))
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(options) { option in
                Button { plan = option.action } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.text)
                            if let detail = option.detail {
                                Text(detail).font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                        Spacer()
                        if plan == option.action {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.gold)
                        }
                    }
                }
                .buttonStyle(ChoiceButtonStyle())
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Theme.gold, lineWidth: plan == option.action ? 2 : 0)
                }
                .disabled(!option.enabled || remaining == 0)
            }
        }
    }
}

struct ChoiceList: View {
    let title: String
    let subtitle: String?
    let options: [ChoiceOption]
    let send: (PlayerAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.heading)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(options) { option in
                ChoiceButton(option: option, send: send)
            }
        }
    }
}

struct ChoiceButton: View {
    let option: ChoiceOption
    let send: (PlayerAction) -> Void

    var body: some View {
        Button { send(option.action) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(option.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                if let detail = option.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .buttonStyle(ChoiceButtonStyle())
        .disabled(!option.enabled)
    }
}
