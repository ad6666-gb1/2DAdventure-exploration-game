"""Bake full poses for falling trees, broken resources and defeated creatures."""
from argparse import ArgumentParser
from math import cos, pi, sin
from pathlib import Path
from random import Random
import json

from PIL import Image, ImageDraw

from build_creature_motion import BASELINE as LIVE_BASELINE, body_plan, load_views, setup
from field_projection import render_fall

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "sprites" / "field"
ECOLOGY = ROOT / "assets" / "sprites" / "tiles" / "ecology"
STEPS = 16
PROP_FRAME = (226, 182)
PROP_FOOT = (82, 116)
PROP_SIZE = 96
BODY_FRAME = (256, 210)
BODY_FOOT = (128, 110)
SHADOW_DATA = ROOT / "config" / "field_death_projection.json"
TREES = ("pine", "oak", "birch", "snow_fir", "rift_tree")
STONES = ("shore_rock", "copper_rock", "violet_quartz", "snow_rock", "obsidian")
MINERALS = ("tin", "iron", "silver", "coal", "starstone")
PLANTS = ("berry_bush", "marsh", "fern", "wildflowers", "mushrooms", "coral_tuft")


def ease(start, stop, frame):
    ratio = max(0.0, min(1.0, (frame-start)/(stop-start)))
    return ratio*ratio*(3-2*ratio)


def opacity(art, strength):
    if strength >= 0.999:
        return art
    output = art.copy()
    output.putalpha(output.getchannel("A").point(lambda value: round(value*max(0, strength))))
    return output


def place(canvas, art, pivot, contact, angle=0.0, scale=(1.0,1.0), strength=1.0):
    """Texture-space rotation about a chosen anatomical join or root."""
    sx,sy = scale
    a,b = cos(angle)/sx,sin(angle)/sx
    d,e = -sin(angle)/sy,cos(angle)/sy
    tx,ty = contact
    x,y = pivot
    posed = art.transform(canvas.size,Image.Transform.AFFINE,
                          (a,b,x-a*tx-b*ty,d,e,y-d*tx-e*ty),Image.Resampling.BICUBIC)
    canvas.alpha_composite(opacity(posed, strength))


def grounded_box(art):
    alpha = art.getchannel("A")
    box = alpha.getbbox()
    for y in range(box[3]-1,box[1]-1,-1):
        if sum(a >= 145 for a in alpha.crop((box[0],y,box[2],y+1)).tobytes()) >= 3:
            return ((box[0]+box[2])/2,y+1)
    return ((box[0]+box[2])/2,box[3])


def dust(canvas, center, phase, size, tone, salt, leaves=False):
    if phase <= 0 or phase >= 0.99:
        return
    art = Image.new("RGBA",canvas.size)
    paint = ImageDraw.Draw(art)
    random = Random(salt)
    bright = tuple(min(255,c+26) for c in tone)
    for index in range(12):
        direction = -1 if index%2 else 1
        flight = max(0.0,phase-random.uniform(0.0,.18))
        speed = random.uniform(.38,1.10)
        x = center[0]+direction*size*speed*flight
        y = center[1]-size*random.uniform(.49,1.01)*sin(pi*min(1,flight))*.36
        y += random.uniform(-3.6,2.4)*flight
        alpha = round(224*(1-ease(.26,.98,phase)))
        radius = random.uniform(.7,2.5)*(1+.22*phase)
        if leaves or index%3==0:
            paint.polygon((x-radius,y,x+radius,y-radius*.8,x+radius*.52,y+radius),fill=(*bright,alpha))
            paint.line((x-radius,y,x+radius,y-radius*.8),fill=(*tone,alpha),width=1)
        else:
            paint.ellipse((x-radius*1.8,y-radius,x+radius*1.8,y+radius),fill=(*tone,alpha))
    canvas.alpha_composite(art)


