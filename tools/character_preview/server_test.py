"""Pure-Python preview transaction tests; no engine or server is started."""

import base64
import contextlib
import copy
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("preview_server", Path(__file__).with_name("server.py"))
server = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(server)
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=")


class GpuReuseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="preview-server-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.cache = self.root / "cache"
        self.prefix = "/data/generations/origin"
        self.origin = self.cache / "generations/origin"
        self.origin.mkdir(parents=True)
        self.deps = {"scripts/overlay.gd": "1" * 64}
        self.cached = {"sourceFingerprint": server._hash_sequence(self.deps), "generatedAt": "2026-12-10T10:47:47Z",
                       "effects": [], "textures": {}}
        for identity in server.GPU_IDS:
            texture_id = identity + "_atlas"
            texture = self.origin / "textures" / (texture_id + ".png")
            texture.parent.mkdir(exist_ok=True)
            texture.write_bytes(PNG)
            clip = {"id": "effect", "duration": 0.1, "fps": 60, "loop": False,
                    "frames": [{"draws": [{"type": "sprite", "texture": texture_id}]}]}
            file = self.origin / "clips" / identity / "effect.json"
            file.parent.mkdir(parents=True)
            file.write_text(json.dumps(clip), encoding="utf-8")
            info = {k: clip[k] for k in ("id", "duration", "fps", "loop")}
            info.update(url=self.prefix + f"/clips/{identity}/effect.json", frameCount=1)
            self.cached["effects"].append({"id": identity, "clips": [info]})
            self.cached["textures"][texture_id] = {"url": self.prefix + f"/textures/{texture_id}.png", "width": 1, "height": 1}
        self.write_cached()
        items, textures, artifacts = server._gpu_payload(self.cached, self.origin, self.prefix)
        self.audit = {"schemaVersion": 1, "sourceFingerprint": self.cached["sourceFingerprint"],
                      "sourceHashes": self.deps, "sourceGeneratedAt": self.cached["generatedAt"],
                      "sourceManifestHash": server._json_hash(self.cached), "effectIds": list(server.GPU_IDS),
                      "dependencyHashes": self.deps, "artifactHashes": artifacts,
                      "gpuCatalogHash": server._gpu_catalog_hash(items, textures, self.prefix)}
        self.audit_path = self.root / "bootstrap.json"
        self.audit_path.write_text(json.dumps(self.audit), encoding="utf-8")
        self.addCleanup(patch.stopall)
        patch.object(server, "CACHE", self.cache).start()
        patch.object(server, "gpu_dependency_hashes", return_value=self.deps).start()
        self.engine = self.root / "godot.exe"
        self.engine.touch()
        self.state = server.PreviewState(self.engine, self.audit_path)

    def write_cached(self):
        (self.cache / "manifest.json").write_text(json.dumps(self.cached), encoding="utf-8")

    @staticmethod
    def seed():
        return {"effects": [], "textures": {}, "counts": {"clips": 0, "frames": 0, "textures": 0}}

    def output(self, name="new"):
        output = self.cache / "generations" / name
        output.mkdir(exist_ok=True)
        return output

    def test_verified_bootstrap_copies_bytes_and_rebases_only_new_generation(self):
        before = (self.cache / "manifest.json").read_bytes()
        fresh = self.seed()
        output = self.output()
        self.state._reuse_gpu(fresh, output, "/data/generations/new")
        self.assertEqual(before, (self.cache / "manifest.json").read_bytes())
        self.assertEqual(len(fresh["effects"]), 5)
        for relative, digest in self.audit["artifactHashes"].items():
            self.assertEqual(server._sha256(output / relative), digest)
        self.assertTrue(all(c["url"].startswith("/data/generations/new/")
                            for item in fresh["effects"] for c in item["clips"]))
        self.assertEqual(fresh["gpuEffectsProvenance"]["originGeneratedAt"], self.cached["generatedAt"])

    def test_next_generation_uses_embedded_proof_without_bootstrap_file(self):
        fresh = self.seed()
        self.state._reuse_gpu(fresh, self.output(), "/data/generations/new")
        self.cached = fresh
        self.cached["sourceFingerprint"] = "2" * 64  # New, unrelated character input.
        self.write_cached()
        self.audit_path.unlink()
        second = self.seed()
        server.PreviewState(self.engine)._reuse_gpu(second, self.output("second"), "/data/generations/second")
        self.assertEqual(second["gpuEffectsProvenance"]["originGeneration"], "origin")

    def test_changed_gpu_source_is_rejected(self):
        with patch.object(server, "gpu_dependency_hashes", return_value={"scripts/overlay.gd": "3" * 64}):
            with self.assertRaisesRegex(ValueError, "不能安全复用"):
                self.state._reuse_gpu(self.seed(), self.output(), "/data/generations/new")

    def test_changed_dependency_can_be_shown_as_verified_history_across_generations(self):
        changed = {"scripts/overlay.gd": "3" * 64}
        original_catalog = copy.deepcopy(self.cached["effects"])
        with patch.object(server, "gpu_dependency_hashes", return_value=changed):
            fresh = self.seed()
            self.state._reuse_gpu(fresh, self.output(), "/data/generations/new", allow_historical=True)
            status = fresh["gpuEffectsStatus"]
            self.assertEqual(status["state"], "historical")
            self.assertEqual(status["pendingEffects"], list(server.GPU_IDS))
            self.assertEqual(status["changedDependencies"], ["scripts/overlay.gd"])
            self.assertIn("历史样本", status["message"])
            proof = fresh["gpuEffectsProvenance"]
            self.assertEqual(proof["dependencyHashes"], self.deps)
            self.assertEqual(proof["dependencyFingerprint"], server._hash_sequence(self.deps))
            self.assertNotEqual(proof["dependencyFingerprint"], server._hash_sequence(changed))
            self.assertEqual(server._rebase(fresh["effects"], "/data/generations/new", self.prefix), original_catalog)
            self.cached = fresh
            self.cached["sourceFingerprint"] = "5" * 64
            self.write_cached()
            self.audit_path.unlink()
            second = self.seed()
            state = server.PreviewState(self.engine)
            state._reuse_gpu(second, self.output("second"), "/data/generations/second", allow_historical=True)
            self.assertEqual(second["gpuEffectsStatus"], status)
            self.assertEqual(second["gpuEffectsProvenance"]["sourceHashes"], proof["sourceHashes"])
            self.assertEqual(second["gpuEffectsProvenance"]["gpuCatalogHash"], proof["gpuCatalogHash"])
            self.cached = second
            self.cached["sourceFingerprint"] = "5" * 64
            self.write_cached()
            with patch.object(state, "fingerprint", return_value="5" * 64):
                actual = state.status()
            self.assertFalse(actual["stale"])
            self.assertEqual(actual["pendingGpuEffects"], list(server.GPU_IDS))
            self.assertEqual(actual["gpuEffectsStatus"]["state"], "historical")

    def test_historical_mode_never_accepts_damaged_pixels_catalog_or_proof(self):
        fresh = self.seed()
        self.state._reuse_gpu(fresh, self.output(), "/data/generations/new")
        self.cached = fresh
        for field in ("dependencyFingerprint", "gpuCatalogHash", "originSourceFingerprint"):
            with self.subTest(field=field):
                damaged = copy.deepcopy(fresh)
                damaged["gpuEffectsProvenance"][field] = "0" * 64
                self.cached = damaged
                self.write_cached()
                with patch.object(server, "gpu_dependency_hashes", return_value={"scripts/overlay.gd": "3" * 64}):
                    with self.assertRaises(ValueError):
                        self.state._reuse_gpu(self.seed(), self.output("bad-" + field), "/data/generations/bad", allow_historical=True)
        self.cached = fresh
        self.write_cached()
        (self.cache / "generations/new/textures/battle_hit_atlas.png").write_bytes(PNG + b"changed")
        with patch.object(server, "gpu_dependency_hashes", return_value={"scripts/overlay.gd": "3" * 64}):
            with self.assertRaisesRegex(ValueError, "不能安全复用"):
                self.state._reuse_gpu(self.seed(), self.output("bad-pixel"), "/data/generations/bad", allow_historical=True)

    def test_embedded_proof_requires_dependency_fingerprint_and_original_source_mapping(self):
        fresh = self.seed()
        self.state._reuse_gpu(fresh, self.output(), "/data/generations/new")
        for kind in ("missing-fingerprint", "wrong-source-mapping"):
            with self.subTest(kind=kind):
                self.cached = copy.deepcopy(fresh)
                proof = self.cached["gpuEffectsProvenance"]
                if kind == "missing-fingerprint":
                    proof.pop("dependencyFingerprint")
                else:
                    proof["dependencyHashes"] = {"scripts/overlay.gd": "3" * 64}
                    proof["dependencyFingerprint"] = server._hash_sequence(proof["dependencyHashes"])
                self.write_cached()
                with self.assertRaises(ValueError):
                    self.state._reuse_gpu(self.seed(), self.output(kind), "/data/generations/bad", allow_historical=True)

    def test_current_dependency_state_is_explicit_and_proof_keeps_original_fingerprint(self):
        fresh = self.seed()
        self.state._reuse_gpu(fresh, self.output(), "/data/generations/new", allow_historical=True)
        self.assertEqual(fresh["gpuEffectsStatus"]["state"], "current")
        self.assertEqual(fresh["gpuEffectsStatus"]["pendingEffects"], [])
        self.assertNotIn("warnings", fresh)

    @staticmethod
    def native_manifest(output, prefix):
        texture = output / "textures/native.png"
        texture.parent.mkdir(exist_ok=True)
        texture.write_bytes(PNG)
        clip_file = output / "clips/native/Attack.json"
        clip_file.parent.mkdir(parents=True)
        clip = {"id": "Attack", "duration": .1, "fps": 60, "loop": False,
                "frames": [{"draws": [{"type": "sprite", "texture": "native"}]}]}
        clip_file.write_text(json.dumps(clip), encoding="utf-8")
        info = {"id": "Attack", "url": prefix + "/clips/native/Attack.json", "frameCount": 1}
        manifest = {"sourceFingerprint": "5" * 64, "generatedAt": "2026-12-11T08:00:00Z",
                    "characters": [{"id": "char" + str(i), "clips": [copy.deepcopy(info)]} for i in range(8)],
                    "effects": [{"id": "native" + str(i), "clips": [copy.deepcopy(info)]} for i in range(3)],
                    "combos": [{"id": "combo" + str(i), "clips": [copy.deepcopy(info)]} for i in range(2)],
                    "textures": {"native": {"url": prefix + "/textures/native.png", "width": 1, "height": 1}},
                    "counts": {"clips": 13, "frames": 13, "textures": 1}}
        return manifest, clip, clip_file

    def test_build_publishes_current_characters_with_explicit_historical_gpu_state(self):
        calls = []
        budgets = []
        def fake_engine(arguments, log_path, timeout=180):
            calls.append(arguments)
            budgets.append(timeout)
            if "--output" in arguments:
                output = Path(arguments[arguments.index("--output") + 1])
                prefix = arguments[arguments.index("--url-prefix") + 1]
                manifest, _, _ = self.native_manifest(output, prefix)
                (output / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        logs = self.root / "logs"
        logs.mkdir()
        with patch.object(self.state, "_godot", side_effect=fake_engine), \
                patch.object(self.state, "fingerprint", return_value="5" * 64), \
                patch.object(server, "gpu_dependency_hashes", return_value={"scripts/overlay.gd": "3" * 64}), \
                patch.object(server.tempfile, "mkdtemp", return_value=str(logs)), \
                contextlib.redirect_stdout(io.StringIO()):
            self.state._build()
        published = server._read_json(self.cache / "manifest.json")
        self.assertIsNone(self.state.error)
        self.assertFalse(self.state.building)
        self.assertEqual(published["sourceFingerprint"], "5" * 64)
        self.assertEqual(published["gpuEffectsStatus"]["state"], "historical")
        self.assertIn("历史样本", self.state.stage)
        self.assertEqual(len(published["characters"]), 8)
        self.assertEqual(len(published["effects"]), 8)
        self.assertEqual(len(calls), 2)
        self.assertEqual(budgets, [180, server.CHARACTER_EXPORT_TIMEOUT_SECONDS])
        self.assertTrue(all("--headless" in args for args in calls))

    def test_direction_variants_receive_the_same_publication_checks_as_base_frames(self):
        output = self.output()
        prefix = "/data/generations/new"
        manifest, clip, path = self.native_manifest(output, prefix)
        self.state._reuse_gpu(manifest, output, prefix)
        directions = ("right", "up_right", "up", "up_left", "left", "down_left", "down", "down_right")
        clip["attackDirections"] = {"mode": "sampled", "bounds": [-1, -1, 1, 1],
                                    "variants": {key: {"bounds": [-1, -1, 1, 1], "frames": copy.deepcopy(clip["frames"])} for key in directions}}
        def validate(data):
            path.write_text(json.dumps(data), encoding="utf-8")
            self.state._validate(manifest, output, prefix)
        validate(clip)
        for kind in ("missing", "count", "texture", "geometry", "bounds"):
            with self.subTest(kind=kind):
                damaged = copy.deepcopy(clip)
                variants = damaged["attackDirections"]["variants"]
                if kind == "missing":
                    variants.pop("up")
                elif kind == "count":
                    variants["up"]["frames"] = []
                elif kind == "texture":
                    variants["up"]["frames"][0]["draws"][0]["texture"] = "unknown"
                elif kind == "geometry":
                    variants["up"]["frames"][0]["draws"][0]["geometryId"] = "missing"
                else:
                    variants["up"]["bounds"] = [0, 0, float("nan"), 1]
                with self.assertRaises(ValueError):
                    validate(damaged)

    def test_changed_gpu_artifact_is_rejected(self):
        (self.origin / "textures/battle_hit_atlas.png").write_bytes(PNG + b"changed")
        with self.assertRaisesRegex(ValueError, "审计"):
            self.state._reuse_gpu(self.seed(), self.output(), "/data/generations/new")

    def test_forged_historical_source_list_is_rejected(self):
        self.audit["sourceHashes"] = {"scripts/overlay.gd": "4" * 64}
        self.audit_path.write_text(json.dumps(self.audit), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "审计"):
            self.state._reuse_gpu(self.seed(), self.output(), "/data/generations/new")

    def test_non_headless_engine_call_is_never_started(self):
        with patch.object(server.subprocess, "run") as run:
            with self.assertRaisesRegex(RuntimeError, "仅允许无窗口"):
                self.state._godot(["--script", "render_effects.gd"], self.root / "log")
            run.assert_not_called()

    def test_failed_build_keeps_published_manifest_and_only_calls_headless(self):
        before = (self.cache / "manifest.json").read_bytes()
        calls = []

        def fake_engine(arguments, log_path, timeout=180):
            calls.append(arguments)
            if "--output" in arguments:
                output = Path(arguments[arguments.index("--output") + 1])
                (output / "manifest.json").write_text(json.dumps(self.seed()), encoding="utf-8")

        logs = self.root / "logs"
        logs.mkdir()
        with patch.object(self.state, "_godot", side_effect=fake_engine), \
                patch.object(self.state, "fingerprint", return_value="5" * 64), \
                patch.object(self.state, "_validate", side_effect=ValueError("expected validation failure")), \
                patch.object(server.tempfile, "mkdtemp", return_value=str(logs)), \
                contextlib.redirect_stderr(io.StringIO()):
            self.state._build()
        self.assertEqual(before, (self.cache / "manifest.json").read_bytes())
        self.assertIn("expected validation failure", self.state.error)
        self.assertEqual(len(calls), 2)
        self.assertTrue(all("--headless" in c for c in calls))
        self.assertFalse(any("res://tools/character_preview/render_effects.gd" in c for c in calls))

    def test_fingerprint_tracks_fixture_and_reference_content(self):
        project = self.root / "project"
        tool = project / "tools/character_preview"
        tool.mkdir(parents=True)
        for file in [project / "project.godot", tool / "export.gd", tool / "render_effects.gd", tool / "direction_model.gd", tool / "server.py"]:
            file.write_text("initial", encoding="utf-8")
        fixture = tool / "fixtures/hero.tscn"
        fixture.parent.mkdir()
        fixture.write_text("old", encoding="utf-8")
        reference = tool / "references/source.gif"
        reference.parent.mkdir()
        reference.write_bytes(b"old")
        with patch.object(server, "PROJECT", project), patch.object(server, "TOOL", tool):
            a = self.state.fingerprint(force=True)
            fixture.write_text("new", encoding="utf-8")
            b = self.state.fingerprint(force=True)
            reference.write_bytes(b"new")
            c = self.state.fingerprint(force=True)
            (tool / "direction_model.gd").write_text("changed continuous debug model", encoding="utf-8")
            d = self.state.fingerprint(force=True)
            demo = project / server.TERRAIN_DEMO[0]
            demo.parent.mkdir()
            demo.write_text("unrelated", encoding="utf-8")
            self.assertEqual(d, self.state.fingerprint(force=True))
            fixture.write_text("res://" + server.TERRAIN_DEMO[0], encoding="utf-8")
            linked = self.state.fingerprint(force=True)
            demo.write_text("linked", encoding="utf-8")
            self.assertNotEqual(linked, self.state.fingerprint(force=True))
        self.assertNotEqual(a, b)
        self.assertNotEqual(b, c)
        self.assertNotEqual(c, d)


if __name__ == "__main__":
    unittest.main()
