"""Prepare editable Godot source only. No engine, compiler, SDK, or signing."""
import argparse
import hashlib
import json
import struct
import math
from pathlib import Path
import re
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parents[1]
SHARED = HERE / "shared"
# A recursive clone pins both dependencies. Never mix one pinned checkout
# with a different revision in a neighbouring development directory.
PINNED = any((SHARED / repo / "next").is_dir() for repo in ("yggdrasil-client-3d", "yggdrasil"))
SOURCES = SHARED if PINNED else HERE.parent
NEXT = SOURCES / "yggdrasil-client-3d" / "next"
WIDTH, HEIGHT = 1280, 720
VERSION = "0.1.0-beta.5-touch"


def adapt(path, *changes):
    source = path.read_text(encoding="utf-8")
    for old, new in changes:
        if source.count(old) != 1:
            raise ValueError(f"Shared client changed: {path.name}: {old[:48]}")
        source = source.replace(old, new)
    path.write_text(source, encoding="utf-8", newline="\n")


def mobile_surfaces(project):
    """Reserve GLES texture units for engine lighting, shadow maps and sky."""
    # Use the same biome, water, footprints, and map-specific shader functions.
    # Derive the material response of the ground from pigment instead of
    # binding four extra ARM maps and bump maps for walls and bridge planks.
    shader = project/"paving.gdshader"
    text = shader.read_text(encoding="utf-8")
    for slot in ("road_arm", "bed_arm", "wall_arm", "plank_arm", "wall_n", "plank_n"):
        text, count = re.subn(r"^uniform sampler2D "+slot+r" : [^;]+;\n", "", text, flags=re.M)
        if count != 1:
            raise ValueError("Missing terrain sampler " + slot)
    text = text.replace("filter_linear_mipmap_anisotropic", "filter_linear_mipmap")
    shader.write_text(text, encoding="utf-8", newline="\n")
    adapt(shader,
          ("vec3 arm=texture(road_arm,road_uv).rgb;", ""),
          ("vec3 sub=texture(bed_arm,bed_uv).rgb;", """float road_luma=dot(surface,vec3(.24,.66,.10));
    float soil_luma=dot(soil,vec3(.24,.66,.10));
    vec3 arm=vec3(.69+.31*smoothstep(.04,.54,road_luma),.78-.21*road_luma,0.);
    vec3 sub=vec3(.72+.28*smoothstep(.04,.47,soil_luma),.88-.10*soil_luma,0.);""".replace("    ", "\t")),
          ("arm=texture(wall_arm,wall_uv).rgb;", "arm=vec3(.92,.76,0.);"),
          ("arm=texture(plank_arm,board).rgb;", "arm=vec3(.87,.73,0.);"),
          ("relief=texture(wall_n,wall_uv).rgb*2.-1.;", "relief=vec3(0.,0.,1.);"),
          ("relief=texture(plank_n,board).rgb*2.-1.;", "relief=vec3(0.,0.,1.);"),
          ("vec3 a = fract(p.xyx", "highp vec3 a = fract(p.xyx"))
    if shader.read_text(encoding="utf8").count("uniform sampler2D") != 9:
        raise ValueError("Check the Android terrain texture budget")

    lib = project/"assets/surfaces.gd"
    text = lib.read_text(encoding="utf-8")
    start = text.index("static func texture(")
    end = text.index("func setup(", start)
    # Use imported textures directly; never read back a GPU texture on Android.
    text = text[:start]+'''static func texture(key: String) -> Texture2D:
    if not photos.has(key):
        photos[key]=load(ROOT+key) as Texture2D
    return photos[key]

static func bind_set(mat: ShaderMaterial,prefix: String,key: String) -> void:
    mat.set_shader_parameter(prefix+"_color",texture(key+"_diff_2k.jpg"))
    if prefix in ["wall","plank"]:
        return
    mat.set_shader_parameter(prefix+"_n",texture(key+"_nor_gl_2k.jpg"))
    if prefix not in ["road","bed"]:
        mat.set_shader_parameter(prefix+"_arm",texture(key+"_arm_1k.jpg"))

'''.replace("    ", "\t")+text[end:]
    lib.write_text(text,encoding="utf-8",newline="\n")
    # Mipmaps are prepared once on the build machine. Avoid 2K normal maps
    # fighting for mobile VRAM when transferring between biomes.
    for image in (project/"assets/surfaces").iterdir():
        if image.suffix not in {".jpg",".png"}:
            continue
        image.with_suffix(image.suffix+".import").write_text(
            '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
            'compress/mode=0\nmipmaps/generate=true\nprocess/size_limit=1024\ndetect_3d/compress_to=0\n',
            encoding="utf8", newline="\n")




