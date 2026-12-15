#!/usr/bin/env python3
"""Prepare local Ogg Vorbis recordings; paid synthesis is opt-in only."""
import argparse
import csv
import json
import os
import re
import shutil
import subprocess
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "docs/commentary_pt_br.csv"
PREFIX = PurePosixPath("assets/commentary/pt_br")
RAW = ROOT / ".local/commentary_raw"
ROLES = ("narrador", "comentarista")
MODES = ("fut_fight", "gozinho")


def read_manifest(path=MANIFEST):
    with Path(path).open(encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle, delimiter=";"))
    seen = set()
    for row in rows:
        if row["modo"] not in MODES or row["voz"] not in ROLES:
            raise ValueError("Modo ou voz inválidos")
        if not re.fullmatch(r"[a-z_]+_[0-9]{2}", row["id"]):
            raise ValueError("ID inválido: " + row["id"])
        expected = PREFIX / row["modo"] / row["voz"] / (row["id"] + ".ogg")
        if row["arquivo_ogg"] != str(expected) or expected in seen or not row["texto"].strip():
            raise ValueError("Caminho duplicado, inválido ou fala vazia: " + str(expected))
        seen.add(expected)
    return rows


def relative_clip(row):
    return Path(row["modo"]) / row["voz"] / row["id"]


def source_file(root, row):
    stem = Path(root) / relative_clip(row)
    choices = [stem.with_suffix(ext) for ext in (".wav", ".mp3", ".ogg") if stem.with_suffix(ext).is_file()]
    if len(choices) > 1:
        raise ValueError("Mais de uma gravação para " + str(stem))
    return choices[0] if choices else None


def valid_ogg(path):
    if not path.is_file():
        return False
    with path.open("rb") as handle:
        header = handle.read(4096)
    return header.startswith(b"OggS") and b"\x01vorbis" in header


def normalize(src, dest, ffmpeg):
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as td:
        tmp = Path(td) / "normalized.ogg"
        subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-y", "-i", str(src),
                        "-vn", "-af", "highpass=f=75,loudnorm=I=-16:TP=-1.5:LRA=7",
                        "-ac", "1", "-ar", "32000", "-c:a", "libvorbis", "-q:a", "3", str(tmp)], check=True)
        if not valid_ogg(tmp):
            raise ValueError("Conversão não produziu Ogg Vorbis")
        os.replace(tmp, dest)


def draft_record(row, dest, espeak):
    dramatic = row["emocao"] in ("explosivo", "urgente", "empolgado", "tenso")
    narrator = row["voz"] == "narrador"
    voice = "pt-br+m3" if narrator else "pt-br+m1"
    rate = 183 if dramatic else (172 if narrator else 163)
    pitch = 48 if narrator else 39
    subprocess.run([espeak, "-v", voice, "-s", str(rate), "-p", str(pitch), "-b", "1",
                    "-w", str(dest), "--stdin"], input=row["texto"].encode("utf-8"), check=True)


