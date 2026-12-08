import CoreGraphics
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

    func testCPUUsesCounterDeltasOverActualElapsedTime() {
        let start = CPUSample(wallNanoseconds: 10_000, processNanoseconds: 1_000)
        let end = CPUSample(wallNanoseconds: 12_000, processNanoseconds: 1_100)
        XCTAssertEqual(end.percent(since: start), 5)
        XCTAssertEqual(CPUSample(wallNanoseconds: 12_000, processNanoseconds: 1_000).percent(since: start), 0)
    }

    private func window(id: CGWindowID, pid: pid_t, layer: Int) -> [String: Any] {
        [kCGWindowNumber as String: id, kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer]
    }
}
