"""Cuts the tree-felling axe hits out of a recording Cody supplied (Pixabay, freesound_community,
"Chopping a tree with hatchet in a forest close up", 68478) into audio/export/sheet_axe.ogg.
Run:  uv run --with numpy --with scipy python audio/cut_axe.py path/to/recording.mp3"""
import subprocess, sys
import numpy as np
from make_sounds import SR, fade, save

HITS = [0.81, 1.70, 5.23, 8.82, 9.87]  # about where five clean, undistorted hits are, seconds
LENGTH = 0.55

raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", sys.argv[1], "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
x = np.frombuffer(raw, np.float32)
out, at = [np.zeros(int(0.25 * SR))], 0.25
for i, t in enumerate(HITS):
    near = np.abs(x[int((t - 0.08) * SR) : int((t + 0.08) * SR)])
    start = int((t - 0.08) * SR) + int(np.argmax(near > near.max() * 0.15)) - int(0.004 * SR)  # just before the blade lands
    hit = fade(x[start : start + int(LENGTH * SR)].astype(float), 0.002, 0.15)
    out += [hit / np.abs(hit).max(), np.zeros(int(0.3 * SR))]
    print(f'\taxe_{i + 1} = slice("sheet_axe", {at:.3f}, {LENGTH:.3f}), found at {start / SR:.3f} s, rms {np.sqrt(np.mean(out[-2]**2)):.3f}')
    at += LENGTH + 0.3
save("sheet_axe", np.concatenate(out), peak=0.8, kbps=160)
