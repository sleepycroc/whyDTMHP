"""Run the hosted macOS tests, retrying only a pre-suite watchdog timeout."""

import os
import re
import shutil
import signal
import subprocess
import sys
from contextlib import suppress
from pathlib import Path
from tempfile import TemporaryFile
from typing import Final

# The observed Xcode handshake failure takes 360+ seconds to report.
WATCHDOG_SECONDS: Final = 330
TEST_PROGRESS: Final = re.compile(rb"Test (Suite|Case) ")


def run_tests(command: list[str]) -> int | None:
    """Return the exit status, or None for a timeout with no test progress."""
    with TemporaryFile() as log, subprocess.Popen(
        command,
        stdout=log,
        stderr=subprocess.STDOUT,
        start_new_session=True,
    ) as process:
        status: int | None
        try:
            status = process.wait(timeout=WATCHDOG_SECONDS)
        except subprocess.TimeoutExpired:
            status = process.poll()
            if status is None:
                print(f"XCTest watchdog fired after {WATCHDOG_SECONDS}s.", flush=True)
                with suppress(ProcessLookupError):
                    os.killpg(process.pid, signal.SIGTERM)
                with suppress(subprocess.TimeoutExpired):
                    process.wait(timeout=10)
                with suppress(ProcessLookupError):
                    os.killpg(process.pid, signal.SIGKILL)
                process.wait()

        log.seek(0)
        test_progress = status is None and any(TEST_PROGRESS.match(line) for line in log)
        log.seek(0)
        shutil.copyfileobj(log, sys.stdout.buffer)
        sys.stdout.buffer.flush()
        if test_progress:
            print("::error::XCTest timed out after reporting test progress; not retrying.")
            return 124
        return status


def main() -> int:
    command = [
        "xcodebuild",
        "-project", "whyDTMHP.xcodeproj",
        "-scheme", "whyDTMHP",
        "-destination", "platform=macOS",
        "-derivedDataPath", str(Path(os.environ["RUNNER_TEMP"]) / "whyDTMHP-build"),
    ]
    build = subprocess.run([*command, "build-for-testing"], check=False)
    if build.returncode:
        return build.returncode

    for attempt in (1, 2):
        print(f"XCTest attempt {attempt}/2", flush=True)
        status = run_tests([*command, "test-without-building"])
        if status is not None:
            return status if status >= 0 else 128 - status
        if attempt == 1:
            print("::warning::No XCTest suite or result reported before the watchdog; retrying once.", flush=True)

    print("::error::XCTest reported no progress before either watchdog deadline.")
    return 124


if __name__ == "__main__":
    sys.exit(main())
