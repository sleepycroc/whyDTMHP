import CoreGraphics
import Foundation
import XCTest
@testable import MeasurePerformance

final class MeasurementTests: XCTestCase {
    func testWindowSelectionSkipsOtherAppsAndNonDocumentLayers() {
        let windows = [
            window(id: 11, pid: 500, layer: 0),
            window(id: 12, pid: 100, layer: 8),
            window(id: 13, pid: 100, layer: 0),
        ]
        XCTAssertEqual(documentWindowID(in: windows, ownedBy: 100), 13)
        XCTAssertNil(documentWindowID(in: Array(windows.prefix(2)), ownedBy: 100))
    }

    func testWarmMedianUsesMiddleOfSortedWarmRuns() {
        XCTAssertEqual(LaunchSamples(cold: 0.9, warm: [0.4, 0.1, 0.2]).warmMedian, 0.2)
        XCTAssertEqual(LaunchSamples(cold: 0.9, warm: [0.4, 0.1, 0.3, 0.2]).warmMedian, 0.25)
    }

    func testCPUConvertsTickDeltasBeforeDividingByElapsedNanoseconds() {
        let timebase = MachTimebase(numerator: 125, denominator: 3)
        let start = CPUSample(wallNanoseconds: 10_000, processTicks: 1_000)
        let busy = CPUSample(wallNanoseconds: 12_500, processTicks: 1_060)
        let idle = CPUSample(wallNanoseconds: 12_500, processTicks: 1_000)
        XCTAssertEqual(busy.percent(since: start, timebase: timebase), 100, accuracy: 0.000001)
        XCTAssertEqual(idle.percent(since: start, timebase: timebase), 0)
    }

    // CPU percentage over wall time is the behavior under test, so these calibrations sample real intervals.
    func testBusyChildMeasuresNearOneCore() throws {
        let percent = try childCPUPercent("/bin/sh", ["-c", "while :; do :; done"], label: "Busy")
        XCTAssertTrue((80...110).contains(percent), "Expected near one core, measured \(percent)%")
    }

    func testSleepingChildMeasuresNearZero() throws {
        let percent = try childCPUPercent("/bin/sleep", ["60"], label: "Sleeping")
        XCTAssertTrue((0...1).contains(percent), "Expected near zero, measured \(percent)%")
    }

    private func childCPUPercent(_ executable: String, _ arguments: [String], label: String) throws -> Double {
        let timebase = try MachTimebase.host()
        let child = Process()
        child.executableURL = URL(fileURLWithPath: executable)
        child.arguments = arguments
        try child.run()
        defer {
            child.terminate()
            child.waitUntilExit()
        }

        let start = try ProcessUsage.read(pid: child.processIdentifier).cpu
        Thread.sleep(forTimeInterval: 2)
        let end = try ProcessUsage.read(pid: child.processIdentifier).cpu
        let percent = end.percent(since: start, timebase: timebase)
        print(String(format: "%@ child: %.3f%% of one core (Mach timebase %u/%u)",
                     label, percent, timebase.numerator, timebase.denominator))
        return percent
    }

    private func window(id: CGWindowID, pid: pid_t, layer: Int) -> [String: Any] {
        [kCGWindowNumber as String: id, kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer]
    }
}
