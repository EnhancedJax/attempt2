#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SKIP_IMPORT=0
BUILD_ONLY=0
CHECK_SCRIPTS=0
EXTRA_ARGS=()

while [[ $# -gt 0 ]]; do
	case "$1" in
		--skip-import)
			SKIP_IMPORT=1
			shift
			;;
		--build-only)
			BUILD_ONLY=1
			shift
			;;
		--check-scripts)
			CHECK_SCRIPTS=1
			shift
			;;
		-h|--help)
			cat <<EOF
Usage: $0 [options] [-- <godot args...>]

Imports assets, updates build info, and launches the game without opening the
Godot editor.

Options:
  --skip-import    Skip 'godot --headless --path . --import' (faster relaunch)
  --check-scripts  Run headless script compile check before launching
  --build-only     Prepare the project without launching the game window
  -h, --help       Show this help message

Environment:
  GODOT_BIN        Path to the Godot executable (auto-detected if unset)
EOF
			exit 0
			;;
		--)
			shift
			EXTRA_ARGS=("$@")
			break
			;;
		*)
			echo "Unknown option: $1" >&2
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

if [[ "$SKIP_IMPORT" -eq 0 || ! -d "$ROOT_DIR/.godot" ]]; then
	echo "Importing assets..."
	"$GODOT_BIN" --headless --path . --import >"$LOG_DIR/import.log" 2>&1
	if grep -En '^[[:space:]]*(SCRIPT ERROR:|Parse Error:)' "$LOG_DIR/import.log"; then
		echo "Import failed with script/parse errors." >&2
		exit 1
	fi
fi

if [[ "$CHECK_SCRIPTS" -eq 1 ]]; then
	COMPILE_CHECK="$ROOT_DIR/.agents/skills/godot-gdscript/assets/check_scripts_compile.gd"
	if [[ -f "$COMPILE_CHECK" ]]; then
		echo "Checking script compilation..."
		if ! "$GODOT_BIN" --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd >"$LOG_DIR/compile.log" 2>&1; then
			cat "$LOG_DIR/compile.log" >&2
			echo "Script compile check failed." >&2
			exit 1
		fi
		if grep -En '^[[:space:]]*(SCRIPT ERROR:|Parse Error:)' "$LOG_DIR/compile.log"; then
			echo "Script compile check reported errors." >&2
			exit 1
		fi
	fi
fi

BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo "0")"
BUILD_TIME="$(date "+%Y-%m-%d %H:%M:%S")"
cat > tables/build_info.json <<EOF
{
	"build_number": "$BUILD_NUMBER",
	"build_time": "$BUILD_TIME"
}
EOF
echo "Prepared build #$BUILD_NUMBER ($BUILD_TIME)"

if [[ "$BUILD_ONLY" -eq 1 ]]; then
	exit 0
fi

echo "Starting game..."
if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
	exec "$GODOT_BIN" --path . "${EXTRA_ARGS[@]}"
else
	exec "$GODOT_BIN" --path .
fi
