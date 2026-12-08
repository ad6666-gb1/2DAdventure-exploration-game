"""Rebuild the authored gameplay catalog using the standard library."""
from collections import Counter
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]
TABLES = {name: [] for name in
          ("items", "crops", "recipes", "buildings", "enemies", "biomes", "npcs", "affixes")}

BIOMES = [
    ("meadow", "微风草甸", 1, ["#588443", "#77a54d", "#b5bb76"], "none", "古角鹿王", "copper"),
    ("fungal", "幽暗菌林", 1, ["#302d51", "#51416e", "#977398"], "poison", "孢子母巢", "tin"),
    ("ruins", "沉没遗迹", 2, ["#356c6d", "#568b80", "#9bad87"], "none", "溺潮守卫", "iron"),
    ("volcanic", "焦热矿脉", 3, ["#6a3732", "#8f4840", "#c67850"], "heat", "熔脊巨兽", "obsidian"),
    ("winter", "凛冬雪原", 3, ["#688e9c", "#abcdd1", "#d5e4dc"], "cold", "霜翼鸮后", "silver"),
    ("void", "虚空裂隙", 4, ["#2d2547", "#584376", "#a485c3"], "none", "星蚀之眼", "starstone"),
]
MATERIALS = [
    ("wood", "原木", 5), ("stone", "碎石", 4), ("fiber", "草纤维", 4), ("berry", "野浆果", 7),
    ("soil", "腐殖肥", 8), ("water", "泉水", 3), ("coal", "燃煤", 10), ("hide", "兽皮", 12),
    ("bone", "硬骨", 10), ("gel", "凝胶", 9), ("scale", "怪物鳞片", 16),
    ("dust", "强化粉尘", 13), ("glow", "萤光粉", 12), ("pearl", "潮汐珍珠", 26),
    ("copper", "赤铜矿", 11), ("tin", "锡白矿", 14), ("iron", "蓝铁矿", 18),
    ("obsidian", "黑曜矿", 22), ("silver", "冰银矿", 26), ("starstone", "星辉原石", 35),
]
CROPS = [
    ("wheat","小麦"),("carrot","胡萝卜"),("turnip","芜菁"),("potato","土豆"),("lettuce","莴苣"),
    ("cabbage","卷心菜"),("corn","甜玉米"),("onion","甜洋葱"),("tomato","番茄"),("bean","豆荚"),
    ("beet","甜菜"),("pumpkin","蜜南瓜"),("flax","亚麻"),("cotton","棉花"),("hop","啤酒花"),
    ("tea","新茶"),("dye","靛蓝草"),("mint","野薄荷"),("sage","鼠尾草"),("ginger","老姜"),
    ("nightcap","幽光菇"),("kelp","潮息藻"),("emberroot","火绒根"),("frostbell","冰铃花"),
    ("starvine","星藤"),("moonberry","月莓"),("honey","野花蜜"),("egg","散养鸡蛋"),
    ("milk","羊乳"),("trout","溪鳟"),("silk","沙蚕丝"),("wool","细羊毛"),
]
GEAR = [
    ("bronze","青铜","copper"),("mycelium","菌钢","tin"),("tidal","潮铁","iron"),
    ("ember","焰晶","obsidian"),("glacier","霜银","silver"),("astral","星陨","starstone")
]
WEAPONS = [
    ("sword", "阔剑", "melee", 27, 0.49), ("spear", "长枪", "melee", 22, 0.36),
    ("bow", "反曲弓", "ranged", 21, 0.59), ("crossbow", "轻弩", "ranged", 34, 0.94),
    ("staff", "法杖", "magic", 25, 0.68)
]
STATIONS = [
    ("workbench","木工台","workbench"), ("carpenter","细木作坊","workbench"),
    ("furnace","炼炉","furnace"), ("kiln","炭窑","furnace"), ("smelter","鼓风高炉","furnace"),
    ("cooking_pot","炖锅","cooking_pot"), ("oven","面包炉","cooking_pot"),
    ("smoker","熏烤架","cooking_pot"), ("alchemy_table","炼金台","alchemy_table"),
    ("distillery","蒸馏台","alchemy_table"), ("anvil","铁砧","anvil"), ("forge","铸造台","anvil"),
]
DECOR = [
    ("fern","陶盆蕨"),("daisy","雏菊盆"),("bamboo","矮竹盆"),("torch","松脂灯"),("lantern","琥珀提灯"),
    ("paper_lamp","纸灯笼"),("frost_lamp","冰霜壁灯"),("carpet","织纹毯"),("runner","行商长毯"),
    ("canvas","海风挂画"),("map","拓荒地图"),("framed_leaf","压叶画框"),("books","旅行书架"),
    ("desk","账簿书桌"),("stool","矮脚凳"),("bench","松木长椅"),("chair","藤编椅"),("clock","旧时钟"),
    ("vase","青陶花瓶"),("bell","风铃"),("fountain","庭院喷泉"),("statue","鹿王雕像"),("totem","菌林图腾"),
    ("banner","行会旗帜"),("bedroll","旅行软垫"),("bed","白棉床"),("bath","木浴桶"),("rack","墙上工具架"),
    ("wheel","闲置水车"),("scarecrow","草帽稻草人"),("chime","星砂摇铃"),("teaset","釉色茶具"),
    ("bed_ash","灰木双层床"),("bed_tide","潮纹凉床")
]
MONSTERS = [
    [("slime","草露团","grazer"),("boar","锯牙野猪","charge"),("hare","尖耳草兔","skittish"),("wasp","黄蜂信使","swarm")],
    [("spore","孢囊虫","ranged"),("mush","蘑斗士","grazer"),("bat","匙鼻蝠","swarm"),("crawler","盲壳爬虫","ambush")],
    [("crab","锁潮蟹","guard"),("eel","蓝纹电鳗","charge"),("shade","沉灯残影","ranged"),("coral","珊瑚傀儡","guard")],
    [("sparker","滚火灵","ranged"),("golem","炭心石人","guard"),("ram","红角岩羊","charge"),("salamander","火鳃蜥","grazer")],
    [("wolf","冰纹雪狼","swarm"),("owl","雪耳鸮","ambush"),("mammoth","短牙雪象","guard"),("iceworm","穿冰虫","charge")],
    [("seeker","追星体","ranged"),("mote","幽光微灵","swarm"),("oracle","悬浮织眼","ambush"),("shell","黑空甲壳","guard")],
]

