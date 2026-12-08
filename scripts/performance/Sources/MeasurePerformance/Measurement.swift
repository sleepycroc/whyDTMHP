import CoreGraphics
import Foundation

func documentWindowID(in windows: [[String: Any]], ownedBy pid: pid_t) -> CGWindowID? {
    windows.lazy.compactMap { window -> CGWindowID? in
        guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
              window[kCGWindowLayer as String] as? Int == 0 else { return nil }
        return window[kCGWindowNumber as String] as? CGWindowID
    }.first
}

struct LaunchSamples {
    // The first run is kept separate from the repeat runs.
    let cold: Double
    let warm: [Double]

    var warmMedian: Double {
        let sorted = warm.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2
            : sorted[middle]
    }
}

struct CPUSample {
    let wallNanoseconds: UInt64
    let processNanoseconds: UInt64

    func percent(since previous: Self) -> Double {
        100 * Double(processNanoseconds - previous.processNanoseconds)
            / Double(wallNanoseconds - previous.wallNanoseconds)
    }
}