def mobile_paths(project):
    # Replace desktop paths only in the generated copy. Godot's resource
    # loader resolves imported models, textures and audio in a mobile PCK.
    adapt(project/"ui/entrance.gd",
          ('"迈锡尼    /    Beta 5 · 英灵     F9  减少动态  "+("开" if Comfort.reduced else "关")+"      F10  声音"',
           '"遗迹传说    /    Android Beta 5     轻触输入账号和口令"'))
    adapt(project/"online.gd", ('FileAccess.file_exists("res://scenes/Main.tscn")',
                               'ResourceLoader.exists("res://scenes/Main.tscn")'))
    adapt(project/"assets/wardrobe.gd", ('FileAccess.file_exists("res://ui/item_art.gd")',
                                         'ResourceLoader.exists("res://ui/item_art.gd")'))
    adapt(project/"quick_belt.gd", ("338,226", "338,310"), ("153,32", "153,48"),
          ("(i/2)*36", "(i/2)*53"), ("position.x-90,407", "position.x-90,323"))
    adapt(project/"field_hud.gd",
          ('"交互 E"', '"交互"'), ('"人物 C"', '"人物"'), ('"物品 V"', '"物品"'),
          ('"任务 Z"', '"任务"'), ('"系统":"Esc"', '"系统":"系统"'))
    # The mobile adapter uses the same skill, item and inventory handlers.
    hints = (
        ('点图寻路   ·   Tab 展开', '点图寻路 · 点边框展开'),
        ('按 Tab 随时打开或关闭区域地图。', '点边框展开，点标题收起。'),
        ('任务    J', '任务'),
        ('按 F9 恢复粒子和倒影', '在系统菜单恢复粒子和倒影'),
        ('F9 减少动态。', '系统菜单可减少动态。'),
        ('    ·    Z', ''),
        ('    ·    C', ''),
        ('    ·    V', ''),
        ('悬停查路线    ·    点击返回', '点按返回'),
        ("左键选技能    ·    右键设连击    ·    Alt + 1 至 6 切回单招", "点按选技能    ·    长按设连击"),
        ("左键或 %d 使用    右键更换物品", "点按第 %d 格使用    长按更换物品"),
        ("Shift + 左键查看各档数量", "长按更换药品"), ("Shift + 左键选择药量", "长按选择药量"),
        ("Tab / Esc 收起地图", "点标题或按返回键收起"), ("按住 Ctrl 可步行前往营地", "点营地标记前往营地"),
        ("右键设连击", "长按技能格设连击"), ("右键连击", "技能连击"),
        ("绑定右键", "绑定技能键"), ("右键单招", "技能单招"),
        ("右键点敌", "技能键选敌"), ("右键点空地", "技能键选空地"),
        ("右键沿线穿行", "瞄准后松手穿行"), ("右键施放", "技能键施放"),
        ("右键点击怪物", "技能键选怪"), ("右键 3 格", "技能键选 3 格"),
        ("左键普攻   右键", "点怪普攻   技能·"), ("右键  ", "技能  "),
        ("右键已绑定", "已选技能"), ("鼠标左键", "点按地图"),
        ("按住左键拖动旋转 · 双击复位", "拖动旋转 · 点复位按钮"),
        ("双击复位", "点复位按钮"), ("右击", "长按"), ("右键", "长按"),
        ("左键", "点按"), ("Esc 菜单", "返回键菜单"), ("按 Esc", "按返回键"),
        ("或 Esc", "或返回键"))
    for name in ("field_hud.gd", "quick_belt.gd", "potion_picker.gd", "field_chart.gd",
                 "world_map.gd", "journey.gd", "online.gd", "ui/satchel.gd", "shell.gd", "ui/field_mouse.gd",
                 "ui/field_pages.gd"):
        path = project/name
        text = path.read_text(encoding="utf-8")
        for old, new in hints:
            text = text.replace(old, new)
        path.write_text(text, encoding="utf-8", newline="\n")
    for item in ("assets/library.gd", "assets/attire_view.gd", "assets/catalog.json", "assets/actors.json",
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
          ('root.path_join("src/client/maps/royalia.txt")', 'root.path_join("royalia.txt")'),
          ('root.path_join("src/client/maps/fixtures.txt")', 'root.path_join("fixtures.txt")'))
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
    mobile_surfaces(project)
    adapt(project/"soundscape.gd",
          ('AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(ROOT + key + ".wav"))',
           'load(ROOT + key + ".wav") as AudioStreamWAV'),
          ('AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(ROOT+key+".wav"))',
           'load(ROOT+key+".wav") as AudioStreamWAV'),
          ('AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(ROOT + next + ".ogg"))',
           'load(ROOT + next + ".ogg") as AudioStreamOggVorbis'))


