"""Build the grounded, low-noise art used by the Godot game."""
from collections import deque
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps, ImageChops
from build_character_art import build_character_art
from build_traveler_art import build as build_traveler_art

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-src"
TARGET = ROOT / "assets" / "sprites"
INK = "#302c28"
PALETTE = [
    "#292523","#38322e","#473d36","#55453a","#6a5345","#8a6a52","#a47d60","#bf9375","#cfa88b","#dac0a3",
    "#d7cab1","#e5d8bc","#eee4cf","#b49878","#9b8773","#786e62","#5c574d","#a19d91","#827f76",
    "#3a4b42","#506253","#627361","#758669","#8e9b74","#a3ae81","#b7bd99","#c9ceb1","#dde0c9",
    "#3a5053","#546a6f","#637f82","#75999a","#88a9ad","#9fbbc0","#adccca","#cad9d2","#dbe5db",
    "#524351","#69566c","#7b6680","#95829a","#ad98ad","#c2acc1","#d2bdc8","#e0cbd0",
    "#67423d","#815048","#9b5d53","#ac6c61","#bf8071","#cb9888","#d5a99a","#e3c2af",
    "#68543d","#8c6a42","#a5814d","#bb975e","#cbb077","#dbc28e","#e6d4a4",
]
RESAMPLE = Image.Resampling.LANCZOS
WRITTEN = set()