def put(table, **row):
    TABLES[table].append(row)

def item(id, name, category, price, tags, *, icon_extension="png", **stats):
    defaults = dict(damage=0, attack_speed=1.0, stamina_cost=0, hunger_restore=0,
                    hp_restore=0, buff_id="", buff_duration=0)
    put("items", id=id, name=name, category=category, base_price=price,
        max_stack=1 if category in {"weapon", "armor", "tool"} else 99, tags=tags,
        sprite_path=f"res://assets/sprites/items/{id}.{icon_extension}", stats=defaults | stats)

def components(cost):
    return [dict(item_id=i, count=n) for i, n in cost]

def recipe(id, station, output, cost, seconds, count=1, unlock=None):
    put("recipes", id=id, station_type=station, inputs=components(cost), output_item_id=output,
        output_count=count, craft_time_sec=seconds, unlock_blueprint_id=unlock)

def building(id, name, category, cost, *, size=(1, 1), free=False, hp=120, decor=0, **extra):
    defense = dict(range=0, damage=0, cooldown=0, target_mode="nearest")
    defense.update(extra.pop("defense", {}))
    put("buildings", id=id, name=name, category=category, grid_size=list(size), free_place=free,
        build_cost=components(cost), max_hp=hp, decor_score=decor, is_wall=extra.pop("wall", False),
        is_door=extra.pop("door", False), defense_stats=defense,
        sprite_path=f"res://assets/sprites/buildings/{id}.png", **extra)

def drop(id, low, high, chance, quality=0):
    return dict(item_id=id, min=low, max=high, chance=chance, quality_bonus=quality)

