#!/usr/bin/env python3
# Miniaturas: seletor de wallpaper (CLI) e gerenciador de arquivos (import: make/video/pdf).
# CLI: thumbs.py SAIDA ORIGEM [SAIDA ORIGEM ...] -> cobre 480x270 sem cortar (o cartao recorta), jpg q88.
# JPEG decodifica ja reduzido (draft = escala no DCT: ~10 ms num 4K). So refaz se a miniatura nao existe
# ou e mais velha que a origem. Imprime "ok<TAB>origem" para cada miniatura pronta.
import math, os, subprocess, sys, time
try:
    from PIL import Image, ImageOps
except ImportError:
    Image = ImageOps = None

W, H = 480, 270


def _tmp(out):
    return "%s.%d.tmp" % (out, os.getpid())


def make(out, src, w=W, h=H, mode="cover"):
    # cover = enche w x h (o cartao recorta); fit = cabe dentro de w x h e respeita EXIF.
    # fit com transparencia grava PNG (troca a extensao de out). Devolve o caminho gravado.
    if Image is None:
        raise RuntimeError("PIL ausente")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im = Image.open(src)
    im.draft("RGB", (w * 2, h * 2))
    fit = mode == "fit"
    alpha = fit and (im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info)
    if fit:
        im = ImageOps.exif_transpose(im)
    im = im.convert("RGBA" if alpha else "RGB")
    k = min(w / im.width, h / im.height) if fit else max(w / im.width, h / im.height)
    if k < 1:
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    png = out.lower().endswith(".png")
    if alpha and not png:
        out = os.path.splitext(out)[0] + ".png"
        png = True
    tmp = _tmp(out)
    if png:
        im.save(tmp, "PNG")
    else:
        im.save(tmp, "JPEG", quality=88, optimize=True)
    os.replace(tmp, out)
    return out


def _duration(src, timeout):
    try:
        r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=nw=1:nk=1", src],
                           stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
        d = float(r.stdout.strip().splitlines()[0])
        return d if math.isfinite(d) and d > 0 else 0.0
    except Exception:
        return 0.0


def video(out, src, size):
    # um quadro a ~10% da duracao (max 30 s), escalado para caber em size x size; 8 s no total
    t0 = time.monotonic()
    src = os.path.abspath(src)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    ss = min(30.0, _duration(src, 8) * 0.1)
    tmp = _tmp(out)
    vf = "scale=w=min(%d\\,iw):h=min(%d\\,ih):force_original_aspect_ratio=decrease" % (size, size)
    cmd = ["ffmpeg", "-nostdin", "-v", "error", "-y", "-ss", "%.3f" % ss, "-i", src, "-an", "-sn", "-frames:v", "1",
           "-vf", vf, "-c:v", "mjpeg", "-q:v", "4", "-pix_fmt", "yuvj420p", "-f", "image2", "-update", "1", tmp]
    r = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, timeout=max(1.0, 8 - (time.monotonic() - t0)))
    if r.returncode != 0 or not os.path.exists(tmp) or os.path.getsize(tmp) == 0:
        raise RuntimeError("ffmpeg falhou")
    os.replace(tmp, out)
    return out


def pdf(out, src, size):
    # primeira pagina; pdftoppm acrescenta .jpg ao prefixo
    src = os.path.abspath(src)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    base = _tmp(out)
    r = subprocess.run(["pdftoppm", "-jpeg", "-f", "1", "-l", "1", "-scale-to", str(int(size)), "-singlefile", src, base],
                       stdin=subprocess.DEVNULL, capture_output=True, timeout=8)
    if r.returncode != 0 or not os.path.exists(base + ".jpg"):
        raise RuntimeError("pdftoppm falhou")
    os.replace(base + ".jpg", out)
    return out


if __name__ == "__main__":
    if Image is None:
        sys.exit(3)
    args = sys.argv[1:]
    for out, src in zip(args[0::2], args[1::2]):
        try:
            if not (os.path.exists(out) and os.path.getmtime(out) >= os.path.getmtime(src)):
                make(out, src)
            print("ok\t" + src, flush=True)
        except Exception as e:
            print("err\t" + src + "\t" + str(e), file=sys.stderr, flush=True)