ATLASES = {
    "nature": (5, 4, "pine oak birch snow_fir rift_tree berry_bush fern wildflowers mushrooms coral_tuft shore_rock copper_rock violet_quartz snow_rock obsidian fence well lantern pot marsh"),
    "produce": (6, 5, "wheat carrot turnip potato lettuce cabbage corn onion tomato bean beet pumpkin flax cotton hop tea dye mint sage ginger nightcap kelp emberroot frostbell starvine moonberry honey egg milk trout"),
    "supplies": (6, 5, "stone coal bone iron copper pearl wood hide fiber wool trout scale bread jam stew spore_antidote tea_brew astral_pie emerald ruby blue_gem violet_gem key plan axe can sword spear bow crossbow"),
    "buildings": (5, 4, "fence stone_wall wood_floor stone_floor door window workbench furnace anvil cooking_pot apiary animal_pen fish_pond silkworm_box garden_plot shelf shelf_glass counter stock_chest noticeboard"),
    "decor": (6, 5, "pot daisy lantern carpet stool bench books jar bowl brazier sundial statue bell tapestry screen rack crate bale barrel plates quilt teaset orb compass fountain basket flag trellis chime coral"),
    "creatures": (6, 5, "slime boar hare wasp meadow_elite spore mush bat crawler fungal_elite crab eel shade coral ruins_elite sparker golem ram salamander volcanic_elite wolf owl mammoth iceworm winter_elite seeker mote oracle shell void_elite"),
    "bosses": (3, 2, "boss_meadow boss_fungal boss_ruins boss_volcanic boss_winter boss_void"),
}
GEAR = {
    "starter": "#97876e","bronze":"#b38462","mycelium":"#9b819d","tidal":"#7c9fa6",
    "ember":"#ab6c56","glacier":"#9aaeb7","astral":"#aa91b6",
    "wood":"#ae825b","stone":"#9f9c89","copper":"#b77c5e","iron":"#8c9493","obsidian":"#65576c","silver":"#aeb9b8",
}
DECOR = {
    "fern":"plant:fern", "daisy":"daisy", "bamboo":"plant:marsh", "torch":"brazier", "lantern":"plant:lantern",
    "paper_lamp":"lantern", "frost_lamp":"orb", "carpet":"carpet", "runner":"tapestry", "canvas":"tapestry",
    "map":"compass", "framed_leaf":"screen", "books":"books", "desk":"bench", "stool":"stool", "bench":"bench",
    "chair":"stool", "clock":"sundial", "vase":"pot", "bell":"bell", "fountain":"fountain", "statue":"statue",
    "totem":"coral", "banner":"flag", "bath":"barrel", "rack":"rack", "wheel":"compass", "scarecrow":"flag",
    "chime":"chime", "teaset":"teaset",
}
BUILT = {
    "workbench":"workbench","carpenter":"workbench","furnace":"furnace","kiln":"furnace","smelter":"furnace",
    "cooking_pot":"cooking_pot","oven":"furnace","smoker":"cooking_pot","alchemy_table":"workbench","distillery":"cooking_pot",
    "anvil":"anvil","forge":"anvil","apiary":"apiary","animal_pen":"animal_pen","fish_pond":"fish_pond",
    "silkworm_box":"silkworm_box","garden_plot":"garden_plot","shelf":"shelf","shelf_stone":"shelf",
    "shelf_glass":"shelf_glass","shelf_cold":"shelf_glass","shelf_gilded":"shelf_glass","counter":"counter",
    "counter_grand":"counter","stock_chest":"stock_chest","pack_chest":"stock_chest","noticeboard":"noticeboard",
    "market_sign":"noticeboard","banner_sign":"flag",
}
MAT = {
    "wood":"wood","stone":"stone","fiber":"fiber","soil":"stone","water":"tea_brew","coal":"coal","hide":"hide","bone":"bone",
    "gel":"emerald","scale":"scale","dust":"fiber","glow":"ruby","pearl":"pearl","copper":"copper","tin":"iron","iron":"iron",
    "obsidian":"coal","silver":"pearl","starstone":"violet_gem","berry":"emerald","stew":"stew","bread":"bread","jam":"jam",
    "tonic":"spore_antidote","broth":"stew","tea_brew":"tea_brew","spore_antidote":"spore_antidote","astral_pie":"astral_pie",
    "wool":"wool","silk":"fiber","trout":"trout",
}
SHADOW_FREE = {"floor","water","grass","path","stone_paving","boards","sand","garden","hazard"}
REDRAW = {
    "world-surfaces": (
        "nature:oak nature:birch nature:pine nature:berry_bush "
        "nature:shore_rock - nature:fern - "
        "buildings:cottage buildings:watchtower ui:portal buildings:counter "
        "buildings:furnace buildings:workbench decor:barrel buildings:garden_plot"
    ),
    "biomes": (
        "- - nature:rift_tree nature:snow_fir "
        "nature:mushrooms nature:violet_quartz nature:copper_rock nature:obsidian "
        "nature:snow_rock nature:coral_tuft nature:wildflowers nature:marsh "
        "nature:fence nature:well nature:lantern nature:pot"
    ),
    "objects": (
        "buildings:shelf buildings:stock_chest buildings:bed buildings:fish_pond "
        "buildings:apiary buildings:cooking_pot buildings:anvil buildings:noticeboard "
        "ui:hammer supplies:can produce:wheat produce:beet "
        "supplies:spore_antidote supplies:key supplies:violet_gem produce:sage"
    ),
    "fauna": (
        "creatures:slime creatures:boar creatures:hare creatures:wasp "
        "creatures:mush creatures:bat creatures:crab creatures:crawler "
        "creatures:salamander creatures:golem creatures:wolf creatures:owl "
        "creatures:mammoth creatures:iceworm creatures:shell creatures:oracle"
    ),
    "harvest-a": "produce:wheat produce:carrot produce:turnip produce:potato produce:lettuce produce:cabbage produce:corn produce:onion produce:tomato produce:bean produce:beet produce:pumpkin produce:flax produce:cotton produce:hop produce:tea",
    "harvest-b": "produce:dye produce:mint produce:sage produce:ginger produce:nightcap produce:kelp produce:emberroot produce:frostbell produce:starvine produce:moonberry produce:honey produce:egg produce:milk produce:trout produce:silk produce:wool",
    "guardians": "bosses:boss_meadow bosses:boss_fungal bosses:boss_ruins bosses:boss_volcanic bosses:boss_winter bosses:boss_void",
}
AUDITED_SHEETS = {
    "audit-tools": ("tools", "sword spear bow crossbow staff hood coat boots pick axe hoe can ingot seed_pouch stock_crate key"),
    "audit-materials": ("goods", "wood stone fiber berry soil water coal hide bone gel scale dust glow pearl copper iron"),
    "audit-kitchen": ("goods", "tin obsidian silver stew bread jam tonic broth tea_brew spore_antidote astral_pie silk wool compass plan satchel"),
    "audit-bestiary": ("creatures", "meadow_elite spore fungal_elite eel shade coral ruins_elite sparker ram volcanic_elite winter_elite seeker mote void_elite looter raider_runner"),
    "audit-workshops": ("furniture", "carpenter kiln smelter oven smoker alchemy_table distillery forge animal_pen silkworm_box shelf_stone shelf_glass shelf_cold shelf_gilded counter_grand banner_sign"),
    "audit-defense": ("furniture", "ballista arcane_tower frost_tower spikes snare star_tower enemy:raider_hex enemy:siege bedroll bed_ash bed_tide brazier cart pack_chest scarecrow market_sign"),
    "audit-decor-a": ("furniture", "daisy torch paper_lamp frost_lamp canvas map framed_leaf books desk stool bench chair clock vase bell fountain"),
    "audit-decor-b": ("furniture", "statue totem banner bath rack wheel chime teaset stock:honey stock:egg stock:milk stock:trout stock:silk stock:wool bamboo orb"),
    "audit-joinery": ("joinery", "wood_wall wood_wall_side wood_door wood_door_open wood_door_side wood_door_open_side wood_window wood_window_side stone_wall stone_wall_side stone_door stone_door_open stone_door_side stone_door_open_side stone_window stone_window_side"),
    "audit-interface": ("interface", "hand seed can soil bag map hammer coin health hunger stamina clock lock compass flame guild"),
    "audit-surfaces": ("surface", "grass path stone_paving boards sand garden hazard water furniture:carpet furniture:runner furniture:fence_side interface:parchment sprout:leaf sprout:root sprout:fungus sprout:grain"),
}

