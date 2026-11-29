#!/usr/bin/env python3
# Gera quickshell/settings.default.json (o que o install.sh instala numa maquina nova) a partir do settings.json do shell em uso,
# e copia o wallpaper atual para quickshell/wallpapers/. O repositorio e publico: fica de fora o que e pessoal (chave de API,
# historico, notas, visuais salvos, fotos) e o que so vale nesta maquina (monitores, pastas, teclado e mouse). Qualquer valor que
# ainda aponte para a pasta pessoal tambem sai, com aviso.
# Uso (na raiz do repositorio):  python3 scripts/gen-defaults.py [caminho do settings.json]
import json, os, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/quickshell/mine/settings.json")
DST = os.path.join(ROOT, "quickshell", "settings.default.json")
WPDIR = os.path.join(ROOT, "quickshell", "wallpapers")
HOME = os.path.expanduser("~")

# pessoais ou desta maquina; pastas e wallpaper o instalador preenche
DROP = {
    "whApiKey", "launcherUsage", "presets", "shelfFiles", "homeTodo", "overlayNotes", "launcherClipPins", "launcherFavs",
    "launcherHidden", "trayHidden", "appCmds", "hyprAutostart", "hyprMonitor", "hyprMonitors", "desktopScreens", "vpnProfile",
    "weatherCity", "displayName", "mediaPreferred", "homeLastTab", "overlayImage", "wallpaper", "wpDir", "shotDir", "recDir",
}
EMPTY = {"homeBannerImage": ""}                       # a foto do banner e pessoal: o banner usa o padrao dele
HYPR_DROP = ("input:", "misc:vrr", "cursor:")         # teclado, mouse e recursos do monitor sao de cada um

cur = json.load(open(SRC, encoding="utf-8"))
out, dropped = {}, []
for k, v in cur.items():
    if k in DROP:
        continue
    if k in EMPTY:
        out[k] = EMPTY[k]
        continue
    if k == "hyprCfg":
        v = {h: x for h, x in v.items() if not h.startswith(HYPR_DROP)}
    if HOME in json.dumps(v, ensure_ascii=False):
        dropped.append(k)
        continue
    out[k] = v

wp = cur.get("wallpaper", "")
if wp and os.path.isfile(os.path.expanduser(wp)):
    os.makedirs(WPDIR, exist_ok=True)
    shutil.copy2(os.path.expanduser(wp), os.path.join(WPDIR, os.path.basename(wp)))
    out["wallpaper"] = os.path.basename(wp)           # o install.sh copia para a pasta de wallpapers e poe o caminho inteiro
    print("wallpaper:", os.path.basename(wp))
else:
    print("aviso: wallpaper atual nao encontrado:", wp or "(vazio)")

with open(DST, "w", encoding="utf-8") as f:
    json.dump(dict(sorted(out.items())), f, indent=2, ensure_ascii=False)
    f.write("\n")
print(f"{os.path.relpath(DST, ROOT)}: {len(out)} chaves (de {len(cur)})")
if dropped:
    print("aviso: fora por apontarem para a pasta pessoal:", ", ".join(dropped))
