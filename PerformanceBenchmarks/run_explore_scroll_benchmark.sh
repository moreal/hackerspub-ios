#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TEST_SOURCE="$SCRIPT_DIR/ExploreScrollBenchmarkUITests.swift"
PARSER="$SCRIPT_DIR/parse_sample.py"
SOURCE_WORKTREE=""
OUTPUT_DIR=""
DEVICE_UDID=""
LABEL=""
GESTURE_MODE="coordinate"
SAMPLE_DURATION=45
SAMPLE_INTERVAL_MS=3

usage() {
    echo "Usage: $0 --source-worktree PATH --output PATH [options]"
    echo ""
    echo "Options:"
    echo "  --device-udid UDID       Booted Simulator (default: booted iPhone 17 Pro)"
    echo "  --label LABEL            Report label (default: source branch)"
    echo "  --gesture coordinate     Low-AX coordinate drag; default"
    echo "  --gesture swipe-up       Compatibility mode using XCUIApplication.swipeUp()"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --source-worktree) SOURCE_WORKTREE="$2"; shift 2 ;;
        --output) OUTPUT_DIR="$2"; shift 2 ;;
        --device-udid) DEVICE_UDID="$2"; shift 2 ;;
        --label) LABEL="$2"; shift 2 ;;
        --gesture) GESTURE_MODE="$2"; shift 2 ;;
        --help|-h) usage; exit 0 ;;
        *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "$SOURCE_WORKTREE" || -z "$OUTPUT_DIR" ]]; then
    usage >&2
    exit 2
fi
if [[ "$GESTURE_MODE" != "coordinate" && "$GESTURE_MODE" != "swipe-up" ]]; then
    echo "--gesture must be coordinate or swipe-up" >&2
    exit 2
fi

SOURCE_WORKTREE="$(cd "$SOURCE_WORKTREE" && pwd -P)"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd -P)"
if find "$OUTPUT_DIR" -mindepth 1 -maxdepth 1 -print -quit | grep -q .; then
    echo "Output directory must be empty: $OUTPUT_DIR" >&2
    exit 2
fi

if [[ ! -f "$SOURCE_WORKTREE/HackersPub.xcodeproj/project.pbxproj" ]]; then
    echo "Not a HackersPub iOS worktree: $SOURCE_WORKTREE" >&2
    exit 2
fi
if [[ -z "$DEVICE_UDID" ]]; then
    device_udids="$(xcrun simctl list devices booted | sed -n 's/.*iPhone 17 Pro (\([A-F0-9-]*\)) (Booted).*/\1/p')"
    DEVICE_UDID="${device_udids%%$'\n'*}"
fi
if [[ -z "$DEVICE_UDID" ]]; then
    echo "No booted iPhone 17 Pro Simulator found; pass --device-udid" >&2
    exit 1
fi
if [[ -z "$LABEL" ]]; then
    LABEL="$(git -C "$SOURCE_WORKTREE" branch --show-current)"
fi

INJECTED_TEST="$SOURCE_WORKTREE/HackersPubUITests/ExploreScrollBenchmarkUITests.swift"
if [[ -e "$INJECTED_TEST" || -L "$INJECTED_TEST" ]]; then
    echo "Refusing to replace existing path: $INJECTED_TEST" >&2
    exit 1
fi

TEST_PID=""
SAMPLE_PID=""
MARKER_PID=""
cleanup() {
    if [[ -n "$MARKER_PID" ]] && kill -0 "$MARKER_PID" 2>/dev/null; then
        kill "$MARKER_PID" 2>/dev/null || true
    fi
    if [[ -n "$SAMPLE_PID" ]] && kill -0 "$SAMPLE_PID" 2>/dev/null; then
        kill "$SAMPLE_PID" 2>/dev/null || true
    fi
    if [[ -n "$TEST_PID" ]] && kill -0 "$TEST_PID" 2>/dev/null; then
        kill "$TEST_PID" 2>/dev/null || true
    fi
    if [[ -L "$INJECTED_TEST" && "$(readlink "$INJECTED_TEST")" == "$TEST_SOURCE" ]]; then
        rm -f "$INJECTED_TEST"
    fi
}
trap cleanup EXIT INT TERM
ln -s "$TEST_SOURCE" "$INJECTED_TEST"

