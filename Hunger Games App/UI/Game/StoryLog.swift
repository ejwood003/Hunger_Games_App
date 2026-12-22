import SwiftUI

/// Today's page of the story. New lines fade in one after another; a tap shows them all at once.
struct StoryPage: View {
    static let lineDelay: Duration = .milliseconds(600)

    let entries: [LogEntry]
    let day: Int

    @State private var shown: Set<UUID> = []
    @State private var revealTask: Task<Void, Never>?

    private var page: [LogEntry] { entries.filter { $0.day == day } }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    DayDivider(day: day)
                    ForEach(page) { entry in
                        LogLine(entry: entry, isLatest: true)
                            .opacity(shown.contains(entry.id) ? 1 : 0)
                            .id(entry.id)
                    }
                }
                .padding(16)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .onTapGesture { revealAll(proxy) }
            .onAppear {
                shown = Set(page.map(\.id))
                if let last = page.last?.id { proxy.scrollTo(last, anchor: .bottom) }
            }
            .onChange(of: entries.last?.id) { _, _ in reveal(proxy) }
            .onChange(of: day) { _, _ in reveal(proxy) }
        }
    }

    /// Fades in each line that hasn't been seen, one at a time.
    private func reveal(_ proxy: ScrollViewProxy) {
        revealTask?.cancel()
        let pending = page.filter { !shown.contains($0.id) }
        revealTask = Task { @MainActor in
            for entry in pending {
                withAnimation(.easeIn(duration: 0.45)) {
                    _ = shown.insert(entry.id)
                    proxy.scrollTo(entry.id, anchor: .bottom)
                }
                try? await Task.sleep(for: Self.lineDelay)
                if Task.isCancelled { return }
            }
        }
    }

    private func revealAll(_ proxy: ScrollViewProxy) {
        revealTask?.cancel()
        withAnimation(.easeIn(duration: 0.2)) {
            shown.formUnion(page.map(\.id))
            if let last = page.last?.id { proxy.scrollTo(last, anchor: .bottom) }
        }
    }
}

/// Every line of the run so far, day by day.
struct HistorySheet: View {
    let entries: [LogEntry]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("History").font(Theme.heading)
                Spacer()
                Button("Done") { dismiss() }.foregroundStyle(Theme.gold)
            }
            .padding(16)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            if index == 0 || entries[index - 1].day != entry.day {
                                DayDivider(day: entry.day)
                            }
                            LogLine(entry: entry, isLatest: true).id(entry.id)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .onAppear { if let last = entries.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
            }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .presentationDetents([.large])
    }
}

struct DayDivider: View {
    let day: Int

    var body: some View {
        HStack {
            Rectangle().fill(Theme.gold.opacity(0.25)).frame(height: 1)
            Text(day == 0 ? "THE CAPITOL" : "DAY \(day)")
                .font(.caption2.weight(.bold))
                .tracking(1.5)
                .foregroundStyle(Theme.gold)
            Rectangle().fill(Theme.gold.opacity(0.25)).frame(height: 1)
        }
        .padding(.vertical, 4)
    }
}

struct LogLine: View {
    let entry: LogEntry
    let isLatest: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption)
                    .foregroundStyle(Theme.color(for: entry.style))
            }
            Text(entry.text)
                .font(entry.style == .system ? Theme.narration.italic() : Theme.narration)
                .foregroundStyle(Theme.color(for: entry.style))
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(isLatest ? 1 : 0.72)
    }

    private var symbol: String? {
        switch entry.style {
        case .cannon: "burst.fill"
        case .sponsor: "gift.fill"
        case .danger: "exclamationmark.triangle.fill"
        default: nil
        }
    }
}
