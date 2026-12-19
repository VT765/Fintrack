"""Generates Fintrack's 1024 px app icons (default, dark, tinted).

Run: python3 Tools/make_app_icon.py   (needs Pillow)
"""
from pathlib import Path
from PIL import Image, ImageDraw

SIZE = 1024
SCALE = 4  # draw large, downsample for smooth edges
OUT = Path(__file__).resolve().parent.parent / "Fintrack/Assets.xcassets/AppIcon.appiconset"

BLACK = (12, 12, 14)
CREAM = (242, 232, 213)
ORANGE = (255, 159, 10)


def draw(bg, mark, dot, transparent=False):
    s = SIZE * SCALE
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0) if transparent else bg + (255,))
    d = ImageDraw.Draw(img)
    u = s / 1024
    r = 52 * u
    # "F" made of three rounded bars.
    d.rounded_rectangle([300 * u, 250 * u, 404 * u, 774 * u], r, fill=mark)   # stem
    d.rounded_rectangle([300 * u, 250 * u, 724 * u, 354 * u], r, fill=mark)   # top bar
    d.rounded_rectangle([300 * u, 460 * u, 604 * u, 564 * u], r, fill=mark)   # middle bar
    # Coin dot.
    d.ellipse([624 * u, 662 * u, 736 * u, 774 * u], fill=dot)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    draw(BLACK, CREAM + (255,), ORANGE + (255,)).convert("RGB").save(OUT / "AppIcon.png")
    draw(BLACK, CREAM + (255,), ORANGE + (255,), transparent=True).save(OUT / "AppIcon-Dark.png")
    grey = (230, 230, 230, 255)
    draw(BLACK, grey, (160, 160, 160, 255), transparent=True).save(OUT / "AppIcon-Tinted.png")


if __name__ == "__main__":
    main()