DERIVED_DATA="$OUTPUT_DIR/DerivedData"
RESULT_BUNDLE="$OUTPUT_DIR/Test.xcresult"
BUILD_LOG="$OUTPUT_DIR/build.log"
TEST_LOG="$OUTPUT_DIR/test.log"
SAMPLE_LOG="$OUTPUT_DIR/sample-command.log"
SAMPLE_REPORT="$OUTPUT_DIR/HackersPub.sample.txt"
RUN_METADATA="$OUTPUT_DIR/run-metadata.txt"
READY_NAME="hackerspub-explore-benchmark.ready"
START_NAME="hackerspub-explore-benchmark.start"
DONE_NAME="hackerspub-explore-benchmark.done"
DESTINATION="platform=iOS Simulator,id=$DEVICE_UDID"

echo "Building $LABEL from $SOURCE_WORKTREE"
xcodebuild \
    -project "$SOURCE_WORKTREE/HackersPub.xcodeproj" \
    -scheme HackersPub \
    -destination "$DESTINATION" \
    -derivedDataPath "$DERIVED_DATA" \
    -clonedSourcePackagesDirPath "$DERIVED_DATA/SourcePackages" \
    -only-testing:HackersPubUITests/ExploreScrollBenchmarkUITests/testExploreScrollBenchmark \
    build-for-testing >"$BUILD_LOG" 2>&1

xcrun simctl terminate "$DEVICE_UDID" pub.hackers.HackersPub 2>/dev/null || true

echo "Launching benchmark UI test"
xcodebuild \
    -project "$SOURCE_WORKTREE/HackersPub.xcodeproj" \
    -scheme HackersPub \
    -destination "$DESTINATION" \
    -derivedDataPath "$DERIVED_DATA" \
    -clonedSourcePackagesDirPath "$DERIVED_DATA/SourcePackages" \
    -resultBundlePath "$RESULT_BUNDLE" \
    -only-testing:HackersPubUITests/ExploreScrollBenchmarkUITests/testExploreScrollBenchmark \
    test-without-building >"$TEST_LOG" 2>&1 &
TEST_PID=$!

