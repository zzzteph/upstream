#!/usr/bin/env bash
# Makes the Google Play / YouTube trailer: build/trailer/upstream-trailer-<lang>.mp4
# (1920x1080, 60 fps, about 30 s). See DEVELOPMENT.md, "Store trailer".
#   tools/trailer/make_trailer.sh [lang]          (lang: a key of "text" in edit.json; default en)
#   tools/trailer/make_trailer.sh [lang] --edit   (skip the recording: re-cut the last take)
# EDIT=tools/trailer/edit_social.json makes the vertical social clip instead
# (Reddit, Shorts: 1080x1920, about 25 s): build/trailer/upstream-social-<lang>.mp4.
# Needs: Godot 4.7 ($GODOT, default "godot"), xvfb-run (Mesa's software
# OpenGL is enough), ffmpeg, Node with Playwright's Chromium, Python 3 + numpy.
#
# 1. capture.gd plays the game in Godot's movie maker at a phone's 1080x1920
#    (the menu, a run by Valvy, the leak). Rendering is slower than real time
#    (about 15-30 minutes); every frame is still exact.
# 2. render_overlays.js draws the phone bezel, the nameplate, the captions and
#    the end card (overlay.html).
# 3. compose.py cuts the take at edit.json's "segs", lays it out and adds the
#    captions, the game's sounds and a synthesized music bed (music.py).
set -euo pipefail
cd "$(dirname "$0")/../.."
LANG_CODE=${1:-en}
GODOT=${GODOT:-godot}
EDIT=${EDIT:-tools/trailer/edit.json}
OUT=build/trailer
jq_() { python3 -c "import json,sys; print(json.load(open('$EDIT')).get(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ''))" "$@"; }
NAME=$(jq_ name trailer)
TAKE=$OUT/take-$NAME-$LANG_CODE
OV=$OUT/overlays-$NAME-$LANG_CODE
mkdir -p "$OUT"

if [ "${2:-}" != "--edit" ]; then
	# A clean player: its own save (tutorial done, a best score on the menu,
	# the language), and a phone-sized window via override.cfg (Godot reads it
	# at start; removed again on exit).
	data=$(mktemp -d)
	trap 'rm -rf "$data"; rm -f override.cfg' EXIT
	mkdir -p "$data/godot/app_userdata/Upstream"
	printf '[scores]\n\nscore_medium=850\n\n[flags]\n\ntutorial_done=true\n\n[settings]\n\nlanguage="%s"\n' "$LANG_CODE" \
		> "$data/godot/app_userdata/Upstream/upstream.cfg"
	printf '[display]\n\nwindow/size/window_width_override=1080\nwindow/size/window_height_override=1920\n' > override.cfg
	rm -rf "$TAKE"
	mkdir -p "$TAKE"
	XDG_DATA_HOME="$data" TRAILER_SEED=$(jq_ seed) MENU_S=$(jq_ menu_s) RUN_S=$(jq_ run_s) END_S=$(jq_ end_s) \
		FONT_OUT="$PWD/$OUT/font.woff2" \
		xvfb-run -a -s "-screen 0 1200x2000x24" "$GODOT" --path . --rendering-driver opengl3 \
		--write-movie "$TAKE/f.png" --fixed-fps 60 --script res://tools/trailer/capture.gd | tee "$TAKE.log"
	rm -f override.cfg
fi

rm -rf "$OV"
node tools/trailer/render_overlays.js "$EDIT" "$LANG_CODE" "$OUT/font.woff2" "$OV"
python3 tools/trailer/compose.py "$EDIT" "$TAKE" "$OV" "$OUT/upstream-$NAME-$LANG_CODE.mp4"