def prepare(project, refresh=False):
    if not (NEXT/"tools/pc3d_project.py").is_file() or not (SOURCES/"yggdrasil/next/src/server/go.mod").is_file():
        raise SystemExit("Missing shared source or assets. Run git submodule update --init --recursive --depth 1")
    print("Sources:", "shared/" if PINNED else "sibling development checkouts")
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
          ('run/main_scene="res://online.tscn"', 'run/main_scene="res://mobile/screen.tscn"'),
          ('config/version="0.1.0-beta.4-atlas"', f'config/version="{VERSION}"'),
          ('[application]', '[application]\nconfig/icon="res://art/icon/aqua.png"\nconfig/game_server="116.148.192.117:54321"'),
          ('[rendering]', '[rendering]\ntextures/vram_compression/import_etc2_astc=true'),
          ('window/stretch/mode="canvas_items"', 'window/stretch/mode="disabled"'),
          ('[display]', '''[input_devices]
pointing/emulate_mouse_from_touch=false
pointing/emulate_touch_from_mouse=false

[display]
window/handheld/orientation=4'''),
          ('anti_aliasing/quality/msaa_3d=2', 'anti_aliasing/quality/msaa_3d=0'))
    # Meshes without UVs in these mixed surfaces cannot generate tangents.
    for model in project.rglob("*.glb"):
        if model.stem in {"assassin", "paladin", "swordswoman", "archer_comic_field",
                          "archer_fantasy_field", "archer_gothic_field"}:
            model.with_suffix(".glb.import").write_text(
                '[remap]\nimporter="scene"\n\n[params]\nmeshes/ensure_tangents=false\n', encoding="utf-8")
    validate(project)
    check_assets(project, refresh)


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
    screens = [(1366, 768, 0, 0, 0, 0), (1366, 768, 36, 0, 80, 34),
               (1280, 720, 0, 0, 0, 0), (1920, 1080, 0, 0, 140, 0),
               (2340, 1080, 110, 0, 0, 72), (2560, 1080, 0, 0, 140, 56),
               (2048, 1536, 0, 80, 0, 90), (1280, 720, 0, 0, 80, 175)]
    for width, height, left, top, right, bottom in screens:
        fit = min((width-left-right)/WIDTH, (height-top-bottom)/HEIGHT)
        ox = left+(width-right-left-WIDTH*fit)/2
        oy = top+(height-bottom-top-HEIGHT*fit)/2
        for x, y, r, label in circles:
            px, py = ox+x*fit, oy+y*fit
            if min(px-left, py-top, width-right-px, height-bottom-py) + 1e-6 < (r+margin)*fit:
                raise ValueError(f"Unsafe touch position: {label}, {width}x{height}")
    for title in ("生命药", "法力药", "快捷三", "快捷四", "任务", "角色", "背包", "系统"):
        tile = re.search(r'"'+title+r'":Rect2\((\d+),(\d+),(\d+),(\d+)\)', hud)
        x, y, w, h = map(int, tile.groups())
        if min(w, h) < 48 or x + w > WIDTH or y + h > HEIGHT:
            raise ValueError(f"Unsafe shortcut: {title}")
    print(f"OK: {len(circles)} touch actions, four belt slots, {len(screens)} safe-area cases")


