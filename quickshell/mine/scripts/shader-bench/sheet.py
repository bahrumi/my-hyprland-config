import sys, os
from PIL import Image, ImageChops, ImageDraw
out, A, B, shaders = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
ref = [Image.open(p).convert('RGB').resize((480, 270)) for p in (A, B)]
lab = ["0", ".02", ".1", ".2", ".3", ".4", ".5", ".6", ".7", ".8", ".9", ".98", "1"]
def bad(im, r):   # pixels que diferem (a escala do teste sozinha da ~100 em p=0 e ~10 em p=1)
    return sum(1 for v in ImageChops.difference(im, r).convert('L').get_flattened_data() if v > 8)
for f in shaders:
    n = os.path.basename(f).replace('.frag', '')
    fs = sorted(x for x in os.listdir(out) if x.startswith(n + '_'))
    ims = [Image.open(os.path.join(out, x)).convert('RGB') for x in fs]
    if not ims: print(n, "sem quadros (veja log.txt)"); continue
    sheet = Image.new('RGB', (240 * 5, 135 * 3), 'black')
    for i, im in enumerate(ims):
        t = im.resize((240, 135)); ImageDraw.Draw(t).text((4, 2), lab[i], fill=(255, 255, 0))
        sheet.paste(t, ((i % 5) * 240, (i // 5) * 135))
    sheet.save(os.path.join(out, n + '.png'))
    for x in fs: os.remove(os.path.join(out, x))
    print(f"{n:13s} p0 {bad(ims[0], ref[0]):6d}  p1 {bad(ims[-1], ref[1]):6d}")