def audited_sprites():
    groups = {k:{} for k in ("tools","goods","creatures","furniture","joinery","interface","stock","surface","sprout")}
    for name,(category,keys) in AUDITED_SHEETS.items():
        sheet = Image.open(SOURCE/"redraw"/f"{name}.png").convert("RGBA")
        for index, key in enumerate(keys.split()):
            group = category
            if ":" in key:
                kind,key = key.split(":")
                group = "creatures" if kind=="enemy" else kind
            region = cell(sheet,4,4,index)
            # Some generators provide a faint grid backdrop along with the alpha channel.
            if region.getchannel("A").getextrema()[0]>10:
                region = remove_grid(region)
            groups[group][key] = trim(remove_motion_marks(region))
    return groups

def widen_open_aperture(art):
    """Fit the open leaf and jambs around a walkable front elevation."""
    width, height = art.size
    alpha = art.getchannel("A")
    y = round(height * 0.62)
    center = round(width * 0.55)
    if alpha.getpixel((center, y)) >= 90:
        return art
    left = right = center
    while left > 0 and alpha.getpixel((left - 1, y)) < 90:
        left -= 1
    while right < width and alpha.getpixel((right, y)) < 90:
        right += 1
    if left == 0 or right == width:
        return art
    stops = (0, round(width * 0.14), round(width * 0.86), width)
    landmarks = (0, left, right, width)
    mesh = []
    for low, high, start, end in zip(stops, stops[1:], landmarks, landmarks[1:]):
        mesh.append(((low, 0, high, height), (start, 0, start, height, end, height, end, 0)))
    return art.transform(art.size, Image.Transform.MESH, mesh, Image.Resampling.BICUBIC)


def painted_joinery(masters, key, kind, side=False, opened=False, cutaway=False):
    material = key.split("_",1)[0]
    family = "wood" if material=="wood" else "stone"
    suffix = ("_open" if opened else "")+("_side" if side else "")
    art = variant(masters[f"{family}_{kind}{suffix}"],key,
                  None if material in ("wood","stone") else GEAR.get(material))
    ratio = 0.94 if cutaway and not side else (0.36 if side else 0.465)
    art = art.resize((round(art.height*ratio),art.height),RESAMPLE)
    return widen_open_aperture(art) if kind == "door" and opened and not side else art

