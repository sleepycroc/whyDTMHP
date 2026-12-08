"""Run the hosted macOS tests, retrying only when XCTest never starts."""

from __future__ import annotations

import os
import re
import signal
import subprocess
import sys
import threading
from contextlib import suppress
from pathlib import Path
from typing import Final

# The observed Xcode handshake failure takes 360+ seconds to report.
START_DEADLINE_SECONDS: Final = 330
TEST_PROGRESS: Final = re.compile(rb"Test (Suite|Case) '")
TEST_HOST: Final = "whyDTMHP"


def run_tests(command: list[str], start_deadline: float) -> int | None:
    """Return the exit status, or None if no test progress appeared before the deadline.

    Output is streamed live. Once a suite or case reports progress, the run has no
    deadline of its own; the job's timeout-minutes bounds it.
    """
    with subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        start_new_session=True,
    ) as process:
        settled = threading.Event()

        def stream() -> None:
            for line in process.stdout:
                sys.stdout.buffer.write(line)
                sys.stdout.buffer.flush()
                if TEST_PROGRESS.match(line):
                    settled.set()
            settled.set()

        reader = threading.Thread(target=stream, daemon=True)
        reader.start()
        if settled.wait(timeout=start_deadline):
            status = process.wait()
            reader.join()
            return status if status >= 0 else 128 - status

        print(f"XCTest reported no progress within {start_deadline:g}s; stopping it.", flush=True)
        with suppress(ProcessLookupError):
            os.killpg(process.pid, signal.SIGTERM)
        with suppress(subprocess.TimeoutExpired):
            process.wait(timeout=10)
        with suppress(ProcessLookupError):
            os.killpg(process.pid, signal.SIGKILL)
        process.wait()
        reader.join()
        return None


def run_with_retry(command: list[str], start_deadline: float = START_DEADLINE_SECONDS) -> int:
    for attempt in (1, 2):
        print(f"XCTest attempt {attempt}/2", flush=True)
        status = run_tests(command, start_deadline)
        if status is not None:
            return status
        if attempt == 1:
            print("::warning::No XCTest suite or case started before the deadline; retrying once.", flush=True)
            # The test host is launched outside xcodebuild's process group.
            subprocess.run(["pkill", "-x", TEST_HOST], check=False)

    print("::error::XCTest reported no progress before either start deadline.", flush=True)
    return 124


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
    return run_with_retry([*command, "test-without-building"])


if __name__ == "__main__":
    sys.exit(main())
