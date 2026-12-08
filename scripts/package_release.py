"""Package a verified Windows export and its editable Godot project."""
import argparse
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, is_zipfile

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "release"

def archive(destination, entries):
    temporary = destination.with_suffix(".tmp")
    with ZipFile(temporary, "w", compression=ZIP_DEFLATED, compresslevel=6) as package:
        for source, name in entries:
            package.write(source, name)
    if not is_zipfile(temporary):
        raise RuntimeError(f"Archive was not written: {destination}")
    with ZipFile(temporary) as package:
        bad_entry = package.testzip()
        if bad_entry is not None:
            raise RuntimeError(f"Archive failed CRC validation: {bad_entry}")
    temporary.replace(destination)
    print(f"{destination.name}: {destination.stat().st_size:,} bytes")

def package_windows():
    executable = DIST / "AdventureAndCommerce.exe"
    with executable.open("rb") as file:
        if file.read(2) != b"MZ":
            raise RuntimeError("A Windows executable must first be exported")
    windows_files = (executable, DIST / "游玩说明.txt", DIST / "Godot-Licenses.txt",
                     ROOT / "LICENSE", ROOT / "ASSET_LICENSE.md", ROOT / "THIRD_PARTY_NOTICES.md")
    archive(DIST / "AdventureAndCommerce-Windows.zip", [(p,p.name) for p in windows_files])

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--windows-only", action="store_true", help="Package a Windows export from a clean checkout")
    args = parser.parse_args()
    package_windows()
    if args.windows_only:
        return

    roots = ("assets", "config", "scripts", "src", "tests", "art-src", "concepts", "docs")
    top_level = (".gitignore", ".gitattributes", "README.md", "LICENSE", "ASSET_LICENSE.md", "THIRD_PARTY_NOTICES.md",
                 "CHANGELOG.md", "PROGRESS.md", "v1_0.md", "project.godot", "export_presets.cfg",
                 "release/.gdignore", "release/游玩说明.txt", "release/Godot-Licenses.txt")
    source = [ROOT / name for name in top_level]
    retired = {"cover.png", "sheet.png", "adventurer.png", "adventurer_sheet.png", "herbalist.png", "merchant.png", "tree.png", "rock.png", "bush.png"}
    rejected_character_studies = {"cast-a.png", "cast-b.png", "mini-a.png", "mini-b.png"}
    for folder in roots:
        for path in sorted((ROOT / folder).rglob("*")):
            if not path.is_file() or "__pycache__" in path.parts:
                continue
            if folder == "art-src" and path.name.removesuffix(".import") in {"people.png", "hero.png", "fx-motion.png"}:
                continue
            if folder == "art-src" and path.name.removesuffix(".import") in rejected_character_studies:
                continue
            if folder == "assets" and path.name.removesuffix(".import") in retired and path.parent.name in {"sprites", "characters", "tiles"}:
                continue
            if folder == "assets" and path.parent.name == "ui" and (path.name.startswith("frame_") or path.name.startswith("title_doodle.")):
                continue
            source.append(path)
    archive(DIST / "AdventureAndCommerce-Godot-Source.zip",
            [(path, Path("AdventureAndCommerce") / path.relative_to(ROOT)) for path in source])
    concepts = [(path, Path("视觉原稿") / path.name) for path in sorted((ROOT/"art-src"/"redraw").glob("*.png"))
                if path.name not in rejected_character_studies]
    for origin, destination in (("drawn-islanders","岛民逐帧原稿"),("drawn-creatures","敌怪逐帧原稿"),
                                ("drawn-livestock","养殖逐帧原稿"),("drawn-plants","植物逐帧原稿"),
                                ("drawn-landmarks","地图地标原稿"),("portrait-folio","对话立绘原稿"),
                                ("arrival","渡船入场原稿")):
        concepts.extend((path,Path(destination)/path.name)
                        for path in sorted((ROOT/"art-src"/origin).glob("*.png")))
    concepts.append((ROOT/"art-src"/"portrait-folio"/"prompts.md","对话立绘原稿/提示词.md"))
    concept_notes = ("1.2 视觉重制.md", "1.3 人物动作.md", "1.4 美术核查.md", "1.5 岛民与互动.md", "1.6 比例与动作.md",
                     "1.7 旅人与动作.md", "1.8 整身逐帧走跑.md", "1.9 生物植物与地表.md",
                     "1.10 岛屿路线与地标.md", "1.11 美术细节与高画质性能.md", "artwork-coverage.json")
    concepts.extend((ROOT/"concepts"/name, name) for name in concept_notes)
    placement = [(path, Path("比例与接地") / path.name) for path in sorted((ROOT/"concepts"/"placement").glob("*.png"))]
    captures = [(path, Path("实机截图") / path.name) for path in sorted((ROOT/"logs"/"art-1.15-release").glob("*.png"))]
    routes = [(path, Path("地图与地标实机") / path.name) for path in sorted((ROOT/"logs"/"art-1.15-routes").glob("*.png"))]
    frontier = [(path, Path("开拓实机") / path.name) for path in sorted((ROOT/"logs"/"art-1.15-frontier").glob("*.png"))]
    combat = [(path, Path("战斗实机") / path.name) for path in sorted((ROOT/"logs"/"art-1.15-combat").glob("*.png"))]
    review = [(path, Path("核查图册") / path.name) for path in sorted((DIST/"美术核查").glob("*.png"))]
    bodies = [(path, Path("角色与生物比例") / path.name) for path in sorted((ROOT/"concepts"/"anatomy").glob("*.png"))]
    if (len(captures), len(routes), len(frontier), len(combat), len(placement), len(review)) != (34, 16, 13, 7, 4, 9):
        raise RuntimeError("Expected 34 gameplay, 16 map, 13 voyage and 7 combat captures, four placements and nine catalog plates")
    previews = ("实机动作.gif", "岛民角色图鉴.png", "建筑落地预览.png","养殖实机预览.png",
                "岛民动作图鉴.gif","敌怪动作图鉴.gif","家具比例预览.png","角色比例对照.png",
                "岛民交谈预览.png","家具互动预览.png","岛民与家具实机.gif","随机外观四向实机.png",
                "主角与岛民画风对照.png","主角工具动作.gif","砍树倒地实机.gif","生物倒地实机.gif","养殖动作实机.gif",
                "敌怪整身动作实机.gif","主角与岛民整身走跑.gif","作物采收实机.gif","作物三阶段实机.gif",
                "七地图实机对照.jpg","矿脉开采实机.png","角色画质对照.png","岛民工作细节.jpg")
    profiling = [(ROOT/"logs"/"art115-final-live.json","验收/1.15-实机120帧.json"),
                 (ROOT/"logs"/"art115-final-60.json","验收/1.15-实机60帧.json")]
    archive(DIST / "AdventureAndCommerce-Art-and-Previews.zip", concepts + placement + captures + routes + frontier + combat + review + bodies +
            [(DIST / name, name) for name in previews] + profiling)

if __name__ == "__main__":
    main()
