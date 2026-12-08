# Release performance

## Baseline

Measured at 18:41 UTC on December 8, 2026 from checkout `84a1a4e9dbc25d488b69f6e9de5632c6c9d3af9f`, whose app
sources match `main` at `1cb50f0` (complete v1: every v1 issue except this measurement, #20, including paste/drop #18
and dark mode #19). Host: Mac15,11 (Apple M3 Max, arm64), macOS 26.6.2 (25G83), Xcode 27.2 (27B52), Swift 6.4.2.
The machine was otherwise idle: no concurrent builds or test runs.

| Metric | Release result | v0.1 target | Comparison |
| --- | --- | --- | --- |
| App size | 688 KiB allocated (0.705 MB); stripped executable 671,232 bytes | ≤ 5 MB | Meets |
| First document window | First launch of the run 0.290532 s (n=1); warm median 0.266355 s (n=5) | ≤ 0.3 s | Both meet |
| Idle CPU | 0.008961% mean, 0.107941% max (30 samples; 26 read exactly 0) | 0% | Misses (small but nonzero) |
| Idle memory | 43.76 MB physical footprint after 10 s (43,762,528 bytes) | 30–50 MB | Meets |

Warm runs in order (seconds): 0.266355, 0.247367, 0.248642, 0.301100, 0.273259.

This run reused the Release build of an immediately preceding run of the same checkout, so its first launch was not the
first after building. In that preceding run, whose idle phase was cut short by another session's test runner, the first
launch after building took 0.726025 s (warm median 0.256893 s), which misses the target. Treat the first-launch time
as variable rather than as a met target.

### Undo snapshot (observation, no target)

Since #18, history stores each snapshot LZFSE-compressed, on the main thread. Timing the app's own `HistoryBitmap`
(compiled with `-O`) on one full 2560 × 1800 RGBA canvas (18,432,000 bytes), median of 11 runs in the same session:

| Canvas content | Capture (`makeImage` + compress) | Stored | Restore (decompress + `CGImage`) |
| --- | --- | --- | --- |
| Blank white | 173.0 ms | 10,954 bytes | 0.51 ms |
| Random opaque noise (incompressible) | 78.8 ms | 15,715,988 bytes | 20.2 ms |

Capturing a full-canvas snapshot therefore blocks the main thread for roughly 5–10 display frames at 60 Hz, and longer
for highly compressible content than for noise. Smaller edits snapshot only their dirty rectangle and cost
proportionally less.

## Reproduce

From the repository root, on a logged-in macOS desktop with Xcode selected, quit any running copy of whyDTMHP and run:

```sh
./scripts/measure-performance.sh
```

Leave the desktop unlocked and don't interact with the app during the run. No Accessibility or synthetic input is needed. Run without concurrent builds or other heavy work for comparable results. The script prints the source SHA, host and toolchain versions, raw samples and summaries to stdout; build output goes to stderr. Set `DERIVED_DATA_PATH` to override the default (`$TMPDIR/whyDTMHP-performance`).

- **Size:** `du -sk` reports allocated KiB for the Release `.app`, excluding its separate dSYM. The build enables deployment postprocessing and stripping; `stat -f %z` measures the stripped Mach-O in bytes. The target is compared in decimal MB (1 MB = 1,000,000 bytes).
- **Launch:** The monotonic timer starts immediately before spawning the app executable. The probe polls the on-screen Core Graphics window list every 5 ms and stops at the first layer-0 window owned by that PID. This is time to window visibility, not to accepting input or creating a canvas through the startup sheet. The first launch (printed as `cold_median_seconds`, one sample) is the first process launch in a script run, after the Release build step; if that build is already up to date, it is not the first launch after building. macOS caches are neither flushed nor controlled, so this is never a reboot-cold result. Warm runs start new processes from the same build, one second after each previous process exits, with five runs per median.
- **Idle:** Open a generated, blank white 800 × 600 PNG in a fresh Release process to display an empty canvas without the startup sheet or manual input. After the window appears, leave the process untouched for 10 s and sample its physical footprint (not RSS). From then, take 30 approximately one-second CPU intervals. Convert each cumulative user + system CPU delta from Mach ticks to nanoseconds with the host timebase before dividing by elapsed wall time. Mean is total CPU time divided by total wall time; max is the highest interval. 100% means one fully used core. Memory is one snapshot, not a median or a peak.
- **Undo snapshot:** The script compiles the unmodified `whyDTMHP/HistoryBitmap.swift` with `swiftc -O` together with `scripts/performance/UndoSnapshot/UndoSnapshot.swift`, which fills a 2560 × 1800 bitmap laid out like the canvas (sRGB, premultiplied RGBA8) and times 11 captures and restores on the main thread for a blank and a random-noise canvas.
- **CPU calibration:** `xcrun swift test --package-path scripts/performance` checks the sampler against a busy-looping child process (about 100% of one core) and a sleeping one (about 0%).

The script measures the app; it does not tune it or make performance targets into test gates.