def packing_icon(pack, produce):
    sprite = plate((104,106))
    layer(sprite,pack,(89,96),(52,54))
    layer(sprite,produce,(36,36),(52,57))
    return trim(sprite)

def tinted_gear(image,key):
    art = variant(image,key)
    pigment = Image.new("RGB", art.size, material_for(key))
    graded = ImageOps.colorize(ImageOps.grayscale(art), "#352b25", "#e4d5b8",
                               mid=material_for(key), midpoint=138)
    adjusted = Image.blend(art.convert("RGB"),Image.blend(graded,pigment,0.10),0.37).convert("RGBA")
    adjusted.putalpha(art.getchannel("A"))
    return adjusted

def source_rows(table):
    return json.loads((ROOT / "config" / f"{table}.json").read_text(encoding="utf-8"))

def trim(image, cutoff=42):
    alpha = image.getchannel("A")
    mask = alpha.point(lambda v: 0 if v < cutoff else (255 if v > 218 else v))
    image.putalpha(mask)
    bounds = mask.getbbox()
    if not bounds:
        raise ValueError("Atlas cell contains no visible art")
    return image.crop(bounds)

def remove_grid(cell):
    # The facilities and decor sheets have an edge-connected pale stage behind isolated subjects.
    pixels = cell.load()
    w, h = cell.size
    open_edges = deque((x,y) for x,y in [(x,0) for x in range(w)]+[(x,h-1) for x in range(w)]+[(0,y) for y in range(h)]+[(w-1,y) for y in range(h)])
    visited = set()
    while open_edges:
        x,y = open_edges.popleft()
        if not (0 <= x < w and 0 <= y < h) or (x,y) in visited:
            continue
        visited.add((x,y))
        r,g,b,a = pixels[x,y]
        if a<=35 or min(r,g,b)>=196 and max(r,g,b)-min(r,g,b)<32:
            pixels[x,y] = (r,g,b,0)
            open_edges.extend(((x-1,y),(x+1,y),(x,y-1),(x,y+1)))
    return cell

def cell(image, cols, rows, number):
    x,y = number%cols,number//cols
    return image.crop((round(x*image.width/cols),round(y*image.height/rows),round((x+1)*image.width/cols),round((y+1)*image.height/rows)))

def remove_motion_marks(image):
    width,height=image.size
    alpha=image.getchannel("A")
    pixels=alpha.load()
    seen=set()
    groups=[]
    for y in range(height):
        for x in range(width):
            if pixels[x,y]<80 or (x,y) in seen:
                continue
            spread=deque([(x,y)])
            seen.add((x,y))
            group=[]
            while spread:
                a,b=spread.popleft()
                group.append((a,b))
                for nx,ny in ((a-1,b),(a+1,b),(a,b-1),(a,b+1)):
                    if 0<=nx<width and 0<=ny<height and pixels[nx,ny]>=80 and (nx,ny) not in seen:
                        seen.add((nx,ny))
                        spread.append((nx,ny))
            groups.append(group)
    if not groups:
        return image
    largest=max(map(len,groups))
    mask=Image.new("L",image.size)
    finish=mask.load()
    for group in groups:
        if len(group)>=max(14,largest*0.075):
            for x,y in group:
                finish[x,y]=255
    image.putalpha(ImageChops.multiply(alpha,mask.filter(ImageFilter.MaxFilter(3))))
    return image

def inked(image, tone=None, shift=0, max_size=132):
    image = image.copy()
    image.thumbnail((max_size,max_size), RESAMPLE)
    alpha = image.getchannel("A")
    rgb = image.convert("RGB").filter(ImageFilter.MedianFilter(3))
    rgb = ImageEnhance.Color(rgb).enhance(0.82)
    rgb = ImageEnhance.Contrast(rgb).enhance(0.94)
    if tone:
        rgb = Image.blend(rgb,Image.new("RGB",image.size,tone),0.20)
    rgb = rgb.convert("RGBA")
    rgb.putalpha(alpha)
    out = Image.new("RGBA",(rgb.width+4,rgb.height+4))
    out.paste(rgb,(2,2))
    if shift != 0:
        mask = out.getchannel("A")
        outline = mask.filter(ImageFilter.MaxFilter(3))
        layer = Image.new("RGBA",out.size,INK)
        layer.putalpha(outline.point(lambda v: int(v*0.22)))
        layer.alpha_composite(out)
        return layer
    return out

