import SwiftUI

struct TitleView: View {
    let hasSave: Bool
    let onNewGame: () -> Void
    let onContinue: () -> Void

    @AppStorage(Feedback.soundKey) private var soundEnabled = true
    @State private var confirmingNewGame = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                Circle()
                    .stroke(Theme.gold.opacity(0.6), lineWidth: 3)
                    .frame(width: 150, height: 150)
                Image("CapitolEmblem")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 112, height: 112)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 8) {
                Text("THE HUNGER GAMES")
                    .font(.system(.largeTitle, design: .serif).weight(.heavy))
                    .tracking(3)
                    .multilineTextAlignment(.center)
                Text("May the odds be ever in your favor.")
                    .font(.system(.subheadline, design: .serif).italic())
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(spacing: 12) {
                if hasSave {
                    Button("Continue", action: onContinue)
                        .buttonStyle(PrimaryButtonStyle())
                }
                Button("New Game") {
                    if hasSave { confirmingNewGame = true } else { onNewGame() }
                }
                .buttonStyle(PrimaryButtonStyle(
                    tint: hasSave ? Theme.panelRaised : Theme.gold,
                    foreground: hasSave ? Theme.text : .black
                ))

                Toggle(isOn: $soundEnabled) {
                    Label("Sound", systemImage: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .foregroundStyle(Theme.muted)
                }
                .tint(Theme.gold)
                .padding(.top, 8)
            }
            .frame(maxWidth: 420)
        }
        .padding(32)
        .confirmationDialog("Start a new Games?", isPresented: $confirmingNewGame, titleVisibility: .visible) {
            Button("Start Over", role: .destructive, action: onNewGame)
        } message: {
            Text("Your tribute in the arena will be lost.")
        }
    }
}
