import SwiftUI

enum Theme {
    static let background = Color(red: 0.07, green: 0.07, blue: 0.08)
    static let panel = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let panelRaised = Color(red: 0.17, green: 0.17, blue: 0.2)
    static let gold = Color(red: 0.86, green: 0.68, blue: 0.29)
    static let ember = Color(red: 0.89, green: 0.36, blue: 0.2)
    static let blood = Color(red: 0.78, green: 0.2, blue: 0.22)
    static let leaf = Color(red: 0.35, green: 0.68, blue: 0.4)
    static let sky = Color(red: 0.42, green: 0.65, blue: 0.9)
    static let text = Color(white: 0.92)
    static let muted = Color(white: 0.6)

    static let narration = Font.system(.body, design: .serif)
    static let title = Font.system(.largeTitle, design: .serif).weight(.bold)
    static let heading = Font.system(.title3, design: .serif).weight(.semibold)

    static func color(for style: LogStyle) -> Color {
        switch style {
        case .narration: text
        case .danger: Color(red: 0.95, green: 0.45, blue: 0.42)
        case .success: Color(red: 0.55, green: 0.85, blue: 0.55)
        case .system: gold
        case .cannon: Color(red: 0.85, green: 0.55, blue: 0.4)
        case .sponsor: Color(red: 0.75, green: 0.8, blue: 0.95)
        }
    }

    static func color(for zone: Zone) -> Color {
        switch zone {
        case .cornucopia, .island: gold
        case .plain: Color(red: 0.62, green: 0.55, blue: 0.4)
        case .forest: Color(red: 0.2, green: 0.5, blue: 0.27)
        case .deepForest: Color(red: 0.1, green: 0.32, blue: 0.17)
        case .lake, .water: Color(red: 0.18, green: 0.38, blue: 0.7)
        case .stream: Color(red: 0.35, green: 0.6, blue: 0.85)
        case .field: Color(red: 0.85, green: 0.75, blue: 0.4)
        case .rocks: Color(red: 0.45, green: 0.45, blue: 0.48)
        case .meadow: Color(red: 0.55, green: 0.78, blue: 0.4)
        case .mountain: Color(red: 0.5, green: 0.42, blue: 0.38)
        case .volcano: ember
        case .cliff: Color(red: 0.36, green: 0.4, blue: 0.48)
        case .beach: Color(red: 0.88, green: 0.8, blue: 0.6)
        case .jungle: Color(red: 0.12, green: 0.45, blue: 0.35)
        case .lightningTree: Color(red: 0.6, green: 0.45, blue: 0.85)
        case .hedge: Color(red: 0.16, green: 0.4, blue: 0.2)
        }
    }

    static func color(for hazard: TileHazard) -> Color {
        switch hazard {
        case .mutts: Color(red: 0.55, green: 0.1, blue: 0.12)
        case .lava: Color(red: 0.95, green: 0.25, blue: 0.08)
        case .fire: Color(red: 1, green: 0.55, blue: 0.1)
        case .ash: Color(red: 0.22, green: 0.2, blue: 0.2)
        case .flood: Color(red: 0.1, green: 0.25, blue: 0.55)
        }
    }

    static func symbol(for hazard: TileHazard) -> String? {
        switch hazard {
        case .mutts: "pawprint.fill"
        case .fire: "flame.fill"
        default: nil
        }
    }

    static func color(for station: TrainingStation) -> Color {
        switch station {
        case .survival: sky
        case .crafting: Color(red: 0.75, green: 0.55, blue: 0.35)
        case .weapons: blood
        case .plants: leaf
        case .camouflage: Color(red: 0.4, green: 0.5, blue: 0.35)
        case .climbing: Color(red: 0.6, green: 0.5, blue: 0.8)
        case .careers: gold
        }
    }

    static func symbol(for station: TrainingStation) -> String {
        switch station {
        case .survival: "drop.fill"
        case .crafting: "hammer.fill"
        case .weapons: "shield.lefthalf.filled"
        case .plants: "leaf.fill"
        case .camouflage: "eye.slash.fill"
        case .climbing: "figure.climbing"
        case .careers: "binoculars.fill"
        }
    }

    static func symbol(for zone: Zone) -> String? {
        switch zone {
        case .cornucopia, .island: "star.fill"
        case .volcano: "flame.fill"
        case .lightningTree: "bolt.fill"
        case .cliff: "arrow.down.to.line"
        default: nil
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.gold
    var foreground: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(tint.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct ChoiceButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(configuration.isPressed ? Theme.panelRaised.opacity(0.6) : Theme.panelRaised)
            )
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.gold.opacity(isEnabled ? 0.35 : 0.08)))
            .opacity(isEnabled ? 1 : 0.45)
    }
}

struct MeterBar: View {
    let value: Double
    let tint: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(tint).frame(width: proxy.size.width * max(0, min(1, value)))
            }
        }
        .frame(height: height)
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.bold))
            .tracking(1.2)
            .foregroundStyle(Theme.gold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
