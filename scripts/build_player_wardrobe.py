"""Prepare complete playable figures and dye masks from the painted wardrobe sheets."""
from pathlib import Path
import json

from PIL import Image, ImageFilter

from build_character_art import clean, split
from build_traveler_art import feet_on_canvas, remove_pale_stage, sole_landmarks

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "redraw"
DEST = ROOT / "assets" / "sprites" / "characters" / "wardrobe"
OUTFITS = ("linen", "trader", "ranger", "guard", "sage", "apron")


def smooth(low, high, value):
    t = min(1.0, max(0.0, (value - low) / (high - low)))
    return t * t * (3.0 - 2.0 * t)


def refined_proportions(picture):
    """Retarget the whole brush-painted silhouette, keeping neck and shoulders connected."""
    width, height = picture.size
    center = width * .5
    guides = ((0,0),(8,13),(94,102),(145,150),(217,217),(height,height))

    def source_y(y):
        for (top,a),(bottom,b) in zip(guides,guides[1:]):
            if y<=bottom:
                return a+(b-a)*(y-top)/(bottom-top)
        return height

    def source_x(x,y):
        width_ratio = .96+.04*smooth(73,112,y)
        return center+(x-center)/width_ratio

    rows = sorted(set(range(0,height,4)) | {row for row,_ in guides})
    stretches = []
    for y,end in zip(rows,rows[1:]):
        a,b = source_y(y),source_y(end)
        quad = (source_x(0,y),a,source_x(0,end),b,source_x(width,end),b,source_x(width,y),a)
        stretches.append(((0,y,width,end),quad))
    return picture.transform(picture.size,Image.Transform.MESH,stretches,Image.Resampling.BICUBIC)


def dye_mask(image, view):
    width, height = image.size
    result = Image.new("RGB", image.size)
    pixels = image.load()
    mask = result.load()
    hands = []
    crown = image.getchannel("A").crop((0, 8, width, 94)).getbbox()
    left, top, right, _ = crown
    center = (left + right) * .5
    for y in range(height):
        for x in range(width):
            r, g, b, a = pixels[x, y]
            if a < 14:
                continue
            warmth = smooth(4, 19, g-b) * smooth(155, 219, r) * smooth(95, 156, g)
            flesh = 0.0
            if y < 106:
                flesh = warmth * (0.30 if view == 1 and y < 76 else 1.0)
            elif y > 137 and y < 179:
                outer_hand = (x > center+10 if view == 2 else abs(x-center)>19)
                if outer_hand:
                    flesh = warmth
                    if warmth > .68 and a > 180:
                        hands.append((x,y))
            hair = (1.0 - smooth(79, 106, y)) * (1.0-flesh)
            if y < 85 and 39 < y and view != 1:
                facial_x = center+15 if view == 2 else center
                inside_face = 1-smooth(13 if view==2 else 18, 24 if view==2 else 29, abs(x-facial_x))
                hair *= 1-inside_face*.81*smooth(44,64,y)
            fabric = smooth(91, 111, y) * (1 - smooth(169, 193, y)) * (1-flesh)
            mask[x,y] = tuple(round(255 * value) for value in (hair,flesh,fabric))
    preferred = [point for point in hands if point[0] < center] if view == 1 else [point for point in hands if point[0] > center]
    grip = [round(sum(p[i] for p in preferred) / len(preferred) / image.size[i], 4) for i in range(2)] if preferred else None
    return result.filter(ImageFilter.GaussianBlur(.65)), grip, [left, top + 8, right]


def build():
    DEST.mkdir(exist_ok=True)
    profiles = {}
    for outfit, tag in enumerate(OUTFITS):
        illustration = Image.open(SOURCE / f"player-wardrobe-{tag}.png").convert("RGBA")
        for view in range(3):
            for hair in range(5):
                cell = split(illustration, 5, 3, view * 5 + hair)
                cell = remove_pale_stage(cell)
                artwork = refined_proportions(feet_on_canvas(clean(cell)))
                file = f"{outfit}_{hair}_{view}"
                pigment, grip, crown = dye_mask(artwork, view)
                artwork.save(DEST / f"{file}.png", optimize=True)
                pigment.save(DEST / f"{file}_dyes.png", optimize=True)
                profiles[file] = {"soles": sole_landmarks(artwork), "grip": grip, "crown": crown}
    (ROOT/"config"/"player_wardrobe.json").write_text(json.dumps(profiles,indent=2)+"\n",encoding="utf-8")
    print(f"Built {len(profiles)} single-paint figures and pigment masks")


if __name__ == "__main__":
    build()
