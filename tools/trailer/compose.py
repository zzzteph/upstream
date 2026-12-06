# Store trailer, last step (run by make_trailer.sh): cuts the recorded take
# into the trailer and composes the 1920x1080 video - or, for an edit with
# "layout": "vertical", the 1080x1920 social clip: the phone screen full
# frame, the captions across the top, then the end card.
#   python3 compose.py <edit.json> <take dir> <overlay dir> <out.mp4>
# The take is f%08d.png + f.wav at 60 fps (Godot's movie maker). From
# edit.json: "segs" [[start, end], ...] in take seconds, joined with "xfade"
# crossfades; "caps" [[name, start, end], ...] in trailer seconds; "side_in"
# when the nameplate fades in; "end_frames" (30 fps end card frames, faded in
# over the last half second); "music_db" / "sfx_db" levels. The music
# (music.py) is made to fit: its last chord lands on the end card.
import json, os, subprocess, sys
E = json.load(open(sys.argv[1]))
take, ov, out = sys.argv[2:5]
work = os.path.join(os.path.dirname(out), "work"); os.makedirs(work, exist_ok=True)
XF = float(E.get("xfade", 0.3)); FPS = 60
V = E.get("layout") == "vertical"
def run(cmd):
    print("+", " ".join(cmd)[:300]); subprocess.run(cmd, check=True)
# 1. The segments, at phone-screen size (540x960; full size for vertical).
segs = []
for i, (a, b) in enumerate(E["segs"]):
    f = os.path.join(work, "seg%02d.mkv" % i)
    n = round((b - a) * FPS)
    run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", str(FPS), "-start_number", str(round(a * FPS)),
         "-i", os.path.join(take, "f%08d.png"), "-ss", "%.4f" % a, "-t", "%.4f" % (b - a), "-i", os.path.join(take, "f.wav"),
         "-frames:v", str(n), "-vf", "scale=%s:flags=lanczos" % ("1080:1920" if V else "540:960"), "-c:v", "libx264", "-crf", "6", "-preset", "veryfast",
         "-pix_fmt", "yuv444p", "-c:a", "pcm_s16le", "-ar", "44100", "-ac", "2", f])
    segs.append((f, n / FPS))
# 2. Joined with short crossfades.
game = os.path.join(work, "game.mkv")
if len(segs) == 1:
    run(["ffmpeg", "-loglevel", "error", "-y", "-i", segs[0][0], "-c", "copy", game]); G = segs[0][1]
else:
    cmd = ["ffmpeg", "-loglevel", "error", "-y"]
    for f, _ in segs: cmd += ["-i", f]
    fc = []; v = "[0:v]"; a = "[0:a]"; off = 0.0
    for k in range(1, len(segs)):
        off += segs[k - 1][1] - XF
        fc.append("%s[%d:v]xfade=transition=fade:duration=%.3f:offset=%.4f[v%d]" % (v, k, XF, off, k)); v = "[v%d]" % k
        fc.append("%s[%d:a]acrossfade=d=%.3f[a%d]" % (a, k, XF, k)); a = "[a%d]" % k
    G = off + segs[-1][1]
    cmd += ["-filter_complex", ";".join(fc), "-map", v, "-map", a, "-c:v", "libx264", "-crf", "6", "-preset", "veryfast",
            "-pix_fmt", "yuv444p", "-c:a", "pcm_s16le", game]
    run(cmd)
print("gameplay length %.2f s" % G)
# 3. The trailer: blurred gameplay behind, the phone in the middle, the logo on
#    the right, captions on the left; then the end card.
endn = int(E["end_frames"]); END = endn / 30.0; EXF = 0.5
T = G + END - EXF
music = os.path.join(work, "music.wav")
run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "music.py"), music, "%.3f" % T, "%.3f" % (G - EXF)])
cmd = ["ffmpeg", "-loglevel", "error", "-y", "-i", game]
if not V:
    cmd += ["-loop", "1", "-t", "%.3f" % G, "-i", os.path.join(ov, "bezel.png"),
            "-loop", "1", "-t", "%.3f" % G, "-i", os.path.join(ov, "side.png")]
c0 = 1 if V else 3  # The first caption's input.
for name, s, e in E["caps"]:
    cmd += ["-loop", "1", "-t", "%.3f" % G, "-i", os.path.join(ov, "cap_%s.png" % name)]
ci = c0 + len(E["caps"])
cmd += ["-framerate", "30", "-i", os.path.join(ov, "end_%04d.png"), "-i", music]
if V:
    fc = ["[0:v]format=yuv444p[l2]"]
else:
    fc = ["[0:v]split[ga][gb]",
          "[ga]scale=1920:-2,crop=1920:1080:0:(ih-1080)/2,gblur=sigma=30,eq=brightness=-0.14:saturation=0.8,format=yuv444p[bg]",
          "[bg][gb]overlay=690:60[l0]", "[l0][1:v]overlay=0:0[l1]",
          "[2:v]format=rgba,fade=t=in:st=%.2f:d=0.6:alpha=1[side]" % E.get("side_in", 0.0), "[l1][side]overlay=0:0[l2]"]
last = "[l2]"
for k, (name, s, e) in enumerate(E["caps"]):
    i = c0 + k
    fc.append("[%d:v]format=rgba,fade=t=in:st=%.2f:d=0.3:alpha=1,fade=t=out:st=%.2f:d=0.3:alpha=1[c%d]" % (i, s, e - 0.3, k))
    fc.append("%s[c%d]overlay=x=0:y='if(lt(t-%.2f,0.4),36*pow(1-max(0,(t-%.2f))/0.4,2),0)':enable='between(t,%.2f,%.2f)'[m%d]" % (last, k, s, s, s, e, k))
    last = "[m%d]" % k
fc.append("%sformat=yuv420p,fps=%d,settb=AVTB[main]" % (last, FPS))
fc.append("[%d:v]fps=%d,format=yuv420p,settb=AVTB[endc]" % (ci, FPS))
fc.append("[main][endc]xfade=transition=fade:duration=%.2f:offset=%.3f[vout]" % (EXF, G - EXF))
mv = float(E.get("music_db", -9.0)); sv = float(E.get("sfx_db", -1.0))
fc.append("[0:a]volume=%.1fdB,apad=whole_dur=%.3f[sfx]" % (sv, T))
fc.append("[%d:a]atrim=0:%.3f,volume=%.1fdB[mus]" % (ci + 1, T, mv))
fc.append("[sfx][mus]amix=inputs=2:duration=longest:normalize=0,loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000,atrim=0:%.3f[aout]" % T)
cmd += ["-filter_complex", ";".join(fc), "-map", "[vout]", "-map", "[aout]", "-t", "%.3f" % T,
        "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-profile:v", "high", "-pix_fmt", "yuv420p", "-r", str(FPS),
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-movflags", "+faststart", out]
run(cmd)
print("trailer %.2f s -> %s" % (T, out))
