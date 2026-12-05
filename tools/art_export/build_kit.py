# Art kit, last step (run by make_art_kit.sh): turns export_art.gd's raw
# renders into a kit an artist can work from.
#   python3 build_kit.py <raw dir> <kit dir>
# - every PNG converted from premultiplied to straight alpha (what drawing
#   apps expect), same folders and names;
# - a labelled contact sheet per folder (_sheet_*.png, on a checkerboard so
#   transparency shows) and one overview, 00_overview.png;
# - 00_palettes.png: the five zones' colours;
# - manifest.csv: every file, what it is and its size in the game;
# - README.txt: the brief (copied from art_brief.txt next to this script).
import csv, json, os, shutil, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

raw, kit = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
if os.path.exists(kit):
    shutil.rmtree(kit)
os.makedirs(kit)

FONT_PATHS = ["/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]
def font(size, bold=False):
    for p in FONT_PATHS[::-1] if bold else FONT_PATHS:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()

# 1. Straight alpha.
pngs = []
for d, _, files in os.walk(raw):
    for f in sorted(files):
        src = os.path.join(d, f)
        rel = os.path.relpath(src, raw)
        dst = os.path.join(kit, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if f.endswith(".png"):
            a = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32)
            al = a[..., 3:4]
            rgb = np.where(al > 0, np.clip(a[..., :3] * 255.0 / np.maximum(al, 1), 0, 255), 0)
            out = np.concatenate([rgb, al], axis=2).astype(np.uint8)
            Image.fromarray(out, "RGBA").save(dst, optimize=True)
            pngs.append(rel)
        elif f not in ("manifest.tsv", "palettes.json"):
            shutil.copy(src, dst)

# 2. Manifest.
rows = []
with open(os.path.join(raw, "manifest.tsv")) as fh:
    for i, line in enumerate(fh):
        if i == 0 or not line.strip():
            continue
        path, what, size = (line.rstrip("\n").split("\t") + ["", ""])[:3]
        w, h = Image.open(os.path.join(kit, path)).size
        rows.append([path, what, "%d x %d" % (w, h), size])
with open(os.path.join(kit, "manifest.csv"), "w", newline="") as fh:
    wr = csv.writer(fh)
    wr.writerow(["file", "what it is", "exported size (px)", "size in the game"])
    wr.writerows(rows)

# 3. Contact sheets.
def checker(w, h, s=12):
    img = Image.new("RGBA", (w, h), (205, 205, 205, 255))
    d = ImageDraw.Draw(img)
    for y in range(0, h, s):
        for x in range((y // s) % 2 * s, w, s * 2):
            d.rectangle([x, y, x + s - 1, y + s - 1], fill=(235, 235, 235, 255))
    return img

def sheet(files, title, out, thumb=200, cols=6, label_lines=2):
    if not files:
        return
    pad, lab = 14, 16 * label_lines + 8
    rows_n = (len(files) + cols - 1) // cols
    W = cols * (thumb + pad) + pad
    H = 70 + rows_n * (thumb + lab + pad) + pad
    img = Image.new("RGBA", (W, H), (28, 36, 44, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, 18), title, fill=(255, 201, 40), font=font(30, True))
    f_lab = font(13)
    for k, rel in enumerate(files):
        x = pad + (k % cols) * (thumb + pad)
        y = 70 + (k // cols) * (thumb + lab + pad)
        im = Image.open(os.path.join(kit, rel)).convert("RGBA")
        im.thumbnail((thumb, thumb), Image.LANCZOS)
        cell = checker(thumb, thumb)
        cell.alpha_composite(im, ((thumb - im.width) // 2, (thumb - im.height) // 2))
        img.paste(cell, (x, y))
        name = os.path.splitext(os.path.basename(rel))[0]
        lines, cur = [], ""
        for part in name.split("_"):
            t = (cur + "_" + part) if cur else part
            if d.textlength(t, font=f_lab) > thumb:
                lines.append(cur); cur = part
            else:
                cur = t
        lines.append(cur)
        for j, ln in enumerate(lines[:label_lines]):
            d.text((x, y + thumb + 4 + j * 16), ln, fill=(220, 230, 236), font=f_lab)
    img.convert("RGB").save(out, optimize=True)

groups = {}
for rel in pngs:
    groups.setdefault(os.path.dirname(rel), []).append(rel)
titles = {
    "board/zone1_sewer": "Board pieces - zone 1 (Sewer)", "board/zone2_factory": "Board pieces - zone 2 (Factory)",
    "board/zone3_neon": "Board pieces - zone 3 (Neon)", "board/zone4_magma": "Board pieces - zone 4 (Magma)",
    "board/zone5_space": "Board pieces - zone 5 (Space)", "characters": "Valvy and the hand", "effects": "Effect sprites (white, tinted in the game)",
    "frames": "Empty frames: buttons, panels, bars (no text)", "icons": "Icons", "hud": "In-game HUD (from the game)",
    "menu": "Menu (from the game)", "panels": "Panels (from the game)", "screens": "Screens, for context",
}
for g, files in sorted(groups.items()):
    name = g.replace("/", "_")
    big = g in ("screens",)
    sheet(files, titles.get(g, g), os.path.join(kit, "_sheet_%s.png" % name), thumb=260 if big else 200, cols=5 if big else 6)

# 4. Overview: zone 1 board, characters, icons, frames, menu, HUD, panels.
order = ["board/zone1_sewer", "characters", "icons", "frames", "menu", "hud", "panels", "effects"]
ov = [r for g in order for r in groups.get(g, [])]
sheet(ov, "Upstream - every graphic (zone 1; other zones are recolours)", os.path.join(kit, "00_overview.png"), thumb=150, cols=10)

# 5. Palettes.
pals = json.load(open(os.path.join(raw, "palettes.json")))
keys = ["bg_top", "bg_bottom", "board", "tile", "tile_hi", "rock", "rock_dark", "rock_hi", "metal", "metal_dark", "metal_light",
        "brass", "brass_dark", "channel", "goo", "accent", "wall"]
sw, pad = 92, 16
img = Image.new("RGB", (pad * 2 + 170 + len(keys) * (sw + 6), 90 + len(pals) * (sw + 40)), (28, 36, 44))
d = ImageDraw.Draw(img)
d.text((pad, 18), "Zone colours (the game changes zone every 25 rows; the water is the same blue everywhere)", fill=(255, 201, 40), font=font(26, True))
for zi, p in enumerate(pals):
    y = 80 + zi * (sw + 40)
    d.text((pad, y + 20), "Zone %d\n%s\n(%s)" % (p["zone"], p["name"].title(), p["background_decoration"]), fill=(230, 238, 244), font=font(16, True))
    for ki, k in enumerate(keys):
        x = pad + 170 + ki * (sw + 6)
        c = p["colors"].get(k, "#000000")
        d.rectangle([x, y, x + sw, y + sw - 26], fill=c, outline=(10, 14, 18))
        d.text((x, y + sw - 22), k, fill=(220, 230, 236), font=font(12))
        d.text((x, y + sw - 8), c, fill=(150, 165, 175), font=font(11))
img.save(os.path.join(kit, "00_palettes.png"), optimize=True)
json.dump(pals, open(os.path.join(kit, "palettes.json"), "w"), indent=2)

# 6. The brief.
shutil.copy(os.path.join(here, "art_brief.txt"), os.path.join(kit, "README.txt"))
print("kit: %d images, %d sheets -> %s" % (len(pngs), len(groups) + 2, kit))
