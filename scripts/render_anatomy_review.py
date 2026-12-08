"""Render the shipped actor art at the same world scale for visual review."""

import json
from pathlib import Path
import re

from PIL import Image, ImageDraw, ImageFont

from build_creature_motion import BASELINE, COUNT, DRAW_HEIGHT, FRAME, body_plan
from build_livestock_motion import BASELINE as STOCK_BASELINE
from build_livestock_motion import CELL as STOCK_CELL
from build_livestock_motion import DRAW_HEIGHT as STOCK_DRAW_HEIGHT
from build_traveler_art import BASELINE as HUMAN_SOLE, CHIN_LINE, DRAW_HEIGHT as HUMAN_TALL


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets" / "sprites"
DEST = ROOT / "concepts" / "anatomy"
PAPER, CARD, INK, GUIDE = "#ede4d0", "#e1d6bc", "#473d30", "#a49777"
TYPES = {
    "fourlegged":"四足", "hopper":"跳跃", "winged":"飞翼", "feathered":"羽翼",
    "gryphon":"狮鹫型",
    "serpent":"蛇形", "hover":"漂浮", "soft":"柔体", "heavy":"多足或壳体",
    "heavy_biped":"重甲双足", "cart":"轮轴", "upright":"人形",
}
STOCK = {"honey":"蜂群", "egg":"母鸡", "milk":"奶牛", "trout":"鳟鱼", "silk":"蚕", "wool":"绵羊"}


def font(size, bold=False):
    name = "msyhbd.ttc" if bold else "msyh.ttc"
    return ImageFont.truetype(f"C:/Windows/Fonts/{name}", size)


def read_table(name):
    return json.loads((ROOT / "config" / f"{name}.json").read_text(encoding="utf-8"))


def palette_values(script, constant):
    code = (ROOT / script).read_text(encoding="utf-8")
    table = code.split(f"const {constant}:", 1)[1].split("}", 1)[0]
    return {key: float(value) for key, value in re.findall(r'"(\w+)":([\d.]+)', table)}


def load_image(path):
    with Image.open(path) as image:
        return image.convert("RGBA")


def stage(title, subtitle, width, height):
    page = Image.new("RGB", (width, height), PAPER)
    draw = ImageDraw.Draw(page)
    draw.text((34, 24), title, fill=INK, font=font(34, True))
    draw.text((35, 77), subtitle, fill=INK, font=font(18))
    return page, draw


def mount(page, artwork, x, ground, sole, factor):
    size = (round(artwork.width * factor), round(artwork.height * factor))
    artwork = artwork.resize(size, Image.Resampling.LANCZOS)
    page.paste(artwork, (round(x - size[0] / 2), round(ground - sole * factor)), artwork)


def dash(draw, left, right, y):
    for x in range(left, right, 12):
        draw.line((x, y, min(x + 6, right), y), fill=GUIDE)


def players():
    roster = [("hero", "主角")] + [(row["id"], row["name"]) for row in read_table("npcs") if row["type"] != "order"]
    page, draw = stage("灰帆岛 · 主角与岛民体态",
                       "正面、侧面、背面 · 统一比例尺 · 从上到下为头顶、下颌、髋部和脚底基线", 1578, 967)
    art = ART / "characters" / "travel"
    zoom = 64.0 * .93 * 2.25 / 224.0
    draw.line((1417,81,1489,81),fill=INK,width=3)
    for edge in (1417,1489):
        draw.line((edge,76,edge,86),fill=INK,width=2)
    draw.text((1498,69),"1 米",fill=INK,font=font(17))
    for index, (id, name) in enumerate(roster):
        column, row = index % 5, index // 5
        x, y = 32 + column * 306, 122 + row * 205
        ground = y + 164
        draw.rounded_rectangle((x, y, x + 290, y + 184), radius=8, fill=CARD)
        draw.text((x + 11, y + 8), name, fill=INK, font=font(17, True))
        jaw = 94 if id == "hero" else CHIN_LINE
        for mark in (HUMAN_SOLE-HUMAN_TALL,jaw,152,HUMAN_SOLE):
            dash(draw, x + 12, x + 278, round(ground-(HUMAN_SOLE-mark)*zoom))
        for slot, direction in enumerate((0, 2, 1)):
            path = art.parent / "wardrobe" / f"0_0_{direction}.png" if id == "hero" else art / f"{id}_{direction}.png"
            artwork = load_image(path)
            mount(page, artwork, x + 50 + slot * 95, ground, HUMAN_SOLE, zoom)
    page.save(DEST / "01-主角与岛民体态.png", optimize=True)

def cel(path, cell, row, columns):
    atlas = load_image(path)
    if atlas.size[0] != cell[0] * columns or atlas.size[1] % cell[1]:
        raise ValueError(f"Unexpected atlas cell size for {path.name}")
    return atlas.crop((0, row * cell[1], cell[0], (row + 1) * cell[1]))


def creatures():
    world_height = palette_values("src/ui/world_art.gd", "ENEMY_METRES")
    animal_height = palette_values("src/ui/livestock_motion.gd", "HEIGHTS")
    roster = [(row["id"], row["name"], body_plan(row["id"])) for row in read_table("enemies")]
    roster.extend((id, name, "stock") for id, name in STOCK.items())
    page, draw = stage("灰帆岛 · 遭遇与养殖生物比例",
                       "左侧使用统一实机比例，虚线是 1.69 米人物参照 · 右侧放大检视头、躯干和肢体", 1590, 1770)
    zoom = 1.35
    for index, (id, name, family) in enumerate(roster):
        column, row = index % 6, index // 6
        x, y = 32 + column * 256, 124 + row * 202
        ground = y + 177
        draw.rounded_rectangle((x, y, x + 238, y + 190), radius=7, fill=CARD)
        surname = "养殖" if family == "stock" else TYPES[family]
        draw.text((x + 10, y + 7), f"{name} · {surname}", fill=INK, font=font(15, True))
        dash(draw, x + 9, x + 134, ground - round(54 * zoom))
        draw.line((x + 9, ground, x + 136, ground), fill=GUIDE)
        if family == "stock":
            path = ART / "livestock" / "authored" / f"{id}.png"
            if not path.exists():
                path = ART / "livestock" / "motion" / path.name
            side = front = cel(path, STOCK_CELL, 0, 16)
            height, sole = animal_height[id] / STOCK_DRAW_HEIGHT, STOCK_BASELINE
        else:
            path = ART / "enemies" / "authored" / f"{id}_idle.png"
            if not path.exists():
                path = ART / "enemies" / "motion" / path.name
            side, front = cel(path, FRAME, 3, COUNT), cel(path, FRAME, 0, COUNT)
            height, sole = world_height[id] * 32.0 / DRAW_HEIGHT, BASELINE
        mount(page, side, x + 73, ground, sole, height * zoom)
        face = front.crop(front.getbbox())
        face.thumbnail((86, 82), Image.Resampling.LANCZOS)
        page.paste(face, (x + 186 - face.width // 2, ground - face.height), face)
    page.save(DEST / "02-遭遇与养殖生物比例.png", optimize=True)


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    players()
    creatures()
    print("Rendered 1 player, 18 islanders, 40 creatures and 6 livestock from shipped PNGs")
