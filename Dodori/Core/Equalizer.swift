import Foundation
import Combine

/// A curve is independent of the audio device, song, language and bypass switch.
struct EQCurve: Codable, Equatable {
    static let frequencies = [20, 40, 80, 160, 315, 630, 1_250, 2_500, 5_000, 8_000, 12_500, 20_000]
    static let limit: Float = 12
    static let step: Float = 0.5
    static let flat = EQCurve()
    private(set) var gains: [Float]
    private(set) var preamp: Float

    init(_ gains: [Float] = [], preamp: Float = 0) {
        self.gains = gains.count == Self.frequencies.count ? gains.map(Self.level)
            : Array(repeating: 0, count: Self.frequencies.count)
        self.preamp = Self.level(preamp)
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try data.decode([Float].self, forKey: .gains),
                  preamp: try data.decode(Float.self, forKey: .preamp))
    }

    static func level(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        let rounded = (min(limit, max(-limit, value)) / step).rounded() * step
        return rounded == 0 ? 0 : rounded
    }

    mutating func setPreamp(_ value: Float) { preamp = Self.level(value) }

    /// Interpolate skipped bands when the pointer moves faster than the display refresh rate.
    mutating func setBand(_ index: Int, to value: Float, from previous: Int? = nil) {
        guard gains.indices.contains(index) else { return }
        let target = Self.level(value)
        if let start = previous, gains.indices.contains(start), abs(start - index) > 1 {
            let initial = gains[start]
            for band in (min(start, index) + 1)..<max(start, index) {
                let fraction = Float(band - start) / Float(index - start)
                gains[band] = Self.level(initial + fraction * (target - initial))
            }
        }
        gains[index] = target
    }
}

struct EQState: Codable, Equatable {
    var enabled = false
    var curve = EQCurve.flat
}

enum EQPreset: CaseIterable {
    case flat, bass, treble, voice, rock, acoustic, night

    var name: MessageKey {
        switch self {
        case .flat: .eqFlat
        case .bass: .eqBass
        case .treble: .eqTreble
        case .voice: .eqVoice
        case .rock: .eqRock
        case .acoustic: .eqAcoustic
        case .night: .eqNight
        }
    }

    var curve: EQCurve {
        switch self {
        case .flat: .flat
        case .bass: EQCurve([3, 5, 5, 3, 1, 0, -1, -1, 0, 0, 0, 0], preamp: -5)
        case .treble: EQCurve([0, 0, 0, -1, -1, 0, 0, 1, 2, 4, 4, 2], preamp: -4)
        case .voice: EQCurve([-5, -4, -3, -1, 0, 1, 3, 4, 2, 0, -1, -2], preamp: -4)
        case .rock: EQCurve([3, 4, 3, 1, -1, -2, -1, 1, 3, 4, 3, 1], preamp: -4)
        case .acoustic: EQCurve([0, 1, 2, 1, 0, -1, 1, 2, 1, 2, 2, 1], preamp: -2.5)
        case .night: EQCurve([-7, -6, -4, -2, -1, 0, 1, 1, -1, -3, -4, -5], preamp: -1)
        }
    }
}

struct SavedEQPreset: Identifiable, Codable, Equatable {
    let id: UUID
    let name: String
    let curve: EQCurve
}

/// The library does not need to re-render on every slider movement.
@MainActor final class Equalizer: ObservableObject {
    @Published private(set) var state: EQState
    @Published private(set) var presets: [SavedEQPreset]
    var onChange: ((EQState) -> Void)?

    private let defaults: UserDefaults?
    private let settingsKey = "equalizer.v1"
    private let presetsKey = "equalizerPresets.v1"
    private var saving: Task<Void, Never>?

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        state = defaults?.data(forKey: settingsKey).flatMap { try? JSONDecoder().decode(EQState.self, from: $0) } ?? EQState()
        presets = defaults?.data(forKey: presetsKey).flatMap {
            try? JSONDecoder().decode([SavedEQPreset].self, from: $0)
        } ?? []
    }

    func setEnabled(_ enabled: Bool) { apply(EQState(enabled: enabled, curve: state.curve)) }

    func setBand(_ index: Int, to value: Float, from previous: Int? = nil) {
        guard state.curve.gains.indices.contains(index), value.isFinite else { return }
        var curve = state.curve
        curve.setBand(index, to: value, from: previous)
        select(curve)
    }

    func setPreamp(_ value: Float) {
        guard value.isFinite else { return }
        var curve = state.curve
        curve.setPreamp(value)
        select(curve)
    }

    func select(_ curve: EQCurve) { apply(EQState(enabled: true, curve: curve)) }
    func reset() { apply(EQState(enabled: state.enabled, curve: .flat)) }

    private func apply(_ next: EQState) {
        guard next != state else { return }
        state = next
        onChange?(next)
        guard defaults != nil else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            if !Task.isCancelled { self?.flush() }
        }
    }

    func flush() {
        saving?.cancel()
        saving = nil
        guard let defaults, let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: settingsKey)
    }

    func canSave(_ name: String) -> Bool {
        guard let trimmed = name.nilIfEmpty else { return false }
        return !presets.contains { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
    }

    func savePreset(_ name: String) {
        guard let trimmed = name.nilIfEmpty, canSave(trimmed) else { return }
        presets.append(SavedEQPreset(id: UUID(), name: trimmed, curve: state.curve))
        savePresets()
    }

    func deletePreset(_ id: UUID) {
        presets.removeAll { $0.id == id }
        savePresets()
    }

    private func savePresets() {
        guard let defaults, let data = try? JSONEncoder().encode(presets) else { return }
        defaults.set(data, forKey: presetsKey)
    }
}
