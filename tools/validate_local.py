"""Run the Battle Kick CI test suite locally, in an isolated project copy."""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT_ERRORS = r"SCRIPT ERROR|Parse Error"
REGRESSION_OK = r"^[1-9][0-9]* tests, 0 failures\b"


class ValidationError(RuntimeError):
    pass


def pinned_version(root):
    workflow = (root / ".github/workflows/validate.yml").read_text(encoding="utf-8")
    match = re.search(r'GODOT_VERSION:\s*"([0-9.]+)"', workflow)
    if not match:
        raise ValidationError("Cannot read the pinned Godot version from CI.")
    return match.group(1)


def resolve_godot(value):
    executable = shutil.which(value) or (str(Path(value).resolve()) if Path(value).is_file() else None)
    if not executable:
        raise ValidationError("Godot not found. Pass --godot PATH or set GODOT_EXE.")
    return str(Path(executable).resolve())


def prepare_project(root, destination, identity):
    shutil.copytree(root, destination, ignore=shutil.ignore_patterns(
        ".git", ".godot", ".local", "build", "__pycache__", "*.pyc"))
    config = destination / "project.godot"
    text = config.read_text(encoding="utf-8")
    if "[application]" not in text or not re.fullmatch(r"[a-f0-9]{32}", identity):
        raise ValidationError("Cannot safely isolate the validation project's data.")
    text = re.sub(r"(?m)^config/(?:use_custom_user_dir|custom_user_dir_name)\s*=.*\n?", "", text)
    text = text.replace("[application]", '[application]\nconfig/use_custom_user_dir=true\n'
                        f'config/custom_user_dir_name="BattleKickValidation-{identity}"', 1)
    config.write_text(text, encoding="utf-8")


def run_step(name, command, cwd, env, logs, expected=None, reject=None, timeout=1200):
    path = logs / (name + ".log")
    print(f"[RUN] {name}", flush=True)
    try:
        with path.open("wb") as output:
            result = subprocess.run(command, cwd=cwd, env=env, stdout=output,
                                    stderr=subprocess.STDOUT, timeout=timeout, check=False)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValidationError(f"{name}: {error}; log: {path}") from error
    text = path.read_text(encoding="utf-8", errors="replace")
    if result.returncode or (reject and re.search(reject, text)) or (expected and not re.search(expected, text, re.M)):
        print(text[-4000:], file=sys.stderr)
        raise ValidationError(f"{name}: validation failed (exit {result.returncode}); log: {path}")
    print(f"[OK] {name}", flush=True)
    return text


def validate(root, executable, quick=False):
    identity = uuid.uuid4().hex
    logs = root / ".local" / "validation" / identity
    logs.mkdir(parents=True)
    print(f"Logs: {logs}", flush=True)
    version = pinned_version(root)
    with tempfile.TemporaryDirectory(prefix="battlekick-validation-") as temporary:
        sandbox = Path(temporary)
        profile = sandbox / "profile"
        profile.mkdir()
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            env[key] = str(profile)
        run_step("version", [executable, "--version"], sandbox, env, logs,
                 expected=r"^" + re.escape(version) + r"(?:\.stable\b|\s|$)", timeout=30)
        project = sandbox / "project"
        prepare_project(root, project, identity)
        godot = [executable, "--headless", "--path", str(project)]
        run_step("import", godot + ["--import"], project, env, logs, reject=SCRIPT_ERRORS)
        run_step("python-tests", [sys.executable, "-m", "unittest", "discover", "-s", "tests/tools", "-p", "test_*.py", "-v"], project, env, logs)
        run_step("regression", godot + ["--script", "res://tests/run_tests.gd"], project, env, logs, REGRESSION_OK, SCRIPT_ERRORS)
        if not quick:
            for name, duration, mode, count in [("match-soak", "120", "stability", 12), ("match-balance", "60", "balance", 8), ("match-tactics", "45", "tactics", 40)]:
                run_step(name, godot + ["--script", "res://tools/run_match_soak.gd", "--", str(logs / (name + ".json")), duration, mode],
                         project, env, logs, f"^SOAK SUMMARY: {count} cases, 0 failures\\b", SCRIPT_ERRORS)
    print("PASS: local test suite (no platform export performed).", flush=True)
    return logs


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_EXE", "godot"), help="Path to the pinned Godot editor executable")
    parser.add_argument("--quick", action="store_true", help="Skip extended stability, balance and tactics matrices")
    args = parser.parse_args(argv)
    try:
        validate(ROOT, resolve_godot(args.godot), args.quick)
        return 0
    except (ValidationError, OSError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
