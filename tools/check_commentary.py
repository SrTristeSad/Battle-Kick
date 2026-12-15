#!/usr/bin/env python3
"""Check the optional offline voice pack; requires only Python's standard library."""
import argparse
import csv
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "docs/commentary_pt_br.csv"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--strict", action="store_true", help="fail if recordings are missing")
    args = parser.parse_args()
    with MANIFEST.open(encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle, delimiter=";"))
    present, missing, invalid = 0, [], []
    seen = set()
    for row in rows:
        name = row["arquivo_ogg"]
        if name in seen:
            invalid.append("duplicate: " + name)
            continue
        seen.add(name)
        path = ROOT / name
        if not path.is_file():
            missing.append(name)
            continue
        with path.open("rb") as handle:
            header = handle.read(4096)
        if not header.startswith(b"OggS") or b"\x01vorbis" not in header:
            invalid.append("not Ogg Vorbis: " + name)
            continue
        present += 1
    print(f"{present}/{len(rows)} valid recordings; {len(missing)} missing; {len(invalid)} invalid")
    for item in invalid:
        print(item)
    if args.strict:
        for item in missing:
            print("missing:", item)
    return int(bool(invalid or (args.strict and missing)))


if __name__ == "__main__":
    raise SystemExit(main())