def eleven_record(row, dest, config, api_key):
    key = row["modo"] + "/" + row["voz"]
    voice = config.get("voices", {}).get(key, "")
    if not isinstance(voice, str) or not re.fullmatch(r"[A-Za-z0-9_-]{4,128}", voice):
        raise ValueError("Escolha um ID de voz autorizado para " + key)
    body = {"text": row["texto"], "model_id": config.get("model_id", "eleven_multilingual_v2")}
    if config.get("voice_settings"):
        body["voice_settings"] = config["voice_settings"]
    url = "https://api.elevenlabs.io/v1/text-to-speech/" + urllib.parse.quote(voice, safe="") + "?output_format=mp3_44100_128"
    req = urllib.request.Request(url, data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
                                 headers={"xi-api-key": api_key, "Content-Type": "application/json", "Accept": "audio/mpeg"}, method="POST")
    # No retry on timeout or HTTP errors: a retry can consume credits again.
    try:
        with urllib.request.urlopen(req, timeout=90) as response:
            payload = response.read(8 * 1024 * 1024 + 1)
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"ElevenLabs HTTP {exc.code}; lote interrompido sem nova tentativa") from None
    if not payload or len(payload) > 8 * 1024 * 1024:
        raise ValueError("Resposta de áudio vazia ou grande demais")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as td:
        temp = Path(td) / "voice.mp3"
        temp.write_bytes(payload)
        os.replace(temp, dest)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--source", type=Path, help="Pasta com gravações originais")
    source.add_argument("--draft", action="store_true", help="Prévia local com eSpeak NG")
    source.add_argument("--elevenlabs", action="store_true", help="Síntese via API paga opcional")
    parser.add_argument("--voice-config", type=Path)
    parser.add_argument("--allow-paid", action="store_true")
    parser.add_argument("--output-root", type=Path)
    parser.add_argument("--mode", choices=MODES)
    parser.add_argument("--role", choices=ROLES)
    parser.add_argument("--limit", type=int)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--overwrite", action="store_true")
    args = parser.parse_args(argv)
    if args.limit is not None and args.limit < 1:
        parser.error("--limit deve ser positivo")
    root = args.output_root or (ROOT / "build/commentary-preview" if args.draft else ROOT)
    rows = [row for row in read_manifest() if (not args.mode or row["modo"] == args.mode)
            and (not args.role or row["voz"] == args.role)]
    jobs = [(row, root / row["arquivo_ogg"]) for row in rows]
    jobs = [(row, dest) for row, dest in jobs if args.overwrite or not valid_ogg(dest)]
    if args.limit is not None:
        jobs = jobs[:args.limit]
    print(f"{len(jobs)} gravações a preparar; {sum(len(row['texto']) for row, _ in jobs)} caracteres.")
    if args.dry_run:
        for row, dest in jobs:
            print(row["id"], "->", dest)
        return 0
    if not jobs:
        return 0
    if args.elevenlabs and (not args.allow_paid or args.voice_config is None):
        parser.error("A API exige --voice-config e --allow-paid explícitos")
    ffmpeg = shutil.which("ffmpeg")
    espeak = shutil.which("espeak-ng") if args.draft else None
    if not ffmpeg or (args.draft and not espeak):
        parser.error("Instale FFmpeg e, para prévia local, eSpeak NG")
    config = {}
    api_key = ""
    if args.elevenlabs:
        config = json.loads(args.voice_config.read_text(encoding="utf-8"))
        api_key = os.getenv("ELEVENLABS_API_KEY", "")
        if not api_key:
            parser.error("Defina ELEVENLABS_API_KEY no ambiente")
        for row, _ in jobs:
            voice = config.get("voices", {}).get(row["modo"] + "/" + row["voz"], "")
            if not isinstance(voice, str) or not re.fullmatch(r"[A-Za-z0-9_-]{4,128}", voice):
                parser.error("Configure todos os IDs de voz do lote")
    missing = []
    for index, (row, dest) in enumerate(jobs, 1):
        print(f"[{index}/{len(jobs)}] {row['modo']}/{row['voz']}/{row['id']}", flush=True)
        with tempfile.TemporaryDirectory() as td:
            if args.source:
                src = source_file(args.source, row)
                if src is None:
                    missing.append(str(relative_clip(row)))
                    continue
            elif args.draft:
                src = Path(td) / "draft.wav"
                draft_record(row, src, espeak)
            else:
                # Keep raw paid output for future conversion attempts. A change
                # of voice/text/model gets a separate cache key.
                import hashlib
                identity = json.dumps([config, row["texto"]], sort_keys=True, ensure_ascii=False)
                digest = hashlib.sha256(identity.encode("utf-8")).hexdigest()[:16]
                src = RAW / relative_clip(row).parent / (row["id"] + "-" + digest + ".mp3")
                if not src.is_file():
                    eleven_record(row, src, config, api_key)
            normalize(src, dest, ffmpeg)
    if missing:
        print("Gravações faltantes:", *missing, sep="\n")
    return int(bool(missing))


if __name__ == "__main__":
    raise SystemExit(main())
