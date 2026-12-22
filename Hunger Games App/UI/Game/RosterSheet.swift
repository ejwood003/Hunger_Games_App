import SwiftUI

/// Every tribute in the Games, district by district. The dead are crossed out; tap anyone for details.
struct RosterSheet: View {
    let state: GameState

    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?

    private var everyone: [Tribute] { [state.player.tribute] + state.tributes }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The Tributes").font(Theme.heading)
                    Text("\(state.aliveCount) of \(state.totalTributes) remain")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Done") { dismiss() }.foregroundStyle(Theme.gold)
            }
            .padding(16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(District.all, id: \.self) { district in
                        VStack(alignment: .leading, spacing: 6) {
                            SectionHeader(title: "District \(district)")
                            ForEach(everyone.filter { $0.district == district }) { tribute in
                                row(tribute)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .presentationDetents([.large])
    }

    private func row(_ tribute: Tribute) -> some View {
        let isPlayer = tribute.id == state.player.tribute.id
        let expanded = selected == tribute.id
        return Button {
            withAnimation(.snappy) { selected = expanded ? nil : tribute.id }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: tribute.isAlive ? "person.fill" : "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tribute.isAlive ? (isPlayer ? Theme.gold : Theme.text) : Theme.blood)
                        .frame(width: 20)
                    Text(isPlayer ? "\(tribute.name) (you)" : tribute.name)
                        .font(.body.weight(isPlayer ? .semibold : .regular))
                        .strikethrough(!tribute.isAlive, color: Theme.blood)
                        .foregroundStyle(tribute.isAlive ? Theme.text : Theme.muted)
                    Spacer()
                    if tribute.isAlly {
                        Image(systemName: "person.2.fill").font(.caption).foregroundStyle(Theme.leaf)
                    }
                    Text(tribute.gender.displayName)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                if expanded {
                    Text(detail(tribute))
                        .font(.caption)
                        .foregroundStyle(tribute.isAlive ? Theme.muted : Theme.color(for: .danger))
                        .padding(.leading, 30)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
        }
        .buttonStyle(.plain)
    }

    private func detail(_ tribute: Tribute) -> String {
        if tribute.isAlive {
            return "District \(tribute.district) · age \(tribute.age)"
        }
        let cause = tribute.causeOfDeath ?? (tribute.id == state.player.tribute.id ? state.lastHarm : "unknown causes")
        let day = tribute.deathDay.map { " on day \($0)" } ?? ""
        return "Died\(day): \(cause)."
    }
}
