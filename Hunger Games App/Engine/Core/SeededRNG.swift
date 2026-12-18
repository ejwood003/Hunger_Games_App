import Foundation

/// SplitMix64. Stored in the save file so a resumed run continues the same random sequence.
struct SeededRNG: RandomNumberGenerator, Codable, Equatable {
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func chance(_ probability: Double) -> Bool {
        guard probability > 0 else { return false }
        guard probability < 1 else { return true }
        return Double.random(in: 0..<1, using: &self) < probability
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    mutating func double(_ range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }

    mutating func d10() -> Int { int(1...10) }

    mutating func pick<T>(_ items: [T]) -> T? {
        items.randomElement(using: &self)
    }

    mutating func shuffled<T>(_ items: [T]) -> [T] {
        items.shuffled(using: &self)
    }

    mutating func weightedPick<T>(_ items: [T], weight: (T) -> Double) -> T? {
        let total = items.reduce(0) { $0 + max(0, weight($1)) }
        guard total > 0 else { return nil }
        var roll = Double.random(in: 0..<total, using: &self)
        for item in items {
            roll -= max(0, weight(item))
            if roll < 0 { return item }
        }
        return items.last
    }
}
