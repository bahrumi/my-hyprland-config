#!/bin/sh
# Compila (so quando o Hyprland ou o codigo do plugin muda) e carrega o minebars no Hyprland em execucao. O shell chama ao ligar
# as janelas tradicionais e ao iniciar com elas ligadas (HyprSync). Compila contra os cabecalhos que o pacote hyprland instala
# (/usr/include/hyprland), sem rede e sem hyprpm; o .so fica em ~/.local/share/quickshell-mine/minebars/minebars-<commit>-<codigo>.so.
# Se outra compilacao ja esta carregada (o codigo mudou), descarrega e carrega a nova.
# Ultima linha da saida: carregado | sem compilador | sem cabecalhos | versao diferente | compilacao falhou | nao carregou
set -u
D=$(dirname "$(readlink -f "$0")")
OUT="${XDG_DATA_HOME:-$HOME/.local/share}/quickshell-mine/minebars"
loaded() { hyprctl plugin list 2>/dev/null | grep -q "Plugin minebars"; }
HDR=$(sed -n 's/.*GIT_COMMIT_HASH *"\(.*\)".*/\1/p' /usr/include/hyprland/src/version.h 2>/dev/null)
SRC=$(cat "$D"/*.cpp "$D"/*.hpp "$D"/Makefile | sha1sum | cut -c1-10)
SO="$OUT/minebars-$HDR-$SRC.so"
LAST=$(cat "$OUT/loaded" 2>/dev/null)
if loaded; then
    [ "$LAST" = "$SO" ] && { echo carregado; exit 0; }
    [ -n "$LAST" ] && hyprctl plugin unload "$LAST" >/dev/null 2>&1
    loaded && { echo carregado; exit 0; }   # carregado por fora (caminho desconhecido): fica como esta
fi
for c in make g++ pkg-config; do command -v "$c" >/dev/null || { echo "sem compilador"; exit 1; }; done
[ -n "$HDR" ] || { echo "sem cabecalhos"; exit 1; }
RUN=$(hyprctl version -j 2>/dev/null | sed -n 's/.*"commit": *"\([0-9a-f]*\)".*/\1/p' | head -n 1)
# o pacote atualizou e a sessao ainda roda o Hyprland antigo: o plugin novo so carrega no proximo login
[ "$RUN" = "$HDR" ] || { echo "versao diferente"; exit 1; }
if [ ! -f "$SO" ]; then
    mkdir -p "$OUT"
    B=$(mktemp -d)
    cp "$D"/*.cpp "$D"/*.hpp "$D"/Makefile "$B"/
    if ! make -C "$B" all >"$OUT/build.log" 2>&1; then rm -rf "$B"; echo "compilacao falhou"; exit 1; fi
    mv "$B/minebars.so" "$SO"
    rm -rf "$B"
    find "$OUT" -name 'minebars-*.so' ! -name "minebars-$HDR-$SRC.so" -delete   # compilacoes antigas (outra versao do Hyprland ou do plugin)
fi
hyprctl plugin load "$SO" >/dev/null 2>&1
if loaded; then echo "$SO" > "$OUT/loaded"; echo carregado; else echo "nao carregou"; exit 1; fi
