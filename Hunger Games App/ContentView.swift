import SwiftUI

struct ContentView: View {
    @State private var loaded = Result { try ContentLoader.load() }

    var body: some View {
        Group {
            switch loaded {
            case .success(let content):
                RootView(content: content)
            case .failure(let error):
                ContentUnavailableView(
                    "The arena failed to load",
                    systemImage: "exclamationmark.triangle",
                    description: Text(String(describing: error))
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct RootView: View {
    @State private var session: GameSession
    @State private var feedback = Feedback()
    @State private var showingSetup = false

    init(content: GameContent) {
        _session = State(initialValue: GameSession(content: content))
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if session.state != nil {
                GameView(session: session) {
                    session.returnToTitle()
                    showingSetup = true
                }
                .transition(.opacity)
            } else if showingSetup {
                SetupFlowView(content: session.content) { config in
                    session.start(config)
                    showingSetup = false
                } onCancel: {
                    showingSetup = false
                }
                .transition(.move(edge: .trailing))
            } else {
                TitleView(hasSave: session.hasSavedRun) {
                    showingSetup = true
                } onContinue: {
                    session.resume()
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: session.state == nil)
        .animation(.easeInOut(duration: 0.3), value: showingSetup)
        .foregroundStyle(Theme.text)
        .onAppear {
            session.onSignals = { [feedback] signals in feedback.play(signals) }
        }
    }
}

#if !SWIFT_PACKAGE
#Preview {
    ContentView()
}
#endif
