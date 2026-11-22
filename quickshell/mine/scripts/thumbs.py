#!/usr/bin/env python3
# Miniaturas dos wallpapers para o seletor e as previas: thumbs.py SAIDA ORIGEM [SAIDA ORIGEM ...]
# Cobre 480x270 sem cortar (o cartao recorta), jpg q88. JPEG decodifica ja reduzido (draft = escala no DCT: ~10 ms num 4K).
# So refaz se a miniatura nao existe ou e mais velha que a origem. Imprime "ok<TAB>origem" para cada miniatura pronta.
import os, sys
try:
    from PIL import Image
except ImportError:
    sys.exit(3)
W, H = 480, 270
args = sys.argv[1:]
for out, src in zip(args[0::2], args[1::2]):
    try:
        if not (os.path.exists(out) and os.path.getmtime(out) >= os.path.getmtime(src)):
            os.makedirs(os.path.dirname(out), exist_ok=True)
            im = Image.open(src)
            im.draft("RGB", (W * 2, H * 2))
            im = im.convert("RGB")
            k = max(W / im.width, H / im.height)
            if k < 1:
                im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
            tmp = out + ".tmp"
            im.save(tmp, "JPEG", quality=88, optimize=True)
            os.replace(tmp, out)
        print("ok\t" + src, flush=True)
    except Exception as e:
        print("err\t" + src + "\t" + str(e), file=sys.stderr, flush=True)
