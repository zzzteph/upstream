#!/usr/bin/env bash
# Performance benchmark: plays the real game through every phase and action
# and prints what each costs in CPU, drawing and memory (see bench.gd).
#   tools/perf/bench.sh [out.json]             phone-sized window, rendered (xvfb)
#   tools/perf/bench.sh --headless [out.json]  CPU only, no rendering
# Needs Godot 4.7 ($GODOT, default "godot"); the rendered run needs xvfb-run
# (Mesa's software OpenGL: its render times stand in for the GPU's work).
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
headless=0
if [ "${1:-}" = "--headless" ]; then headless=1; shift; fi
out=${1:-}
[ -n "$out" ] && out=$(realpath -m "$out")

# A clean player (walkthrough done, English); a 1080 x 1920 window laid out
# like a phone (override.cfg, removed again on exit).
data=$(mktemp -d)
trap 'rm -rf "$data"; rm -f override.cfg' EXIT
mkdir -p "$data/godot/app_userdata/Upstream"
printf '[flags]\n\ntutorial_done=true\n\n[settings]\n\nlanguage="en"\n' > "$data/godot/app_userdata/Upstream/upstream.cfg"
if [ $headless = 1 ]; then
	XDG_DATA_HOME="$data" BENCH_OUT="$out" "$GODOT" --headless --path . --fixed-fps 60 --script res://tools/perf/bench.gd
else
	printf '[display]\n\nwindow/size/window_width_override=1080\nwindow/size/window_height_override=1920\n' > override.cfg
	XDG_DATA_HOME="$data" BENCH_OUT="$out" xvfb-run -a -s "-screen 0 1200x2000x24" "$GODOT" --path . \
		--rendering-driver opengl3 --fixed-fps 60 --script res://tools/perf/bench.gd -- --uiscale=2.25
fi
