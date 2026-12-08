#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
export LC_ALL=C
derived_data="${DERIVED_DATA_PATH:-${TMPDIR:-/tmp}/whyDTMHP-performance}"
package="$PWD/scripts/performance"
mkdir -p "$derived_data"
derived_data="$(cd "$derived_data" && pwd)"
scratch="$derived_data/performance-tool"

if [[ -n "$(git status --porcelain -- whyDTMHP whyDTMHP.xcodeproj)" ]]; then
    echo "Commit app and project changes before measuring so the source SHA identifies the build." >&2
    exit 1
fi

printf 'source_sha=%s\n' "$(git rev-parse HEAD)"
printf 'measured_at_utc=%s\n' "$(date -u +%FT%TZ)"
sysctl -n hw.model machdep.cpu.brand_string
uname -m
sw_vers
xcodebuild -version
xcrun swift --version

xcrun swift build --package-path "$package" --scratch-path "$scratch" -c release >&2
tool_dir="$(xcrun swift build --package-path "$package" --scratch-path "$scratch" -c release --show-bin-path)"
xcodebuild -project whyDTMHP.xcodeproj -scheme whyDTMHP -destination platform=macOS \
    -configuration Release -derivedDataPath "$derived_data" \
    DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES build >&2

app="$derived_data/Build/Products/Release/whyDTMHP.app"
bundle_size="$(du -sk "$app")"
printf 'bundle_allocated_kib=%s\n' "${bundle_size%%[[:space:]]*}"
printf 'stripped_binary_bytes=%s\n' "$(stat -f %z "$app/Contents/MacOS/whyDTMHP")"
xcrun swiftc -O -parse-as-library -o "$scratch/undo-snapshot" \
    whyDTMHP/HistoryBitmap.swift "$package/UndoSnapshot/UndoSnapshot.swift" >&2
"$scratch/undo-snapshot"
exec "$tool_dir/measure-performance" "$app"
