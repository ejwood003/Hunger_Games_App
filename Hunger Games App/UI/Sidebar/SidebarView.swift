import SwiftUI

struct SidebarView: View {
    let session: GameSession
    let state: GameState
    var onClose: (() -> Void)? = nil

    @State private var confirmingAbandon = false

    private var engine: GameEngine { session.engine }
    private var player: PlayerState { state.player }
    private var tribute: Tribute { player.tribute }

    /// Inventory changes are free actions, but not mid-fight or once the Games are over.
    private var canManageGear: Bool {
        switch state.phase {
        case .exploring, .night: true
        default: false
        }
    }

    var body: some View {
        ScrollView { sections }
            .background(Theme.panel)
    }

    var sections: some View {
        VStack(alignment: .leading, spacing: 22) {
            identity
            vitals
            equipment
            inventory
            if !state.allies.isEmpty { allies }
            stats
            footer
        }
        .padding(18)
        .confirmationDialog("Abandon this run?", isPresented: $confirmingAbandon, titleVisibility: .visible) {
            Button("Abandon Run", role: .destructive) { session.abandonRun() }
        } message: {
            Text("Your tribute and their save will be deleted.")
        }
    }

    // MARK: - Sections

    private var identity: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tribute.name).font(Theme.heading)
                Text("District \(tribute.district) · \(session.content.build(tribute.buildID)?.name ?? "")")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                if player.inCareerPack {
                    Text("Career pack").font(.caption2.weight(.bold)).foregroundStyle(Theme.ember)
                }
            }
            Spacer()
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var vitals: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Vitals")
            vitalRow("Health", tribute.health, tribute.maxHealth, Theme.blood)
            vitalRow("Hunger", player.hunger, 100, Theme.ember)
            vitalRow("Thirst", player.thirst, 100, Theme.sky)
            vitalRow("Sponsors", player.sponsorFavor, 100, Theme.color(for: .sponsor))
            HStack {
                Text("Carrying").font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                let weight = engine.currentWeight(state)
                let capacity = engine.carryCapacity(state)
                Text(String(format: "%.1f / %.0f", weight, capacity))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(weight > capacity ? Theme.blood : Theme.text)
            }
            if !player.statuses.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(player.statuses, id: \.kind) { status in
                        Text("\(status.kind.displayName) · \(status.turns)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.blood.opacity(0.2), in: Capsule())
                            .foregroundStyle(Theme.blood)
                            .help(status.kind.summary)
                    }
                }
            }
        }
    }

    private func vitalRow(_ label: String, _ value: Int, _ max: Int, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .frame(width: 64, alignment: .leading)
            MeterBar(value: Double(value) / Double(Swift.max(1, max)), tint: tint)
            Text("\(value)")
                .font(.caption.monospacedDigit())
                .frame(width: 30, alignment: .trailing)
        }
    }

    private var equipment: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Equipped")
            slotRow("Weapon", symbol: "scope", item: engine.equippedWeapon(state)) { def in
                let tier = def.skill.map { tribute.proficiencies.tier($0) } ?? .untrained
                return "\(def.damage ?? 0) dmg · \(tier.displayName)"
            }
            ForEach(ClothingSlot.allCases, id: \.self) { slot in
                let def = player.clothing[slot].flatMap { id in player.inventory.first { $0.id == id } }.flatMap(engine.def)
                slotRow(slot.displayName, symbol: symbol(for: slot), item: def) { def in
                    [def.warmth.map { "+\($0) warmth" }, def.protection.map { "+\($0) armor" }, def.stealth.map { "+\($0) stealth" }]
                        .compactMap { $0 }.joined(separator: " · ")
                }
            }
            if state.arena == .games75 {
                let pieces = engine.armorPieces(state)
                HStack(spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .frame(width: 20)
                        .foregroundStyle(pieces.isEmpty ? Theme.muted : Theme.gold)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pieces.isEmpty ? "No Beast Armor" : "Beast Armor (\(pieces.count)/4)")
                            .font(.subheadline)
                            .foregroundStyle(pieces.isEmpty ? Theme.muted : Theme.text)
                        if !pieces.isEmpty {
                            Text(pieces.map(\.name).joined(separator: ", ") + " · +\(engine.armorTotal(\.protection, state)) armor")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
    }

    private func slotRow(_ label: String, symbol: String, item: ItemDef?, detail: (ItemDef) -> String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 20)
                .foregroundStyle(item == nil ? Theme.muted : Theme.gold)
            VStack(alignment: .leading, spacing: 1) {
                Text(item?.name ?? "No \(label.lowercased())")
                    .font(.subheadline)
                    .foregroundStyle(item == nil ? Theme.muted : Theme.text)
                if let item, !detail(item).isEmpty {
                    Text(detail(item)).font(.caption2).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func symbol(for slot: ClothingSlot) -> String {
        switch slot {
        case .head: "graduationcap.fill"
        case .body: "tshirt.fill"
        case .feet: "shoeprints.fill"
        case .accessory: "sparkles"
        }
    }

    private var inventory: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Inventory")
            let rows = engine.inventoryRows(state)
            if rows.isEmpty {
                Text("Empty-handed.").font(.caption).foregroundStyle(Theme.muted)
            }
            ForEach(rows) { row in
                InventoryRowView(row: row, enabled: canManageGear) { session.send($0) }
            }
        }
    }

    private var allies: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Allies")
            ForEach(state.allies) { ally in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(ally.name).font(.subheadline.weight(.semibold))
                        Text("D\(ally.district)").font(.caption).foregroundStyle(Theme.muted)
                        Spacer()
                        Text(trustLabel(ally.trust))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(ally.trust >= 50 ? Theme.leaf : Theme.ember)
                    }
                    MeterBar(value: Double(ally.health) / Double(max(1, ally.maxHealth)), tint: Theme.leaf, height: 6)
                    Button("Share food") { session.send(.shareFood(ally.id)) }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.gold)
                        .buttonStyle(.plain)
                        .disabled(!canManageGear || !engine.canShareFood(state))
                        .opacity(canManageGear && engine.canShareFood(state) ? 1 : 0.4)
                }
                .padding(10)
                .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func trustLabel(_ trust: Int) -> String {
        switch trust {
        case 70...: "Loyal"
        case 50..<70: "Trusting"
        case 35..<50: "Wary"
        default: "Restless"
        }
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Stats")
            StatGrid(stats: tribute.stats) { engine.effectiveStat($0, state) }
            ProficiencyTags(proficiencies: tribute.proficiencies)
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if !state.isOver {
                Button("Save & Return to Title") { session.returnToTitle() }
                    .buttonStyle(PrimaryButtonStyle(tint: Theme.panelRaised, foreground: Theme.text))
                Button("Abandon Run", role: .destructive) { confirmingAbandon = true }
                    .font(.footnote)
                    .foregroundStyle(Theme.blood)
                    .buttonStyle(.plain)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

private struct InventoryRowView: View {
    let row: InventoryRow
    let enabled: Bool
    let send: (PlayerAction) -> Void

    private var def: ItemDef { row.def }
    private var equippable: Bool { def.category == .weapon || def.slot != nil }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(def.name).font(.subheadline)
                    if row.equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.gold)
                    }
                }
                Text(def.description)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Menu {
                if def.isConsumable && !def.hasTag("nightlock") {
                    Button("Use", systemImage: "hand.tap") { send(.useItem(row.id)) }
                }
                if equippable {
                    if row.equipped {
                        Button("Unequip", systemImage: "minus.circle") { send(.unequip(row.id)) }
                    } else {
                        Button("Equip", systemImage: "plus.circle") { send(.equip(row.id)) }
                    }
                }
                Button("Drop", systemImage: "trash", role: .destructive) { send(.drop(row.id)) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(enabled ? Theme.gold : Theme.muted)
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(!enabled)
        }
        .padding(.vertical, 2)
    }
}
