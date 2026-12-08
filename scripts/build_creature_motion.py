"""Bake the creature roster's grounded four-direction action sheets."""
from math import pi, sin
from pathlib import Path
import json
import sys

from PIL import Image, ImageOps

from build_character_art import clean, split
from build_traveler_art import remove_pale_stage
from creature_projection import CreatureRig

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src" / "redraw"
ENEMIES = ROOT / "assets" / "sprites" / "enemies"
FRAME = (152,146)
BASELINE = 117
DRAW_HEIGHT = 82
POSES = ("idle","walk","run","warn","attack","hurt","sleep","eat")
COUNT = 16
PROJECTION_DATA = ROOT / "config" / "creature_gait_projection.json"
BODY_PLANS = {
    "fourlegged": {"boar","meadow_elite","boss_meadow","ram","salamander","boss_volcanic","wolf","mammoth","boss_winter"},
    "hopper": {"hare","winter_elite","boss_fungal"},
    "winged": {"wasp","bat"},
    "feathered": {"owl"},
    "gryphon": {"boss_void"},
    "serpent": {"eel","iceworm"},
    "hover": {"shade","sparker","seeker","mote","oracle"},
    "soft": {"slime","spore","mush","fungal_elite"},
    "heavy": {"crawler","crab","shell"},
    "heavy_biped": {"coral","golem","volcanic_elite","boss_ruins"},
    "cart": {"siege"},
    "upright": {"ruins_elite","void_elite","looter","raider_runner","raider_hex"},
}


def ease(a,b,u):
    u = max(0,min(1,(u-a)/(b-a)))
    return u*u*(3-2*u)


def support(phase, distance, clearance, fast):
    """Backward at the speed of the body while planted, then lift and swing."""
    duty = .51 if fast else .62
    t = phase % 1.0
    reach = distance*duty*.5
    if t <= duty:
        return reach-distance*t, 0.0
    swing = (t-duty)/(1-duty)
    tangent = -distance*(1-duty)
    blend = swing*swing*(3-2*swing)
    roll = swing*(1-swing)*(1-2*swing)
    return -reach+2*reach*blend+tangent*roll, sin(swing*pi)**2*clearance


def body_plan(name):
    return next(kind for kind, roster in BODY_PLANS.items() if name in roster)


def load_views(rows):
    for group,start in enumerate(range(0,len(rows),5),1):
        reference = Image.open(SOURCE/f"creature-turn-{group}.png").convert("RGBA")
        for col,row in enumerate(rows[start:start+5]):
            original = Image.open(ROOT/row["sprite_path"].removeprefix("res://")).convert("RGBA")
            posed = [split(reference,5,2,pos*5+col) for pos in range(2)]
            side,back = [clean(remove_pale_stage(image) if image.getchannel("A").getextrema()[0]>10 else image)
                         for image in posed]
            yield row,[clean(original),back,ImageOps.mirror(side),side]


def setup(sprite,morphology):
    sprite.thumbnail((77,82),Image.Resampling.LANCZOS)
    out=Image.new("RGBA",FRAME)
    hover=6 if morphology in ("winged","hover","serpent") else 0
    box=((FRAME[0]-sprite.width)//2,BASELINE-sprite.height-hover,sprite.width,sprite.height)
    out.alpha_composite(sprite,box[:2])
    return out,box


def build(only=(), clips=None):
    rows=json.loads((ROOT/"config"/"enemies.json").read_text(encoding="utf-8"))
    output=ENEMIES/"motion"
    output.mkdir(exist_ok=True)
    baked=0
    targeted = bool(only) or clips is not None
    strides = json.loads(PROJECTION_DATA.read_text(encoding="utf-8")) if targeted and PROJECTION_DATA.exists() else {}
    for row,faces in load_views(rows):
        name=row["id"]
        if (only and name not in only) or (clips is not None and name not in clips):
            continue
        morphology=body_plan(name)
        strength=.82+sum(ord(ch) for ch in name)%17*.019
        views = []
        for view,face in enumerate(faces):
            art,box = setup(face,morphology)
            views.append(CreatureRig(art,box,morphology,view,strength,FRAME))
        for pose in POSES:
            if clips is not None and pose not in clips[name]:
                continue
            sheet=Image.new("RGBA",(FRAME[0]*COUNT,FRAME[1]*4))
            for view,rig in enumerate(views):
                cels = set()
                for frame in range(COUNT):
                    cel=rig.render(pose,float(frame)/COUNT)
                    solid = cel.getchannel("A").point(lambda value: 255 if value>36 else 0).getbbox()
                    if not solid:
                        raise ValueError(f"Empty creature pose {name} {pose} {view} {frame}")
                    if solid[0]==0 or solid[1]==0 or solid[2]==FRAME[0] or solid[3]==FRAME[1]:
                        raise ValueError(f"Clipped creature pose {name} {pose} {view} {frame} {solid}")
                    cels.add(cel.tobytes())
                    sheet.alpha_composite(cel,(frame*FRAME[0],view*FRAME[1]))
                if len(cels)!=COUNT:
                    raise ValueError(f"Repeated creature pose {name} {pose} {view}: {len(cels)} of {COUNT} unique frames")
            sheet.save(output/f"{name}_{pose}.png",compress_level=6)
            baked+=1
        strides[name] = [list(rig.steps) for rig in views]
        print(f"{name} · {morphology} · {strides[name]}",flush=True)
    PROJECTION_DATA.write_text(json.dumps(strides,separators=(",",":"))+"\n",encoding="utf-8")
    print(f"Compiled {baked} enemy action sheets and {baked*COUNT*4} frames.")


if __name__=="__main__":
    build(sys.argv[1:])

