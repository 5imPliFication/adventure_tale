#!/usr/bin/env bash
# Runs content validation, unit tests, and a simulation smoke test.
# Fails if any step fails OR if Godot printed a script error (GDScript errors don't stop a test
# method from "returning", so they must be caught from the output).
set -u
cd "$(dirname "$0")/.."

status=0
run_step() {
	local name="$1"; shift
	local out
	out="$("$@" 2>&1)"
	local code=$?
	echo "$out" | grep -vE '^Godot Engine|^$'
	if [ $code -ne 0 ] || echo "$out" | grep -qE 'SCRIPT ERROR|Parse Error'; then
		echo ">>> $name: FAILED"
		status=1
	else
		echo ">>> $name: ok"
	fi
	echo
}

run_step "content" godot --headless --path . -s tools/validate_content.gd
run_step "unit tests" godot --headless --path . -s tests/run_tests.gd
run_step "simulation" godot --headless --path . -s tools/simulate.gd -- 200 1
run_step "ui smoke" godot --headless --path . -s tools/ui_smoke.gd
exit $status
