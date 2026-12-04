// SPDX-License-Identifier: GPL-3.0-only
/// Phase-based 30 Hz pacing. A 24 Hz interval measured from each accepted
/// 30 Hz frame accidentally halves throughput; advance a deadline instead.
public struct FramePacer {
    private var deadline: Double?
    public init() {}
    public mutating func shouldRender(at time: Double) -> Bool {
        guard time.isFinite else { return false }
        let interval = 1.0 / 30.0
        if let deadline, time + 0.001 < deadline { return false }
        deadline = max((deadline ?? time) + interval, time + interval * 0.5)
        return true
    }
}
