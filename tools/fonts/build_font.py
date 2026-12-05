"""Builds assets/fonts/OpenSans-ExtraBold.woff2, the game's only font.

Open Sans is the font Godot ships as its default (SemiBold). The game used to
thicken that with FontVariation.variation_embolden, but emboldened outlines
cross themselves at sharp corners, and distance-field (MSDF) text shows those
crossings as little arrows inside letters. A real ExtraBold has clean outlines,
so it can be drawn from distance fields: one small glyph texture for every
size and outline instead of a 4 MB texture per size and outline.

Source: the variable Open Sans from Fontsource (npm @fontsource-variable/open-sans),
SIL Open Font License 1.1 (no Reserved Font Name). This pins the weight axis
at 800 and merges the Latin, Latin Extended, Cyrillic and Cyrillic Extended
subsets (every language in lang.gd) into one file.

Usage: python3 build_font.py <fontsource package dir> <out.woff2>
Needs: pip install fonttools brotli
"""
import os
import sys
import tempfile

from fontTools import merge
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

WEIGHT = 800
SUBSETS = ["latin", "latin-ext", "cyrillic", "cyrillic-ext"]

pkg, out = sys.argv[1], sys.argv[2]
tmp = tempfile.mkdtemp()
parts = []
for sub in SUBSETS:
    f = TTFont(os.path.join(pkg, "files", f"open-sans-{sub}-wght-normal.woff2"))
    inst = instancer.instantiateVariableFont(f, {"wght": WEIGHT}, updateFontNames=False)
    inst.flavor = None
    path = os.path.join(tmp, sub + ".ttf")
    inst.save(path)
    parts.append(path)

font = merge.Merger().merge(parts)
names = font["name"]
for rec in list(names.names):
    if rec.nameID in (1, 3, 4, 6, 13, 14, 16, 17):
        names.removeNames(nameID=rec.nameID)
names.setName("Open Sans ExtraBold", 1, 3, 1, 0x409)
names.setName("Open Sans ExtraBold (Upstream subset)", 3, 3, 1, 0x409)
names.setName("Open Sans ExtraBold", 4, 3, 1, 0x409)
names.setName("OpenSans-ExtraBold", 6, 3, 1, 0x409)
# The licence travels inside the file too (the OFL asks for it with every copy).
names.setName("This Font Software is licensed under the SIL Open Font License, Version 1.1. "
              "This license is available with a FAQ at: https://openfontlicense.org", 13, 3, 1, 0x409)
names.setName("https://openfontlicense.org", 14, 3, 1, 0x409)
font["OS/2"].usWeightClass = WEIGHT
font.flavor = "woff2"
font.save(out)
print(out, os.path.getsize(out), "bytes,", len(font.getGlyphOrder()), "glyphs")
