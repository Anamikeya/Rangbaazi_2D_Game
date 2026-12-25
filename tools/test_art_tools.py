"""Tests of tools/import_art.py and tools/gen_arena_stages.py: how a list of packs is merged.

    python tools/test_art_tools.py        exit 0 = every test passed

They build small made-up packs in a temporary folder; the real packs are not needed.
"""
import json
import os
import shutil
import sys
import tempfile
import unittest
import warnings

sys.dont_write_bytecode = True
warnings.simplefilter("ignore", ResourceWarning)  # the tools read small files without closing them
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_arena_stages as stages  # noqa: E402
import import_art as art  # noqa: E402


def write(path, content=b"x"):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(content if isinstance(content, bytes) else json.dumps(content).encode("utf-8"))


def level(title, platform_x=0):
    return {"title": title, "layouts": [{
        "platforms": [{"id": "floor", "x": 0, "y": 650, "w": 1280, "h": 44},
                      {"id": "lower", "x": platform_x, "y": 500, "w": 200, "h": 26}],
        "hazards": [{"type": "spring", "x": 100 + platform_x, "y": 500, "w": 132}]}]}


class Packs(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="rangbaazi-test-")
        self.temps = []

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)
        for t in self.temps:
            shutil.rmtree(t, ignore_errors=True)

    def pack(self, name):
        return os.path.join(self.root, name)

    def merged(self, packs, skip=frozenset()):
        out = art.merged(packs, skip)
        self.temps.append(out)
        return out

    def files(self, folder):
        return sorted(os.path.relpath(os.path.join(d, f), folder).replace(os.sep, "/")
                      for d, _, fs in os.walk(folder) for f in fs)


