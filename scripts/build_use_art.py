"""Bake the gameplay animation layers for fixtures from painted moving parts."""
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw

from build_character_art import clean, split

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "redraw" / "fixture-parts.png"
DESTINATION = ROOT / "assets" / "sprites" / "building_motion"
PARTS = "flame steam embers dust ripple drops leaves straw drawer lid bell cushion fabric shutter book hammer".split()
CELL = 88
FRAMES = 8


def stamp(canvas, sprite, x, y, width, height, angle=0, opacity=1, stretch=False):
    scale = min(width / sprite.width, height / sprite.height)
    size = (max(1, round(sprite.width * scale)), max(1, round(sprite.height * scale)))
    if stretch:
        size = (max(1,round(width)),max(1,round(height)))
    picture = sprite.resize(size, Image.Resampling.LANCZOS)
    if angle:
        picture = picture.rotate(angle, Image.Resampling.BICUBIC, expand=True)
    if opacity < 1:
        picture.putalpha(picture.getchannel("A").point(lambda value: round(value * max(0, opacity))))
    canvas.alpha_composite(picture, (round(x - picture.width / 2), round(y - picture.height / 2)))


def paint(action, frame, parts):
    image = Image.new("RGBA", (CELL, CELL))
    phase = frame / (FRAMES - 1)
    loop = frame * 2 * pi / FRAMES
    lift = sin(phase * pi)
    wave = sin(loop)
    def layer(name, x, y, w, h, angle=0, opacity=1, stretch=False):
        stamp(image, parts[name], x, y, w, h, angle, opacity, stretch)

    if action == "flame":
        layer("flame", 44 + 2 * wave, 50 - 3 * cos(loop), 43 + 4 * wave, 47 + 6 * cos(loop), -5 * wave, .85 + .15 * lift)
    elif action == "embers":
        layer("embers", 43 - 7 * wave, 57-28*phase, 30+21*phase, 39, -7+17*phase, 1-.78*phase)
    elif action in ("water", "rinse"):
        layer("ripple", 44, 58, 34 + 36*phase, 26, 0, .90-.62*phase)
        if action == "rinse":
            layer("drops", 42+8*wave, 28+16*phase, 32, 34, 13*wave, .43+.55*lift)
    elif action in ("surface", "masonry", "hinge"):
        if action == "hinge":
            layer("dust", 51+10*phase, 60, 30+27*phase, 18, -8, .86-.68*phase)
        elif action == "masonry":
            layer("dust", 37+15*phase, 52+8*phase, 40+16*phase, 24, 8, .75-.57*phase)
            layer("straw", 28-13*phase, 28+17*phase, 22, 28, -50+65*phase, .74-.60*phase)
        else:
            layer("dust", 36+12*phase, 62, 44+23*phase, 22, 0, .62-.44*phase)
    elif action in ("seat", "sleep"):
        layer("cushion", 44, 51+4*lift, 43+5*lift, 25-5*lift, -2*wave)
        if action == "sleep":
            layer("steam", 52+7*phase, 23-10*phase, 23, 31, -6, .56-.44*phase)
    elif action == "leaf" or action == "garden":
        layer("leaves", 37+11*wave, 54-18*lift, 41, 37, -25+43*phase, 1-.55*phase)
        if action == "garden":
            layer("drops", 55, 48+12*phase, 29, 31, -15, .36+.60*lift)
    elif action == "storage":
        layer("lid", 42, 41-19*lift, 51, 24+13*lift, 18*lift, .85)
        layer("drawer", 46, 57+5*lift, 56, 38, -4*lift)
    elif action == "commerce" or action == "study":
        layer("book", 43+4*wave, 51-6*lift, 45+5*lift, 32+11*lift, 12*wave)
        if action == "commerce":
            layer("straw", 59, 31-5*lift, 25, 28, 14*wave, .32+.62*lift)
    elif action == "chime":
        layer("bell", 44+9*wave, 48-4*abs(wave), 43, 43, -19*wave)
    elif action == "fabric":
        layer("fabric", 43+8*wave, 43-2*wave, 42+6*wave, 52, -11*wave)
    elif action == "shutter":
        # The outer edge hinges around the same jamb throughout the transition.
        width = 10+32*phase
        layer("shutter", 33+width*.32, 43, width, 60, -4*(1-phase), stretch=True)
    elif action == "dial":
        glow = ImageDraw.Draw(image)
        x, y = 44 + 25*sin(-.85+phase*1.5), 44+13*cos(-.85+phase*1.5)
        glow.arc((18,33,70,62),20,175,fill=(216,189,126,round(120+90*lift)),width=2)
        glow.ellipse((x-3,y-2,x+3,y+2),fill=(244,213,147,round(123+109*lift)))
        glow.line((44,42,x,y),fill=(229,197,125,round(85+101*lift)),width=2)
    elif action == "pottery":
        sheen = ImageDraw.Draw(image)
        x = 22+32*phase
        sheen.arc((x,26,x+16,59),77,213,fill=(239,211,159,round(85+120*lift)),width=3)
        sheen.ellipse((x+2,33,x+6,36),fill=(250,224,174,round(83+140*lift)))
    elif action == "tea":
        layer("steam", 35+13*phase, 43-15*phase, 25+12*phase, 36, 8*wave, .88-.60*phase)
        tea = ImageDraw.Draw(image)
        tea.arc((34,60,57+9*phase,69),12,155,fill=(163,104,64,round(114+89*lift)),width=2)
    elif action in ("work", "defense"):
        layer("hammer", 41+8*lift, 38+7*wave, 44, 45, 21-38*lift)
        layer("embers", 61, 59-16*phase, 33, 31, 14*wave, .28+.7*lift)
        if action == "work":
            layer("steam", 32-7*phase, 36-16*phase, 23, 32, 4*wave, .44-.32*phase)
    return image


