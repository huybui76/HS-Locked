import Foundation

public struct AttemptPolicy {
    public private(set) var failures = 0
    private var deadline: TimeInterval = 0

    public init() {}

    public mutating func recordFailure(at now: TimeInterval) {
        guard remaining(at: now) == 0 else { return }
        if failures == 5 { failures = 0 }
        failures += 1
        if failures == 5 { deadline = now + 30 }
    }

    public func remaining(at now: TimeInterval) -> Int {
        Int(max(0, ceil(deadline - now)))
    }
}