class MergeTests(Packs):
    def test_a_later_packs_file_wins_and_the_rest_stays(self):
        base, delta = self.pack("round-brawler-v6"), self.pack("round-brawler-v9")
        write(os.path.join(base, "characters", "aman", "art", "head.webp"), b"old head")
        write(os.path.join(base, "characters", "aman", "art", "foot.webp"), b"old foot")
        write(os.path.join(delta, "characters", "aman", "art", "head.webp"), b"new head")
        out = self.merged([base, delta])
        self.assertEqual(open(os.path.join(out, "characters", "aman", "art", "head.webp"), "rb").read(), b"new head")
        self.assertEqual(open(os.path.join(out, "characters", "aman", "art", "foot.webp"), "rb").read(), b"old foot")

    def test_v11_replaces_harsh_whole(self):
        base, mid, v11 = self.pack("round-brawler-v6"), self.pack("round-brawler-v9"), self.pack("round-brawler-v11")
        write(os.path.join(base, "characters", "harsh", "art", "head.webp"), b"monkey")
        write(os.path.join(base, "characters", "harsh", "art", "tail.webp"), b"monkey tail")
        write(os.path.join(mid, "characters", "harsh", "anim", "monkey_flip.json"), {})
        write(os.path.join(base, "levels", "harsh", "hazards", "banana-idle.webp"), b"banana")
        write(os.path.join(base, "levels", "harsh", "ambient", "leaf.webp"), b"leaf")
        write(os.path.join(base, "levels", "shahn", "layers", "far.webp"), b"rooftops")
        write(os.path.join(base, "effects", "harsh-hit.webp"), b"monkey hit")
        write(os.path.join(v11, "characters", "harsh", "art", "head.webp"), b"sprinter")
        write(os.path.join(v11, "levels", "harsh", "hazards", "gust-idle.webp"), b"gust")
        write(os.path.join(v11, "effects", "harsh-hit.webp"), b"sprinter hit")
        out = self.merged([base, mid, v11])
        self.assertEqual(self.files(os.path.join(out, "characters", "harsh")), ["art/head.webp"])
        self.assertEqual(open(os.path.join(out, "characters", "harsh", "art", "head.webp"), "rb").read(), b"sprinter")
        self.assertEqual(self.files(os.path.join(out, "levels", "harsh")), ["hazards/gust-idle.webp"])
        self.assertEqual(open(os.path.join(out, "effects", "harsh-hit.webp"), "rb").read(), b"sprinter hit")
        self.assertTrue(os.path.exists(os.path.join(out, "levels", "shahn", "layers", "far.webp")), "other arenas are kept")

    def test_a_pack_without_the_folder_replaces_nothing(self):
        base, v11 = self.pack("round-brawler-v6"), self.pack("round-brawler-v11")
        write(os.path.join(base, "levels", "harsh", "level.json"), level("Laughing Ring"))
        write(os.path.join(base, "characters", "harsh", "rig.json"), {"parts": {}})
        write(os.path.join(v11, "characters", "veer", "rig.json"), {"parts": {}})
        out = self.merged([base, v11])
        self.assertTrue(os.path.exists(os.path.join(out, "levels", "harsh", "level.json")))
        self.assertTrue(os.path.exists(os.path.join(out, "characters", "harsh", "rig.json")))

    def test_a_skipped_file_leaves_the_one_under_it(self):
        base, v11 = self.pack("round-brawler-v6"), self.pack("round-brawler-v11")
        write(os.path.join(base, "effects", "aman-hit.webp"), b"base")
        write(os.path.join(v11, "effects", "aman-hit.webp"), b"rejected")
        write(os.path.join(v11, "effects", "jisoo-hit.webp"), b"rejected")
        out = self.merged([base, v11], {"round-brawler-v11/effects/aman-hit.webp", "effects/jisoo-hit.webp"})
        self.assertEqual(open(os.path.join(out, "effects", "aman-hit.webp"), "rb").read(), b"base")
        self.assertFalse(os.path.exists(os.path.join(out, "effects", "jisoo-hit.webp")))

    def test_the_last_cast_list_is_the_one_used(self):
        base, v11 = self.pack("round-brawler-v6"), self.pack("round-brawler-v11")
        write(os.path.join(base, "characters.json"), {"characters": [{"id": "harsh", "role": "Comedy Brawler"}]})
        write(os.path.join(v11, "characters.json"), {"characters": [{"id": "harsh", "role": "Sprinter"}, {"id": "veer"}]})
        out = self.merged([base, v11])
        cast = json.load(open(os.path.join(out, "characters.json"), encoding="utf-8"))["characters"]
        self.assertEqual([c["id"] for c in cast], ["harsh", "veer"])
        self.assertEqual(cast[0]["role"], "Sprinter")


class CharacterTests(Packs):
    def character(self, cid):
        pack = self.pack("pack")
        write(os.path.join(pack, "characters", cid, "art", "head.webp"), b"RIFF")
        write(os.path.join(pack, "characters", cid, "art", "tail.webp"), b"RIFF")
        write(os.path.join(pack, "characters", cid, "art", "dot.webp"), b"RIFF")
        spring = {"stiffness": 0.5, "bounce": 0.4}
        write(os.path.join(pack, "characters", cid, "rig.json"), {"parts": {
            "head": {"texture": "neutral", "textures": {"neutral": f"characters/{cid}/art/head.webp"}},
            "secondary": {"parent": "head", "texture": f"characters/{cid}/art/tail.webp", "spring": spring},
            "detail": {"parent": "head", "texture": f"characters/{cid}/art/dot.webp", "spring": spring}}})
        keys = [{"frame": 0, "opacity": 1}, {"frame": 5, "opacity": 0.06}, {"frame": 20, "opacity": 1}]
        for clip in ("dodge_spot", "idle", "special_carry"):
            write(os.path.join(pack, "characters", cid, "anim", clip + ".json"),
                  {"durationFrames": 24, "tracks": {"head": keys, "hold": [{"frame": 0, "x": 0, "y": -286}]}})
        out = os.path.join(self.root, "out")
        art.import_character(pack, cid, out)
        return json.load(open(os.path.join(out, "characters", cid, "clips.json"), encoding="utf-8"))

    def test_the_new_fighters_secondary_piece_is_marked_to_show(self):
        data = self.character("veer")
        self.assertTrue(data["parts"]["secondary"].get("show"))
        self.assertNotIn("show", data["parts"]["detail"])
        self.assertNotIn("show", data["parts"]["head"])
        old = self.character("aman")
        self.assertNotIn("show", old["parts"]["secondary"])

    def test_shalinis_dodges_stay_visible(self):
        data = self.character("shalini")
        self.assertEqual([k[6] for k in data["clips"]["dodge_spot"]["tracks"]["head"]], [1.0, 0.35, 1.0])
        self.assertEqual([k[6] for k in data["clips"]["idle"]["tracks"]["head"]], [1.0, 0.06, 1.0])
        other = self.character("harsh")
        self.assertEqual([k[6] for k in other["clips"]["dodge_spot"]["tracks"]["head"]], [1.0, 0.06, 1.0])

    def test_a_special_clip_and_its_hold_track_come_through(self):
        data = self.character("dewashish")
        self.assertEqual(data["clips"]["special_carry"]["tracks"]["hold"], [[0, 0.0, -286.0, 0.0, 1.0, 1.0, 1.0, 0]])


