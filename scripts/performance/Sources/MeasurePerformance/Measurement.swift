import CoreGraphics
import Darwin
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

struct MachTimebase {
    let numerator: UInt32
    let denominator: UInt32

    static func host() throws -> Self {
        var info = mach_timebase_info_data_t()
        guard mach_timebase_info(&info) == KERN_SUCCESS, info.denom != 0 else {
            throw MeasurementError.timebaseUnavailable
        }
        return Self(numerator: info.numer, denominator: info.denom)
    }
}

struct CPUSample {
    let wallNanoseconds: UInt64
    let processTicks: UInt64

    func percent(since previous: Self, timebase: MachTimebase) -> Double {
        let processNanoseconds = Double(processTicks - previous.processTicks)
            * Double(timebase.numerator) / Double(timebase.denominator)
        return 100 * processNanoseconds / Double(wallNanoseconds - previous.wallNanoseconds)
    }
}

struct ProcessUsage {
    let cpu: CPUSample
    let footprintBytes: UInt64

    static func read(pid: pid_t) throws -> Self {
        var usage = rusage_info_v0()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V0, $0)
            }
        }
        guard status == 0 else { throw MeasurementError.processUsage(pid) }
        // proc_pid_rusage CPU counters use Mach ticks, unlike DispatchTime's nanoseconds.
        return Self(cpu: CPUSample(wallNanoseconds: DispatchTime.now().uptimeNanoseconds,
                                  processTicks: usage.ri_user_time + usage.ri_system_time),
                    footprintBytes: usage.ri_phys_footprint)
    }
}
