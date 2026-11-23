#!/usr/bin/env python3
"""Posicao automatica e brilho dos widgets da area de trabalho a partir do wallpaper.

Uso: desk_place.py <wallpaper> <telaW> <telaH> <json>
json = { "area": [x, y, w, h], "grid": { "x", "y", "sx", "sy", "cols", "rows" },
         "widgets": [{ "id", "x", "y", "w", "h", "cs", "rs", "mode": "free" | "calm" | "busy" }] }
Saida (stdout, JSON): { id: { "fx", "fy", "lum" } }
  - calm/busy: fx, fy (coluna e linha como fracao das livres, igual ao DeskState) da celula da grade com menos/mais
    detalhe (bordas) que nao cruza outro widget
  - lum: brilho medio (0..1) do wallpaper embaixo do widget (para escolher texto claro ou escuro)
O wallpaper e recortado como na tela (preenche cortando, PreserveAspectCrop) e reduzido para ficar rapido.
"""
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile

from PIL import Image, ImageFilter, ImageOps, ImageStat


def wallpaper_gray(path, size):
    # Cada slot guarda uma amostra sem perdas. Reposicionar widgets reutiliza o mesmo recorte.
    stat = os.stat(path)
    key = json.dumps([os.path.abspath(path), stat.st_ino, stat.st_size, stat.st_mtime_ns, size]).encode() + b"\n"
    slot = hashlib.sha256(os.fsencode(os.path.abspath(path))).digest()[0] % 64
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "quickshell-mine" / "luminance"
    target = cache / str(slot)
    length = size[0] * size[1]
    try:
        with target.open("rb") as f:
            if f.readline(len(key) + 1) == key:
                data = f.read(length + 1)
                if len(data) == length:
                    return Image.frombytes("L", size, data)
    except OSError:
        pass

    with Image.open(path) as original:
        img = original if original.mode == "RGB" else original.convert("RGB")
        gray = ImageOps.grayscale(ImageOps.fit(img, size, Image.Resampling.BILINEAR))
    try:
        cache.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=cache) as tmp:
            staged = Path(tmp) / "gray"
            staged.write_bytes(key + gray.tobytes())
            os.replace(staged, target)
    except OSError:
        pass  # cache indisponivel: a medicao continua valendo
    return gray


def main():
    path, sw, sh, spec = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), json.loads(sys.argv[4])
    k = 8  # 1 pixel reduzido = k pixels da tela
    gw, gh = max(8, sw // k), max(8, sh // k)
    gray = wallpaper_gray(path, (gw, gh))
    ws = spec["widgets"]
    automatic = [wd for wd in ws if wd.get("mode") in ("calm", "busy")]

    def integral(vals):
        I = [[0.0] * (gw + 1) for _ in range(gh + 1)]
        for y in range(gh):
            row = 0.0
            for x in range(gw):
                row += vals[y * gw + x]
                I[y + 1][x + 1] = I[y][x + 1] + row
        return I

    if automatic:
        edges = gray.filter(ImageFilter.FIND_EDGES)
        pixels = edges.get_flattened_data() if hasattr(edges, "get_flattened_data") else edges.getdata()
        IE = integral(pixels)

    def box(I, x, y, w, h):
        x0, y0 = max(0, min(gw, x)), max(0, min(gh, y))
        x1, y1 = max(0, min(gw, x + w)), max(0, min(gh, y + h))
        a = max(1, (x1 - x0) * (y1 - y0))
        return (I[y1][x1] - I[y0][x1] - I[y1][x0] + I[y0][x0]) / a

    g = spec["grid"]
    out, taken = {}, []
    # widgets livres ocupam o lugar deles; os automaticos procuram uma celula livre depois (os maiores primeiro)
    for wd in ws:
        if wd.get("mode", "free") == "free":
            taken.append((wd["x"] / k, wd["y"] / k, wd["w"] / k, wd["h"] / k))
    for wd in sorted(automatic, key=lambda w: -w["w"] * w["h"]):
        w, h = wd["w"] / k, wd["h"] / k
        fc, fr = max(0, g["cols"] - wd["cs"]), max(0, g["rows"] - wd["rs"])
        best, bi, bj = None, 0, 0
        for j in range(fr + 1):
            for i in range(fc + 1):
                x, y = (g["x"] + i * g["sx"]) / k, (g["y"] + j * g["sy"]) / k
                hit = any(x < tx + tw - 0.1 and tx < x + w - 0.1 and y < ty + th - 0.1 and ty < y + h - 0.1 for tx, ty, tw, th in taken)
                if not hit:
                    e = box(IE, int(x), int(y), int(w), int(h))
                    score = e if wd["mode"] == "calm" else -e
                    if best is None or score < best:
                        best, bi, bj = score, i, j
        x, y = g["x"] + bi * g["sx"], g["y"] + bj * g["sy"]
        taken.append((x / k, y / k, w, h))
        out[wd["id"]] = {"fx": bi / fc if fc else 0, "fy": bj / fr if fr else 0, "x": x, "y": y}
    for wd in ws:
        r = out.get(wd["id"])
        x, y = (r["x"], r["y"]) if r else (wd["x"], wd["y"])
        l, t = int(x / k), int(y / k)
        r, b = min(gw, l + int(wd["w"] / k)), min(gh, t + int(wd["h"] / k))
        l, t = max(0, l), max(0, t)
        lum = ImageStat.Stat(gray.crop((l, t, r, b))).mean[0] / 255.0 if r > l and b > t else 0.0
        out.setdefault(wd["id"], {})["lum"] = round(lum, 3)
    print(json.dumps(out))


if __name__ == "__main__":
    main()
