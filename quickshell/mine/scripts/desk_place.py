#!/usr/bin/env python3
"""Posicao automatica e brilho dos widgets da area de trabalho a partir do wallpaper.

Uso: desk_place.py <wallpaper> <telaW> <telaH> <json>
json = { "area": [x, y, w, h], "widgets": [{ "id", "x", "y", "w", "h", "mode": "free" | "calm" | "busy" }] }
Saida (stdout, JSON): { id: { "fx", "fy", "lum" } }
  - calm/busy: fx, fy (0..1 dentro da area) do lugar com menos/mais detalhe (bordas) que nao cruza outro widget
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

    ax, ay, aw, ah = [v / k for v in spec["area"]]
    out, taken = {}, []
    # widgets livres ocupam o lugar deles; os automaticos procuram lugar depois (os maiores primeiro)
    for wd in ws:
        if wd.get("mode", "free") == "free":
            taken.append((wd["x"] / k, wd["y"] / k, wd["w"] / k, wd["h"] / k))
    for wd in sorted(automatic, key=lambda w: -w["w"] * w["h"]):
        w, h = wd["w"] / k, wd["h"] / k
        best, bx, by = None, ax, ay
        step = 2
        y = ay
        while y + h <= ay + ah + 0.01:
            x = ax
            while x + w <= ax + aw + 0.01:
                pad = 2
                hit = any(x < tx + tw + pad and tx < x + w + pad and y < ty + th + pad and ty < y + h + pad for tx, ty, tw, th in taken)
                if not hit:
                    e = box(IE, int(x), int(y), int(w), int(h))
                    score = e if wd["mode"] == "calm" else -e
                    if best is None or score < best:
                        best, bx, by = score, x, y
                x += step
            y += step
        taken.append((bx, by, w, h))
        fx = 0.5 if aw - w <= 0 else (bx - ax) / (aw - w)
        fy = 0.5 if ah - h <= 0 else (by - ay) / (ah - h)
        out[wd["id"]] = {"fx": max(0, min(1, fx)), "fy": max(0, min(1, fy)), "x": bx * k, "y": by * k}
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
