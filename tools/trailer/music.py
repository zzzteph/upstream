# Store trailer music (run by make_trailer.sh), synthesized like the game's
# sounds: 120 BPM, A minor, Am-F-C-G with one chord a bar (2 s). The first bar
# is the arpeggio alone, then the beat comes in; at <end> one chord rings out.
#   python3 music.py <out.wav> <seconds> <end>
import sys, wave, numpy as np
SR = 44100
out, total = sys.argv[1], float(sys.argv[2])
N = int(SR * total)
L = np.zeros(N); R = np.zeros(N)
beat = 0.5; bar = 2.0
rng = np.random.default_rng(3)
def note(m): return 440.0 * 2 ** ((m - 69) / 12)
def add(sig, t0, pan=0.0, gain=1.0):
    i = int(t0 * SR)
    if i >= N: return
    s = sig[: N - i] * gain
    L[i:i + len(s)] += s * (1 - pan) ** 0.5 * 0.9 if pan > 0 else s
    R[i:i + len(s)] += s * (1 + pan) ** 0.5 * 0.9 if pan < 0 else s
def env(n, a, d):
    t = np.arange(n) / SR
    return np.minimum(1, t / a) * np.exp(-t / d)
def kick():
    n = int(0.35 * SR); t = np.arange(n) / SR
    f = 45 + 95 * np.exp(-t / 0.035)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.14) * 0.9
def hat(d=0.03):
    n = int(0.08 * SR); x = rng.standard_normal(n)
    x = np.diff(np.concatenate([[0], x]))  # brighter
    return x * env(n, 0.001, d) * 0.12
def clap():
    n = int(0.25 * SR); t = np.arange(n) / SR; x = rng.standard_normal(n)
    lp = np.convolve(x, np.ones(6) / 6, 'same')
    return (lp * np.exp(-t / 0.07) * 0.45 + np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.03) * 0.25)
def bass(m, d):
    n = int(d * SR); t = np.arange(n) / SR; f = note(m)
    s = 2 * ((t * f) % 1) - 1  # saw
    y = np.zeros(n); a = 0.08; acc = 0.0
    for i in range(n):  # one-pole low-pass
        acc += a * (s[i] - acc); y[i] = acc
    return y * np.minimum(1, t / 0.005) * np.exp(-t / 0.35) * 0.5
def pluck(m, d=0.5):
    n = int(d * SR); t = np.arange(n) / SR; f = note(m)
    s = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) + 0.12 * np.sin(6 * np.pi * f * t)
    return s * env(n, 0.002, 0.16) * 0.16
def pad(ms, d):
    n = int(d * SR); t = np.arange(n) / SR
    s = sum(np.sin(2 * np.pi * note(m) * t * (1 + det)) for m in ms for det in (-0.003, 0.003))
    e = np.minimum(1, t / 0.6) * np.minimum(1, np.maximum(0, (d - t) / 0.8))
    return s * e * 0.025
chords = [(57, [69, 72, 76]), (53, [65, 69, 72]), (48, [67, 72, 76]), (55, [67, 71, 74])]  # Am F C G
bars = int(np.ceil(total / bar))
end_at = float(sys.argv[3]) if len(sys.argv) > 3 else total - 4.0
for b in range(bars):
    t0 = b * bar
    root, tones = chords[b % 4]
    if t0 >= end_at:
        break
    add(pad([m - 12 for m in tones], bar + 0.8), t0)
    arp = tones + [tones[1] + 12, tones[2] + 12, tones[1] + 12]
    for k in range(8):
        add(pluck(arp[k % len(arp)]), t0 + k * 0.25, pan=(0.4 if k % 2 else -0.4))
    if b >= 1:
        for k in range(4):
            add(kick(), t0 + k * beat)
            add(hat(), t0 + k * beat + 0.25, pan=0.3)
        for k in (1, 3):
            add(clap(), t0 + k * beat)
        for k in range(8):
            add(bass(root - 12 + (12 if k in (3, 7) else 0), 0.25), t0 + k * 0.25)
# End: one big chord ringing out.
root, tones = chords[0]
add(kick(), end_at, gain=1.1)
add(pad([m - 12 for m in tones] + tones, total - end_at), end_at, gain=2.2)
add(bass(root - 12, 2.5), end_at)
for k, m in enumerate(tones + [tones[0] + 12]):
    add(pluck(m, 1.5), end_at + k * 0.09)
mix = np.stack([L, R], 1)
mix /= np.max(np.abs(mix)) + 1e-9
mix *= 0.89
fade = int(0.8 * SR); mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
with wave.open(out, 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype('<i2').tobytes())
print('ok', out, total)