def save(image, name):
    target = TARGET / (name+".png")
    target.parent.mkdir(parents=True,exist_ok=True)
    image.save(target,optimize=True)
    WRITTEN.add(name)

def layer(canvas,image,size,point):
    item = image.copy()
    item.thumbnail(size,RESAMPLE)
    canvas.alpha_composite(item,(round(point[0]-item.width/2),round(point[1]-item.height/2)))

def plate(size=(96,96)):
    return Image.new("RGBA",size)

def rough_poly(d, points, fill, width=3):
    d.polygon(points,fill=fill)
    d.line(points+[points[0]],fill="#54483e",width=max(1,width-1),joint="curve")

def material_for(key):
    return GEAR.get(key.split("_")[0],PALETTE[4+sum(map(ord,key))%11])

def variant(image,key,color=None,rare=False):
    image=inked(image,color,1,144)
    if not rare:
        return image
    canvas=plate((image.width+9,image.height+8))
    canvas.alpha_composite(image,(2,6))
    d=ImageDraw.Draw(canvas)
    x,y=canvas.width-6,7
    d.line([(x-5,y),(x+4,y),(x,y-6),(x,y+5)],fill="#cdb27c",width=2)
    return canvas

def tone_for(key):
    tones = GEAR.get(key.split("_")[0])
    if tones:
        return tones
    if key in ("coal","wood","stone","bread","scale","pearl","trout"):
        return None
    return PALETTE[18+sum((i+3)*ord(c) for i,c in enumerate(key))%41]

