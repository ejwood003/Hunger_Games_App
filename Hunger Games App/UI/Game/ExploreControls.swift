import SwiftUI

struct ExploreControls: View {
    let session: GameSession
    let state: GameState

    @State private var showingMap = false
    @State private var crafting = false

    private var arena: ArenaDef { session.engine.arena(state) }
    private var options: [ChoiceOption] { session.options }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                Button { showingMap = true } label: {
                    MinimapView(arena: arena, state: state, engine: session.engine)
                        .frame(width: 132, height: 132)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open map")

                DirectionPad(arena: arena, state: state) { session.send(.move($0)) }
            }
            .frame(maxWidth: .infinity)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(options.filter { if case .move = $0.action { false } else { true } }) { option in
                    ActionChip(option: option) {
                        if case .craft = option.action { crafting = true } else { session.send(option.action) }
                    }
                }
            }
        }
        .sheet(isPresented: $showingMap) {
            MapSheet(arena: arena, state: state, engine: session.engine)
        }
        .sheet(isPresented: $crafting) {
            CraftSheet(engine: session.engine, state: state, send: session.send)
        }
    }
}

private struct ActionChip: View {
    let option: ChoiceOption
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.title3)
                Text(shortTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelRaised))
            .foregroundStyle(option.enabled ? Theme.text : Theme.muted)
        }
        .buttonStyle(.plain)
        .disabled(!option.enabled)
        .opacity(option.enabled ? 1 : 0.5)
        .help(option.detail ?? option.title)
        .accessibilityHint(option.detail ?? "")
    }

    private var symbol: String {
        switch option.action {
        case .search: "magnifyingglass"
        case .drink: "drop.fill"
        case .rest: "bed.double.fill"
        case .rigWire: "bolt.fill"
        case .craft: "hammer.fill"
        case .cornucopia(.enter): "star.fill"
        case .cornucopia(.sneakIn): "eye.slash.fill"
        case .cornucopia(.fightGuards): "figure.fencing"
        default: "circle"
        }
    }

    private var shortTitle: String {
        switch option.action {
        case .rigWire: "Rig Wire"
        case .cornucopia(.enter): "Cornucopia"
        case .cornucopia(.sneakIn): "Sneak In"
        case .cornucopia(.fightGuards): "Fight Guards"
        default: option.title
        }
    }
}

private struct DirectionPad: View {
    let arena: ArenaDef
    let state: GameState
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
                here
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

    private var here: some View {
        let zone = arena.zone(at: state.player.tribute.position)
        return VStack(spacing: 2) {
            Image(systemName: "figure.walk")
                .font(.title3)
                .foregroundStyle(Theme.gold)
            Text(zone?.displayName ?? "")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 40)
    }

