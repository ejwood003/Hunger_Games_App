import SwiftUI

/// One screen of the pre-game flow. The flow walks `SetupFlowView.steps` in order, so new steps
/// (the Reaping, the training score, the Caesar interview) slot in by adding a case and a view here.
enum SetupStep: String, CaseIterable, Identifiable {
    case start, arena, district, identity, build, difficulty

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: "How Do You Want to Begin?"
        case .arena: "Choose Your Games"
        case .district: "Choose Your District"
        case .identity: "Who Are You?"
        case .build: "Choose Your Build"
        case .difficulty: "Choose Your Odds"
        }
    }

    func isComplete(_ config: SetupConfig) -> Bool {
        switch self {
        case .identity: !config.name.trimmingCharacters(in: .whitespaces).isEmpty
        case .build: !config.buildID.isEmpty
        default: true
        }
    }
}

struct SetupFlowView: View {
    static let steps: [SetupStep] = [.start, .arena, .district, .identity, .build, .difficulty]

    let content: GameContent
    let onStart: (SetupConfig) -> Void
    let onCancel: () -> Void

    @State private var config = SetupConfig()
    @State private var index = 0
    @State private var seedCode = ""

    private var step: SetupStep { Self.steps[index] }
    private var isLast: Bool { index == Self.steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                stepBody
                    .padding(20)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .id(step)
            }
            footer
        }
        .onAppear(perform: prepareDefaults)
        .onChange(of: config.district) { _, _ in
            resetBuild()
            config.replacedTributeID = nil
        }
        .onChange(of: config.arena) { _, _ in config.replacedTributeID = nil }
        .onChange(of: config.gender) { _, _ in
            config.replacedTributeID = nil
            if config.name.isEmpty || (content.names.female + content.names.male).contains(config.name) {
                config.name = randomName()
            }
        }
    }

    // MARK: - Chrome

    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    if index == 0 { onCancel() } else { withAnimation { index -= 1 } }
                } label: {
                    Image(systemName: index == 0 ? "xmark" : "chevron.left")
                        .font(.headline)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(Self.steps.indices, id: \.self) { i in
                        Capsule()
                            .fill(i <= index ? Theme.gold : Color.white.opacity(0.15))
                            .frame(width: i == index ? 22 : 8, height: 8)
                    }
                }
                Spacer()
                Color.clear.frame(width: 36, height: 36)
            }
            Text(step.title)
                .font(Theme.heading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Theme.panel)
    }

    private var footer: some View {
        Button(isLast ? "Enter the Arena" : "Next") {
            if isLast {
                config.name = config.name.trimmingCharacters(in: .whitespaces)
                config.arenaSeed = config.arena == .generated ? ArenaGenerator.seed(from: seedCode) : nil
                onStart(config)
            } else {
                withAnimation { index += 1 }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!step.isComplete(config))
        .opacity(step.isComplete(config) ? 1 : 0.5)
        .frame(maxWidth: 480)
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Theme.panel)
    }

    @ViewBuilder
    private var stepBody: some View {
        switch step {
        case .start: StartStepView(selection: $config.startMode)
        case .arena: ArenaStepView(content: content, selection: $config.arena, seedCode: $seedCode)
        case .district: DistrictStepView(selection: $config.district)
        case .identity: IdentityStepView(config: $config, candidates: replacementCandidates, randomName: randomName)
        case .build: BuildStepView(builds: content.builds(for: config.district), selection: $config.buildID)
        case .difficulty: DifficultyStepView(selection: $config.difficulty)
        }
    }

    // MARK: - Defaults

    /// Canon tributes the player could stand in for. The 50th has two per district and gender, and you pick.
    private var replacementCandidates: [CanonTributeDef] {
        content.canon[config.arena]?.filter { $0.district == config.district && $0.gender == config.gender } ?? []
    }

    private func prepareDefaults() {
        if let first = content.availableArenas.first { config.arena = first }
        config.district = District.all.randomElement() ?? 12
        config.gender = Gender.allCases.randomElement() ?? .female
        config.name = randomName()
        resetBuild()
    }

    private func resetBuild() {
        config.buildID = content.builds(for: config.district).first?.id ?? ""
    }

    private func randomName() -> String {
        let pool = config.gender == .female ? content.names.female : content.names.male
        return pool.randomElement() ?? ""
    }
}

// MARK: - Steps

