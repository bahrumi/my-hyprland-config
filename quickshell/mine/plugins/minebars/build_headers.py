"""Prepara os headers da ABI da sessao so no diretorio temporario da compilacao."""
import json
from pathlib import Path
import re
import subprocess
import sys

PACKAGES = {
    "buildAquamarine": "aquamarine", "buildHyprutils": "hyprutils",
    "buildHyprgraphics": "hyprgraphics", "buildHyprcursor": "hyprcursor",
    "buildHyprlang": "hyprlang",
}


def compositor_headers(version, cache, dest):
    header = "usr/include/hyprland/src/version.h"
    def matches(text):
        macros = dict(re.findall(r'^#define\s+(\w+)\s+"([^"]+)"', text, re.M))
        return macros.get("GIT_COMMIT_HASH") == version["commit"] and all(
            macros.get(package.upper() + "_VERSION", "").rsplit(".", 1)[0] == version[key].rsplit(".", 1)[0]
            for key, package in PACKAGES.items()
        )
    if matches(Path("/", header).read_text()):
        return
    for archive in sorted(cache.glob(f"hyprland-{version['version']}-*-*.pkg.tar.zst"), reverse=True):
        text = subprocess.check_output(["bsdtar", "-xOf", archive, header], text=True)
        if matches(text):
            subprocess.run(["bsdtar", "-xf", archive, "-C", dest, "usr/include/hyprland"], check=True)
            return
    raise FileNotFoundError("Faltam os cabeçalhos do Hyprland correspondentes à ABI da sessão")


def prepare(build, version):
    include = build / "compat"
    include.mkdir()
    cache = Path("/var/cache/pacman/pkg")
    compositor_headers(version, cache, include)
    for key, package in PACKAGES.items():
        wanted = version[key]
        installed = subprocess.check_output(["pkg-config", "--modversion", package], text=True).strip()
        if installed.rsplit(".", 1)[0] == wanted.rsplit(".", 1)[0]:
            continue
        if not re.fullmatch(r"[0-9]+(?:\.[0-9]+)+", wanted):
            raise ValueError(f"Versão desconhecida de {package}: {wanted}")
        archives = sorted(cache.glob(f"{package}-{wanted}-*-*.pkg.tar.zst"), key=lambda p: p.stat().st_mtime)
        if not archives:
            raise FileNotFoundError(f"Faltam os cabeçalhos de {package} {wanted} no cache do pacman")
        subprocess.run(["bsdtar", "-xf", archives[-1], "-C", include, "usr/include"], check=True)


if __name__ == "__main__":
    prepare(Path(sys.argv[1]), json.load(sys.stdin))
