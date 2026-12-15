import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("validate_local", ROOT / "tools/validate_local.py")
validation = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validation)


class LocalValidationTests(unittest.TestCase):
    def test_project_copy_isolates_data_and_never_edits_original(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "source"
            root.mkdir()
            original = '[application]\nconfig/name="Battle Kick"\nconfig/use_custom_user_dir=false\nconfig/custom_user_dir_name="existing"\n'
            (root / "project.godot").write_text(original, encoding="utf-8")
            for name in (".git", ".godot", ".local", "build"):
                (root / name).mkdir()
                (root / name / "keep.txt").write_text("original")
            copy = Path(directory) / "copy"
            validation.prepare_project(root, copy, "a" * 32)
            text = (copy / "project.godot").read_text(encoding="utf-8")
            self.assertIn('config/custom_user_dir_name="BattleKickValidation-' + "a" * 32 + '"', text)
            self.assertIn("config/use_custom_user_dir=true", text)
            self.assertNotIn('"existing"', text)
            self.assertEqual((root / "project.godot").read_text(encoding="utf-8"), original)
            for name in (".git", ".godot", ".local", "build"):
                self.assertFalse((copy / name).exists())
                self.assertTrue((root / name / "keep.txt").exists())

    def test_run_step_requires_success_summary_and_no_script_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            def run(name, output, code=0):
                return validation.run_step(name, [sys.executable, "-c", f"print({output!r}); raise SystemExit({code})"], folder, os.environ.copy(), folder, validation.REGRESSION_OK, validation.SCRIPT_ERRORS, timeout=10)
            self.assertIn("2 tests, 0 failures", run("success", "2 tests, 0 failures"))
            for name, output, code in [("exit", "2 tests, 0 failures", 1), ("empty", "0 tests, 0 failures", 0), ("missing", "done", 0), ("parse", "SCRIPT ERROR\n2 tests, 0 failures", 0), ("failed", "2 tests, 1 failures", 0)]:
                with self.subTest(name=name), self.assertRaises(validation.ValidationError):
                    run(name, output, code)
                self.assertTrue((folder / (name + ".log")).exists())

    def test_version_is_read_from_workflow_and_missing_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            workflow = root / ".github/workflows/validate.yml"
            workflow.parent.mkdir(parents=True)
            workflow.write_text('env:\n  GODOT_VERSION: "4.7.2"\n', encoding="utf-8")
            self.assertEqual(validation.pinned_version(root), "4.7.2")
            workflow.write_text("env: {}\n", encoding="utf-8")
            with self.assertRaises(validation.ValidationError):
                validation.pinned_version(root)

    def test_resolve_existing_executable_and_missing(self):
        self.assertEqual(validation.resolve_godot(sys.executable), str(Path(sys.executable).resolve()))
        with self.assertRaises(validation.ValidationError):
            validation.resolve_godot("nonexistent-battlekick-godot-999999")