class LayerTests(Packs):
    def test_every_arenas_layers_are_listed_for_the_shrink(self):
        out = os.path.join(self.root, "assets")
        write(os.path.join(out, "arenas", "veer", "arena.json"), {"layers": [{"file": "far.wbin"}, {"file": "mid.wbin"}]})
        write(os.path.join(out, "arenas", "rooftops", "arena.json"), {"layers": [{"file": "near.wbin"}], "pieces": {"a": {"left": "a-left.wbin"}}})
        write(os.path.join(out, "arenas", "veer", "spring-idle.wbin"))
        os.makedirs(os.path.join(out, "arenas", "empty"))
        self.assertEqual(art.layer_files(out), ["rooftops/near.wbin", "veer/far.wbin", "veer/mid.wbin"])
        self.assertEqual(art.layer_files(os.path.join(self.root, "nothing")), [])

    def test_the_layer_limit_is_the_older_arenas_width_or_off(self):
        self.assertIn(art.LAYER_MAX_WIDTH, (0, 1280))


class StageTests(Packs):
    def test_the_last_pack_with_a_level_file_wins(self):
        base, mid, v11 = self.pack("round-brawler-v6"), self.pack("round-brawler-v7"), self.pack("round-brawler-v11")
        write(os.path.join(base, "levels", "harsh", "level.json"), level("Laughing Ring"))
        write(os.path.join(base, "levels", "shahn", "level.json"), level("Rookie Rooftops"))
        write(os.path.join(mid, "levels", "harsh", "arena-art.json"), {})  # a delta with art and no layout
        write(os.path.join(v11, "levels", "harsh", "level.json"), level("Rush-Hour Flyover", 400))
        write(os.path.join(v11, "levels", "veer", "level.json"), level("Iron Terrace"))
        os.makedirs(os.path.join(self.root, "no-levels"))
        arenas = stages.read_arenas([base, mid, os.path.join(self.root, "no-levels"), v11])
        self.assertEqual([(a[0], a[1], a[2]) for a in arenas],
                         [("harsh", "harsh", "Rush-Hour Flyover"), ("rooftops", "shahn", "Rookie Rooftops"), ("veer", "veer", "Iron Terrace")])
        harsh = arenas[0]
        self.assertEqual(harsh[3][1][0], stages.ratio(400 - 640))  # the new layout's platform, not the old one's
        self.assertEqual(stages.read_arenas([v11, base])[0][2], "Laughing Ring")  # the order decides

    def test_one_pack_alone_still_works(self):
        base = self.pack("round-brawler-v6")
        write(os.path.join(base, "levels", "shahn", "level.json"), level("Rookie Rooftops"))
        self.assertEqual(len(stages.read_arenas([base])), 1)


if __name__ == "__main__":
    unittest.main(verbosity=1)