private struct SelectableCard<Content: View>: View {
    let selected: Bool
    var enabled = true
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(selected ? Theme.gold.opacity(0.14) : Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? Theme.gold : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1))
                .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct StartStepView: View {
    @Binding var selection: StartMode

    var body: some View {
        VStack(spacing: 14) {
            ForEach(StartMode.allCases) { mode in
                SelectableCard(selected: selection == mode) {
                    selection = mode
                } content: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(mode.title)
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(Theme.gold)
                        Text(mode.summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }
}

private struct ArenaStepView: View {
    let content: GameContent
    @Binding var selection: ArenaID
    @Binding var seedCode: String

    var body: some View {
        VStack(spacing: 14) {
            ForEach(ArenaID.allCases, id: \.self) { arena in
                let available = content.availableArenas.contains(arena)
                SelectableCard(selected: selection == arena, enabled: available) {
                    selection = arena
                } content: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(arena.title).font(.headline)
                            Spacer()
                            if arena.isQuarterQuell { tag("Quarter Quell", Theme.ember) }
                            if !arena.isCanon { tag("Non-canon", Theme.sky) }
                            tag(available ? "\(arena.sizeLabel) arena" : "Coming soon", Theme.muted)
                        }
                        Text(arena.arenaName)
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(Theme.gold)
                        Text(arena.tagline)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            if selection == .generated {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Arena seed (optional)").font(.subheadline.weight(.semibold))
                    TextField("Leave blank for a new arena", text: $seedCode)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
                    Text("Every non-canon arena has a code on its ending screen. Enter one to replay that arena.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color)
    }
}

private struct DistrictStepView: View {
    @Binding var selection: Int

    var body: some View {
        VStack(spacing: 16) {
            Button {
                withAnimation { selection = District.all.filter { $0 != selection }.randomElement() ?? 12 }
            } label: {
                Label("Leave it to the Reaping", systemImage: "dice.fill")
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.panelRaised, foreground: Theme.text))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(District.all, id: \.self) { district in
                    SelectableCard(selected: selection == district) {
                        selection = district
                    } content: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(district)")
                                    .font(.system(.title, design: .serif).weight(.bold))
                                    .foregroundStyle(Theme.gold)
                                Spacer()
                                if District.isCareer(district) {
                                    Text("CAREER")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Theme.ember)
                                }
                            }
                            Text(District.industry(district))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(2, reservesSpace: true)
                        }
                    }
                }
            }
        }
    }
}

private struct IdentityStepView: View {
    @Binding var config: SetupConfig
    let candidates: [CanonTributeDef]
    let randomName: () -> String

    private var chosenID: String? { config.replacedTributeID ?? candidates.first?.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("\(District.name(config.district)) · \(District.industry(config.district))")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)

            Picker("Tribute", selection: $config.gender) {
                ForEach(Gender.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack {
                TextField("Name", text: $config.name)
                    .textFieldStyle(.plain)
                    .font(.system(.title2, design: .serif))
                    .padding(14)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                    .autocorrectionDisabled()
                Button {
                    config.name = randomName()
                } label: {
                    Image(systemName: "dice")
                        .font(.title2)
                        .frame(width: 52, height: 52)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }

            if candidates.count > 1 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Whose place do you take?").font(.subheadline.weight(.semibold))
                    ForEach(candidates) { tribute in
                        SelectableCard(selected: chosenID == tribute.id) {
                            config.replacedTributeID = tribute.id
                        } content: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tribute.name ?? "An unnamed tribute").font(.headline)
                                if let bio = tribute.bio {
                                    Text(bio).font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    }
                }
            } else if let replaced = candidates.first {
                Label("You take the place of \(replaced.name ?? "an unnamed tribute") in these Games.", systemImage: "person.fill.questionmark")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}

private struct BuildStepView: View {
    let builds: [TributeBuild]
    @Binding var selection: String

    var body: some View {
        VStack(spacing: 14) {
            ForEach(builds) { build in
                SelectableCard(selected: selection == build.id) {
                    selection = build.id
                } content: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(build.name).font(.headline)
                        Text(build.summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                        StatGrid(stats: build.stats)
                        ProficiencyTags(proficiencies: build.proficiencies)
                    }
                }
            }
        }
    }
}

private struct DifficultyStepView: View {
    @Binding var selection: Difficulty

    var body: some View {
        VStack(spacing: 14) {
            ForEach(Difficulty.allCases) { difficulty in
                SelectableCard(selected: selection == difficulty) {
                    selection = difficulty
                } content: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(difficulty.displayName).font(.headline)
                        Text(difficulty.summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            Label("Permadeath: the run auto-saves, and when you fall, it's over.", systemImage: "exclamationmark.shield")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
        }
    }
}

// MARK: - Shared stat displays

struct StatGrid: View {
    let stats: Stats
    var effective: ((StatKind) -> Int)? = nil

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 6) {
            ForEach(StatKind.allCases, id: \.self) { kind in
                let value = effective?(kind) ?? stats[kind]
                HStack(spacing: 6) {
                    Text(kind.abbreviation)
                        .font(.caption2.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 30, alignment: .leading)
                    MeterBar(value: Double(value) / 10, tint: value >= 7 ? Theme.gold : Theme.sky, height: 6)
                    Text("\(value)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(value == stats[kind] ? Theme.text : (value > stats[kind] ? Theme.leaf : Theme.blood))
                        .frame(width: 20, alignment: .trailing)
                }
                .help(kind.summary)
            }
        }
    }
}

struct ProficiencyTags: View {
    let proficiencies: Proficiencies

    private var trained: [(Skill, ProficiencyTier)] {
        proficiencies.filter { $0.value > .untrained }
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
    }

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(trained, id: \.0) { skill, tier in
                Text("\(skill.displayName)\(tier == .expert ? " ★" : "")")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((tier == .expert ? Theme.gold : Theme.sky).opacity(0.18), in: Capsule())
                    .foregroundStyle(tier == .expert ? Theme.gold : Theme.sky)
            }
        }
    }
}

/// Wraps children onto new lines when they run out of width.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !current.indices.isEmpty && current.width + spacing + size.width > width {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
            }
            current.width += (current.indices.isEmpty ? 0 : spacing) + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
