import Foundation

enum RepeatMode: String, Codable, CaseIterable {
    case off, all, one

    var next: Self {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }

    var labelKey: MessageKey {
        switch self {
        case .off: .repeatOff
        case .all: .repeatAll
        case .one: .repeatOne
        }
    }
}

struct Markers: Equatable {
    static let minimum = 0.10
    private(set) var a: Double?
    private(set) var b: Double?
    var range: Range<Double>? {
        guard let a, let b else { return nil }
        return a..<b
    }

    @discardableResult
    mutating func markA(at time: Double, duration: Double) -> Bool {
        guard time >= 0, time + Self.minimum <= duration else { return false }
        a = time
        b = nil
        return true
    }

    @discardableResult
    mutating func markB(at time: Double, duration: Double) -> Bool {
        setRange(from: a ?? 0, to: time, duration: duration)
    }

    @discardableResult
    mutating func setRange(from start: Double, to end: Double, duration: Double) -> Bool {
        guard start >= 0, end <= duration, end >= start + Self.minimum else { return false }
        a = start
        b = end
        return true
    }

    func playbackRange(mode: RepeatMode, duration: Double) -> Range<Double>? {
        range ?? (mode == .one && duration > 0 ? 0..<duration : nil)
    }
}

struct PlayQueue: Equatable {
    private(set) var ids: [UUID] = []
    private(set) var source: CollectionID = .library
    private(set) var shuffled = false

    mutating func reset(_ ids: [UUID], from source: CollectionID, shuffled: Bool, current: UUID?) {
        self.source = source
        self.shuffled = shuffled
        self.ids = shuffled ? ids.shuffled() : ids
        if shuffled, let current, let index = self.ids.firstIndex(of: current) {
            self.ids.swapAt(0, index)
        }
    }

    /// Keep a shuffle stable while editing a playlist or adding more songs.
    mutating func reconcile(with ordered: [UUID]) {
        guard shuffled else { ids = ordered; return }
        let remaining = Set(ordered)
        ids.removeAll { !remaining.contains($0) }
        let existing = Set(ids)
        ids.append(contentsOf: ordered.filter { !existing.contains($0) }.shuffled())
    }

    func next(after id: UUID?, repeatMode: RepeatMode, manual: Bool) -> UUID? {
        guard let id, let index = ids.firstIndex(of: id) else { return ids.first }
        if repeatMode == .one && !manual { return id }
        if index + 1 < ids.count { return ids[index + 1] }
        return manual || repeatMode == .all ? ids.first : nil
    }

    func previous(before id: UUID?) -> UUID? {
        guard let id, let index = ids.firstIndex(of: id), index > 0 else { return ids.last }
        return ids[index - 1]
    }
}
