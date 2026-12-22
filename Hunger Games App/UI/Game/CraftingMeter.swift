import SwiftUI

/// The crafting mini-game: the needle sinks on its own and each tap pushes it up.
/// Keep it inside the gold band for three seconds before six run out.
struct CraftingMeterView: View {
    static let window = 6.0
    static let goal = 3.0
    static let drain = 0.38
    static let push = 0.11
    static let tick = 1.0 / 30

    let bandWidth: Double
    let onFinish: (Bool) -> Void

    @State private var level = 0.5
    @State private var held = 0.0
    @State private var elapsed = 0.0
    @State private var bandCenter = Double.random(in: 0.45...0.7)
    @State private var finished: Bool?

    private var inBand: Bool { abs(level - bandCenter) <= bandWidth / 2 }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .bottom, spacing: 20) {
                meter.frame(width: 64, height: 220)
                VStack(alignment: .leading, spacing: 10) {
                    Text(finished == nil ? "Tap to push the needle up. Keep it in the gold band." : (finished! ? "It holds." : "It slips."))
                        .font(.subheadline)
                        .foregroundStyle(finished == false ? Theme.blood : Theme.text)
                    progress("Held", held / Self.goal, Theme.gold)
                    progress("Time", 1 - elapsed / Self.window, Theme.muted)
                }
            }
            Button {
                level = min(1, level + Self.push)
            } label: {
                Label("Push", systemImage: "hand.tap.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(finished != nil)
        }
        .task { await run() }
    }

    private var meter: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08))
                Rectangle()
                    .fill(Theme.gold.opacity(inBand ? 0.55 : 0.3))
                    .frame(height: height * bandWidth)
                    .offset(y: -height * (bandCenter - bandWidth / 2))
                Capsule()
                    .fill(inBand ? Theme.leaf : Theme.text)
                    .frame(height: 6)
                    .offset(y: -height * level + 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.gold.opacity(0.4)))
        }
        .accessibilityElement()
        .accessibilityLabel(inBand ? "In the band" : (level > bandCenter ? "Above the band" : "Below the band"))
    }

    private func progress(_ label: String, _ value: Double, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 40, alignment: .leading)
            MeterBar(value: value, tint: tint)
        }
    }

    private func run() async {
        while finished == nil {
            try? await Task.sleep(for: .seconds(Self.tick))
            if Task.isCancelled { return }
            level = max(0, level - Self.drain * Self.tick)
            elapsed += Self.tick
            if inBand { held += Self.tick }
            if held >= Self.goal {
                finish(true)
            } else if elapsed >= Self.window {
                finish(false)
            }
        }
    }

    private func finish(_ success: Bool) {
        withAnimation { finished = success }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            onFinish(success)
        }
    }
}

/// Pick something to make, then work the meter for it.
struct CraftSheet: View {
    let engine: GameEngine
    let state: GameState
    let send: (PlayerAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var recipe: CraftRecipe?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(recipe?.title ?? "Craft").font(Theme.heading)
                Spacer()
                Button("Cancel") { dismiss() }.foregroundStyle(Theme.gold)
            }
            if let recipe {
                CraftingMeterView(bandWidth: engine.craftBandWidth(state)) { success in
                    send(.craft(recipe, success: success))
                    dismiss()
                }
            } else {
                Text("Takes a turn. Craftsmanship \(state.player.tribute.stats[.craftsmanship]) widens the band.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                ForEach(CraftRecipe.arena) { option in
                    let available = engine.canMake(option, state)
                    Button { recipe = option } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                            Text(available ? option.summary : unavailableReason(option))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .buttonStyle(ChoiceButtonStyle())
                    .disabled(!available)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(recipe != nil)
    }

    private func unavailableReason(_ recipe: CraftRecipe) -> String {
        switch recipe {
        case .snare: state.snareReadyAt != nil ? "You already have a snare out." : "Needs rope or wire."
        case .trap: "Needs rope or wire."
        case .spear: "Needs a blade."
        case .practice: ""
        }
    }
}
