"""Prepare editable Godot source only. No engine, compiler, SDK, or signing."""
import argparse
import json
import math
from pathlib import Path
import re
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parents[1]
NEXT = HERE.parent / "yggdrasil-client-3d" / "next"


def adapt(path, *changes):
    source = path.read_text(encoding="utf-8")
    for old, new in changes:
        if source.count(old) != 1:
            raise ValueError(f"Shared client changed: {path.name}: {old[:48]}")
        source = source.replace(old, new)
    path.write_text(source, encoding="utf-8", newline="\n")


def mobile_paths(project):
    # Replace desktop paths only in the generated copy. Godot's resource
    # loader resolves imported models, textures and audio in a mobile PCK.
    adapt(project/"field_hud.gd",
          ('Esc · 系统菜单', '返回键 · 系统菜单'),
          ('右键查看各档数量', '长按查看各档数量'),
          ('左键使用此药    右键选择大小', '轻触用药    长按选档'),
          ('"左键  "+basic,"右键  "+skill', '"点按  "+basic,"技能  "+skill'),
          ('"左键普攻   右键"+f.skill_name(last_job)', '"点怪普攻   技能 · "+f.skill_name(last_job)'),
          ('"AQUA %d   ·   Esc 菜单"', '"AQUA %d   ·   返回键菜单"'))
    adapt(project/"potion_picker.gd",
          # Keep the bottom edge above the shortcuts and enlarge each row.
          ('position=Vector2(161,455)', 'position=Vector2(161,397)'),
          ('size=Vector2(264,174)', 'size=Vector2(264,232)'),
          ('Rect2(8,32+40*index,248,36)', 'Rect2(8,36+56*index,248,52)'),
          *((f'p+Vector2({x},24)', f'p+Vector2({x},32)') for x in (5, 24, 112, 165)),
          ('Vector2(10,166)', 'Vector2(10,220)'),
          ('◆ 快捷栏首选    左键用一瓶    右键收起', '◆ 快捷首选    点按使用    返回收起'))
    adapt(project/"journey.gd",
          ('起可绑定右键', '起可绑定技能键'),
          ('抵达后右击图纸', '抵达后在行囊点挖掘'),
          ('抵达后左键点一只', '抵达后点一只'),
          ('到达后左键点怪', '到达后点怪'))
    adapt(project/"field_chart.gd",
          ('藏宝点 · 右键使用图纸', '藏宝点 · 在行囊中使用图纸'),
          ('抵达后左键点怪', '抵达后点怪'),
          ('鼠标左键', '点按地图'),
          ('点击标题或按 Esc 收起', '点标题或按返回键收起'),
          ('按住 Ctrl 可步行前往营地', '点营地标记前往营地'))
    adapt(project/"online.gd", ('右键沿线穿行', '瞄准后松手穿行'))
    adapt(project/"shell.gd", ('点击技能格绑定右键', '点技能格绑定技能键'))
    adapt(project/"ui/field_pages.gd",
          ('左键普攻    右键「%s」', '点怪普攻    技能键「%s」'),
          ('左键点怪持续普攻', '点怪持续普攻'),
          ('右键施放已绑定的技能。', '从技能键拖动瞄准，松手施放。'),
          ('绑定右键', '绑定技能键'),
          ('右键点敌', '技能键选敌'))
    # Several classes share these descriptions, including both ground dashes.
    skills = project/"ui/field_mouse.gd"
    text = skills.read_text(encoding="utf-8")
    for old, new in (('右键点敌', '技能键选敌'), ('右键点空地', '技能键选空地'),
                     ('右键已绑定', '技能键已绑定'), ('右键 3 格内空地', '技能键选 3 格内空地'),
                     ('右键点击怪物施放', '技能键选怪施放')):
        text = text.replace(old, new)
    skills.write_text(text, encoding="utf-8", newline="\n")
    adapt(project/"ui/satchel.gd",
          ('"可绑定右键"', '"可绑定技能键"'),
          ('Lv.%d 可绑定右键', 'Lv.%d 可绑定技能键'),
          ('右击宝石可直接强化', '选中宝石后点强化'),
          ('按住左键拖动旋转 · 双击复位', '拖动旋转 · 点复位按钮'),
          ('左键切换到', '点按切换到'),
          ('到达后右键挖掘', '到达后点挖掘'),
          ('右键兑换 1000 AQUA', '选中后点兑换 1000 AQUA'),
          ('"右键挖掘"', '"挖掘"'),
          ('抵达后右键挖掘', '抵达后在行囊点挖掘'),
          ('右击使用', '选中后点使用'),
          ('右击兑换', '选中后点兑换'),
          ('右击取回行囊', '选中后点取回'),
          ('右击直接取回', '选中后点取回'),
          ('右击寻路，抵达坐标后再右击挖掘', '点寻路，抵达坐标后再点挖掘'),
          ('右击选择装备', '点宝石强化选择装备'),
          ('"右击卸下"', '"选中后点卸下"'),
          ('右击卸下，需留出行囊空间', '点卸下，需留出行囊空间'),
          ('已穿戴，右击上方装备卸下', '选上方装备后点卸下'),
          ('在行囊中右击装备穿戴', '在行囊选装备后点穿戴'),
          ('拖动人物旋转，双击复位', '拖动人物旋转，点复位按钮'),
          ('拖到上方穿戴，右击已穿装备卸下', '拖到上方穿戴，选已穿装备后点卸下'))
    for item in ("assets/library.gd", "assets/catalog.json", "assets/actors.json",
                 "soundscape.gd", "lab/lion_road_view.gd", "verify.gd"):
        path = project / item
        text = path.read_text(encoding="utf-8").replace("res://../../", "res://")
        path.write_text(text, encoding="utf-8", newline="\n")
    adapt(project/"lab/lion_road_view.gd",
          ('FileAccess.file_exists(ProjectSettings.globalize_path("res://" + path))',
           'ResourceLoader.exists("res://" + path)'))
    adapt(project/"grid.gd",
          ('var root := ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()',
           'var root := "res://maps"'),
          ('root.path_join("src/client/maps/royalia.txt")', 'root.path_join("royalia.txt")'))
    adapt(project/"art.gd", ('''	var path := ProjectSettings.globalize_path(file).simplify_path()
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state) as Node3D''',
        '''	if not ResourceLoader.exists(file):
		return null
	var model := load(file) as PackedScene
	return model.instantiate() as Node3D if model else null'''))
    adapt(project/"plates.gd", ('''	var root := ProjectSettings.globalize_path("res://")
	var path := root.path_join("../../").path_join(rel).simplify_path()
	var img := Image.new()
	var tex: Texture2D = null
	if img.load(path) == OK:''',
        '''	var path := "res://" + rel
	if not ResourceLoader.exists(path):
		return null
	var imported := load(path) as Texture2D
	var img := imported.get_image()
	var tex: Texture2D = null
	if img and not img.is_empty():
		if img.is_compressed():
			img.decompress()'''))
    adapt(project/"assets/surfaces.gd",
          ('var plane := Image.load_from_file(ROOT+key)',
           'var imported := load(ROOT+key) as Texture2D\n\t\tvar plane := imported.get_image() if imported else null'),
          ('plane.generate_mipmaps(', 'if plane.is_compressed():\n\t\t\tplane.decompress()\n\t\tplane.generate_mipmaps('))
    adapt(project/"soundscape.gd",
          ('AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(ROOT + key + ".wav"))',
           'load(ROOT + key + ".wav") as AudioStreamWAV'),
          ('AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(ROOT+key+".wav"))',
           'load(ROOT+key+".wav") as AudioStreamWAV'),
          ('AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(ROOT + next + ".ogg"))',
           'load(ROOT + next + ".ogg") as AudioStreamOggVorbis'))


