import AVFoundation
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Plays the game's sounds and haptics. Sounds are synthesized at launch, so the app ships no audio files.
final class Feedback {
    static let soundKey = "soundEnabled"

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [Signal: AVAudioPCMBuffer] = [:]
    private var started = false

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        buffers[.cannon] = cannon()
        buffers[.parachute] = chime()
        buffers[.anthem] = anthem()
        buffers[.victory] = fanfare()
        buffers[.death] = toll()
        buffers[.hit] = thud()
    }

    func play(_ signals: [Signal]) {
        var seen = Set<Signal>()
        for signal in signals where seen.insert(signal).inserted {
            haptic(for: signal)
            if UserDefaults.standard.object(forKey: Feedback.soundKey) as? Bool ?? true {
                sound(for: signal)
            }
        }
    }

    // MARK: - Haptics

    private func haptic(for signal: Signal) {
        #if os(iOS)
        switch signal {
        case .cannon, .death:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .hit:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        case .parachute, .victory:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .anthem:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        #endif
    }

    // MARK: - Sound

    private func sound(for signal: Signal) {
        guard let buffer = buffers[signal] else { return }
        if !started {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            guard (try? engine.start()) != nil else { return }
            started = true
        }
        player.scheduleBuffer(buffer, at: nil, options: [])
        if !player.isPlaying { player.play() }
    }

    private func buffer(seconds: Double, _ sample: (Double) -> Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        for frame in 0..<Int(frames) {
            channel[frame] = Float(max(-1, min(1, sample(Double(frame) / format.sampleRate))))
        }
        return buffer
    }

    private func tone(_ frequency: Double, _ t: Double) -> Double { sin(2 * .pi * frequency * t) }

    private func cannon() -> AVAudioPCMBuffer? {
        var smoothed = 0.0
        return buffer(seconds: 1.4) { t in
            smoothed += (Double.random(in: -1...1) - smoothed) * 0.04
            let boom = self.tone(48 * (1 - t * 0.3), t) * exp(-t * 3)
            return (boom * 0.8 + smoothed * 2.5 * exp(-t * 5)) * 0.9
        }
    }

    private func thud() -> AVAudioPCMBuffer? {
        buffer(seconds: 0.18) { t in self.tone(90, t) * exp(-t * 30) * 0.5 }
    }

    private func chime() -> AVAudioPCMBuffer? {
        buffer(seconds: 1.2) { t in
            let first = self.tone(1046, t) * exp(-t * 4)
            let second = t > 0.15 ? self.tone(1568, t) * exp(-(t - 0.15) * 4) : 0
            return (first + second) * 0.25
        }
    }

    private func melody(_ notes: [(Double, Double)], volume: Double) -> AVAudioPCMBuffer? {
        let total = notes.reduce(0) { $0 + $1.1 }
        return buffer(seconds: total + 0.4) { t in
            var start = 0.0
            for (frequency, length) in notes {
                if t >= start && t < start + length + 0.4 {
                    let local = t - start
                    let envelope = min(1, local * 30) * exp(-local * 2.5)
                    return (self.tone(frequency, local) + 0.3 * self.tone(frequency * 2, local)) * envelope * volume
                }
                start += length
            }
            return 0
        }
    }

    private func anthem() -> AVAudioPCMBuffer? {
        melody([(392, 0.45), (523.25, 0.45), (659.25, 0.45), (587.33, 0.3), (523.25, 0.6), (392, 0.9)], volume: 0.18)
    }

    private func fanfare() -> AVAudioPCMBuffer? {
        melody([(523.25, 0.18), (659.25, 0.18), (783.99, 0.18), (1046.5, 0.8)], volume: 0.2)
    }

    private func toll() -> AVAudioPCMBuffer? {
        melody([(196, 0.8), (146.83, 1.4)], volume: 0.25)
    }
}