def enemy(id, name, hp, speed, damage, behavior, drops, *, kind="regular", phases=(), tier=1):
    put("enemies", id=id, name=name, is_boss=kind=="boss", is_raider=kind=="raider", max_hp=hp,
        move_speed=speed, attack_damage=damage, aggro_range=200 + tier * 16,
        attack_range=135 if behavior=="ranged" else 34 + tier * 3, phases=list(phases),
        loot_table=drops, behavior=behavior, tier=tier, sprite_path=f"res://assets/sprites/enemies/{id}.png")

def make_catalog():
    for id, name, price in MATERIALS:
        item(id, name, "consumable" if id=="berry" else "material", price,
             ["food", "forage"] if id=="berry" else ["material", "ore" if price>10 else "forage"],
             hunger_restore=9 if id=="berry" else 0)
    item("game_meat","鲜野味","consumable",11,["food","game","forage"],icon_extension="svg",hunger_restore=15)
    item("roast_game","松火烤野味","consumable",32,["food","game","crafted"],icon_extension="svg",
         hunger_restore=37,hp_restore=5,buff_id="endurance",buff_duration=70)
    recipe("roast_game","cooking_pot","roast_game",[("game_meat",1),("wood",1)],6)
    item("starter_sword","拓荒短剑","weapon",12,["melee"],damage=24,attack_speed=.45,stamina_cost=3,range=72)
    item("starter_pick","旧矿镐","tool",12,["pick"],stamina_cost=4,tier=1)
    item("starter_hoe","木柄锄","tool",12,["hoe"],stamina_cost=2,tier=1)
    item("starter_axe","拓荒斧","tool",12,["axe"],stamina_cost=3,tier=1)
    for i, (id,name) in enumerate(CROPS):
        animal = i >= 26
        use = "animal" if animal else ("herb" if i>=17 else ("fiber" if i in range(12,17) else "food"))
        biome = BIOMES[i-19][0] if 20<=i<=24 else "home_island"
        seed = ("stock_" if animal else "seed_") + id
        item(seed, name + ("种群" if animal else "种子"), "seed", 5+i//3, [use])
        item(id, name, "material" if use in {"fiber","herb"} or id in {"silk","wool"} else "consumable",
             12+i, [use,"produce"], hunger_restore=5+i%7)
        mutation = "mut_" + id
        item(mutation, "异变"+name, "consumable" if use=="food" else "material", 30+i*2,
             [use,"rare","produce"], hunger_restore=18 if use=="food" else 0)
        put("crops", id=id, seed_item_id=seed, harvest_item_id=id, stages=4+i%2, growth_hours=6+i%7*2+i//7,
            water_consume_per_day=.82+i%6*.11, preferred_biomes=[biome], base_yield_min=2 if i<26 else 1,
            base_yield_max=4+i%2 if i<26 else 3, mutant_item_id=mutation, mutant_chance=.018+i%6*.008,
            preferred_season=("spring" if i < 6 else "summer" if i < 16 else
                              "autumn" if i < 23 else "winter" if i < 26 else "all"),
            husbandry=animal, facility={"honey":"apiary","trout":"fish_pond","silk":"silkworm_box"}.get(id,"animal_pen" if animal else ""))
    for i, (prefix, label, ore) in enumerate(GEAR):
        ingot = f"bar_{prefix}"
        unlock = None if i==0 else f"key_{BIOMES[i-1][0]}"
        item(ingot,label+"锭","material",20+i*11,["ore","material"])
        recipe(ingot,"furnace",ingot,[(ore,3),("coal",1)],6+i,unlock=unlock)
        for family, name, tag, damage, speed in WEAPONS:
            id = f"{prefix}_{family}"
            item(id,label+name,"weapon",38+i*34,[tag,family],damage=damage+i*11, attack_speed=round(speed-i*.018,3),
                 stamina_cost=3+i//2, range={"melee":95 if family=="spear" else 72,"ranged":360,"magic":250}[tag], tier=i+1)
            recipe(id,"anvil",id,[(ingot,3),("wood",2),("fiber",1+i//2)],8+i*2,unlock=unlock)
        for slot, name, factor in [("hood","兜帽",1),("coat","护甲",2),("boots","行靴",1)]:
            id=f"{prefix}_{slot}"
            item(id,label+name,"armor",35+i*22,["armor",slot], armor=(i+2)*factor,tier=i+1)
            recipe(id,"anvil",id,[(ingot,factor+1),("hide",factor)],7+i,unlock=unlock)
        for family, name, cost in [("pick","矿镐",4),("axe","斧",3),("hoe","锄",2),("can","水壶",2)]:
            id=f"{prefix}_{family}"
            item(id,label+name,"tool",29+i*19,[family],stamina_cost=cost,mining=2+i,tier=i+1)
            recipe(id,"workbench",id,[(ingot,2),("wood",2)],5+i,unlock=unlock)
    for id,name,ingredients,hunger,hp,buff in [
        ("stew","田园炖菜",[("carrot",2),("potato",1)],35,8,"vitality"),
        ("bread","炉烤麦饼",[("wheat",3)],28,0,"endurance"),
        ("jam","野莓果酱",[("berry",4),("honey",1)],34,12,"speed"),
        ("tonic","薄荷醒神剂",[("mint",2),("water",1)],15,22,"endurance"),
        ("broth","霜鳟鱼汤",[("trout",1),("onion",1)],48,35,"warmth"),
        ("tea_brew","松火热茶",[("tea",2),("water",1)],18,7,"warmth"),
        ("spore_antidote","醒菌解毒剂",[("nightcap",1),("sage",2)],0,25,"antidote"),
        ("astral_pie","星莓馅饼",[("moonberry",2),("wheat",2)],62,45,"vitality"),
    ]:
        item(id,name,"consumable",17+hunger,["food","crafted"],hunger_restore=hunger,hp_restore=hp,buff_id=buff,buff_duration=120)
        recipe(id,"alchemy_table" if id in ("tonic","spore_antidote") else "cooking_pot",id,ingredients,6+hunger/10)
    for i,(mat,label) in enumerate([("wood","松木"),("stone","青岩"),("copper","赤铜"),("iron","蓝铁"),("obsidian","黑曜"),("silver","冰银")]):
        for kind,name in [("wall","墙"),("floor","铺板"),("door","门"),("window","窗")]:
            building(f"{mat}_{kind}",label+name,"structure",[(mat,2+(kind=="door"))],
                     hp=70+35*i,wall=kind in {"wall","window"},door=kind=="door",kind=kind,material=mat)
    for i,(id,name,station) in enumerate(STATIONS):
        building(id,name,"production",[("wood",5+i%3),("stone",3+i%4)],size=(2,1),station=station,station_tier=i%3+1,kind="station")
    for id,name,facility in [("apiary","蜂房","apiary"),("animal_pen","牲畜圈","animal_pen"),
        ("fish_pond","养殖池","fish_pond"),("silkworm_box","蚕室","silkworm_box"),("garden_plot","耕种箱","garden")]:
        building(id,name,"production",[("wood",5),("stone",3),("fiber",2)],kind="facility",facility=facility)
    for idx,(id,name,kind) in enumerate([
        ("shelf","松木货架","shelf"),("shelf_stone","石质陈列柜","shelf"),("shelf_glass","玻璃展架","shelf"),
        ("shelf_cold","冷藏货架","shelf"),("shelf_gilded","镀金货架","shelf"),("counter","木纹收银台","counter"),
        ("counter_grand","会馆收银台","counter"),("market_sign","挂式店招","sign"),("banner_sign","行商旌旗","sign"),
        ("stock_chest","补货箱","storage"),("noticeboard","招募板","board"),("pack_chest","旅行木箱","storage")
    ]):
        building(id,name,"market",[("wood",4+idx%6),("stone",1+idx%4)],kind=kind,capacity=12+idx%4*4)
    for i,(id,name,mode) in enumerate([
        ("arrow_tower","木制箭塔","nearest"),("longbow_tower","长弓哨塔","farthest"),
        ("ballista","碎甲弩台","strongest"),("arcane_tower","魔导塔","splash"),
        ("frost_tower","雪芯尖塔","slow"),("spikes","磐石地刺","trap"),
        ("snare","缠根陷阱","slow"),("star_tower","星辉雷柱","splash")
    ]):
        building(id,name,"defense",[("wood",6),("stone",7+i),("copper",2+i)],hp=180+i*30,kind=mode,
                 defense=dict(range=42 if mode=="trap" else 145+i*9, damage=20+i*7, cooldown=round(1.1+i*.07,2),target_mode=mode))
    for i,(id,name) in enumerate(DECOR):
        building(id,name,"decor",[("wood",2+i%4),("fiber",1+i%3)],free=True,hp=85,
                 decor=1+i%7,kind="bed" if id.startswith("bed") else "decor")
    for i,(id,name,tier,palette,hazard,boss_name,ore) in enumerate(BIOMES):
        key=f"key_{id}"
        item(key,("星港核心" if i==5 else BIOMES[i+1][1]+"通行印"),"material",0,["key","bound"])
        pool=[]
        for j,(eid,label,behavior) in enumerate(MONSTERS[i]):
            pool.append(eid)
            drops = [drop(["gel","hide","bone","glow"][j],1,3,.88),drop(ore,1,2,.38,i*.08)]
            if eid in ("hare","boar"):
                drops.insert(0,drop("game_meat",1,2 if eid=="hare" else 3,1.0))
            enemy(eid,label,32+i*17+j*12,62+j*13+i*3,7+i*3+j*2,behavior,
                  drops,tier=tier)
        elite=f"{id}_elite"
        pool.append(elite)
        enemy(elite,["金角猎手","菌帽领主","遗迹武士","赤岩监工","盐霜追猎者","裂隙传令者"][i],
              95+i*29,76+i*5,14+i*6,["charge","ranged","guard","ranged","swarm","ambush"][i],
              [drop("dust",1,3,1,.3),drop(ore,2,5,.8,.3)],tier=tier)
        boss=f"boss_{id}"
        mechanics=[
            ("charge","stomp","stampede"),("poison","brood","spore_ring"),("tide","guard","ripple"),
            ("fireline","eruption","inferno"),("gust","freeze","blizzard"),("warp","orbit","eclipse")
        ][i]
        phases=[dict(threshold=hp,skill_id=skill,windup=round(.92-j*.12,2),radius=60+i*7+j*30,
                     damage_mult=round(1.0+j*.33,2)) for j,(hp,skill) in enumerate(zip((1,.66,.33),mechanics))]
        enemy(boss,boss_name,280+i*145,60+i*7,18+i*6,"boss",
              [drop(key,1,1,1,1),drop(ore,5+i,10+i,1,.7),drop("dust",3,7,1,1)],kind="boss",phases=phases,tier=tier)
        put("biomes", id=id,name=name,tier=tier,tile_palette=palette,ambient_hazard=hazard,
            ore_weights={ore:8,"stone":6,"coal":2},enemy_pool=pool,boss_id=boss,
            unlock_key_item=None if i==0 else f"key_{BIOMES[i-1][0]}",width=52+i*4,height=42+i*2,
            feature=["glades","spore_lanes","canals","lava_pockets","drifts","islets"][i])
    for i,(id,name,behavior) in enumerate([("siege","拆墙兽","siege"),("looter","掠架猴","looter"),
        ("raider_runner","疾足劫掠者","charge"),("raider_hex","袭营术士","ranged")]):
        enemy(id,name,58+i*26,72+i*13,12+i*4,behavior,[drop("hide",1,2,.8),drop("dust",1,1,.6)],kind="raider")
    for i,(id,name,tag,tolerance,budget) in enumerate([
        ("farmer","来赶集的农夫","produce",1.10,45),("merchant","远行富商","rare",1.45,185),
        ("chef","寻味厨师","food",1.26,95),("smith","矿灯铁匠","ore",1.22,130),
        ("guard","巡岛卫兵","melee",1.30,145),("herbalist","采药人","herb",1.16,80)
    ]):
        put("npcs",id=id,name=name,type="customer",budget_range=[int(budget*.55),budget],
            price_tolerance=tolerance,preferred_tags=[tag],patience=10+i*2)
    for i,(id,name,modifier,amount) in enumerate([
        ("steady","沉着","persuasion",.14),("swift","手脚麻利","efficiency",.2),("friendly","熟络","attraction",.16),
        ("frugal","节俭","wage",-.18),("learned","见多识广","persuasion",.22),("tidy","爱整洁","efficiency",.26)
    ]):
        put("affixes",id=id,name=name,target_type="clerk",stat_modifiers={modifier:amount})
    for i,name in enumerate(["木雀","栗豆","笋白","橘风","枫梨","潮禾","云耳","麦厘","尘灯","林葵","火团","雪栎"]):
        traits=[r["id"] for r in TABLES["affixes"]]
        put("npcs",id=f"clerk_{i}",name=name,type="clerk",role=["stock","cashier","greeter"][i%3],
            hire_cost=40+i*11,daily_wage=4+i//2,efficiency=round(.85+i*.063,2),persuasion=round(.42+i*.034,2),
            trait_ids=[traits[(i*5+i//6)%6]])
    for i,(id,name) in enumerate(CROPS[:22]):
        put("npcs",id=f"order_{id}",name=name+"补给委托",type="order",item_id=id,count=3+i%4,
            price_mult=round(1.6+(i%7)*.1,2),minimum_quality=1 if i<10 else 2)
    for id,name,supply,count,pay in [
        ("berries","厨房果篮","berry",5,1.65),
        ("timber","工坊备料","wood",7,1.55),
        ("game","猎人鲜货","game_meat",3,1.75)
    ]:
        put("npcs",id=f"order_frontier_{id}",name=name,type="order",item_id=supply,count=count,
            price_mult=pay,minimum_quality=0)
    for category,stats in {"weapon":[("锋利","damage",.12),("迅捷","speed",.13),("轻握","cost",-.16),("会心","crit",.11)],
                           "armor":[("扎实","armor",.15),("灵巧","move",.09),("持久","stamina",.13),("御寒","resist",.20)],
                           "tool":[("高效","yield",.20),("轻巧","cost",-.2),("精工","quality",.17),("顺手","speed",.11)]}.items():
        for i,(name,stat,value) in enumerate(stats):
            put("affixes",id=f"{category}_{i}",name=name,target_type=category,stat_modifiers={stat:value})

def validate():
    ids = {table: {row["id"] for row in rows} for table,rows in TABLES.items()}
    for table, rows in TABLES.items():
        assert len(rows) == len(ids[table]), f"Duplicate IDs in {table}"
    item_refs = []
    for row in TABLES["recipes"]:
        item_refs.extend([row["output_item_id"], row["unlock_blueprint_id"], *(x["item_id"] for x in row["inputs"])])
    for row in TABLES["crops"]:
        item_refs.extend(row[key] for key in ("seed_item_id", "harvest_item_id", "mutant_item_id"))
        assert set(row["preferred_biomes"]) <= ids["biomes"] | {"home_island"}
        assert not row["facility"] or row["facility"] in ids["buildings"]
    for row in TABLES["buildings"]:
        item_refs.extend(x["item_id"] for x in row["build_cost"])
    for row in TABLES["enemies"]:
        item_refs.extend(x["item_id"] for x in row["loot_table"])
    for row in TABLES["biomes"]:
        item_refs.extend([row["unlock_key_item"], *row["ore_weights"]])
        assert set(row["enemy_pool"] + [row["boss_id"]]) <= ids["enemies"]
    for row in TABLES["npcs"]:
        if row["type"]=="clerk":
            assert set(row["trait_ids"]) <= ids["affixes"]
        if row["type"]=="order":
            item_refs.append(row["item_id"])
    missing = set(filter(None, item_refs)) - ids["items"]
    assert not missing, missing
    minimum = dict(items=80,crops=30,recipes=30,buildings=80,enemies=31,biomes=6,npcs=36,affixes=15)
    assert all(len(TABLES[table]) >= count for table,count in minimum.items())
    assert Counter(r["type"] for r in TABLES["npcs"]) == {"clerk":12,"order":25,"customer":6}

if __name__ == "__main__":
    make_catalog()
    validate()
    (ROOT / "config").mkdir(exist_ok=True)
    for name, rows in TABLES.items():
        path = ROOT / "config" / f"{name}.json"
        path.write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"{name}: {len(rows)} records")
