"""Lists every character the game can show in the font's import settings.

The font is drawn from distance fields (MSDF). Making a distance field for a
glyph is slow (several ms each on a phone), so the importer makes them all
once, at import time, and stores them in the imported font: the game never
makes one while it runs (no hitch the first time a letter shows up, a fast
start). This writes the "preload" list of
assets/fonts/OpenSans-ExtraBold.woff2.import: printable ASCII plus every
character in a string in scripts/*.gd (all the translations in lang.gd).
Run it after adding text, then import again (godot --headless --import);
run_tests.gd fails if a character is missing.

Usage: python3 tools/fonts/preload_chars.py
"""
import glob
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
IMPORT = os.path.join(ROOT, "assets", "fonts", "OpenSans-ExtraBold.woff2.import")

chars = set(range(32, 127))
for path in glob.glob(os.path.join(ROOT, "scripts", "*.gd")):
    with open(path, encoding="utf-8") as f:
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', f.read()):
            chars.update(ord(c) for c in m.group(1) if ord(c) >= 32)
# Box-drawing characters only appear in debug names; skip anything the font lacks.
chars = [c for c in chars if not (0x2500 <= c <= 0x25FF)]


# The most used first (capitals, digits, punctuation, then small letters):
# they land on the same few glyph textures, so a line of text mostly draws
# from one texture (fewer draw calls).
def group(c):
    ch = chr(c)
    if c < 128 and (ch.isupper() or ch.isdigit() or ch in " :!?.,%-+/'()"):
        return 0
    if c < 128 and ch.islower():
        return 1
    if c < 128:
        return 2
    return 3 if ch.isupper() else 4


chars.sort(key=lambda c: (group(c), c))

entry = ('preload=[{\n"chars": [%s],\n"glyphs": [],\n"name": "Game text",\n'
         '"size": Vector2i(16, 0)\n}]' % ", ".join(str(c) for c in chars))
with open(IMPORT, encoding="utf-8") as f:
    text = f.read()
text, n = re.subn(r"^preload=\[(\]|\{.*?\}\])$", lambda m: entry, text, count=1, flags=re.S | re.M)
assert n == 1, "no preload line in " + IMPORT
with open(IMPORT, "w", encoding="utf-8") as f:
    f.write(text)
print(len(chars), "characters ->", os.path.relpath(IMPORT, ROOT))
