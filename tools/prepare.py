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
          ('"左键  "+basic,"右键  "+skill', '"点按  "+basic,"技能  "+skill'),
          ('"左键普攻   右键"+f.skill_name(last_job)', '"点怪普攻   技能 · "+f.skill_name(last_job)'),
          ('"AQUA %d   ·   Esc 菜单"', '"AQUA %d   ·   返回键菜单"'))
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
    if any(hint in hud for hint in ("左键", "右键", "Esc 菜单")):
        raise ValueError("Desktop controls in Android combat HUD")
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


def validate(project):
    check_touch_layout(project)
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
