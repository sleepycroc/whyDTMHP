import AppKit
import ImageIO
import UniformTypeIdentifiers

enum MeasurementError: LocalizedError {
    case invalidArguments, appAlreadyRunning, windowServerUnavailable, noWindow(pid_t)
    case fixture, processUsage(pid_t), processStillRunning(pid_t)

    var errorDescription: String? {
        switch self {
        case .invalidArguments: "Usage: measure-performance /path/to/whyDTMHP.app"
        case .appAlreadyRunning: "Quit whyDTMHP before measuring."
        case .windowServerUnavailable: "Run the benchmark from a logged-in macOS GUI session."
        case .noWindow(let pid): "No on-screen document window found for PID \(pid) within 10 seconds."
        case .fixture: "Could not create the blank PNG fixture."
        case .processUsage(let pid): "Could not read resource usage for PID \(pid)."
        case .processStillRunning(let pid): "PID \(pid) did not exit after cleanup."
        }
    }
}

@main
struct Benchmark {
    @MainActor
    static func main() async {
        let task = Task { try await run() }
        let cancellation = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { task.cancel() }
            source.resume()
            return source
        }
        defer { cancellation.forEach { $0.cancel() } }
        do {
            try await task.value
        } catch {
            FileHandle.standardError.write(Data("Measurement failed: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    @MainActor
    private static func run() async throws {
        guard CommandLine.arguments.count == 2 else { throw MeasurementError.invalidArguments }
        let app = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        guard NSRunningApplication.runningApplications(
            withBundleIdentifier: "io.github.sleepycroc.whydtmhp"
        ).isEmpty else { throw MeasurementError.appAlreadyRunning }

        let cold = try await launch(app)
        var warm: [Double] = []
        for _ in 0..<5 {
            try await Task.sleep(for: .seconds(1))
            warm.append(try await launch(app))
        }
        let samples = LaunchSamples(cold: cold, warm: warm)
        print(String(format: "cold_median_seconds=%.6f (n=1)", samples.cold))
        print("warm_seconds=\(samples.warm.map { String(format: "%.6f", $0) }.joined(separator: ","))")
        print(String(format: "warm_median_seconds=%.6f (n=%d)", samples.warmMedian, samples.warm.count))
        try await measureIdle(app)
    }

    private static func launch(_ app: URL) async throws -> Double {
        let process = Process()
        process.executableURL = app.appending(path: "Contents/MacOS/whyDTMHP")
        process.arguments = ["-ApplePersistenceIgnoreState", "YES", "-NSQuitAlwaysKeepsWindows", "NO"]
        let start = DispatchTime.now().uptimeNanoseconds
        try process.run()
        defer {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
        }
        _ = try await waitForWindow(ownedBy: process.processIdentifier)
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
    }

    @MainActor
    private static func measureIdle(_ app: URL) async throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appending(path: "whydtmhp-idle-\(UUID())")
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: directory) }
        let png = directory.appending(path: "Blank.png")
        try writeBlankPNG(to: png)

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.addsToRecentItems = false
        configuration.arguments = ["-ApplePersistenceIgnoreState", "YES", "-NSQuitAlwaysKeepsWindows", "NO"]
        let running = try await NSWorkspace.shared.open([png], withApplicationAt: app, configuration: configuration)
        let pid = running.processIdentifier
        do {
            let windowID = try await waitForWindow(ownedBy: pid)
            print("idle_window_id=\(windowID)")
            try await sampleIdle(ownedBy: pid)
        } catch {
            try await stop(running)
            throw error
        }
        try await stop(running)
    }

    @MainActor
    private static func stop(_ app: NSRunningApplication) async throws {
        guard !app.isTerminated else { return }
        app.forceTerminate()
        // This must finish even if the benchmark task itself has been cancelled.
        let deadline = ContinuousClock.now + .seconds(3)
        while !app.isTerminated {
            guard ContinuousClock.now < deadline else {
                throw MeasurementError.processStillRunning(app.processIdentifier)
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20)) { continuation.resume() }
            }
        }
    }

    private static func waitForWindow(ownedBy pid: pid_t) async throws -> CGWindowID {
        let deadline = ContinuousClock.now + .seconds(10)
        repeat {
            try Task.checkCancellation()
            guard let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
            ) as? [[String: Any]] else { throw MeasurementError.windowServerUnavailable }
            if let windowID = documentWindowID(in: windows, ownedBy: pid) { return windowID }
            try await Task.sleep(for: .milliseconds(5))
        } while ContinuousClock.now < deadline
        throw MeasurementError.noWindow(pid)
    }

    private static func sampleIdle(ownedBy pid: pid_t) async throws {
        try await Task.sleep(for: .seconds(10))
        let baseline = try resourceUsage(ownedBy: pid)
        print("idle_footprint_bytes=\(baseline.footprintBytes)")
        let clock = ContinuousClock()
        let start = clock.now
        var previous = baseline.cpu
        var peak = 0.0
        for second in 1...30 {
            try await clock.sleep(until: start + .seconds(second))
            let current = try resourceUsage(ownedBy: pid).cpu
            let percent = current.percent(since: previous)
            peak = max(peak, percent)
            print(String(format: "idle_cpu_sample_%02d_percent=%.6f", second, percent))
            previous = current
        }
        print(String(format: "idle_cpu_mean_percent=%.6f", previous.percent(since: baseline.cpu)))
        print(String(format: "idle_cpu_max_percent=%.6f", peak))
    }

    private static func resourceUsage(ownedBy pid: pid_t) throws -> (cpu: CPUSample, footprintBytes: UInt64) {
        var usage = rusage_info_v0()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V0, $0)
            }
        }
        guard status == 0 else { throw MeasurementError.processUsage(pid) }
        return (CPUSample(wallNanoseconds: DispatchTime.now().uptimeNanoseconds,
                          processNanoseconds: usage.ri_user_time + usage.ri_system_time),
                usage.ri_phys_footprint)
    }

    private static func writeBlankPNG(to url: URL) throws {
        guard let context = CGContext(
            data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw MeasurementError.fixture }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw MeasurementError.fixture }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw MeasurementError.fixture }
    }
}
