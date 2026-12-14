#!/usr/bin/env bash
# Re-takes the store page pictures in site/ (for thenakedcat.games) from the
# real game: site/icon.png and site/shots/01.jpg ... 05.jpg. site/game.json is
# written by hand. See DEVELOPMENT.md, "Store page (site/)".
#   tools/site/make_site.sh            (SITE_SEED=<n> to try another run)
# Needs: Godot 4.7 ($GODOT, default "godot") and xvfb-run (Mesa's software
# OpenGL is enough). Takes a few minutes.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}

# A clean player (walkthrough done, English) and a phone-sized window
# (override.cfg, removed again on exit); --uiscale=2.25 lays the screen out as
# a 1080 x 1920 phone does.
data=$(mktemp -d)
trap 'rm -rf "$data"; rm -f override.cfg' EXIT
mkdir -p "$data/godot/app_userdata/Upstream"
printf '[flags]\n\ntutorial_done=true\n\n[settings]\n\nlanguage="en"\n' \
	> "$data/godot/app_userdata/Upstream/upstream.cfg"
printf '[display]\n\nwindow/size/window_width_override=1080\nwindow/size/window_height_override=1920\n' > override.cfg
XDG_DATA_HOME="$data" xvfb-run -a -s "-screen 0 1200x2000x24" "$GODOT" --path . --audio-driver Dummy \
	--rendering-driver opengl3 --fixed-fps 60 --script res://tools/site/capture_site.gd -- --uiscale=2.25
# The app icon: the Google Play icon (icon.svg, full-bleed, 512 x 512).
cp store/graphics/icon-512x512.png site/icon.png
ls -la site/icon.png site/shots/