def stump(art, root):
    width = max(13,round(art.width*.23))
    output = Image.new("RGBA",(width,19))
    rd = Random(435)
    ink = ImageDraw.Draw(output)
    bark = (83,62,42)
    p = art.getpixel((min(art.width-1,round(root[0])),max(0,round(root[1])-13)))
    if p[3]>100:
        bark = tuple(round(c*.59+n*.41) for c,n in zip(p[:3],bark))
    ink.polygon([(1,16),(4,12),(6,4),(width-6,4),(width-5,12),(width-2,16),
                 (width-7,18),(width//2,16),(5,18)],fill=(*bark,255),outline=(50,42,32,255))
    for x in range(4,width-3,2):
        shade = tuple(min(255,c+rd.randrange(-19,19)) for c in bark)
        ink.line((x,6,x-1,rd.randrange(12,17)),fill=(*shade,220),width=1)
    ink.ellipse((5,2,width-6,9),fill=(174,135,85,255),outline=(88,63,41,255))
    if width>16:
        ink.arc((7,3,width-8,8),0,250,fill=(131,93,59,255))
    return output


def fell_tree(canvas, art, root, trunk, phase):
    load = ease(0,.17,phase)
    released = ease(.12,.69,phase)
    settle = sin(pi*ease(.64,.80,phase))*0.037
    angle = -0.075*load+1.61*released+settle
    left,top = PROP_FOOT
    start = (left,top-3.0*released)
    if released>0.17:
        place(canvas,trunk,(trunk.width/2,trunk.height),(left,top),
              strength=ease(.17,.36,released)*(1-ease(.79,1.0,phase)*.94))
    place(canvas,art,root,start,angle,scale=(1.0,1.0-.10*ease(.51,.74,phase)),
          strength=1-ease(.84,1.0,phase)*.92)
    dust(canvas,(left+3,top),ease(.01,.62,phase),58,(151,114,74),709,True)
    dust(canvas,(left+85,top+3),ease(.59,.99,phase),45,(157,139,100),827)


def fragments(art):
    w,h = art.size
    points = ((0,0),(w,0),(w,h),(0,h))
    shapes = [(points[0],(w*.49,0),(w*.51,h*.31),(w*.36,h*.58),(w*.44,h),points[3]),
              ((w*.49,0),points[1],(w,h*.57),(w*.64,h*.70),(w*.36,h*.58),(w*.51,h*.31)),
              ((w*.36,h*.58),(w*.64,h*.70),(w,h*.57),points[2],(w*.44,h))]
    pieces=[]
    for polygon in shapes:
        mask=Image.new("1",art.size)
        ImageDraw.Draw(mask).polygon(polygon,fill=1)
        piece=Image.new("RGBA",art.size)
        piece.paste(art,(0,0),mask)
        pieces.append(piece)
    return pieces


def break_prop(canvas, art, root, pieces, phase, stone):
    left,top=PROP_FOOT
    if phase<.17:
        squeeze = sin(pi*phase/.17)
        if stone:
            place(canvas,art,root,(left,top),-.048*squeeze)
        else:
            place(canvas,art,root,(left,top),-.11*squeeze,(1.0+.09*squeeze,1.0-.11*squeeze))
    else:
        spread = ease(.17,.86,phase)
        lift = sin(pi*ease(.17,.80,phase))
        for index,piece in enumerate(pieces):
            side=(-1.0,.75,1.03)[index]
            strength=1-ease(.45,.99,phase)*.94
            place(canvas,piece,root,(left+side*27*spread,top-8.5*lift+3*spread),side*(.44 if stone else .92)*spread,
                  (1.0-.11*spread,1.0-(.39 if stone else .53)*spread),strength)
    dust(canvas,(left+2,top-2),ease(.13,.84,phase),38,(151,140,106) if stone else (123,143,74),417,not stone)


def bake_prop(name):
    folder = ECOLOGY.parent.parent / "items" if name in MINERALS else ECOLOGY
    with Image.open(folder/f"{name}.png") as painting:
        source = painting.convert("RGBA")
    scale = PROP_SIZE/max(source.size)
    art = source.resize(tuple(round(value*scale) for value in source.size),Image.Resampling.LANCZOS)
    root = grounded_box(art)
    trunk = stump(art,root) if name in TREES else None
    pieces = fragments(art)
    atlas = Image.new("RGBA",(PROP_FRAME[0]*STEPS,PROP_FRAME[1]))
    for index in range(STEPS):
        stage = Image.new("RGBA",PROP_FRAME)
        phase = index/(STEPS-1)
        if trunk is not None:
            fell_tree(stage,art,root,trunk,phase)
        else:
            break_prop(stage,art,root,pieces,phase,name in STONES+MINERALS)
        atlas.alpha_composite(stage,(index*PROP_FRAME[0],0))
    atlas.save(OUT/f"topple_{name}.png",optimize=True)


def bake_contact(kind):
    cell=44
    sheet=Image.new("RGBA",(cell*STEPS,cell))
    palette={"tree":(150,112,63),"rock":(160,152,129),"plant":(125,146,68)}
    for index in range(STEPS):
        stage=Image.new("RGBA",(cell,cell))
        dust(stage,(22,32),.11+index/STEPS*.78,18,palette[kind],244,kind!="rock")
        sheet.alpha_composite(stage,(cell*index,0))
    sheet.save(OUT/f"touch_{kind}.png",optimize=True)


def fall_motion(sprite, kind, view, frame):
    phase=frame/(STEPS-1)
    design = body_plan(kind)
    _, box = setup(sprite.copy(),design)
    sprite = sprite.resize((box[2],box[3]),Image.Resampling.LANCZOS)
    altitude = max(0,LIVE_BASELINE-box[1]-box[3])
    stage,shadow = render_fall(sprite,design,view,phase,altitude,BODY_FRAME,BODY_FOOT)
    dust_center = (BODY_FOOT[0]+shadow[0],BODY_FOOT[1]+shadow[1])
    dust(stage,dust_center,ease(.54,.97,phase),26 if design=="winged" else 35,
         (122,115,132) if design=="hover" else (146,136,110),673,design in ("soft","winged"))
    return stage,shadow


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--minerals", action="store_true", help="Only rebuild mineral breakdown atlases")
    args = parser.parse_args()
    OUT.mkdir(parents=True,exist_ok=True)
    for name in MINERALS:
        bake_prop(name)
    if args.minerals:
        return
    for name in TREES+STONES+PLANTS:
        bake_prop(name)
    for kind in ("tree","rock","plant"):
        bake_contact(kind)
    roster = json.loads((ROOT/"config"/"enemies.json").read_text(encoding="utf-8"))
    projections = {}
    for record,views in load_views(roster):
        atlas=Image.new("RGBA",(BODY_FRAME[0]*STEPS,BODY_FRAME[1]*4))
        headings = []
        for view,sprite in enumerate(views):
            shadow_frames = []
            for frame in range(STEPS):
                painted,shadow = fall_motion(sprite,record["id"],view,frame)
                atlas.alpha_composite(painted,(frame*BODY_FRAME[0],view*BODY_FRAME[1]))
                shadow_frames.append(shadow)
            headings.append(shadow_frames)
        atlas.save(OUT/f"down_{record['id']}.png",optimize=True)
        projections[record["id"]] = headings
        print("Projected",record["id"],flush=True)
    SHADOW_DATA.write_text(json.dumps(projections,separators=(",",":"))+"\n",encoding="utf-8")
    print(f"Baked {len(roster)} four-angle falls, {len(TREES+STONES+PLANTS+MINERALS)} field breakdowns and 3 impact strips at {STEPS} frames")


if __name__ == "__main__":
    main()
