#!/usr/bin/env python3
"""Write and verify an alpha package's identity and binary checksum.

No network, credentials, device data or signing keys are read.
"""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = {"windows": "BattleKick.exe", "android": "BattleKick.apk"}
PACKAGE = "io.github.srtristesad.battlekick"


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def version_info(project, presets):
    match = re.search(r'^config/version="([^"]+)"$', project, re.M)
    name = re.search(r'^version/name="([^"]+)"$', presets, re.M)
    code = re.search(r"^version/code=(\d+)$", presets, re.M)
    package = re.search(r'^package/unique_name="([^"]+)"$', presets, re.M)
    if not (match and name and code and package):
        raise ValueError("Incomplete release metadata")
    if match[1] != name[1] or package[1] != PACKAGE or int(code[1]) < 1:
        raise ValueError("Project version, APK version or package identifier mismatch")
    if not re.fullmatch(r"\d+\.\d+\.\d+-alpha\.\d+", match[1]):
        raise ValueError("Expected explicit alpha version")
    return match[1], int(code[1])


def create_info(folder, platform, commit):
    folder = Path(folder)
    binary = folder / FILES[platform]
    if not binary.is_file() or binary.stat().st_size == 0:
        raise ValueError("Missing binary: " + str(binary))
    if not re.fullmatch(r"[a-fA-F0-9]{40}", commit):
        raise ValueError("Expected full Git commit SHA")
    version, code = version_info((ROOT / "project.godot").read_text(encoding="utf-8"),
                                 (ROOT / "export_presets.cfg").read_text(encoding="utf-8"))
    info = {"game": "Battle Kick", "version": version, "source_commit": commit.lower(),
            "platform": platform, "architecture": "x86_64" if platform == "windows" else "arm64-v8a",
            "binary": binary.name, "bytes": binary.stat().st_size, "sha256": sha256(binary),
            "channel": "alpha", "voice_pack": "optional_not_bundled"}
    if platform == "android":
        info.update(package_id=PACKAGE, version_code=code, signing="debug_only")
    else:
        info.update(signing="unsigned")
    (folder / "BUILD-INFO.json").write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (folder / "SHA256SUMS.txt").write_text(info["sha256"] + "  " + binary.name + "\n", encoding="utf-8")
    return info


def verify_info(folder):
    folder = Path(folder)
    info = json.loads((folder / "BUILD-INFO.json").read_text(encoding="utf-8"))
    platform = info["platform"]
    if platform not in FILES or info["binary"] != FILES[platform]:
        raise ValueError("Unexpected package filename")
    binary = folder / FILES[platform]
    if binary.stat().st_size != info["bytes"] or sha256(binary) != info["sha256"]:
        raise ValueError("Binary differs from BUILD-INFO.json")
    expected = info["sha256"] + "  " + binary.name
    if (folder / "SHA256SUMS.txt").read_text(encoding="utf-8").strip() != expected:
        raise ValueError("Checksum listing differs from manifest")
    return info


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--platform", choices=FILES)
    parser.add_argument("--commit", default=os.environ.get("GITHUB_SHA", ""))
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    if not args.verify and not args.platform:
        parser.error("--platform is required when creating metadata")
    info = verify_info(args.folder) if args.verify else create_info(args.folder, args.platform, args.commit)
    print(json.dumps(info, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