def check_combat_api(project):
    # A previous 3D checkout may still have ground_skill but lack pin state.
    field = (project/"ui/field_mouse.gd").read_text(encoding="utf-8")
    required = ("func pin_left(", "func ground_skill(", "var pin_origin ", "var bound ")
    missing = [symbol.strip() for symbol in required if symbol not in field]
    if missing:
        raise ValueError("Update the sibling 3D client, missing combat API: " + ", ".join(missing))


def check_display(project):
    config = (project/"project.godot").read_text(encoding="utf-8").splitlines()
    preset = (project/"export_presets.cfg").read_text(encoding="utf-8").splitlines()
    required = ('run/main_scene="res://mobile/screen.tscn"', f'config/version="{VERSION}"',
                "window/size/viewport_width=1280", "window/size/viewport_height=720",
                "window/handheld/orientation=4", 'window/stretch/mode="disabled"',
                "textures/vram_compression/import_etc2_astc=true",
                "pointing/emulate_mouse_from_touch=false")
    for line in required:
        key = line.partition("=")[0] + "="
        if [s for s in config if s.startswith(key)] != [line]:
            raise ValueError(f"Expected unique Android setting: {line}")
    if f'version/name="{VERSION}"' not in preset or "permissions/internet=true" not in preset:
        raise ValueError("Invalid Android export preset")
    print(f"OK: Android {VERSION}, {WIDTH}x{HEIGHT} landscape")


def check_assets(project, refresh=False):
    # Hash raw art and sound only. Text files can have different line endings
    # on the machine preparing the project. Git pins their original sources.
    types = {".glb", ".png", ".jpg", ".jpeg", ".webp", ".ttf", ".ogg", ".wav"}
    paths = sorted((p for p in project.rglob("*") if p.suffix.lower() in types and p.is_file()),
                   key=lambda p: p.relative_to(project).as_posix())
    hashes = []
    for path in paths:
        with path.open("rb") as stream:
            if path.suffix == ".glb":
                header = stream.read(12)
                if len(header) != 12 or struct.unpack("<4sII", header) != (b"glTF", 2, path.stat().st_size):
                    raise ValueError(f"Invalid or truncated model: {path.name}")
                stream.seek(0)
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        hashes.append(f"{digest}  {path.relative_to(project).as_posix()}")
    manifest = HERE/"assets.sha256"
    if refresh:
        manifest.write_text("\n".join(hashes)+"\n", encoding="utf-8", newline="\n")
    expected = manifest.read_text(encoding="utf-8").splitlines()
    if not hashes or hashes != expected:
        changes = sorted(set(expected).symmetric_difference(hashes))
        raise ValueError(f"Asset mismatch. Check pinned submodules. {changes[:3]}")
    print(f"OK: {len(hashes)} art and audio files, SHA-256")


def validate(project):
    check_display(project)
    check_combat_api(project)
    check_touch_layout(project)
    for name in ("field_hud.gd", "potion_picker.gd", "field_chart.gd", "journey.gd",
                 "online.gd", "ui/satchel.gd", "shell.gd", "ui/field_mouse.gd", "ui/field_pages.gd"):
        text = (project/name).read_text(encoding="utf-8")
        if any(hint in text for hint in ("左键", "右键", "右击", "按 Esc", "Esc 菜单", "按住 Ctrl")):
            raise ValueError(f"Desktop controls in Android hints: {name}")
    login = (project/"ui/entrance.gd").read_text(encoding="utf-8")
    if "F9  减少动态" in login or "F10  声音" in login:
        raise ValueError("Desktop function keys in Android login hint")
    required = {"scenes/Main.tscn", "online.gd", "mobile/start.gd", "mobile/actions.gd",
                "maps/fixtures.txt", "maps/royalia.txt", "maps/royalia.json", "maps/encounters.json",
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
    print(f"OK: {len(required)} references, {len(list(project.rglob('*.glb')))} models")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check sources in a disposable directory")
    parser.add_argument("--refresh-assets", action="store_true",
                        help="Maintainers only: regenerate assets.sha256 after reviewing shared art changes")
    args = parser.parse_args()
    if args.refresh_assets and not args.check:
        parser.error("--refresh-assets requires --check")
    if args.check:
        with tempfile.TemporaryDirectory(prefix="ygg-source-") as tmp:
            prepare(Path(tmp), args.refresh_assets)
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