    private func button(_ direction: Direction) -> some View {
        let target = state.player.tribute.position.moved(direction)
        let hint = hint(for: target)
        return Button { move(direction) } label: {
            VStack(spacing: 2) {
                Image(systemName: arrow(direction))
                    .font(.headline)
                Text(hint.text)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(hint.color)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Go \(direction.displayName), \(hint.text)")
    }

    private func hint(for coord: Coord) -> (text: String, color: Color) {
        if state.player.knownEdges.contains(coord) { return ("Force field", Color.cyan) }
        guard let zone = arena.zone(at: coord) else { return ("Humming", Color.cyan) }
        if let hazard = state.hazards[coord] { return (hazard.displayName, Theme.color(for: hazard)) }
        guard state.player.revealed.contains(coord) else { return ("Unknown", Theme.muted) }
        return (zone.displayName, Theme.color(for: zone))
    }

    private func arrow(_ direction: Direction) -> String {
        switch direction {
        case .north: "arrow.up"
        case .south: "arrow.down"
        case .east: "arrow.right"
        case .west: "arrow.left"
        }
    }
}

// MARK: - Map

struct MinimapView: View {
    let arena: ArenaDef
    let state: GameState
    let engine: GameEngine
    var showsHours = false

    var body: some View {
        let player = state.player
        let clockKnown = arena.id == .games75 && state.flags.contains("clockUnderstood")
        let activeHours = clockKnown ? Set(engine.activeClockHours(state)) : []

        Canvas { context, size in
            // One spare ring around the arena so bumped force-field edges have somewhere to draw.
            let columns = CGFloat(arena.width + 2), rows = CGFloat(arena.height + 2)
            let cell = min(size.width / columns, size.height / rows)
            let origin = CGPoint(x: (size.width - cell * columns) / 2 + cell,
                                 y: (size.height - cell * rows) / 2 + cell)

            for y in -1...arena.height {
                for x in -1...arena.width {
                    let coord = Coord(x: x, y: y)
                    let rect = CGRect(x: origin.x + CGFloat(x) * cell, y: origin.y + CGFloat(y) * cell, width: cell, height: cell)
                        .insetBy(dx: 0.5, dy: 0.5)
                    let path = Path(roundedRect: rect, cornerRadius: cell * 0.15)

                    guard let zone = arena.zone(at: coord) else {
                        if player.knownEdges.contains(coord) {
                            context.fill(path, with: .color(Color.cyan.opacity(0.25)))
                            context.stroke(path, with: .color(Color.cyan.opacity(0.7)), lineWidth: 1)
                        }
                        continue
                    }
                    guard player.revealed.contains(coord) else { continue }
                    let opacity = player.visited.contains(coord) ? 1.0 : 0.55
                    context.fill(path, with: .color(Theme.color(for: zone).opacity(opacity)))

                    if let hour = arena.clockHour(at: coord), activeHours.contains(hour) {
                        context.fill(path, with: .color(Theme.blood.opacity(0.45)))
                    }
                    let hazard = state.hazards[coord]
                    if let hazard {
                        context.fill(path, with: .color(Theme.color(for: hazard).opacity(hazard == .mutts ? 0.6 : 0.9)))
                    }
                    if let hazard, let symbol = Theme.symbol(for: hazard), cell >= 12 {
                        context.draw(Text(Image(systemName: symbol)).font(.system(size: cell * 0.45)).foregroundColor(.black.opacity(0.6)),
                                     at: CGPoint(x: rect.midX, y: rect.midY))
                    } else if hazard == nil, let symbol = Theme.symbol(for: zone), cell >= 12 {
                        context.draw(Text(Image(systemName: symbol)).font(.system(size: cell * 0.5)).foregroundColor(.black.opacity(0.55)),
                                     at: CGPoint(x: rect.midX, y: rect.midY))
                    } else if showsHours, clockKnown, let hour = arena.clockHour(at: coord) {
                        context.draw(Text("\(hour)").font(.system(size: cell * 0.35, weight: .bold)).foregroundColor(.black.opacity(0.6)),
                                     at: CGPoint(x: rect.midX, y: rect.midY))
                    }
                }
            }

            let position = player.tribute.position
            let center = CGPoint(x: origin.x + (CGFloat(position.x) + 0.5) * cell, y: origin.y + (CGFloat(position.y) + 0.5) * cell)
            let marker = Path(ellipseIn: CGRect(x: center.x - cell * 0.3, y: center.y - cell * 0.3, width: cell * 0.6, height: cell * 0.6))
            context.fill(marker, with: .color(.white))
            context.stroke(marker, with: .color(.black), lineWidth: max(1, cell * 0.08))
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
    }
}

private struct MapSheet: View {
    let arena: ArenaDef
    let state: GameState
    let engine: GameEngine

    @Environment(\.dismiss) private var dismiss

    private var zones: [Zone] {
        Array(Set(arena.legend.values)).sorted { $0.displayName < $1.displayName }
    }

    private var hazards: [TileHazard] {
        Array(Set(state.hazards.values)).sorted { $0.displayName < $1.displayName }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text(arena.name).font(Theme.heading)
                    Text(arena.summary)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .foregroundStyle(Theme.gold)
            }
            MinimapView(arena: arena, state: state, engine: engine, showsHours: true)
                .aspectRatio(CGFloat(arena.width + 2) / CGFloat(arena.height + 2), contentMode: .fit)
                .frame(maxWidth: 520)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(zones, id: \.self) { zone in
                    legendRow(Theme.color(for: zone), zone.displayName)
                }
                ForEach(hazards, id: \.self) { hazard in
                    legendRow(Theme.color(for: hazard), hazard.displayName)
                }
                legendRow(Color.cyan.opacity(0.5), "Force field")
                if arena.id == .games75 && state.flags.contains("clockUnderstood") {
                    legendRow(Theme.blood.opacity(0.7), "Active hour")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .presentationDetents([.large])
    }

    private func legendRow(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 14, height: 14)
            Text(label).font(.caption)
        }
    }
}
