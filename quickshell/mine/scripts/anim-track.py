#!/usr/bin/env python3
# Mede a lisura de uma animacao gravada: acompanha um trecho do conteudo quadro a quadro (perfil de luminancia de uma faixa
# vertical, casamento SAD 1-D com ajuste parabolico = fracao de pixel) e imprime o deslocamento por quadro. Movimento liso =
# diferencas que mudam devagar; tremor = saltos/serrilhado.
#   gravar: wf-recorder -o HDMI-A-1 -g "X,Y LxA" -r 60 -c libx264rgb -p crf=0 -p preset=ultrafast -f anim.mkv  (Ctrl+C para parar)
#   extrair: mkdir q && ffmpeg -i anim.mkv -fps_mode passthrough q/%03d.png
#   medir:  anim-track.py q X0 X1 Y0 Y1   (faixa x0..x1 e trecho y0..y1 do ULTIMO quadro usado como modelo)
import sys, os
from PIL import Image
d = sys.argv[1]; x0, x1, ty0, ty1 = map(int, sys.argv[2:6])
fs = sorted(os.listdir(d))
def prof(f):
    im = Image.open(os.path.join(d, f)).convert('L').crop((x0, 0, x1, Image.open(os.path.join(d, f)).size[1])); px = im.load(); W, H = im.size
    return [sum(px[x, y] for x in range(W)) / W for y in range(H)]
T = prof(fs[-1])[ty0:ty1]; L = len(T); pos = []
for f in fs:
    p = prof(f); sc = {}
    for off in range(-ty0, len(p) - ty1):
        sc[off] = sum(abs(p[ty0 + off + i] - T[i]) for i in range(L)) / L
    b = min(sc, key=sc.get)
    if sc[b] > 6: pos.append(None); continue
    a, c = sc.get(b - 1, sc[b]), sc.get(b + 1, sc[b]); den = a - 2 * sc[b] + c
    pos.append(b + (0.5 * (a - c) / den if den > 1e-6 else 0))
v = [round(pos[i] - pos[i - 1], 2) for i in range(1, len(pos)) if pos[i] is not None and pos[i - 1] is not None]
while v and abs(v[-1]) < 0.01: v.pop()
while v and abs(v[0]) < 0.01: v.pop(0)
print('deslocamento por quadro (px):', v)
