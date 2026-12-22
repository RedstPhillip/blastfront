"""Builds the main menu's backdrop pictures from captures of the worlds themselves.

  python tools/build_menu_plates.py <folder with menu_plate captures>

The captures come from the test toolkit, one run per world in full HD:
  BF_FULLHD=1 BF_WORLD=<world> tools/testing/run_capture.sh menu_plate
Each gives <world>_back.png (the landscape) and the ledge over black and over white. The difference of those
two is the ledge's transparency. Writes assets/menu/<world>_back.webp and assets/menu/<world>_ledge.webp;
the ledge is cropped to LEDGE, which MenuBackdrop lays it out by.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

WORLDS = ["verdant", "mars", "tidewater", "rimefall"]
LEDGE = (960, 648, 1920, 1080)  # left, top, right, bottom in the 1920x1080 capture


def find(root, name):
    return glob.glob(os.path.join(root, "**", name), recursive=True)[0]


def main():
    root = sys.argv[1]
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "menu")
    os.makedirs(out, exist_ok=True)
    for world in WORLDS:
        back = Image.open(find(root, f"{world}_back.png")).convert("RGB")
        back.save(os.path.join(out, f"{world}_back.webp"), quality=93, method=6)
        black = np.asarray(Image.open(find(root, f"{world}_black.png")).convert("RGB")).astype(np.float32) / 255.0
        white = np.asarray(Image.open(find(root, f"{world}_white.png")).convert("RGB")).astype(np.float32) / 255.0
        alpha = np.clip(1.0 - (white - black).mean(axis=2), 0.0, 1.0)
        alpha[alpha < 0.02] = 0.0
        color = np.clip(black / np.maximum(alpha, 0.02)[..., None], 0.0, 1.0)
        plate = (np.dstack([color, alpha]) * 255.0 + 0.5).astype(np.uint8)
        Image.fromarray(plate, "RGBA").crop(LEDGE).save(os.path.join(out, f"{world}_ledge.webp"), quality=95, method=6, exact=True)
        print(world, back.size, f"ledge covers {float((alpha > 0.5).mean()):.0%}")


main()
