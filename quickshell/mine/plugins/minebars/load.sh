#!/bin/sh
# Carrega o minebars compilado para a versao do Hyprland da sessao.
# Ultima linha: estado mostrado em Configuracoes > Janelas.
set -eu
D=$(dirname "$(readlink -f "$0")")
OUT="${XDG_DATA_HOME:-$HOME/.local/share}/quickshell-mine/minebars"
mkdir -p "$OUT"
# Duas instancias podem pedir o mesmo plugin durante um reinicio do shell.
exec 9>"$OUT/build.lock"
flock 9
loaded() { hyprctl plugin list 2>/dev/null | grep -q "Plugin minebars"; }
fail() {
    if loaded; then echo anterior; fi
    echo "$1"
    exit 1
}
HDR=$(sed -n 's/.*GIT_COMMIT_HASH *"\(.*\)".*/\1/p' /usr/include/hyprland/src/version.h 2>/dev/null) || fail "sem cabecalhos"
[ -n "$HDR" ] || fail "sem cabecalhos"
# A expansao dos globos precisa da mesma ordem no terminal e na sessao grafica.
SRC=$(export LC_ALL=C; cat "$D"/*.cpp "$D"/*.hpp "$D"/Makefile "$D"/build_headers.py | sha1sum | cut -c1-10)
VER=$(hyprctl version -j) || fail "versao diferente"
ABI=$(printf '%s' "$VER" | python3 -c 'import sys,json; print(json.load(sys.stdin)["abiHash"])') || fail "versao diferente"
case "$ABI" in "$HDR"_*) ;; *) fail "versao diferente" ;; esac
SO="$OUT/minebars-$ABI-$SRC.so"
LAST=$(cat "$OUT/loaded" 2>/dev/null || :)
active=0
if loaded; then
    active=1
    [ "$LAST" != "$SO" ] || { echo carregado; exit 0; }
    # Carregado por fora, sem caminho conhecido para descarregar.
    [ -n "$LAST" ] || { echo carregado; exit 0; }
fi
if [ ! -f "$SO" ]; then
    for c in make g++ pkg-config; do command -v "$c" >/dev/null || fail "sem compilador"; done
    B=$(mktemp -d "$OUT/.build.XXXXXXXX")
    trap 'rm -rf "$B"' EXIT
    cp "$D"/*.cpp "$D"/*.hpp "$D"/Makefile "$B/"
    printf '%s' "$VER" | python3 "$D/build_headers.py" "$B" >"$OUT/build.log" 2>&1 || fail "cabecalhos incompativeis"
    make -C "$B" CPPFLAGS="-I$B/compat/usr/include" all >>"$OUT/build.log" 2>&1 || fail "compilacao falhou"
    mv "$B/minebars.so" "$SO"
fi
if [ "$active" = 1 ]; then
    hyprctl plugin unload "$LAST" >/dev/null 2>&1 || :
    loaded && { echo carregado; exit 0; }
fi
hyprctl plugin load "$SO" >/dev/null 2>&1 || :
if loaded; then
    printf '%s\n' "$SO" > "$OUT/loaded.tmp"
    mv "$OUT/loaded.tmp" "$OUT/loaded"
    # Mantem a ultima compilacao boa para recuperacao.
    find "$OUT" -maxdepth 1 -name 'minebars-*.so' ! -path "$SO" ! -path "$LAST" -delete
    echo carregado
else
    if [ "$active" = 1 ] && [ -f "$LAST" ]; then
        hyprctl plugin load "$LAST" >/dev/null 2>&1 || :
    fi
    fail "nao carregou"
fi
