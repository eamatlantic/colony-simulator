"""Makes every Settleroot sound from scratch (no samples): python audio/make_sounds.py
Needs numpy, scipy and ffmpeg:  uv run --with numpy --with scipy python audio/make_sounds.py
Loops are built on a circle (random-phase noise, whole LFO cycles, wrapped events), so they join without a seam."""
import os, subprocess, sys, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "export")
rng = np.random.default_rng(1347)
TAU = 2 * np.pi


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def loop_noise(sec, shape):
    """Circular noise whose spectrum follows shape(freqs)."""
    n = int(sec * SR)
    f = np.fft.rfftfreq(n, 1 / SR)
    spec = shape(np.maximum(f, 1)) * np.exp(1j * rng.uniform(0, TAU, f.size))
    spec[0] = 0
    x = np.fft.irfft(spec, n)
    return x / np.std(x)


def band(lo, hi, tilt=0.0, order=2):
    return lambda f: f**tilt / np.sqrt((1 + (lo / f) ** (2 * order)) * (1 + (f / hi) ** (2 * order)))


def drift(sec, cycles, lo, hi):
    """Slow random movement that also loops: a few whole-cycle sines."""
    t = t_(sec) / sec
    x = sum(np.sin(TAU * (c * t + rng.uniform())) / (i + 1) ** 0.5 for i, c in enumerate(cycles))
    x = (x - x.min()) / (x.max() - x.min())
    return lo + (hi - lo) * x


def filt(x, kind, freq, order=2):
    return sosfilt(butter(order, freq, kind, fs=SR, output="sos"), x)


def add(buf, x, at, gain=1.0, pan=0.0, wrap=False):
    """Mixes mono x into a stereo or mono buffer at a sample position."""
    n = buf.shape[0]
    idx = int(at) + np.arange(len(x))
    if wrap:
        idx %= n
    else:
        keep = idx < n
        idx, x = idx[keep], x[keep]
    if buf.ndim == 2:
        a = (pan + 1) * np.pi / 4
        np.add.at(buf[:, 0], idx, x * gain * np.cos(a) * 1.414)
        np.add.at(buf[:, 1], idx, x * gain * np.sin(a) * 1.414)
    else:
        np.add.at(buf, idx, x * gain)


def room(x, sec=1.2, wet=0.25, bright=3500, wrap=False):
    """Soft reverb: convolution with decaying filtered noise. wrap folds the tail onto the start."""
    n = int(sec * SR)
    st = x if x.ndim == 2 else np.stack([x, x], 1)
    out = np.zeros((len(x) + n, 2))
    for c in range(2):
        ir = rng.standard_normal(n) * np.exp(-6.0 * np.arange(n) / n)
        ir[: int(0.012 * SR)] = 0
        ir = filt(ir, "low", bright)
        ir /= np.sqrt(np.sum(ir**2))
        w = fftconvolve(st[:, c], ir)[: len(out)]
        out[: len(w), c] += w * wet
        out[: len(x), c] += st[:, c]
    if wrap:
        out[:n] += out[len(x):]
        out = out[: len(x)]
    return out if x.ndim == 2 else (out if wet and x.ndim == 1 else x)


def modes(freqs, decays, gains, sec):
    t = t_(sec)
    x = np.zeros_like(t)
    for f, d, g in zip(freqs, decays, gains):
        x += g * np.sin(TAU * f * t + rng.uniform(0, 0.6)) * np.exp(-t / d)
    return x


def burst(sec, decay, lo, hi, attack=0.0008):
    t = t_(sec)
    x = rng.standard_normal(t.size)
    x = filt(filt(x, "high", lo), "low", min(hi, 20000))
    return x / np.std(x) * np.exp(-t / decay) * np.minimum(1, t / attack)


