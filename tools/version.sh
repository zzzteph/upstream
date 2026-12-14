#!/usr/bin/env bash
# The game's version, from the number of commits: every commit (every change,
# however small) is one step, and the digits carry like a counter:
#   1 -> 0.0.1, 9 -> 0.0.9, 10 -> 0.1.0, 99 -> 0.9.9, 100 -> 1.0.0
# Writes it to project.godot (application/config/version: shown on the menu),
# to the Android export presets (the version name, and the commit count as
# the version code, which Google Play needs to grow with every upload) and to
# the Windows preset (the exe's file and product version, as 0.6.9.0).
# Run by the deploy, Android and Windows workflows; needs the whole history
# (actions/checkout with fetch-depth: 0). Prints the version.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "$(git rev-parse --is-shallow-repository)" = "true" ]; then
  echo "version.sh: shallow clone - fetch the whole history to count commits" >&2
  exit 1
fi
n=$(git rev-list --count HEAD)
name="$((n / 100)).$(((n / 10) % 10)).$((n % 10))"
sed -i "s/^config\/version=.*/config\/version=\"$name\"/" project.godot
grep -q "^config/version=\"$name\"" project.godot
sed -i "s/^version\/code=.*/version\/code=$n/; s/^version\/name=.*/version\/name=\"$name\"/" export_presets.cfg
sed -i "s/^application\/\(file\|product\)_version=.*/application\/\1_version=\"$name.0\"/" export_presets.cfg
grep -q "^application/file_version=\"$name.0\"" export_presets.cfg
echo "$name"
