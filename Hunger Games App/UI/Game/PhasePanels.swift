import SwiftUI

// MARK: - Combat

struct CombatPanel: View {
    let combat: CombatState
    let options: [ChoiceOption]
    let send: (PlayerAction) -> Void

    private var player: Combatant? { combat.combatants.first { $0.side == .player } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Combat").font(Theme.heading)
                Spacer()
                Text("Round \(combat.round)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                if !combat.canFlee {
                    Text("NO ESCAPE")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.blood)
                }
            }

            ForEach(combat.combatants.filter { $0.side == .enemy && $0.isActive }) { enemy in
                CombatantRow(combatant: enemy, tint: Theme.blood)
            }
            ForEach(combat.combatants.filter { $0.side == .ally && $0.isActive }) { ally in
                CombatantRow(combatant: ally, tint: Theme.leaf)
            }
            if let player {
                CombatantRow(combatant: player, tint: Theme.gold)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(options) { option in
                    ChoiceButton(option: option, send: send)
                }
            }
        }
    }
}

private struct CombatantRow: View {
    let combatant: Combatant
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                if combatant.side == .ally {
                    Image(systemName: "person.2.fill").font(.caption2)
                }
                Text(combatant.side == .player ? "You" : combatant.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(combatant.side == .enemy ? Theme.text : tint)
            .frame(width: 120, alignment: .leading)
            MeterBar(value: Double(combatant.health) / Double(max(1, combatant.maxHealth)), tint: tint)
            Text("\(combatant.health)")
                .font(.caption.monospacedDigit())
                .frame(width: 28, alignment: .trailing)
            if combatant.entangled > 0 {
                Image(systemName: "circle.grid.cross").foregroundStyle(Theme.sky).help("Entangled")
            }
            if combatant.defending {
                Image(systemName: "shield.fill").foregroundStyle(Theme.muted).help("Defending")
            }
        }
    }
}

// MARK: - Night

struct NightPanel: View {
    let state: GameState
    let night: NightState
    let options: [ChoiceOption]
    let send: (PlayerAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "moon.stars.fill").foregroundStyle(Theme.sky)
                Text("Night \(state.day)").font(Theme.heading)
            }
            if night.fallen.isEmpty {
                Text("The sky stays dark. No faces tonight.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("The fallen")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    FlowLayout(spacing: 6) {
                        ForEach(night.fallen, id: \.self) { name in
                            Text(name)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                }
            }
            if let gift = night.gift {
                Label(gift, systemImage: "gift.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.color(for: .sponsor))
            }
            if let note = night.note {
                Text("\u{201C}\(note)\u{201D}")
                    .font(Theme.narration.italic())
                    .foregroundStyle(Theme.gold)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(options) { option in
                    ChoiceButton(option: option, send: send)
                }
            }
        }
    }
}

// MARK: - Ending

/// After the player's cannon: who won, and who fell after them.
private struct AftermathView: View {
    let state: GameState
    let aftermath: Aftermath
    let onRoster: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "The Games went on")
            if let victor = aftermath.victorID.flatMap(state.tribute) {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").foregroundStyle(Theme.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(victor.name), District \(victor.district)").font(.headline)
                        Text("Victor on day \(aftermath.finalDay)").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            if !aftermath.laterDeaths.isEmpty {
                Text("Fell after you").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(aftermath.laterDeaths.enumerated()), id: \.element) { index, id in
                        if let tribute = state.tribute(id) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(index + 1).").font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
                                    .frame(width: 24, alignment: .trailing)
                                Text("\(tribute.name) (D\(tribute.district))").font(.caption.weight(.medium))
                                Text("\(tribute.causeOfDeath ?? "the arena"), day \(tribute.deathDay ?? aftermath.finalDay)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
            }
            Button("See every tribute", action: onRoster)
                .buttonStyle(PrimaryButtonStyle(tint: Theme.panelRaised, foreground: Theme.text))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelRaised.opacity(0.5)))
    }
}

struct EndingPanel: View {
    let state: GameState
    let ending: Ending
    let onNewGame: () -> Void
    let onTitle: () -> Void

    @State private var showingRoster = false

    var body: some View {
        VStack(spacing: 14) {
            content
            if let aftermath = state.aftermath, !ending.isVictory {
                AftermathView(state: state, aftermath: aftermath) { showingRoster = true }
            }
            HStack(spacing: 10) {
                Button("Title Screen", action: onTitle)
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.panelRaised, foreground: Theme.text))
                Button("New Games", action: onNewGame)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showingRoster) { RosterSheet(state: state) }
    }

    @ViewBuilder
    private var content: some View {
        Image(systemName: ending.isVictory ? "crown.fill" : "xmark.seal.fill")
            .font(.system(size: 44))
            .foregroundStyle(ending.isVictory ? Theme.gold : Theme.blood)
        Text(title)
            .font(Theme.title)
            .multilineTextAlignment(.center)
        Text(subtitle)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
        HStack(spacing: 24) {
            stat("Days", "\(state.day)")
            stat("Kills", "\(state.player.tribute.kills)")
            stat("Place", placement)
        }
        .padding(.vertical, 6)
        if let seed = state.config.arenaSeed {
            VStack(spacing: 4) {
                Text("ARENA SEED")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                Text(ArenaGenerator.code(for: seed))
                    .font(.title3.monospaced().weight(.bold))
                    .foregroundStyle(Theme.gold)
                    .textSelection(.enabled)
            }
        }
    }

    private var title: String {
        switch ending {
        case .victory(let kind): kind.title
        case .death: "Fallen"
        }
    }

    private var subtitle: String {
        switch ending {
        case .victory(.beastSlayer): "The Beast is dead. The Capitol has a new President: \(state.player.tribute.name) of District \(state.player.tribute.district)."
        case .victory: "\(state.player.tribute.name) of District \(state.player.tribute.district) wins \(state.title)."
        case .death(let cause, _): "Killed by \(cause) on day \(state.day)."
        }
    }

    private var placement: String {
        switch ending {
        case .victory: "1st"
        case .death(_, let place): "\(place)\(ordinalSuffix(place)) / \(state.totalTributes)"
        }
    }

    private func ordinalSuffix(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "th" }
        switch n % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold).monospacedDigit())
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
        }
    }
}
