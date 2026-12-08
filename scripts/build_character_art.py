"""Build the two-head chibi NPC art and the modular playable character."""
import json
from collections import deque
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art-src" / "redraw"
SPRITES = ROOT / "assets" / "sprites" / "characters"
RESAMPLE = Image.Resampling.LANCZOS
FABRIC = ("#7e8b6b", "#6b8799", "#a56354", "#82728b", "#a9956c", "#655d59")
HAIR = ("#785342", "#393235", "#c1a575", "#a06048", "#c0b4a6", "#a76e7c")


def split(sheet, cols, rows, index):
    x, y = index % cols, index // cols
    return sheet.crop((round(x*sheet.width/cols), round(y*sheet.height/rows),
                       round((x+1)*sheet.width/cols), round((y+1)*sheet.height/rows)))


def clean(image):
    alpha = image.getchannel("A").point(lambda a: 0 if a < 29 else min(255, round(a*1.04)))
    bounds = alpha.getbbox()
    if not bounds:
        raise ValueError("Empty painted character component")
    alpha = alpha.crop(bounds)
    image = image.crop(bounds)
    mask = alpha.point(lambda a: 1 if a >= 108 else 0)
    w, h = mask.size
    ink = bytearray(mask.tobytes())
    groups = []
    for pixel, value in enumerate(ink):
        if not value:
            continue
        ink[pixel] = 0
        pending = deque([pixel])
        group = []
        while pending:
            at = pending.popleft()
            group.append(at)
            x, y = at%w, at//w
            for nx, ny in ((x-1,y),(x+1,y),(x,y-1),(x,y+1)):
                if 0<=nx<w and 0<=ny<h and ink[ny*w+nx]:
                    ink[ny*w+nx] = 0
                    pending.append(ny*w+nx)
        groups.append(group)
    limit = max(10, round(max(map(len,groups),default=0)*0.026))
    opaque = bytearray(w*h)
    for group in groups:
        if len(group) >= limit:
            for at in group:
                opaque[at] = 255
    connected = Image.frombytes("L",(w,h),bytes(opaque)).filter(ImageFilter.MaxFilter(5))
    image.putalpha(ImageChops.multiply(alpha,connected))
    return image.crop(image.getbbox())


def dye(sprite, tone, weight):
    rgb = sprite.convert("RGB")
    paint = ImageOps.colorize(ImageOps.grayscale(rgb), "#2e2623", "#f0dabb",
                              mid=tone, midpoint=141)
    tinted = Image.blend(rgb, paint, weight).convert("RGBA")
    tinted.putalpha(sprite.getchannel("A"))
    return tinted


def eyes(face, choice):
    if choice == 0:
        return face
    out = face.copy()
    w, h = face.size
    box = (round(w*0.20), round(h*0.53), round(w*0.82), round(h*0.77))
    ink = face.crop(box)
    if choice == 1:
        strip = ink.resize((ink.width, round(ink.height*0.62)), RESAMPLE)
        ink = Image.new("RGBA", ink.size)
        skin = face.crop((box[0], round(h*.45), box[2], round(h*.52))).resize(ink.size, RESAMPLE)
        ink.alpha_composite(skin)
        ink.alpha_composite(strip, (0,(ink.height-strip.height)//2))
    else:
        scale = 1.10 if choice == 2 else 0.86
        ink = ink.resize((ink.width, max(2,round(ink.height*scale))), RESAMPLE)
        ink = ImageOps.fit(ink, (box[2]-box[0],box[3]-box[1]), RESAMPLE)
    mask = Image.new("L", ink.size)
    px = mask.load()
    for y in range(mask.height):
        for x in range(mask.width):
            px[x,y] = min(255,round(255*min(x/9,y/9,(mask.width-1-x)/9,(mask.height-1-y)/9)))
    out.paste(ink,box[:2],mask)
    return out


def q_shape(sprite, neck_share):
    height = sprite.height
    neck = round(height*neck_share)
    target = round(height*0.53)
    top = sprite.crop((0,0,sprite.width,neck))
    bottom = sprite.crop((0,neck,sprite.width,height))
    result = Image.new("RGBA", sprite.size)
    result.alpha_composite(top.resize((sprite.width,target), RESAMPLE))
    result.alpha_composite(bottom.resize((sprite.width,height-target), RESAMPLE),(0,target))
    return result


def build_character_art():
    heads = Image.open(SRC / "doll-heads.png").convert("RGBA")
    clothes = Image.open(SRC / "doll-clothes.png").convert("RGBA")
    parts = SPRITES / "painted"
    parts.mkdir(parents=True, exist_ok=True)
    count = 0

    def save(sprite, path):
        nonlocal count
        sprite.save(path, optimize=True)
        count += 1

    for index in range(6):
        face = clean(split(heads,4,4,index))
        face.thumbnail((212,212),RESAMPLE)
        for eye in range(4 if index in [0,1,2,4] else 1):
            save(eyes(face,eye),parts/f"head_{index}_{eye}.png")
    hair_cells = (6,7,8,9,10,11,12,13)
    for index, source in enumerate(hair_cells):
        wig = clean(split(heads,4,4,source))
        wig.thumbnail((212,212),RESAMPLE)
        for color, tone in enumerate(HAIR):
            save(dye(wig,tone,0.86),parts/f"hair_{index}_{color}.png")
    for index in range(12):
        garment = clean(split(clothes,4,4,index))
        garment.thumbnail((200,200),RESAMPLE)
        for color, tone in enumerate(FABRIC):
            save(dye(garment,tone,0.71),parts/f"coat_{index}_{color}.png")
    for index, name in ((14,"pants"),(12,"sleeve"),(15,"scarf")):
        save(clean(split(clothes,4,4,index)),parts/f"{name}.png")
    for index, name in ((14,"cap"),(15,"bandana")):
        save(clean(split(heads,4,4,index)),parts/f"{name}.png")
    pair = clean(split(clothes,4,4,13))
    save(clean(pair.crop((0,0,pair.width//2,pair.height))),parts/"left_boot.png")
    save(clean(pair.crop((pair.width//2,0,pair.width,pair.height))),parts/"right_boot.png")

    people = [p["id"] for p in json.loads((ROOT/"config/npcs.json").read_text(encoding="utf-8")) if p["type"]!="order"]
    necks = (
        .50,.49,.51,.49,.51,.50,
        .50,.50,.49,.51,.50,.50,
        .52,.51,.49,.49,.50,.50,
    )
    for page in range(3):
        atlas = Image.open(SRC/f"q-cast-{page+1}.png").convert("RGBA")
        for cell, person in enumerate(people[page*6:page*6+6]):
            chibi = q_shape(clean(split(atlas,3,2,cell)),necks[page*6+cell])
            portrait = chibi.crop((0,0,chibi.width,round(chibi.height*0.81)))
            alpha = portrait.getchannel("A")
            for y in range(portrait.height-9,portrait.height):
                strength = (portrait.height-y-1)/8
                alpha.paste(alpha.crop((0,y,alpha.width,y+1)).point(lambda a: round(a*strength)),(0,y))
            portrait.putalpha(alpha)
            save(portrait,SPRITES/"npcs"/f"{person}.png")
            chibi.thumbnail((220,236),RESAMPLE)
            save(chibi,parts/f"{person}_field.png")
    return count


if __name__ == "__main__":
    print(f"Painted character sprite pieces and portraits: {build_character_art()}")

