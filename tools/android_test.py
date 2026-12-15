#!/usr/bin/env python3
"""Install/start the Battle Kick debug APK or collect app-only diagnostics.

Requires Android platform-tools (adb). Never uninstalls an app, clears
settings, resets logcat, modifies debug flags, or taps hard-coded positions.
"""
import argparse
import shutil
import subprocess
from pathlib import Path

import alpha_build_info

PACKAGE = "io.github.srtristesad.battlekick"
ROOT = Path(__file__).resolve().parents[1]


def connected_devices(output):
    result = []
    for line in output.splitlines():
        parts = line.strip().split()
        if len(parts) >= 2 and parts[1] == "device":
            result.append(parts[0])
    return result


def choose_serial(devices, requested=None):
    if requested:
        if requested not in devices:
            raise ValueError("Dispositivo escolhido não está conectado e autorizado.")
        return requested
    if len(devices) != 1:
        raise ValueError("Conecte um dispositivo autorizado ou use --serial. Disponíveis: " + ", ".join(devices))
    return devices[0]


def adb_command(adb, serial, *args):
    return [str(adb), "-s", serial, *map(str, args)]


def validate_apk(apk, require_manifest=False):
    apk = Path(apk).resolve()
    if not apk.is_file() or apk.suffix.lower() != ".apk":
        raise ValueError("APK não encontrado: " + str(apk))
    manifest = apk.parent / "BUILD-INFO.json"
    checksums = apk.parent / "SHA256SUMS.txt"
    if require_manifest or manifest.exists() or checksums.exists():
        try:
            info = alpha_build_info.verify_info(apk.parent)
            if info["platform"] != "android" or apk.name != info["binary"]:
                raise ValueError("APK não corresponde ao pacote Android.")
        except (OSError, ValueError, KeyError, TypeError) as exc:
            raise ValueError("Pacote incompleto ou corrompido; extraia novamente o ZIP original.") from exc
    return apk


def installation_error(output):
    if any(code in output for code in ("INSTALL_FAILED_UPDATE_INCOMPATIBLE", "INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES")):
        return "Assinatura incompatível. Preserve o aplicativo e os dados; use um APK com a mesma assinatura."
    if "INSTALL_FAILED_VERSION_DOWNGRADE" in output:
        return "Versão anterior à instalada. Use uma atualização compatível; não desinstale nem force downgrade."
    if "INSTALL_FAILED_INSUFFICIENT_STORAGE" in output:
        return "Espaço insuficiente. Libere espaço sem apagar os dados do jogo e tente novamente."
    return "Instalação não confirmada: " + output.strip()


def locate_adb():
    path = shutil.which("adb")
    if path:
        return path
    local = Path(__file__).resolve().parent / "adb.exe"
    if local.is_file():
        return str(local)
    raise ValueError("Instale Android SDK Platform-Tools e coloque adb no PATH.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial")
    parser.add_argument("--apk", type=Path, help="APK já compilado; atualização preserva os dados")
    parser.add_argument("--require-manifest", action="store_true", help="Exigir e verificar os metadados do pacote antes da instalação")
    parser.add_argument("--launch", action="store_true", help="Abrir o jogo instalado")
    parser.add_argument("--log", type=Path, help="Salvar apenas log do processo em execução")
    args = parser.parse_args()
    if not (args.apk or args.launch or args.log):
        parser.error("Escolha --apk, --launch ou --log")
    try:
        apk = validate_apk(args.apk, args.require_manifest) if args.apk else None
        adb = locate_adb()
        result = subprocess.run([adb, "devices"], check=True, capture_output=True, text=True, timeout=15)
        serial = choose_serial(connected_devices(result.stdout), args.serial)
        def execute(*cmd, capture=False, timeout=30):
            return subprocess.run(adb_command(adb, serial, *cmd), check=True, capture_output=capture, text=True, timeout=timeout)
        if apk:
            try:
                result = execute("install", "-r", apk, capture=True, timeout=180)
            except subprocess.CalledProcessError as exc:
                raise ValueError(installation_error((exc.stdout or "") + "\n" + (exc.stderr or ""))) from exc
            if "Success" not in result.stdout:
                raise ValueError(installation_error(result.stdout + "\n" + result.stderr))
            print("APK instalado/atualizado sem limpar dados.")
        if args.launch or args.apk:
            execute("shell", "monkey", "-p", PACKAGE, "-c", "android.intent.category.LAUNCHER", "1")
        if args.log:
            result = execute("shell", "pidof", PACKAGE, capture=True)
            ids = result.stdout.strip().split()
            if not ids or not ids[0].isdigit():
                raise ValueError("Abra o jogo antes de coletar o log.")
            output = execute("logcat", "-d", "--pid=" + ids[0], "-t", "3000", capture=True, timeout=30)
            args.log.parent.mkdir(parents=True, exist_ok=True)
            args.log.write_text(output.stdout, encoding="utf-8")
            print("Log salvo em", args.log)
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        print("Teste interrompido:", exc)
        print("Nenhum aplicativo foi desinstalado e nenhum dado foi apagado.")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
