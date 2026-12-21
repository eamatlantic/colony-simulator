"""Cuts single hits out of recordings Cody supplied and packs them into one file each. The recordings are
third-party sound (file names look like Pixabay downloads), so neither they nor the cut files are in
the repo.
Run:  uv run --with numpy --with scipy python audio/cut_recordings.py axe|split|peg path/to/recording.mp3"""
import subprocess, sys
import numpy as np
from make_sounds import SR, fade, save

# Roughly where each clean hit is (seconds), how long to keep, and how much of the end fades out.
CUTS = {
    # "Chopping a tree with hatchet in a forest close up", 68478: felling a tree
    "axe": dict(hits=[0.81, 1.70, 5.23, 8.82, 9.87], length=0.55, fade=0.15),
    # "Chopping logs", 73222: splitting firewood, with the pieces dropping
    "split": dict(hits=[1.22, 5.49, 10.60, 12.51, 20.89], length=0.95, fade=0.3),
    # "Hammering wooden pegs", nematoki, 401206: building
    "peg": dict(hits=[5.65, 6.59, 7.06, 10.65, 11.14], length=0.42, fade=0.15),
}

name = sys.argv[1]
cut = CUTS[name]
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", sys.argv[2], "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
x = np.frombuffer(raw, np.float32)
out, at = [np.zeros(int(0.25 * SR))], 0.25
for i, t in enumerate(cut["hits"]):
    near = np.abs(x[int((t - 0.08) * SR) : int((t + 0.08) * SR)])
    start = int((t - 0.08) * SR) + int(np.argmax(near > near.max() * 0.15)) - int(0.004 * SR)  # just before the blade lands
    hit = fade(x[start : start + int(cut["length"] * SR)].astype(float), 0.002, cut["fade"])
    out += [hit / np.abs(hit).max(), np.zeros(int(0.3 * SR))]
    print(f'\t{name}_{i + 1} = slice("sheet_{name}", {at:.3f}, {cut["length"]:.3f}), found at {start / SR:.3f} s')
    at += cut["length"] + 0.3
save(f"sheet_{name}", np.concatenate(out), peak=0.8, kbps=160)