echo "Waiting for the post-warmup ready marker"
READY_PATH=""
RUNNER_DATA=""
RUNNER_DEVICE_UDID=""
RUNNER_DEVICE_ROOT=""
for _ in $(seq 1 1200); do
    if ! kill -0 "$TEST_PID" 2>/dev/null; then
        echo "UI test exited before the ready marker; see $TEST_LOG" >&2
        exit 1
    fi
    # Xcode normally executes UI tests on an ephemeral device beneath
    # ~/Library/Developer/XCTestDevices. That private device set is absent from
    # the default `simctl list`, so derive its root from the live runner path.
    runner_pids="$(pgrep -f '/HackersPubUITests-Runner.app/HackersPubUITests-Runner$' || true)"
    runner_pid="${runner_pids##*$'\n'}"
    if [[ "$runner_pid" =~ ^[0-9]+$ ]]; then
        runner_command="$(ps -p "$runner_pid" -o command= 2>/dev/null || true)"
        if [[ "$runner_command" == */data/Containers/Bundle/Application/* ]]; then
            candidate_root="${runner_command%%/data/Containers/Bundle/Application/*}"
            candidate_ready="$(find "$candidate_root/data/Containers/Data/Application" \
                -maxdepth 3 -type f -name "$READY_NAME" -print -quit 2>/dev/null || true)"
            if [[ -n "$candidate_ready" && -f "$candidate_ready" ]]; then
                RUNNER_DEVICE_ROOT="$candidate_root"
                RUNNER_DEVICE_UDID="$(basename "$candidate_root")"
                RUNNER_DATA="${candidate_ready%/Documents/$READY_NAME}"
                READY_PATH="$candidate_ready"
                break
            fi
        fi
    fi
    sleep 0.25
done
if [[ -z "$RUNNER_DEVICE_UDID" || -z "$READY_PATH" || ! -f "$READY_PATH" ]]; then
    echo "Timed out waiting for ready marker; see $TEST_LOG" >&2
    exit 1
fi

APP_PID=""
for _ in $(seq 1 100); do
    app_pids="$(pgrep -f "$RUNNER_DEVICE_ROOT/data/Containers/Bundle/Application/.*/HackersPub.app/HackersPub" || true)"
    APP_PID="${app_pids##*$'\n'}"
    if [[ "$APP_PID" =~ ^[0-9]+$ ]]; then
        break
    fi
    sleep 0.1
done
if [[ ! "$APP_PID" =~ ^[0-9]+$ ]]; then
    echo "Could not resolve the HackersPub PID" >&2
    exit 1
fi

{
    echo "label=$LABEL"
    echo "source_worktree=$SOURCE_WORKTREE"
    echo "source_commit=$(git -C "$SOURCE_WORKTREE" rev-parse HEAD)"
    echo "source_branch=$(git -C "$SOURCE_WORKTREE" branch --show-current)"
    echo "requested_device_udid=$DEVICE_UDID"
    echo "runner_device_udid=$RUNNER_DEVICE_UDID"
    echo "app_pid=$APP_PID"
    echo "gesture_mode=$GESTURE_MODE"
    echo "warmup_seconds=10"
    echo "scroll_seconds=45"
    echo "gesture_interval_seconds=3.75"
    echo "sample_duration_seconds=$SAMPLE_DURATION"
    echo "sample_interval_ms=$SAMPLE_INTERVAL_MS"
} >"$RUN_METADATA"

echo "Sampling HackersPub pid $APP_PID for ${SAMPLE_DURATION}s at ${SAMPLE_INTERVAL_MS}ms"
sample "$APP_PID" "$SAMPLE_DURATION" "$SAMPLE_INTERVAL_MS" \
    -mayDie -fullPaths -file "$SAMPLE_REPORT" >"$SAMPLE_LOG" 2>&1 &
SAMPLE_PID=$!

# Give `sample` a short attachment guard, then release the UI test. The fixed
# gesture schedule starts only after this marker is visible to the test runner.
sleep 0.5
printf '%s\n' "$GESTURE_MODE" >"$RUNNER_DATA/Documents/$START_NAME"

# Xcode deletes its ephemeral XCTestDevices clone soon after the test returns.
# Copy the completion marker while sampling/symbolication is still in progress.
(
    for _ in $(seq 1 600); do
        if [[ -f "$RUNNER_DATA/Documents/$DONE_NAME" ]]; then
            cp "$RUNNER_DATA/Documents/$DONE_NAME" "$OUTPUT_DIR/ui-test-metadata.txt"
            exit 0
        fi
        sleep 0.1
    done
    exit 1
) &
MARKER_PID=$!

SAMPLE_STATUS=0
wait "$SAMPLE_PID" || SAMPLE_STATUS=$?
SAMPLE_PID=""
if [[ $SAMPLE_STATUS -ne 0 ]]; then
    echo "sample failed with status $SAMPLE_STATUS; see $SAMPLE_LOG" >&2
    exit "$SAMPLE_STATUS"
fi

TEST_STATUS=0
wait "$TEST_PID" || TEST_STATUS=$?
TEST_PID=""
if [[ $TEST_STATUS -ne 0 ]]; then
    echo "UI test failed with status $TEST_STATUS; see $TEST_LOG" >&2
    exit "$TEST_STATUS"
fi

MARKER_STATUS=0
wait "$MARKER_PID" || MARKER_STATUS=$?
MARKER_PID=""
if [[ $MARKER_STATUS -eq 0 && -f "$OUTPUT_DIR/ui-test-metadata.txt" ]]; then
    cat "$OUTPUT_DIR/ui-test-metadata.txt" >>"$RUN_METADATA"
else
    echo "Warning: completion metadata was not copied before clone cleanup" >&2
fi

python3 "$PARSER" "$SAMPLE_REPORT" \
    --label "$LABEL" \
    --requested-duration "$SAMPLE_DURATION" \
    --requested-interval-ms "$SAMPLE_INTERVAL_MS" \
    --run-metadata "$RUN_METADATA" \
    --json-output "$OUTPUT_DIR/metrics.json" \
    --markdown-output "$OUTPUT_DIR/summary.md"

echo "Artifacts: $OUTPUT_DIR"
