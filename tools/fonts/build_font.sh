#!/usr/bin/env bash
# Rebuilds assets/fonts/OpenSans-ExtraBold.woff2 (see build_font.py).
# Needs npm, Python 3 and: pip install fonttools brotli
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(cd "$tmp" && npm pack --silent @fontsource-variable/open-sans@5.3.0 >/dev/null && tar xzf ./*.tgz)
python3 tools/fonts/build_font.py "$tmp/package" assets/fonts/OpenSans-ExtraBold.woff2
sed -n '/^Copyright/,$p' "$tmp/package/LICENSE" | sed '1s/ OpenSans-Italic.*$//' > assets/fonts/OFL.txt
