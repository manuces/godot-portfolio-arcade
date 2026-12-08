"""Record the README GIF + screenshot from a real (bot-played) session.

Usage:  python tools/capture.py [path/to/godot.exe]
Needs ffmpeg on PATH. Writes media/gameplay.gif and media/screenshot.png.
"""
import glob
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("GODOT", "godot")
FRAMES = os.path.join(ROOT, "captures")
MEDIA = os.path.join(ROOT, "media")
FPS = 30
SECONDS = 14

shutil.rmtree(FRAMES, ignore_errors=True)
os.makedirs(FRAMES)
open(os.path.join(FRAMES, ".gdignore"), "w").close()  # keep Godot from importing the frames
os.makedirs(MEDIA, exist_ok=True)

# Movie Maker mode renders at a fixed timestep, so the capture is smooth regardless of PC speed.
subprocess.run([
    GODOT, "--path", ROOT,
    "--write-movie", os.path.join(FRAMES, "frame.png"),
    "--fixed-fps", str(FPS), "--quit-after", str(FPS * SECONDS),
    "--", "--autoplay",
], check=True)

frames = sorted(glob.glob(os.path.join(FRAMES, "frame*.png")))
print(f"{len(frames)} frames")
shutil.copy(frames[int(len(frames) * 0.45)], os.path.join(MEDIA, "screenshot.png"))

pattern = os.path.join(FRAMES, "frame%08d.png")
vf = "fps=15,scale=360:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=4"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", pattern,
                "-vf", vf, os.path.join(MEDIA, "gameplay.gif")], check=True)
print("wrote", os.path.join(MEDIA, "gameplay.gif"))
