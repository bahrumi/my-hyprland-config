#!/bin/bash
# Banco de teste das transicoes com shader: renderiza cada .frag (o .qsb ao lado) em 13 progressos com duas miniaturas,
# numa janela de 1 px atras do wallpaper (usa a GPU de verdade; o modo offscreen do Qt cai no software e nao roda shader).
# Gera <saida>/<nome>.png (folha de contato) e confere se p=0 e igual a antiga e p=1 igual a nova.
#   uso: scripts/shader-bench/bench.sh <saida> shaders/swirl.frag [...]   (A/B: variaveis TB_A e TB_B, senao duas miniaturas)
D=$(cd "$(dirname "$0")" && pwd); out=$(realpath -m "$1"); shift
T=~/.cache/quickshell-mine/thumbs
A=${TB_A:-$T/$(ls $T | sed -n 1p)}; B=${TB_B:-$T/$(ls $T | sed -n 5p)}
rm -rf "$out"; mkdir -p "$out"
sh=""; for f in "$@"; do sh="$sh\"$(realpath "$f")\","; done; sh="[${sh%,}]"
export TB_CFG="{\"a\":\"$A\",\"b\":\"$B\",\"out\":\"$out\",\"steps\":[0,0.02,0.1,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.9,0.98,1],\"shaders\":$sh}"
qs -p "$D/shell.qml" > "$out/log.txt" 2>&1 & P=$!
for i in $(seq 1 400); do grep -q TBDONE "$out/log.txt" && break; sleep 0.2; done
kill $P 2>/dev/null; wait $P 2>/dev/null
python3 -I "$D/sheet.py" "$out" "$A" "$B" "$@"
