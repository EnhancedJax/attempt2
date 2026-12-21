#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

RUN_IMPORT=0
for arg in "$@"; do
	case "$arg" in
		--import)
			RUN_IMPORT=1
			;;
		-h|--help)
			echo "Usage: $0 [--import]"
			echo "  --import   Run 'godot --headless --path . --import' before tests (required on fresh checkouts/CI)"
			exit 0
			;;
		*)
			echo "Unknown option: $arg" >&2
			exit 2
			;;
	esac
done

GODOT_BIN="${GODOT_BIN:-}"
if [[ -z "$GODOT_BIN" ]]; then
	if command -v godot >/dev/null 2>&1; then
		GODOT_BIN="$(command -v godot)"
	elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
		GODOT_BIN="/Applications/Godot.app/Contents/MacOS/Godot"
	else
		echo "ERROR: Godot binary not found. Set GODOT_BIN or add 'godot' to PATH." >&2
		exit 1
	fi
fi

echo "Using Godot: $("$GODOT_BIN" --headless --version)"

LOG_DIR="$(mktemp -d)"
trap 'rm -rf "$LOG_DIR"' EXIT

if [[ "$RUN_IMPORT" -eq 1 || ! -d "$ROOT_DIR/.godot" ]]; then
	echo "Running Godot headless import..."
	"$GODOT_BIN" --headless --path . --import >"$LOG_DIR/import.log" 2>&1
	if grep -En '^[[:space:]]*(SCRIPT ERROR:|Parse Error:)' "$LOG_DIR/import.log"; then
		echo "Import failed with script/parse errors." >&2
		exit 1
	fi
fi

echo "Running headless test suite..."
set +e
"$GODOT_BIN" --headless --path . --script res://tests/test_runner.gd 2>&1 | tee "$LOG_DIR/test.log"
TEST_EXIT="${PIPESTATUS[0]}"
set -e

if [[ "$TEST_EXIT" -ne 0 ]]; then
	echo "Test runner exited with status $TEST_EXIT." >&2
	exit "$TEST_EXIT"
fi

# Catch Godot runtime/parse errors that do not change exit code.
# Ignore Godot's benign headless shutdown resource-count diagnostic line only.
FILTERED_LOG="$LOG_DIR/test_filtered.log"
grep -Ev '^ERROR: [0-9]+ resources still in use at exit' "$LOG_DIR/test.log" >"$FILTERED_LOG" || true

if grep -En '^[[:space:]]*(SCRIPT ERROR:|ERROR:|Parse Error:)' "$FILTERED_LOG"; then
	echo "Detected runtime or parse errors in headless test log." >&2
	exit 1
fi

if ! grep -Eq '^Results: [1-9][0-9]* passed, 0 failed$' "$LOG_DIR/test.log"; then
	echo "Missing expected passing results marker in test output." >&2
	exit 1
fi

echo "All headless tests passed with zero runtime/parse errors."
