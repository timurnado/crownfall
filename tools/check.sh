#!/usr/bin/env bash
# Refresh the class cache, compile every script, run the test suite.
cd "$(dirname "$0")/.."
timeout 120 godot --headless --path . --import 2>&1 | grep -iE "^ERROR|SCRIPT ERROR" | head -5
timeout 120 godot --headless --path . res://tools/check_scripts.tscn 2>&1 | grep -E "SCRIPT ERROR|at: GDScript|BROKEN|script check" | head -24
[ "$1" = "quick" ] || timeout 1200 godot --headless --path . -s tests/run_tests.gd 2>&1 | grep -E "FAIL|tests,|expected|only|slot|should"