def prepare(project):
    if not (NEXT/"tools/pc3d_project.py").is_file():
        raise SystemExit("Clone yggdrasil-client-3d and yggdrasil-next (as yggdrasil) alongside this repository")
    sys.path.insert(0, str(NEXT/"tools"))
    from pc3d_project import stage_models, stage_project, verify_asset
    stage_project(project)
    stage_models(project, project)
    for base in ("art", "doc/art/boards"):
        for src in (NEXT/base).rglob("*"):
            if src.suffix.lower() not in {".png", ".wav", ".ogg", ".ttf", ".txt"}:
                continue
            verify_asset(src)
            target = project/src.relative_to(NEXT)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, target)
    shutil.copytree(HERE/"mobile", project/"mobile")
    shutil.copyfile(HERE/"export_presets.cfg", project/"export_presets.cfg")
    mobile_paths(project)
    adapt(project/"project.godot",
          ('config/name="遗迹传说 · 迈锡尼 3D"', 'config/name="遗迹传说 · Android"'),
          ('run/main_scene="res://online.tscn"', 'run/main_scene="res://mobile/start.tscn"'),
          ('[display]', '''[input_devices]
pointing/emulate_mouse_from_touch=false
pointing/emulate_touch_from_mouse=false

[display]
window/handheld/orientation=0'''),
          ('anti_aliasing/quality/msaa_3d=2', 'anti_aliasing/quality/msaa_3d=0'))
    validate(project)


