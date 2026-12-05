#!/usr/bin/env bash
# Makes the art kit: every graphic the game draws as its own transparent PNG,
# with contact sheets, the zone palettes and a brief for redrawing by hand.
# See DEVELOPMENT.md, "Art kit".
#   tools/art_export/make_art_kit.sh    -> build/art/upstream-art-kit/ and build/art/upstream-art-kit.zip
# Needs: Godot 4.7 ($GODOT, default "godot"), xvfb-run (Mesa's software
# OpenGL is enough), Python 3 with numpy and Pillow, zip. Takes a few minutes.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
OUT=build/art
RAW=$OUT/raw
KIT=$OUT/upstream-art-kit
mkdir -p "$OUT"

# A clean player (walkthrough done, English, a best score on the menu) and a
# phone-sized window (override.cfg, removed again on exit); --uiscale=2.25
# lays the screen out as a 1080 x 1920 phone does.
data=$(mktemp -d)
trap 'rm -rf "$data"; rm -f override.cfg' EXIT
mkdir -p "$data/godot/app_userdata/Upstream"
printf '[scores]\n\nscore_medium=850\n\n[flags]\n\ntutorial_done=true\n\n[settings]\n\nlanguage="en"\n' \
	> "$data/godot/app_userdata/Upstream/upstream.cfg"
printf '[display]\n\nwindow/size/window_width_override=1080\nwindow/size/window_height_override=1920\n' > override.cfg
rm -rf "$RAW"
XDG_DATA_HOME="$data" ART_OUT="$PWD/$RAW" xvfb-run -a -s "-screen 0 1200x2000x24" "$GODOT" --path . \
	--rendering-driver opengl3 --fixed-fps 60 --script res://tools/art_export/export_art.gd -- --uiscale=2.25
rm -f override.cfg
grep -q . "$RAW/manifest.tsv"

python3 tools/art_export/build_kit.py "$RAW" "$KIT"
rm -f "$OUT/upstream-art-kit.zip"
(cd "$OUT" && zip -qr upstream-art-kit.zip upstream-art-kit)
ls -la "$OUT/upstream-art-kit.zip"
