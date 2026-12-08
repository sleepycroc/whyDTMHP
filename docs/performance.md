# Release performance

## Baseline

Measured on December 8, 2026 (UTC) from checkout
`fe5ddadee5b1364db8b9fa21f5ce41cba9d6503c` with the CPU timebase correction applied. The app sources match `main` at
`2b27bf218ee1062d973ea2ec15fb51f95d1aad96`, with dark mode (#19) and without paste/drop (#18).
Host: Mac15,11 (Apple M3 Max, arm64), macOS 26.6.2 (25G83), Xcode 27.2 (27B52), Swift 6.4.2.

| Metric | Release result | v0.1 target | Comparison |
| --- | --- | --- | --- |
| App size | 620 KiB allocated (0.635 MB); stripped executable 601,856 bytes | ≤ 5 MB | Meets |
| First document window | Cold 0.230947 s (n=1); warm median 0.259849 s (n=5) | ≤ 0.3 s | Both meet |
| Idle CPU | 0.086882% mean, 2.230483% max (30 samples) | 0% | Misses |
| Idle memory | 42.22 MB physical footprint after 10 s (42,222,432 bytes) | 30–50 MB | Meets |

Warm runs in order (seconds): 0.276108, 0.252986, 0.280444, 0.259849, 0.223047.

## Reproduce

From the repository root, on a logged-in macOS desktop with Xcode selected, quit any running copy of whyDTMHP and run:

```sh
./scripts/measure-performance.sh
```

Leave the desktop unlocked and don't interact with the app during the run. No Accessibility or synthetic input is needed. Run without concurrent builds or other heavy work for comparable results. The script prints the source SHA, host and toolchain versions, raw samples and summaries to stdout; build output goes to stderr. Set `DERIVED_DATA_PATH` to override the default (`$TMPDIR/whyDTMHP-performance`).

- **Size:** `du -sk` reports allocated KiB for the Release `.app`, excluding its separate dSYM. The build enables deployment postprocessing and stripping; `stat -f %z` measures the stripped Mach-O in bytes. The target is compared in decimal MB (1 MB = 1,000,000 bytes).
- **Launch:** The monotonic timer starts immediately before spawning the app executable. The probe polls the on-screen Core Graphics window list every 5 ms and stops at the first layer-0 window owned by that PID. This is time to window visibility, not to accepting input or creating a canvas through the startup sheet. “Cold” is the first process launch after building (one sample, also its median); macOS caches are neither flushed nor controlled, so this is not a reboot-cold result. Warm runs start new processes from the same build, one second after each previous process exits, with five runs per median.
- **Idle:** Open a generated, blank white 800 × 600 PNG in a fresh Release process to display an empty canvas without the startup sheet or manual input. After the window appears, leave the process untouched for 10 s and sample its physical footprint (not RSS). From then, take 30 approximately one-second CPU intervals. Convert each cumulative user + system CPU delta from Mach ticks to nanoseconds with the host timebase before dividing by elapsed wall time. Mean is total CPU time divided by total wall time; max is the highest interval. 100% means one fully used core. Memory is one snapshot, not a median or a peak.

The script measures the app; it does not tune it or make performance targets into test gates.