def fade(x, a=0.002, b=0.03):
    n, m = int(a * SR), int(b * SR)
    env = np.ones(len(x))
    env[:n] = np.linspace(0, 1, n)
    env[-m:] *= np.linspace(1, 0, m) ** 2
    return x * (env[:, None] if x.ndim == 2 else env)


def save(name, x, rms=None, peak=0.8, kbps=112):
    x = np.asarray(x, float)
    x = x - x.mean(axis=0)
    if rms:
        x = x / np.sqrt(np.mean(x**2)) * rms
        x = np.tanh(x / peak) * peak
    else:
        x = x / np.abs(x).max() * peak
    wav = os.path.join(tempfile.gettempdir(), f"sr_{name}.wav")
    wavfile.write(wav, SR, (x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-map_metadata", "-1", "-c:a", "libvorbis", "-b:a", f"{kbps}k", os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(wav)
    print(f"{name:16s} {len(x)/SR:6.2f} s  peak {np.abs(x).max():.2f}  rms {np.sqrt(np.mean(x**2)):.3f}")


# ---------------------------------------------------------------- nature loops

def breeze():
    s = 36
    out = np.zeros((s * SR, 2))
    gust = drift(s, (1, 2, 3, 5), 0.25, 1.0)
    for c in range(2):
        low = loop_noise(s, band(90, 420, -0.5))
        leaves = loop_noise(s, band(1400, 5200, -0.4))
        flutter = 0.7 + 0.3 * drift(s, (23, 37, 61), -1, 1)
        out[:, c] = low * gust + 0.30 * leaves * gust**2 * flutter
    save("amb_breeze", out, rms=0.09)


def winter():
    s = 36
    out = np.zeros((s * SR, 2))
    gust = drift(s, (1, 2, 4, 7), 0.2, 1.0)
    centres = np.geomspace(330, 760, 9)
    where = drift(s, (2, 3, 5), 0, 8)
    for c in range(2):
        out[:, c] += loop_noise(s, band(70, 380, -0.6)) * gust
        out[:, c] += 0.16 * loop_noise(s, band(900, 3000, -0.8)) * gust**1.5
        for i, f in enumerate(centres):  # a moaning note that slides as the gust rises
            near = np.exp(-(((where + gust * 1.5) - i) ** 2) / 0.9)
            out[:, c] += 0.20 * loop_noise(s, lambda q, f=f: 1 / (1 + ((q - f) / (f * 0.035)) ** 4)) * near * gust**2
    save("amb_winter", out, rms=0.09)


def chirp(f0, f1, dur, bend=0.0, trill=0.0, rate=0.0):
    t = t_(dur)
    u = t / dur
    f = f0 + (f1 - f0) * u + bend * np.sin(np.pi * u) + trill * np.sin(TAU * rate * t)
    env = np.sin(np.pi * np.minimum(1, u * 1.02)) ** 1.3
    ph = TAU * np.cumsum(f) / SR
    return (np.sin(ph) + 0.12 * np.sin(2 * ph)) * env


def phrase(kind):
    """One call of one of five made-up birds."""
    p = []
    k = rng.uniform(0.94, 1.06)
    if kind == 0:  # two falling notes, repeated
        for r in range(rng.integers(2, 4)):
            p += [(r * 0.62, chirp(4300 * k, 4100 * k, 0.16)), (r * 0.62 + 0.21, chirp(3300 * k, 3200 * k, 0.24))]
    elif kind == 1:  # quick trill
        for r in range(rng.integers(7, 13)):
            p.append((r * 0.075, chirp(4700 * k, 3900 * k, 0.05) * (0.5 + 0.5 * min(1, r / 4))))
    elif kind == 2:  # blackbird-like flute phrase
        at = 0
        for f in rng.choice([1900, 2130, 2400, 2550, 2850, 3200], rng.integers(4, 7)):
            d = rng.uniform(0.1, 0.24)
            p.append((at, chirp(f * k, f * k * rng.uniform(0.9, 1.12), d, bend=rng.uniform(-150, 200))))
            at += d + rng.uniform(0.02, 0.09)
    elif kind == 3:  # rising sweeps
        for r in range(3):
            p.append((r * 0.28, chirp(3000 * k, 5200 * k, 0.13)))
    else:  # far cuckoo-like pair
        p += [(0, chirp(690 * k, 680 * k, 0.2)), (0.38, chirp(560 * k, 545 * k, 0.3))]
    n = int((max(a for a, _ in p) + 0.5) * SR)
    x = np.zeros(n)
    for at, c in p:
        add(x, c, at * SR)
    return x


def birds():
    s = 48
    out = np.zeros((s * SR, 2))
    for spot in range(6):  # each bird keeps its place and calls every few seconds
        kind, pan, far = spot % 5, rng.uniform(-0.9, 0.9), rng.uniform(0.25, 1)
        at = rng.uniform(0, 7)
        while at < s - 1:
            x = phrase(kind)
            x = filt(x, "low", 3500 + 6000 * far) if kind != 4 else x * 0.8
            add(out, x, at * SR, 0.5 * far, pan, wrap=True)
            at += rng.uniform(5, 13)
    save("amb_birds", room(out, 1.6, 0.55, 5000, wrap=True), peak=0.6)


def crickets():
    s = 24
    out = np.zeros((s * SR, 2))
    t = t_(s)
    for f, pan, g in ((4180, -0.7, 0.8), (4420, 0.5, 1.0), (4660, 0.1, 0.45), (3950, 0.9, 0.35)):
        calls = np.zeros(s * SR)
        at = rng.uniform(0, 0.6)
        while at < s - 0.4:
            for k in range(3):
                n = int(0.026 * SR)
                e = np.sin(np.pi * np.arange(n) / n)
                add(calls, e, (at + k * 0.041) * SR, rng.uniform(0.8, 1))
            at += rng.uniform(0.55, 0.75) if rng.uniform() > 0.12 else rng.uniform(1.2, 2.6)
        add(out, np.sin(TAU * round(f * s) / s * t) * calls, 0, g, pan, wrap=True)
    save("amb_crickets", room(out, 0.8, 0.3, 6000, wrap=True), peak=0.5)


def bubble(f, d):
    t = t_(d * 6)
    return np.sin(TAU * (f * t + f * 0.9 * t**2)) * np.exp(-t / d) * np.minimum(1, t / 0.002)


def river():
    s = 24
    out = np.zeros((s * SR, 2))
    for c in range(2):
        out[:, c] = 0.7 * loop_noise(s, band(300, 1500, -0.6)) * drift(s, (3, 7, 11, 17), 0.75, 1) + 0.12 * loop_noise(s, band(2500, 7000, -0.5))
    for _ in range(s * 55):
        f = np.exp(rng.uniform(np.log(350), np.log(1900)))
        add(out, bubble(f, rng.uniform(0.008, 0.03) * 700 / f + 0.006), rng.uniform(0, s) * SR, rng.uniform(0.3, 1.6), rng.uniform(-0.8, 0.8), wrap=True)
    save("amb_river", out.mean(axis=1), rms=0.10)  # mono: it is played from the water


# ---------------------------------------------------------------- work, one hit each

def jitter(v, k):
    return [x * k * rng.uniform(0.98, 1.02) for x in v]


def chop(i):
    k = (1, 0.9, 1.12)[i]
    x = modes(jitter((165, 390, 720, 1180, 1900), k), (0.07, 0.05, 0.035, 0.022, 0.012), (1, 0.9, 0.7, 0.5, 0.35), 0.45)
    x += 0.55 * burst(0.45, 0.010, 900, 7000) + 0.16 * burst(0.45, 0.05, 1800, 6500)
    save(f"chop_{i+1}", fade(room(x, 0.5, 0.18)[:, 0]))


def pick(i):
    k = (1, 1.09, 0.93)[i]
    x = modes(jitter((1750, 2690, 3880, 5230, 7100), k), (0.05, 0.035, 0.028, 0.018, 0.012), (0.8, 1, 0.7, 0.5, 0.3), 0.45)
    x += modes((240 * k,), (0.03,), (0.9,), 0.45) + 0.4 * burst(0.45, 0.006, 1500, 12000)
    for _ in range(6):  # chips falling
        add(x, burst(0.03, 0.004, 2500, 9000), rng.uniform(0.07, 0.3) * SR, rng.uniform(0.03, 0.1))
    save(f"pick_{i+1}", fade(room(x, 0.5, 0.18)[:, 0]))


def hammer(i):
    k = (1, 1.1, 0.92)[i]
    x = modes(jitter((310, 640, 1120, 1750, 2600), k), (0.05, 0.038, 0.026, 0.016, 0.010), (1, 0.9, 0.7, 0.45, 0.3), 0.35)
    x += 0.4 * burst(0.35, 0.005, 1200, 9000)
    save(f"hammer_{i+1}", fade(room(x, 0.45, 0.18)[:, 0]))


def anvil(i):
    k = (1, 1.03)[i]
    x = modes(jitter((980, 2210, 2235, 3620, 5150, 7350), k), (0.30, 0.34, 0.32, 0.20, 0.12, 0.06), (0.45, 0.8, 0.5, 0.6, 0.4, 0.25), 1.3)
    x += 0.5 * modes((210,), (0.04,), (1,), 1.3) + 0.25 * burst(1.3, 0.004, 2000, 12000)
    save(f"anvil_{i+1}", fade(room(x, 0.7, 0.2)[:, 0], b=0.2))


def rustle(i):
    x = np.zeros(int(0.75 * SR))
    for _ in range(70):
        at = np.clip(rng.normal(0.28, 0.14), 0.01, 0.65)
        lo = rng.uniform(1500, 3200)
        add(x, burst(0.05, rng.uniform(0.004, 0.014), lo, lo * 2.6), at * SR, rng.uniform(0.1, 0.6))
    save(f"rustle_{i+1}", fade(x), peak=0.6)


def dig(i):
    x = 0.8 * modes((95, 170), (0.05, 0.035), (1, 0.6), 0.5)
    for _ in range(40):  # soil grains
        at = min(rng.exponential(0.06), 0.4)
        lo = rng.uniform(350, 1300)
        add(x, burst(0.04, rng.uniform(0.003, 0.010), lo, lo * 3), at * SR, rng.uniform(0.1, 0.45))
    save(f"dig_{i+1}", fade(x), peak=0.7)


def splash(i):
    x = 0.5 * burst(1.0, 0.09, 700, 5000, 0.006)
    for _ in range(26):
        f = rng.uniform(450, 1700)
        add(x, bubble(f, rng.uniform(0.012, 0.035)), (0.03 + min(rng.exponential(0.16), 0.75)) * SR, rng.uniform(0.2, 0.8))
    save(f"splash_{i+1}", fade(x, b=0.15), peak=0.6)


def treefall():
    s = 2.6
    x = np.zeros(int(s * SR))
    at, gap = 0.0, 0.055  # fibres giving way, faster and faster
    while at < 1.15:
        add(x, modes(jitter((420, 830, 1500, 2400), 1), (0.012, 0.010, 0.007, 0.004), (1, 0.8, 0.6, 0.4), 0.07), at * SR, 0.18 + 0.5 * (at / 1.15) ** 2)
        gap = max(0.012, gap * 0.955)
        at += gap * rng.uniform(0.6, 1.5)
    t = t_(s)
    whoosh = filt(rng.standard_normal(t.size), "band", (500, 4500))
    x += 0.5 * whoosh / np.std(whoosh) * np.exp(-(((t - 1.45) / 0.28) ** 2))
    add(x, modes((55, 88, 140, 230), (0.16, 0.12, 0.08, 0.05), (1.6, 1.3, 0.9, 0.5), 0.8), 1.62 * SR, 1.1)
    add(x, burst(0.8, 0.16, 250, 4500, 0.004), 1.62 * SR, 0.32)
    save("treefall", fade(room(x, 0.9, 0.2)[:, 0], b=0.3))


# ---------------------------------------------------------------- lute, whistle, bells

def pluck(freq, sec, soft=0.5):
    """Karplus-Strong string, tuned with a fractional delay."""
    n = int(sec * SR)
    period = SR / freq
    size = int(period - 0.5)
    frac = period - 0.5 - size
    a = (1 - frac) / (1 + frac)
    line = rng.uniform(-1, 1, size)
    line = filt(np.tile(line, 3), "low", 900 + 5200 * (1 - soft))[size : 2 * size]
    k = int(size * 0.22)  # plucked near the bridge end
    line = line - np.roll(line, k)
    line = list(line / np.abs(line).max())
    loss = 0.5 ** (1 / (freq * (1.15 if freq < 200 else 0.8)))
    out = np.empty(n)
    p = 0
    prev = ap_x = ap_y = 0.0
    for i in range(n):
        y = line[p]
        out[i] = y
        v = loss * 0.5 * (y + prev)
        prev = y
        ap_y = a * v + ap_x - a * ap_y
        ap_x = v
        line[p] = ap_y
        p = p + 1 if p + 1 < size else 0
    return fade(out, 0.001, min(0.12, sec / 3))


def body(x):
    """The lute's wooden bowl: two broad resonances."""
    return x + 0.5 * filt(x, "band", (150, 260)) + 0.35 * filt(x, "band", (380, 620))


NOTE = {n: i for i, n in enumerate(("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"))}


def hz(name):
    return 440 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


_cache = {}


def lute(name, sec, soft):
    key = (name, round(sec, 2), soft)
    if key not in _cache:
        _cache[key] = pluck(hz(name), sec, soft)
    return _cache[key]


def whistle(freq, sec):
    t = t_(sec)
    vib = 1 + 0.004 * np.sin(TAU * 4.9 * t) * np.clip((t - 0.25) / 0.4, 0, 1)
    ph = TAU * np.cumsum(freq * vib) / SR
    x = np.sin(ph) + 0.16 * np.sin(2 * ph) + 0.07 * np.sin(3 * ph)
    breath = filt(rng.standard_normal(t.size), "band", (freq * 0.8, min(freq * 3, 9000)))
    x += 0.05 * breath / np.std(breath)
    env = np.minimum(1, t / 0.05) * np.minimum(1, (sec - t) / 0.09)
    return x * env


def tune(name, beat, chords, arps, melody, lead):
    """chords: one per bar (list of notes, low to high). melody: (note or None, beats)."""
    bars = len(chords)
    per = len(arps[0]) / 2  # eighths in a bar
    s = bars * per * beat + 3.5
    mix = np.zeros((int(s * SR), 2))
    for b, ch in enumerate(chords):
        pat = arps[b % len(arps)] if b < bars - 1 else [0] + [None] * (len(arps[0]) - 1)
        for e, n in enumerate(pat):
            if n is None:
                continue
            at = (b * per + e / 2) * beat + rng.uniform(0, 0.014)
            add(mix, body(lute(ch[n], 2.4, 0.75)), at * SR, (0.42 if e == 0 else 0.27) * rng.uniform(0.85, 1.08), -0.25)
        if b == bars - 1:
            for i, n in enumerate(ch[1:]):
                add(mix, body(lute(n, 3.0, 0.75)), (b * per * beat + 0.06 * (i + 1)) * SR, 0.3, -0.25)
    at = 0.0
    for note, beats in melody:
        if note:
            if lead == "lute":
                add(mix, body(lute(note, 2.2, 0.45)), (at * beat + rng.uniform(0, 0.012)) * SR, 0.62 * rng.uniform(0.9, 1.05), 0.2)
            else:
                add(mix, whistle(hz(note), beats * beat * 0.96), at * beat * SR, 0.17, 0.2)
        at += beats
    assert abs(at - bars * per) < 1e-6, (name, at, bars * per)
    save(name, fade(room(mix, 2.0, 0.32, 3200), b=1.2), peak=0.75, kbps=128)


DM, C_, AM, F_, G_ = ["D3", "A3", "D4", "F4"], ["C3", "G3", "C4", "E4"], ["A2", "E3", "A3", "C4"], ["F3", "C4", "F4", "A4"], ["G2", "D3", "G3", "B3"]


def tunes():
    waltz = [[0, None, 2, 3, 2, 1], [0, None, 1, 2, 3, 2]]
    a = [("D4", 1), ("F4", 1), ("A4", 1), ("G4", 1.5), ("E4", 0.5), ("C4", 1), ("D4", 1), ("F4", 1), ("G4", 1), ("A4", 3)]
    a2 = [("A4", 1), ("B4", 1), ("C5", 1), ("B4", 1), ("G4", 2), ("F4", 1), ("E4", 1), ("C4", 1), ("D4", 3)]
    b = [("A4", 1.5), ("C5", 0.5), ("A4", 1), ("G4", 1), ("F4", 1), ("G4", 1), ("E4", 1.5), ("G4", 0.5), ("E4", 1), ("C4", 2), ("E4", 1)]
    b2 = [("F4", 1), ("G4", 1), ("A4", 1), ("G4", 1), ("F4", 1), ("E4", 1), ("D4", 1), ("C4", 1), ("E4", 1), ("D4", 3)]
    ca, ca2 = [DM, C_, DM, AM], [AM, G_, C_, DM]
    cb, cb2 = [F_, DM, C_, AM], [F_, C_, AM, DM]
    rest = [(None, 12)]
    tune("music_hearth", 60 / 92, [DM, C_, DM, AM] + ca + ca2 + ca + ca2 + cb + cb2 + ca + ca2, waltz, rest + a + a2 + a + a2 + b + b2 + a + a2, "lute")
    G, D, C, E = ["G2", "D3", "G3", "B3"], ["D3", "A3", "D4", "F#4"], ["C3", "G3", "C4", "E4"], ["E3", "B3", "E4", "G4"]
    four = [[0, None, 2, None, 3, None, 2, 1], [0, None, 1, None, 2, 3, 2, None]]
    m = [("G4", 1), ("A4", 1), ("B4", 2), ("A4", 1.5), ("G4", 0.5), ("E4", 2), ("G4", 1), ("E4", 1), ("D4", 2), ("D4", 4)]
    m2 = [("B4", 1), ("D5", 1), ("B4", 2), ("A4", 1), ("B4", 1), ("G4", 2), ("E4", 1), ("G4", 1), ("A4", 2), ("G4", 4)]
    n = [("D5", 2), ("E5", 1), ("D5", 1), ("B4", 2), ("G4", 2), ("A4", 1), ("B4", 1), ("A4", 1), ("G4", 1), ("A4", 4)]
    tune("music_meadow", 60 / 84, [G, C] + [G, C, G, D] + [G, C, D, G] + [G, E, C, D] + [G, C, D, G], four, [(None, 8)] + m + m2 + n + m2, "whistle")


def stingers():
    def strum(name, notes, gap, sec=1.8, soft=0.55):
        x = np.zeros(int((gap * len(notes) + sec) * SR))
        for i, n in enumerate(notes):
            add(x, body(lute(n, sec, soft)), i * gap * SR, 0.6)
        save(name, fade(room(x, 1.2, 0.25), b=0.4), peak=0.7)

    strum("news", ["D4", "A4"], 0.10, 1.2)
    strum("good_news", ["D4", "F#4", "A4", "D5"], 0.12)
    strum("goal", ["G3", "D4", "G4", "B4", "D5", "G5"], 0.11, 2.2, 0.45)
    # A village bell, struck twice, for warnings and deaths.
    x = np.zeros(int(3.6 * SR))
    f = 294
    for at in (0, 0.75):
        add(x, modes((f * 0.5, f, f * 1.19, f * 1.5, f * 2, f * 2.67, f * 4.1), (1.3, 0.9, 0.7, 0.5, 0.45, 0.25, 0.12), (0.5, 0.8, 0.5, 0.35, 0.6, 0.3, 0.2), 2.8), at * SR, 1 if at == 0 else 0.7)
    save("bell", fade(room(x, 1.6, 0.25), b=0.6), peak=0.65)


def interface():
    save("ui_click", fade(modes((620, 1340, 2300), (0.014, 0.009, 0.005), (1, 0.6, 0.35), 0.09) + 0.12 * burst(0.09, 0.003, 1500, 7000)), peak=0.5)
    x = np.zeros(int(0.35 * SR))  # a sheet of parchment
    for _ in range(60):
        lo = rng.uniform(1800, 4200)
        add(x, burst(0.03, rng.uniform(0.002, 0.008), lo, lo * 2.2), np.clip(rng.normal(0.12, 0.06), 0.005, 0.3) * SR, rng.uniform(0.1, 0.5))
    save("ui_window", fade(x), peak=0.4)
    save("ui_place", fade(modes((130, 260, 540, 900), (0.07, 0.05, 0.03, 0.018), (1, 0.8, 0.5, 0.3), 0.35) + 0.2 * burst(0.35, 0.012, 500, 3500)), peak=0.7)
    save("ui_refuse", fade(modes((150, 212), (0.06, 0.05), (1, 0.6), 0.3)), peak=0.55)


SHEETS = {  # short sounds share one upload each: Roblox limits audio uploads per month
    "sheet_work": ["chop_1", "chop_2", "chop_3", "pick_1", "pick_2", "pick_3", "hammer_1", "hammer_2", "hammer_3", "anvil_1", "anvil_2", "rustle_1", "rustle_2", "dig_1", "dig_2", "splash_1", "splash_2", "treefall"],
    "sheet_interface": ["ui_click", "ui_window", "ui_place", "ui_refuse", "news", "good_news", "goal", "bell"],
}


def sheets():
    """Packs the finished short sounds end to end, and prints each one's start and length for Shared/Config/Sounds."""
    for name, parts in SHEETS.items():
        ch = 1 if name == "sheet_work" else 2
        out, at = [np.zeros((int(0.25 * SR), ch))], 0.25
        for part in parts:
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(OUT, part + ".ogg"), "-f", "f32le", "-ac", str(ch), "-ar", str(SR), "-"], capture_output=True, check=True).stdout
            x = np.frombuffer(raw, np.float32).reshape(-1, ch)
            gap = int(0.3 * SR)
            out += [x, np.zeros((gap, ch))]
            print(f'\t{part} = slice("{name}", {at:.3f}, {len(x) / SR:.3f}),')
            at += (len(x) + gap) / SR
        x = np.concatenate(out)
        save(name, x[:, 0] if ch == 1 else x, peak=0.8, kbps=160)


JOBS = {
    "nature": lambda: (breeze(), winter(), birds(), crickets(), river()),
    "work": lambda: ([f(i) for f in (chop, pick, hammer) for i in range(3)], [f(i) for f in (anvil, rustle, dig, splash) for i in range(2)], treefall()),
    "interface": lambda: (interface(), stingers()),
    "music": tunes,
    "sheets": sheets,  # after work and interface
}
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or JOBS:  # groups can run side by side: make_sounds.py nature & make_sounds.py work & ...
        rng = np.random.default_rng([1347, *name.encode()])  # so each group comes out the same either way
        JOBS[name]()