def turn_wheel():
    original = Image.open(ROOT / "assets/sprites/buildings/wheel.png").convert("RGBA")
    w,h = original.size
    cx,cy = w*.64,h*.54
    rx,ry = w*.255,h*.331
    mask = Image.new("L",original.size)
    cutout = ImageDraw.Draw(mask)
    cutout.ellipse((cx-rx,cy-ry,cx+rx,cy+ry),fill=255)
    cutout.polygon(((cx-8,cy+2),(cx+12,cy+2),(cx+27,cy+51),(cx+7,cy+51),
                    (cx-1,cy+19),(cx-15,cy+51),(cx-33,cy+51)),fill=0)
    sheet = Image.new("RGBA",(w*FRAMES,h))
    for index in range(FRAMES):
        phase = index/(FRAMES-1)
        angle = -phase*pi*.99
        c,s = cos(angle),sin(angle)
        a,b,d,e = c,-s*rx/ry,s*ry/rx,c
        rot = original.transform(original.size,Image.Transform.AFFINE,
              (a,b,cx-a*cx-b*cy,d,e,cy-d*cx-e*cy),Image.Resampling.BICUBIC)
        # Only opaque spoke pixels replace the old texture. The outer rim and feet stay planted.
        turn = Image.composite(rot,original,mask)
        turn.putalpha(original.getchannel("A"))
        sheet.alpha_composite(turn,(w*index,0))
    return sheet


def main():
    source = Image.open(SOURCE).convert("RGBA")
    parts = {name: clean(split(source, 4, 4, index)) for index, name in enumerate(PARTS)}
    effects = "flame embers water rinse wheel surface masonry hinge seat sleep leaf garden storage commerce study chime fabric shutter work defense dial pottery tea".split()
    DESTINATION.mkdir(parents=True, exist_ok=True)
    for effect in effects:
        if effect == "wheel":
            turn_wheel().save(DESTINATION / f"{effect}.png",optimize=True)
            continue
        sheet = Image.new("RGBA", (CELL * FRAMES, CELL))
        for frame in range(FRAMES):
            sheet.alpha_composite(paint(effect, frame, parts), (frame * CELL, 0))
        sheet.save(DESTINATION / f"{effect}.png", optimize=True)
    print(f"Baked {len(effects)} fixture animation strips, {len(effects) * FRAMES} frames")


if __name__ == "__main__":
    main()