def check_touch_layout(project):
    """Check the actual button data against the shared HUD without Godot."""
    source = (project/"mobile/actions.gd").read_text(encoding="utf-8")
    rows = re.findall(r'\[Vector2\((\d+), (\d+)\), ([\d.]+), "([^"]+)"\]', source)
    if sorted(row[3] for row in rows) != sorted(("普攻", "交互", "技能")):
        raise ValueError("Missing touch actions")
    circles = [(float(x), float(y), float(r), name) for x, y, r, name in rows]
    margin = float(re.search(r'SAFE_MARGIN := ([\d.]+)', source)[1])
    hud = (project/"field_hud.gd").read_text(encoding="utf-8")
    limit = int(re.search(r'point\.y>=(\d+) and \(point\.x<', hud)[1])
    for index, (x, y, r, label) in enumerate(circles):
        if y + r + margin > limit or r < 40:
            raise ValueError(f"Touch target too small or covers the orb: {label}")
        for xx, yy, rr, other in circles[:index]:
            if math.hypot(x-xx, y-yy) < r+rr+8:
                raise ValueError(f"Touch targets too close: {label}, {other}")
    # Width, height, left/top/right/bottom screen insets, in device pixels.
    screens = [(1280, 720, 0, 0, 0, 0), (1920, 1080, 0, 0, 140, 0),
               (2340, 1080, 110, 0, 0, 72), (2560, 1080, 0, 0, 140, 56),
               (2048, 1536, 0, 80, 0, 90), (1280, 720, 0, 0, 80, 175)]
    for width, height, left, top, right, bottom in screens:
        scale = min(width/1280, height/720)
        ox, oy = (width-1280*scale)/2, (height-720*scale)/2
        dx = min(0, (width-right-ox)/scale - max(x+r for x, _, r, _ in circles) - margin)
        dy = min(0, (height-bottom-oy)/scale - max(y+r for _, y, r, _ in circles) - margin)
        for x, y, r, label in circles:
            px, py = ox+(x+dx)*scale, oy+(y+dy)*scale
            padding = (r+margin)*scale
            if min(px-left, py-top, width-right-px, height-bottom-py) + 1e-6 < padding:
                raise ValueError(f"Unsafe touch position: {label}, {width}x{height}")
    print(f"OK: {len(circles)} touch targets, {len(screens)} static safe-area cases")