def field_crop(id,art,stage,sprouts):
    size=72 if stage=="mature" else (50 if stage=="growing" else 42)
    image=plate((size,size))
    d=ImageDraw.Draw(image)
    cx=size//2
    y=size-7
    if stage!="mature":
        form = ("root" if id in ("carrot","turnip","potato","onion","beet","ginger","emberroot")
                else "fungus" if id=="nightcap" else "grain" if id in ("wheat","corn","flax","hop") else "leaf")
        growth = sprouts[form].copy()
        growth.thumbnail((size-5,size-10),RESAMPLE)
        image.alpha_composite(growth,((size-growth.width)//2,y+1-growth.height))
        if stage=="growing":
            layer(image,art,(27,28),(cx,y-18))
    else:
        plant=art.copy()
        if id in ("carrot","beet","turnip","potato","ginger","onion"):
            plant=plant.crop((0,0,plant.width,max(7,int(plant.height*0.70))))
        plant.thumbnail((size-9,size-7),RESAMPLE)
        image.alpha_composite(plant,((size-plant.width)//2,y+2-plant.height))
    d.line([(cx-12,y),(cx-5,y-2),(cx+4,y-2),(cx+12,y)],fill="#6c5743",width=2)
    return trim(image)

def ground_color(kind):
    return {"grass":"#a5af81","path":"#c4ae86","stone_paving":"#b7b3a6","boards":"#b29873","sand":"#ceb992",
            "garden":"#aa7f61","water":"#8da7a3","hazard":"#aa7774"}.get(kind,"#aaa38b")

def surface(master,kind,key):
    margin = max(1,round(min(master.size)*0.042))
    paint=master.crop((margin,margin,master.width-margin,master.height-margin)).convert("RGB").resize((64,64),RESAMPLE)
    color=GEAR.get(key.split("_")[0],ground_color(kind)) if key!=kind else ground_color(kind)
    grain=ImageOps.colorize(ImageOps.grayscale(paint),"#4f4235","#dfd7c1",mid=color,midpoint=135)
    if key!=kind:
        return Image.blend(paint,grain,0.53).convert("RGBA")
    wash = Image.blend(paint,grain,0.36).convert("RGBA")
    pixels=wash.load()
    for swap in (False,True):
        for offset in range(64):
            for edge in range(5):
                a,b=((offset,edge),(offset,63-edge)) if swap else ((edge,offset),(63-edge,offset))
                first,second=pixels[a],pixels[b]
                blend=(1-edge/5)*0.5
                pixels[a]=tuple(round(x*(1-blend)+y*blend) for x,y in zip(first,second))
                pixels[b]=tuple(round(x*blend+y*(1-blend)) for x,y in zip(first,second))
    return wash

def pen_front(pen):
    mask=pen.getchannel("A")
    opening=Image.new("L",pen.size)
    ImageDraw.Draw(opening).polygon([(0,round(pen.height*.79)),(round(pen.width*.29),round(pen.height*.72)),
                                    (round(pen.width*.7),round(pen.height*.73)),(pen.width,round(pen.height*.67)),
                                    (pen.width,pen.height),(0,pen.height)],fill=255)
    result=pen.copy()
    result.putalpha(ImageChops.multiply(mask,opening))
    return result

def fx_sheet(part,frames,dimension):
    w,h=dimension
    out=Image.new("RGBA",(w*6,h))
    for index,image in enumerate(frames):
        tile=plate((w,h))
        sprite=image.copy()
        sprite.thumbnail((w-4,h-4),RESAMPLE)
        tile.alpha_composite(sprite,((w-sprite.width)//2,h-sprite.height-1))
        out.alpha_composite(tile,(index*w,0))
    save(out,f"effects/{part}_motion")

def make_fluid_effects():
    for kind in ("flame","portal","water"):
        frames=[]
        for frame in range(6):
            art=plate((64,76))
            d=ImageDraw.Draw(art)
            beat=[0,2,5,4,3,1][frame]
            if kind=="flame":
                rough_poly(d,[(15,70),(15+beat,54),(24,42),(28+beat,18),(41,35-2*beat),(45,47),
                              (48+beat,51),(52,66),(43,75),(24,74)],"#bf795b",3)
                rough_poly(d,[(27,71),(25,64),(34,50-beat),(43,65),(39,71)],"#dcb177",2)
                d.line([(31+beat,34),(35+beat,46)],fill="#ded0ae",width=3)
            elif kind=="portal":
                d.ellipse((11,9,53,73),fill="#6caba15d",outline="#aec9b7b2",width=3)
                for index in range(3):
                    offset=(index*12+frame*3)%46
                    d.line([(17,21+offset),(25,18+offset),(39,20+offset),(48,16+offset)],fill="#c8d5b3ba",width=2)
            else:
                for wave in range(2):
                    sk=frame*2+wave*4
                    d.arc((13-sk/2,54-wave*3,49+sk/2,62+wave*3),12,164,fill="#d2e0c8b9",width=2)
                    d.arc((13-sk/2,54-wave*3,49+sk/2,62+wave*3),209,337,fill="#a0beb0bd",width=2)
            frames.append(art)
        fx_sheet(kind,frames,(64,82) if kind=="portal" else (56,56))

def animation(image,key):
    actor=image.copy()
    actor.thumbnail((78,84),RESAMPLE)
    w,h=actor.size
    stride = [0,1,2,1,0,-1]
    out=plate((6*88,92))
    asymmetric=any(mark in key for mark in ("wolf","boar","hare","mammoth","ram"))
    for frame in range(6):
        bend = stride[frame]
        body = actor.resize((max(1,w+(bend if not asymmetric else 0)),max(1,h-abs(bend))),RESAMPLE)
        if frame in [1,2,5]:
            body=body.rotate(float(bend*-1.6),resample=Image.Resampling.BICUBIC,expand=True)
        tile=plate((88,92))
        tile.alpha_composite(body,((88-body.width)//2,91-body.height))
        out.alpha_composite(tile,(88*frame,0))
    save(out,key+"_motion")

def redraw_sheets(packs):
    extra = {}
    for name, mapping in REDRAW.items():
        sheet = Image.open(SOURCE / "redraw" / f"{name}.png").convert("RGBA")
        columns, rows = (3,2) if name=="guardians" else (4,4)
        for index, key in enumerate(mapping.split()):
            if key == "-":
                continue
            sprite = cell(sheet,columns,rows,index)
            if name == "objects":
                sprite = remove_grid(sprite)
                sprite.putalpha(sprite.getchannel("A").point(lambda a: 0 if a==0 else min(255,max(0,(a-130)*3))))
            sprite = trim(remove_motion_marks(sprite))
            group, item = key.split(":")
            if group == "ui":
                extra[item] = sprite
            else:
                packs[group][item] = sprite
    return extra

def flat_rug(sprite,key):
    # Audited rug cells can include the lower edge of the prop painted above them.
    alpha = sprite.getchannel("A")
    empty_rows = [y for y in range(sprite.height//10,sprite.height//2)
                  if alpha.crop((0,y,sprite.width,y+1)).getbbox() is None]
    if empty_rows:
        sprite = trim(sprite.crop((0,empty_rows[-1]+1,sprite.width,sprite.height)))
    return variant(sprite,key)

def make():
    packs={}
    for group,(cols,rows,names) in ATLASES.items():
        sheet=Image.open(SOURCE/f"{group}.png").convert("RGBA")
        pack={}
        for n,name in enumerate(names.split()):
            art=cell(sheet,cols,rows,n)
            if group in ("buildings","decor"):
                art=remove_grid(art)
            if group in ("buildings","nature","decor","produce","supplies"):
                art=remove_motion_marks(art)
            pack[name]=trim(art)
        packs[group]=pack

    extra=redraw_sheets(packs)
    redraw=audited_sprites()
    nature=packs["nature"]
    save(variant(packs["buildings"]["cottage"],"home_shelter"),"tiles/ecology/home_shelter")
    for name,texture in nature.items():
        if name=="fence":
            texture=texture.resize((round(texture.height*1.94),texture.height),RESAMPLE)
        save(variant(texture,name),f"tiles/ecology/{name}")
    joinery=redraw["joinery"]
    save(painted_joinery(joinery,"wood_wall","wall",cutaway=True),"tiles/ecology/inside_wall")
    save(painted_joinery(joinery,"wood_wall","wall",side=True),"tiles/ecology/inside_wall_side")

    fence_side=variant(redraw["furniture"]["fence_side"],"fence_side")
    save(fence_side.resize((round(fence_side.height*0.57),fence_side.height),RESAMPLE),"tiles/ecology/fence_side")
    crops=packs["produce"]
    for crop in source_rows("crops"):
        stem = crop["id"]
        icon = variant(crops[stem],stem)
        save(icon,f"crops/{stem}")
        if not crop["seed_item_id"].startswith("stock_"):
            for stage in ("sprout","growing","mature"):
                save(field_crop(stem,icon,stage,redraw["sprout"]),f"crops/{stem}_{stage}")
        else:
            creature=variant(redraw["stock"][stem],stem)
            save(creature,f"livestock/{stem}")
            animation(creature,f"livestock/{stem}")

    goods=packs["supplies"] | redraw["goods"]
    equipment=redraw["tools"]
    seed_map={row["seed_item_id"]: row["id"] for row in source_rows("crops")}
    foods={k:goods[v] for k,v in MAT.items()} | crops | redraw["goods"]
    for row in source_rows("items"):
        key=row["id"]
        k=key.removeprefix("mut_")
        if row["category"]=="seed":
            stock=key.startswith("stock_")
            recipe=redraw["stock"] if stock else crops
            sprite=packing_icon(equipment["stock_crate" if stock else "seed_pouch"],recipe[seed_map[key]])
        elif key.startswith("key_"):
            sprite=variant(equipment["key"],key,tone_for(key),True)
        elif key.startswith("bar_"):
            sprite=tinted_gear(equipment["ingot"],key.removeprefix("bar_")+"_ingot")
        elif k in foods:
            sprite=variant(foods[k],key,tone_for(key) if k not in crops or key!=k else None,key.startswith("mut_"))
        else:
            kind=key.split("_")[-1]
            sprite=tinted_gear(equipment[kind],key)
        save(sprite,f"items/{key}")

    construction=packs["buildings"]
    trim_decor=packs["decor"]
    for row in source_rows("buildings"):
        key,kind=row["id"],row["kind"]
        name=f"buildings/{key}"
        if kind=="floor":
            floor="boards" if key.startswith("wood") else "stone_paving"
            save(surface(redraw["surface"][floor],floor,key),name)
            continue
        if key in ("carpet","runner"):
            save(flat_rug(redraw["furniture"][key],key),name)
            continue
        if kind in ("wall","window","door"):
            save(painted_joinery(joinery,key,kind),name)
            save(painted_joinery(joinery,key,kind,side=True),name+"_side")
            if kind=="door":
                save(painted_joinery(joinery,key,kind,opened=True),name+"_open")
                save(painted_joinery(joinery,key,kind,side=True,opened=True),name+"_open_side")
            continue
        if kind=="bed" or row["category"]=="defense":
            image=construction["watchtower"] if key in ("arrow_tower","longbow_tower") else redraw["furniture"].get(key)
            if kind=="bed" and key=="bed":
                image=construction["bed"]
            art=variant(image,key,tone_for(key) if key=="longbow_tower" else None)
            if key.endswith("_tower"):
                art=art.resize((round(art.height*0.54),art.height),RESAMPLE)
            if kind=="bed":
                art=art.resize((round(art.height*1.72),art.height),RESAMPLE)
                save(art.resize((round(art.height*0.98),round(art.height*1.42)),RESAMPLE),name+"_side")
            save(art,name)
            continue
        if key in redraw["furniture"]:
            image=redraw["furniture"][key]
        elif key in DECOR:
            art=DECOR[key]
            image=nature[art[6:]] if art.startswith("plant:") else trim_decor[art]
        else:
            art=BUILT[key]
            image=construction[art] if art in construction else trim_decor[art]
        style=variant(image,key,tone_for(key))
        save(style,name)
        if key=="animal_pen":
            save(pen_front(style),name+"_front")
        if row["grid_size"]==[2,1]:
            rotated=style.resize((max(8,round(style.width*0.82)),round(style.height*1.16)),RESAMPLE)
            save(rotated,name+"_side")

    creatures = packs["creatures"] | packs["bosses"] | redraw["creatures"]
    for row in source_rows("enemies"):
        key=row["id"]
        sprite=variant(creatures[key],key)
        save(sprite,f"enemies/{key}")
        animation(sprite,f"enemies/{key}")
    make_fluid_effects()

    for ground in sorted(SHADOW_FREE-{"floor"}):
        save(surface(redraw["surface"][ground],ground,ground),f"tiles/surfaces/{ground}")
    for key,image in redraw["interface"].items():
        save(variant(image,key),f"ui/{key}")
    save(variant(crops["wheat"],"wheat"),"ui/wheat")
    save(variant(extra["portal"],"portal"),"tiles/portal")
    cover = Image.open(SOURCE / "redraw" / "cover.png").convert("RGB")
    save(cover,"ui/title_coast")
    character_textures = build_character_art()
    character_views = build_traveler_art()
    report = {
        "items":len(source_rows("items")),"crops":len(source_rows("crops")),
        "buildings":len(source_rows("buildings")),"enemies":len(source_rows("enemies")),
        "live_npcs":sum(r["type"]!="order" for r in source_rows("npcs")),
        "painted_character_textures":character_textures,
        "complete_character_views":character_views-36,
        "authored_walk_run_frames":36,
        "live_husbandry_art":len(redraw["stock"]),
        "audited_painted_sheets":len(AUDITED_SHEETS),
        "texture_count_excluding_live_motion_strips":len(WRITTEN)+character_textures+character_views,
    }
    (ROOT/"concepts"/"artwork-coverage.json").write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n",encoding="utf-8")
    print(report)

if __name__=="__main__":
    make()

