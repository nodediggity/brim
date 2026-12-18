import Cocoa

@testable import BrimApp

/// An animation clock whose time moves only when the test moves it, each move a frame for whatever is ticking. What it
/// runs holds it, and it holds only what it's told to call.
@MainActor
final class ManualAnimationClock {
    private(set) var time: CFTimeInterval = 0
    private var ticks: [Int: () -> Void] = [:]
    private var calls: [Int: (at: CFTimeInterval, action: () -> Void)] = [:]
    private var nextID = 0

    var isTicking: Bool { !ticks.isEmpty }

    var clock: AnimationClock {
        AnimationClock(
            now: { self.time },
            frames: { _, tick in
                let id = self.take()
                self.ticks[id] = tick
                return { [weak self] in self?.ticks[id] = nil }
            },
            after: { delay, action in
                let id = self.take()
                self.calls[id] = (self.time + delay, action)
                return { [weak self] in self?.calls[id] = nil }
            })
    }

    /// Moves time on by `seconds`, as one frame drawn, then makes the calls that have come due.
    func advance(by seconds: CFTimeInterval) {
        time += seconds
        for tick in ticks.values { tick() }
        for (id, call) in calls.sorted(by: { $0.key < $1.key }) where call.at <= time {
            calls[id] = nil
            call.action()
        }
    }

    private func take() -> Int {
        defer { nextID += 1 }
        return nextID
    }
}