def check_potion_layout(project):
    hud = (project/"field_hud.gd").read_text(encoding="utf-8")
    picker = (project/"potion_picker.gd").read_text(encoding="utf-8")
    x, y = map(int, re.search(r"position=Vector2\((\d+),(\d+)\)", picker).groups())
    width, height = map(int, re.search(r"size=Vector2\((\d+),(\d+)\)", picker).groups())
    row = re.search(r"Rect2\((\d+),(\d+)\+(\d+)\*index,(\d+),(\d+)\)", picker)
    left, top, step, w, h = map(int, row.groups())
    if (x + width > 1280 or y + height > 720 or left + w > width or
            top + 2*step + h > height-24 or step < h+4 or min(w, h) < 48):
        raise ValueError("Potion rows overlap, clip or are too small")
    for title in ("生命药", "法力药"):
        tile = re.search(r'"'+title+r'":Rect2\((\d+),(\d+),(\d+),(\d+)\)', hud)
        tx, ty, tw, th = map(int, tile.groups())
        if y + height > ty or min(tw, th) < 48 or tx + tw > 1280 or ty + th > 720:
            raise ValueError(f"Unsafe potion shortcut: {title}")
    print("OK: 2 potion shortcuts, 3 fixed touch rows")


def check_combat_api(project):
    # A previous 3D checkout may still have ground_skill but lack pin state.
    field = (project/"ui/field_mouse.gd").read_text(encoding="utf-8")
    required = ("func pin_left(", "func ground_skill(", "var pin_origin ", "var bound ")
    missing = [symbol.strip() for symbol in required if symbol not in field]
    if missing:
        raise ValueError("Update the sibling 3D client, missing combat API: " + ", ".join(missing))


def validate(project):
    check_combat_api(project)
    check_touch_layout(project)
    check_potion_layout(project)
    for name in ("field_hud.gd", "potion_picker.gd", "field_chart.gd", "journey.gd",
                 "online.gd", "ui/satchel.gd", "shell.gd", "ui/field_mouse.gd", "ui/field_pages.gd"):
        text = (project/name).read_text(encoding="utf-8")
        if any(hint in text for hint in ("左键", "右键", "右击", "按 Esc", "Esc 菜单", "按住 Ctrl")):
            raise ValueError(f"Desktop controls in Android hints: {name}")
    required = {"scenes/Main.tscn", "online.gd", "mobile/start.gd", "mobile/actions.gd",
                "maps/royalia.txt", "maps/royalia.json", "maps/encounters.json",
                "settings/items.toml", "art/audio/royalia.ogg", "ui/entrance.gd"}
    for path in project.rglob("*"):
        if path.suffix not in {".tscn", ".gd", ".godot", ".json"}:
            continue
        text = path.read_text(encoding="utf-8")
        if "res://../" in text or 'path_join("../..' in text:
            raise ValueError(f"Path outside Android project in {path}")
        if path.suffix == ".json":
            json.loads(text)
        required.update(re.findall(r'(?:preload\(|extends |path=|run/main_scene=)"res://([^"]+)"', text))
        if path.suffix == ".json":
            required.update(re.findall(r'"res://([^"]+\.glb)"', text))
    missing = sorted(name for name in required if not (project/name).is_file())
    if missing:
        raise ValueError(f"Missing references: {missing}")
    for path in project.rglob("*.glb"):
        with path.open("rb") as stream:
            if stream.read(4) != b"glTF":
                raise ValueError(f"Expected GLB, check the asset checkout: {path}")
    print(f"OK: {len(required)} references, {len(list(project.rglob('*.glb')))} models, no Android build")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check sources in a disposable directory")
    args = parser.parse_args()
    if args.check:
        with tempfile.TemporaryDirectory(prefix="ygg-source-") as tmp:
            prepare(Path(tmp))
        return
    path = HERE/"local-project"
    if path.exists():
        raise SystemExit("local-project already exists; preserve your edits and move it before refreshing")
    with tempfile.TemporaryDirectory(dir=HERE) as tmp:
        source = Path(tmp)/"source"
        source.mkdir()
        prepare(source)
        source.rename(path)
    print(path/"project.godot")


if __name__ == "__main__":
    main()
