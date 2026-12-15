#!/bin/sh
# Phase 1 helper (macOS). Re-imports the project so new class_name files are
# registered, then runs one headless script from Scripts/Net and prints the exit code.
# Usage:  sh tools/run_godot.sh phase1_checks sim
#         sh tools/run_godot.sh phase1_checks codec
#         sh tools/run_godot.sh replay_harness
# Override the Godot binary with:  GODOT=/path/to/Godot sh tools/run_godot.sh ...
if [ -z "$GODOT" ]; then
	for g in /Applications/Godot.app/Contents/MacOS/Godot /Users/Shared/Godot.app/Contents/MacOS/Godot; do
		[ -x "$g" ] && GODOT="$g" && break
	done
fi
[ -x "$GODOT" ] || { echo "Godot not found. Set GODOT=/path/to/Godot"; exit 2; }
cd "$(dirname "$0")/.." || exit 2
"$GODOT" --headless --path . --import >/dev/null 2>&1
name="$1"; shift
"$GODOT" --headless --path . -s "res://Scripts/Net/$name.gd" -- "$@"
code=$?
if [ $code -eq 0 ]; then echo "EXIT_CODE: 0 (PASS)"; else echo "EXIT_CODE: $code (FAIL)"; fi
exit $code
