"""Copies the finished art pack into the game in a compact form.

    python tools/import_art.py <art pack folder> [<delta pack folder> ...] [--skip <path> ...]
    (the game's art: .../game-art/round-brawler-v6 .../round-brawler-v7 .../round-brawler-v9
    .../round-brawler-v11)

A delta pack holds only the files that changed; its files win over the packs before it, whole
files at a time. A delta may also replace a fighter or an arena whole (REPLACES below: v11's new
Harsh), so that nothing of the old one under it is left to be picked up.
--skip <path> (repeatable) leaves out a file a review rejected: <path> is relative to the pack and
names the delta's file (e.g. round-brawler-v9/fx/road-roller.webp, or just fx/road-roller.webp for
every pack), so the file underneath it from an earlier pack is used instead, if there is one.
Paths listed one per line in tools/import_art_skip.txt (# starts a comment) are skipped too.

Writes client/assets/:
    characters/<id>/clips.json   the rig (parts, rest poses, texture slots, springs) and the 24 own
                                 moves plus any shared moves the fighter replaces, as compact arrays
                                 (Veer and Dewashish have four more, special_*, with a "hold" track
                                 for the fighter they carry: nothing plays them yet)
    characters/<id>/*.wbin       the fighter's images (WebP, renamed so Godot doesn't re-import and
                                 re-encode them: the game decodes them itself, keeping them small)
    shared/clips.json            the 18 shared moves (and held, thrown: for the carried fighter, not played yet)
    arenas/<id>/arena.json       the painted layers, the three platform kinds and which platform uses
                                 which (in the sim's platform order, see tools/gen_arena_stages.py),
                                 the three hazards with a picture for each of their states, and
                                 skyTop / ground: the colours the view paints above and below the
                                 painting (worked out by tools/arena_colours.gd, run in Godot,
                                 which decodes the WebP layers: set GODOT to its console .exe if it
                                 isn't the default install; without it the keys are left out and the
                                 view falls back to sky)
    arenas/<id>/*.wbin           the arena's layer and platform images (the HAZARD_TRIM pictures
                                 have blank top rows cut off by tools/trim_hazards.gd, and the
                                 HAZARD_CLEAR ones their white backdrop by tools/clear_white.gd,
                                 both in Godot; a hazard picture still mostly white makes this
                                 script end with exit code 1; a painted layer wider than
                                 LAYER_MAX_WIDTH is scaled down to it by tools/shrink_layers.gd)
    effects/<id>-<kind>.wbin     each fighter's hit, dodge and landing effect sprites
    fx/<key>.wbin                weapon and status effect strips (frames laid left to right)
    fx/manifest.json             fx-manifest.json of the last pack that has one, its "file" fields
                                 rewritten to <key>.wbin; effects whose strip is missing are left out
    index.json                   the fighters (id, name, role) and arenas (stage id, folder, name)

client/assets/weapons (tools/cut_weapons.gd) is kept as it is.

Clip arrays: tracks part -> [[frame, x, y, rotation, scaleX, scaleY, opacity, easing index], ...],
textures part -> [[frame, slot], ...], order -> [[frame, [parts back to front]], ...]. Easing indexes
follow EASINGS below. Re-run after the art pack changes; it replaces client/assets.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

EASINGS = ["linear", "step", "in", "out", "in_out", "out_back", "out_elastic"]
ARENA_ID = {"shahn": "rooftops"}


def r2(v):
    return round(float(v), 2)


def compact_clip(d, opacity_floor=0.0):
    tracks = {}
    for part, keys in d.get("tracks", {}).items():
        tracks[part] = [[k["frame"], r2(k.get("x", 0)), r2(k.get("y", 0)), round(float(k.get("rotation", 0)), 4),
                         r2(k.get("scaleX", 1)), r2(k.get("scaleY", 1)), max(r2(k.get("opacity", 1)), opacity_floor),
                         EASINGS.index(k.get("easing", "linear")) if k.get("easing", "linear") in EASINGS else 0]
                        for k in keys]
    textures = {}
    for t in d.get("textures", []):
        textures[t["part"]] = [[k["frame"], k.get("slot", k.get("texture"))] for k in t.get("keys", [])]
    order = [[o["frame"], o["parts"]] for o in d.get("drawOrder", [])]
    return {"d": d["durationFrames"], "loop": bool(d.get("loop", False)), "mode": d.get("mode", "replace"),
            "pm": 1 if d.get("positionMode") == "rest_offset" else (2 if d.get("positionMode") == "delta" else 0),
            "tracks": tracks, "tex": textures, "order": order}


def copy_image(pack, rel, out_dir, used):
    """Copies an image (prefers the art/ WebP of a PNG part) and returns its .wbin name."""
    src = os.path.join(pack, rel)
    base = os.path.splitext(os.path.basename(rel))[0]
    webp = os.path.join(os.path.dirname(src), "art", base + ".webp")
    if rel.endswith(".png") and os.path.exists(webp):
        src = webp
    if not os.path.exists(src):
        return None
    name = base + ".wbin"
    if name in used and used[name] != src:
        name = base + "-" + str(len(used)) + ".wbin"
    used[name] = src
    shutil.copyfile(src, os.path.join(out_dir, name))
    return name


# Spring pieces the game draws (FighterPainter draws no spring piece otherwise, see its PACK_EXTRAS:
# the older packs' are stock shapes pinned over the face). The v11 fighters' "secondary" is part
# of the look, drawn behind the head: Veer's shoulder caps, Harsh's crest, Shalini's scarf tail.
# Their "detail" is a stock diamond again and stays off.
SHOWN_EXTRAS = {cid: ["secondary"] for cid in ("veer", "dewashish", "harsh", "sanjana", "shalini", "shruti", "raj", "jisoo")}

# The least opacity a fighter's dodge clips may reach: Shalini's (v11) fade to 0.06 for 14 of
# their 24 frames, which hides the player's own fighter.
DODGE_OPACITY_FLOOR = {"shalini": 0.35}


def import_character(pack, cid, out_root):
    out = os.path.join(out_root, "characters", cid)
    os.makedirs(out, exist_ok=True)
    rig = json.load(open(os.path.join(pack, "characters", cid, "rig.json"), encoding="utf-8"))
    used = {}
    parts = {}
    for pname, p in rig["parts"].items():
        q = {k: p[k] for k in ("width", "height", "pivot", "rest", "z", "parent", "spring", "textureGeometry") if k in p}
        slots = {}
        for slot, rel in (p.get("textures") or {}).items():
            slots[slot] = copy_image(pack, rel, out, used) if rel else None
        tex = p.get("texture")
        if tex and tex not in slots and "/" in str(tex):
            slots["normal"] = copy_image(pack, tex, out, used)
            tex = "normal"
        q["textures"] = slots
        q["texture"] = tex
        if pname in SHOWN_EXTRAS.get(cid, ()):
            q["show"] = True
        parts[pname] = q
    clips = {}
    anim_dir = os.path.join(pack, "characters", cid, "anim")
    for f in sorted(os.listdir(anim_dir)):
        if f.endswith(".json"):
            floor = DODGE_OPACITY_FLOOR.get(cid, 0.0) if f.startswith("dodge_") else 0.0
            clips[f[:-5]] = compact_clip(json.load(open(os.path.join(anim_dir, f), encoding="utf-8")), floor)
    data = {"id": cid, "parts": parts, "clips": clips}
    json.dump(data, open(os.path.join(out, "clips.json"), "w", encoding="utf-8"), separators=(",", ":"))


def import_arena(pack, folder, out_root, level):
    sid = ARENA_ID.get(folder, folder)
    out = os.path.join(out_root, "arenas", sid)
    os.makedirs(out, exist_ok=True)
    art = json.load(open(os.path.join(pack, "levels", folder, "arena-art.json"), encoding="utf-8"))
    used = {}
    layers = []
    for layer in art.get("layers", []):
        name = copy_image(pack, layer["file"], out, used)
        if name:
            layers.append({"file": name, "parallax": layer.get("parallax", 1), "z": layer.get("z", 0),
                           "x": layer.get("x", 0), "y": layer.get("y", 0), "w": layer.get("width", 1280), "h": layer.get("height", 720)})
    pieces = {}
    for kind, piece in (art.get("platformPieces") or {}).items():
        pieces[kind] = {"cap": piece.get("capWidth", 20), "tile": piece.get("tileWidth", 72),
                        "left": copy_image(pack, piece["left"], out, used),
                        "middle": copy_image(pack, piece["middle"], out, used),
                        "right": copy_image(pack, piece["right"], out, used)}
    # The hazards, in the layout's order (the sim's hazard order, see tools/gen_arena_stages.py):
    # where each stands (level pixels: its middle and the platform top) and its picture per state.
    hazards = []
    for h in level["layouts"][0].get("hazards", []):
        spec = (art.get("hazardArt") or {}).get(h["type"]) or {}
        states = {}
        for state in ("idle", "warning", "active", "cooldown"):
            file = ((spec.get("states") or {}).get(state) or {}).get("file")
            states[state] = copy_image(pack, file, out, used) if file else None
        hazards.append({"type": h["type"], "label": h.get("label", ""), "x": h["x"], "y": h["y"],
                        "w": spec.get("width", 160), "h": spec.get("height", 160), "states": states})
    ids = [p["id"] for p in level["layouts"][0]["platforms"]]
    assign = art.get("platformAssignments") or {}
    data = {"id": sid, "title": level["title"], "sky": art.get("sky", "#1a1626"), "layers": layers, "pieces": pieces,
            "platforms": [assign.get(i, "steps") for i in ids], "platformIds": ids, "hazards": hazards}
    json.dump(data, open(os.path.join(out, "arena.json"), "w", encoding="utf-8"), separators=(",", ":"))
    return sid


def godot_exe():
    """The Godot console executable: $GODOT, or the standard 4.7.2 install CLAUDE.md names."""
    exe = os.environ.get("GODOT") or os.path.join(os.environ.get("LOCALAPPDATA", ""), "Programs", "Godot-4.7.2-standard",
                                                  "Godot_v4.7.2-stable_win64_console.exe")
    return exe if os.path.exists(exe) else None


def add_arena_colours(root, out_root):
    """Writes skyTop (the main colour along the far layer's top) and ground (the foreground strip) into each
    arena.json (rooms v1, 2.5), as tools/arena_colours.gd works them out from the layers."""
    exe = godot_exe()
    if exe is None:
        print("Godot not found (set GODOT): arena.json keeps no skyTop / ground; the view falls back to sky")
        return
    arenas = os.path.join(out_root, "arenas")
    run = subprocess.run([exe, "--headless", "--path", os.path.join(root, "client"), "-s", "../tools/arena_colours.gd", "--", arenas],
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    line = next((l for l in run.stdout.splitlines() if l.startswith("ARENA_COLOURS ")), None)
    if line is None:
        print("tools/arena_colours.gd printed no colours: " + run.stdout + run.stderr)
        return
    colours = json.loads(line[len("ARENA_COLOURS "):])
    for sid, keys in colours.items():
        path = os.path.join(arenas, sid, "arena.json")
        data = json.load(open(path, encoding="utf-8"))
        data.update(keys)
        json.dump(data, open(path, "w", encoding="utf-8"), separators=(",", ":"))


# Hazard pictures whose canvas is taller than the hazard's other states, with blank rows on top:
# the view stretches each state into one box, so such a picture is squashed and the hazard jumps
# when its state changes. tools/trim_hazards.gd cuts blank top rows until the picture is this tall
# (and leaves it alone if it already is, or if the rows it would cut have paint in them).
#   unnati/sprinkler-idle (v9): 256x347 with art from row 52; warning is 256x299 (v9 review).
HAZARD_TRIM = {"unnati/sprinkler-idle.wbin": 299}


def trim_hazards(root, out_root):
    """Runs tools/trim_hazards.gd on the HAZARD_TRIM pictures."""
    if not HAZARD_TRIM:
        return
    exe = godot_exe()
    if exe is None:
        print("Godot not found (set GODOT): hazard pictures not trimmed: " + ", ".join(HAZARD_TRIM))
        return
    specs = [f"{rel}:{height}" for rel, height in sorted(HAZARD_TRIM.items())]
    run = subprocess.run([exe, "--headless", "--path", os.path.join(root, "client"), "-s", "../tools/trim_hazards.gd", "--",
                          os.path.join(out_root, "arenas")] + specs,
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    lines = [l for l in run.stdout.splitlines() if l.startswith("TRIM")]
    if not lines:
        print("tools/trim_hazards.gd printed nothing: " + run.stdout + run.stderr)
    for l in lines:
        if l.startswith("TRIM_SKIP"):
            print(l)


# The widest an arena's painted layer is kept (0: as the pack has it). The v11 arenas' layers are
# 2560x1440 where every older arena's are 1280x720, drawn in the same 1280x720 place: four times
# the pixels to decode at the start of a match and to hold in memory (43 MB against 10.7 MB as
# RGBA; 62 ms against 24 ms to decode on the PC, 2026-12-25), not measured on the phone. So they
# are halved to the size the other 30 arenas have always had. To try the full size, set this to 0,
# import again and run tools/phone_bench.ps1 on one of the eight (-Arena veer).
LAYER_MAX_WIDTH = 1280


def layer_files(out_root):
    """Every arena's painted layer pictures, as <arena>/<file>, sorted."""
    arenas = os.path.join(out_root, "arenas")
    files = []
    for sid in sorted(os.listdir(arenas)) if os.path.isdir(arenas) else []:
        path = os.path.join(arenas, sid, "arena.json")
        if os.path.exists(path):
            files += [sid + "/" + layer["file"] for layer in json.load(open(path, encoding="utf-8")).get("layers", [])]
    return files


def shrink_layers(root, out_root):
    """Runs tools/shrink_layers.gd on every arena's layers (it leaves alone the ones narrow enough)."""
    if LAYER_MAX_WIDTH <= 0:
        return
    exe = godot_exe()
    if exe is None:
        print(f"Godot not found (set GODOT): arena layers wider than {LAYER_MAX_WIDTH} are not scaled down")
        return
    run = subprocess.run([exe, "--headless", "--path", os.path.join(root, "client"), "-s", "../tools/shrink_layers.gd", "--",
                          os.path.join(out_root, "arenas"), str(LAYER_MAX_WIDTH)] + layer_files(out_root),
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    lines = [l for l in run.stdout.splitlines() if l.startswith("SHRINK")]
    if not lines:
        print("tools/shrink_layers.gd printed nothing: " + run.stdout + run.stderr)
    done = [l for l in lines if not l.startswith("SHRINK_SKIP")]
    if done:
        print(f"{len(done)} arena layers scaled down to {LAYER_MAX_WIDTH} wide")
    for l in lines:
        if l.startswith("SHRINK_SKIP") and " already " not in l:
            print(l)


# Hazard pictures exported on a solid white backdrop: tools/clear_white.gd takes it out (and leaves a
# picture alone that has none, so a fixed pack needs no change here).
#   nikhil/shutter (v6): 43 to 60% white. The v10 pack's redrawn shutters are clean.
HAZARD_CLEAR = [f"nikhil/shutter-{state}.wbin" for state in ("idle", "warning", "active", "cooldown")]


def clear_white(root, out_root):
    """Clears the HAZARD_CLEAR pictures, then checks every hazard picture. False if one is still mostly white."""
    exe = godot_exe()
    if exe is None:
        print("Godot not found (set GODOT): hazard pictures not checked for a white backdrop, nor cleared: " + ", ".join(HAZARD_CLEAR))
        return True
    arenas = os.path.join(out_root, "arenas")
    names = [rel for rel in HAZARD_CLEAR if os.path.exists(os.path.join(arenas, rel))]
    run = subprocess.run([exe, "--headless", "--path", os.path.join(root, "client"), "-s", "../tools/clear_white.gd", "--", arenas] + names,
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    bad = [l for l in run.stdout.splitlines() if l.startswith("WHITE_BACK")]
    for l in bad:
        print(l + " solid white: export it with a transparent background, or add it to HAZARD_CLEAR")
    if run.returncode != 0 and not bad:
        print("tools/clear_white.gd failed: " + run.stdout + run.stderr)
    return run.returncode == 0


# Names the user set, by id (the ids and art folders keep the packs' spelling):
#   the Portal Ghost (id "akmal") is Simran, the cat Disc Duelist (id "simran") is Aastha,
#   the Slime Trickster (id "chandan") is Akhmal, the Precision Ace (id "artha") is Chandan.
NAME_FIX = {"shahn": "Shan", "saklan": "Saqlain", "avipray": "Abhipray",
            "akmal": "Simran", "simran": "Aastha",
            "chandan": "Akhmal", "artha": "Chandan"}

# Each arena belongs to the fighter it was made for (the one whose folder it shares): Slimeworks
# to the Slime Trickster (Akhmal), Steel Courtyard to the cat (Aastha). Add an entry here only to
# give an arena to someone else.
ARENA_OWNER = {}  # arena folder -> owner's character id


SKIP_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "import_art_skip.txt")


def skipped(pack, rel, skip):
    """True if the review rejected this pack's file (rel uses / and is relative to the pack)."""
    return rel in skip or (os.path.basename(os.path.normpath(pack)) + "/" + rel) in skip


# Folders a delta pack replaces whole, by the pack's folder name: what the packs before it put there
# is thrown away first, so no old picture, clip or hazard of the same fighter or arena survives.
#   round-brawler-v11: the new Harsh (a sprinter, with the Rush-Hour Flyover) replaces the monkey
#   and his Laughing Ring (the owner's decision, 2026-12-25). His three effects/harsh-*.webp are
#   replaced by name.
REPLACES = {"round-brawler-v11": ["characters/harsh", "levels/harsh"]}


def merged(packs, skip=frozenset()):
    """One pack: as it is. A pack plus deltas: a temporary folder with the deltas laid over it."""
    if len(packs) == 1 and not skip:
        return packs[0]
    out = tempfile.mkdtemp(prefix="rangbaazi-pack-")
    for pack in packs:
        for rel in REPLACES.get(os.path.basename(os.path.normpath(pack)), []):
            if os.path.isdir(os.path.join(pack, rel)):
                shutil.rmtree(os.path.join(out, rel), ignore_errors=True)
        for name in ("characters", "levels", "shared", "effects", "fx"):
            src = os.path.join(pack, name)
            if os.path.isdir(src):
                if skip:
                    ignore = lambda d, names, pack=pack: [n for n in names if skipped(
                        pack, os.path.relpath(os.path.join(d, n), pack).replace(os.sep, "/"), skip)]
                else:
                    ignore = None
                shutil.copytree(src, os.path.join(out, name), dirs_exist_ok=True, ignore=ignore)
        for name in ("characters.json", "effects.json", "fx-manifest.json"):
            if os.path.exists(os.path.join(pack, name)) and not skipped(pack, name, skip):
                shutil.copyfile(os.path.join(pack, name), os.path.join(out, name))
    return out


def import_fx(pack, out_root):
    """The weapon and status effect strips and their manifest (frame size, anchor, loop, metres)."""
    path = os.path.join(pack, "fx-manifest.json")
    if not os.path.exists(path):
        return 0
    manifest = json.load(open(path, encoding="utf-8"))
    effects = {}
    os.makedirs(os.path.join(out_root, "fx"))
    for key, e in sorted(manifest.get("effects", {}).items()):
        src = os.path.join(pack, e["file"])
        if not os.path.exists(src):
            print(f"  fx {key}: {e['file']} missing, left out")
            continue
        shutil.copyfile(src, os.path.join(out_root, "fx", key + ".wbin"))
        effects[key] = dict(e, file=key + ".wbin")
    manifest["effects"] = effects
    json.dump(manifest, open(os.path.join(out_root, "fx", "manifest.json"), "w", encoding="utf-8"), indent=1)
    return len(effects)


def parse_args(argv):
    packs, skip = [], set()
    i = 0
    while i < len(argv):
        if argv[i] == "--skip":
            skip.add(argv[i + 1].replace("\\", "/"))
            i += 2
        else:
            packs.append(argv[i])
            i += 1
    if os.path.exists(SKIP_FILE):
        for line in open(SKIP_FILE, encoding="utf-8"):
            line = line.split("#", 1)[0].strip()
            if line:
                skip.add(line.replace("\\", "/"))
    return packs, skip


def main():
    packs, skip = parse_args(sys.argv[1:])
    pack = merged(packs, skip)
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_root = os.path.join(root, "client", "assets")
    os.makedirs(out_root, exist_ok=True)
    for name in os.listdir(out_root):
        if name != "weapons":  # cut by tools/cut_weapons.gd, not by this script
            path = os.path.join(out_root, name)
            shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)

    shared = {}
    for f in sorted(os.listdir(os.path.join(pack, "shared", "anim"))):
        if f.endswith(".json"):
            shared[f[:-5]] = compact_clip(json.load(open(os.path.join(pack, "shared", "anim", f), encoding="utf-8")))
    os.makedirs(os.path.join(out_root, "shared"))
    json.dump({"clips": shared}, open(os.path.join(out_root, "shared", "clips.json"), "w", encoding="utf-8"), separators=(",", ":"))

    # The cast list (names, roles) is characters.json, in this pack or the v3 pack beside it.
    cast_file = os.path.join(pack, "characters.json")
    if not os.path.exists(cast_file):
        cast_file = os.path.join(os.path.dirname(os.path.abspath(packs[0])), "round-brawler-v3", "characters.json")
    cast = json.load(open(cast_file, encoding="utf-8"))["characters"]
    fighters = []
    for c in cast:
        c["name"] = NAME_FIX.get(c["id"], c["name"])
        if os.path.exists(os.path.join(pack, "characters", c["id"], "rig.json")):
            import_character(pack, c["id"], out_root)
            fighters.append({"id": c["id"], "name": c["name"], "role": c.get("role", ""), "type": c.get("type", "")})

    arenas = []
    for folder in sorted(os.listdir(os.path.join(pack, "levels"))):
        lp = os.path.join(pack, "levels", folder, "level.json")
        if os.path.exists(lp) and os.path.exists(os.path.join(pack, "levels", folder, "arena-art.json")):
            level = json.load(open(lp, encoding="utf-8"))
            sid = import_arena(pack, folder, out_root, level)
            arenas.append({"id": sid, "folder": folder, "title": level["title"], "owner": ARENA_OWNER.get(folder, folder)})

    add_arena_colours(root, out_root)
    trim_hazards(root, out_root)
    shrink_layers(root, out_root)
    clean = clear_white(root, out_root)

    # Each fighter's hit, dodge and landing effect sprites (the game animates them itself).
    effects = os.path.join(pack, "effects")
    if os.path.isdir(effects):
        os.makedirs(os.path.join(out_root, "effects"))
        for f in sorted(os.listdir(effects)):
            if f.endswith(".webp"):
                shutil.copyfile(os.path.join(effects, f), os.path.join(out_root, "effects", f[:-5] + ".wbin"))

    fx = import_fx(pack, out_root)

    json.dump({"fighters": fighters, "arenas": arenas, "easings": EASINGS},
              open(os.path.join(out_root, "index.json"), "w", encoding="utf-8"), indent=1)
    total = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(out_root) for f in fs)
    print(f"{len(fighters)} fighters, {len(arenas)} arenas, {fx} fx, {total / 1e6:.1f} MB in client/assets")
    if pack not in packs:
        shutil.rmtree(pack, ignore_errors=True)
    if not clean:
        sys.exit(1)


if __name__ == "__main__":
    main()
