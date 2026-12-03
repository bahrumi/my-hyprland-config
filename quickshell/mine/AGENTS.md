# Instruções para agentes (Claude Code, Codex e outros)

O usuário alterna entre agentes neste projeto. Para todos ficarem a par, **siga o protocolo de passagem abaixo sempre**.

## Protocolo de passagem (obrigatório)

1. **Antes de começar**
   - Leia `HANDOFF.md`, pelo menos o "Estado atual" e as 3 últimas entradas do registro.
   - Rode `git -C ~/dev/claude-workspace/my-hyprland-config log --oneline -8`.
   - Compare o shell em uso com o espelho (comando em "Espelho e commits"). Arquivo diferente sem commit pode ser trabalho de outro agente que não terminou: não sobrescreva sem entender.
2. **Ao terminar** (ou se o limite de uso estiver perto), acrescente uma entrada no **topo** do registro em `HANDOFF.md` com:
   - data, agente e commit;
   - o que mudou;
   - as decisões de design, com o porquê e a referência;
   - erros e problemas encontrados, inclusive os não resolvidos;
   - o que ficou pela metade e o que você planejava fazer.

   Atualize também o "Estado atual" e a lista "Próximos passos" se mudaram.
3. Aprendizados técnicos reutilizáveis vão em `~/.cache/quickshell-mine/parity/LEARNINGS.md`, sempre com a fonte. Regras e armadilhas de QML vão em `~/.cache/quickshell-mine/parity/RULES.md`.

4. **Durante a rodada**, registre cada etapa validada enquanto os resultados estão disponíveis. Vale também para sessões só de pesquisa. No caderno, deixe a pergunta investigada, a fonte ou revisão estudada, o que foi observado, como isso afetou a decisão e o que o próximo agente ainda precisa testar. Guarde os números e o procedimento fora de `/tmp`. Para desempenho, siga o [método com exemplos medidos](DESEMPENHO.md).

## O projeto

- **O que é:** o shell "mine", feito em Quickshell 0.3.2 com Qt 6.12, roda sobre o Hyprland 0.57 configurado em Lua, num Arch com NVIDIA.
- **Onde fica:** o shell em uso está em `~/.config/quickshell/mine`, e essa é a fonte da verdade. O espelho versionado fica em `~/dev/claude-workspace/my-hyprland-config` (shell em `quickshell/mine`, integração com o Hyprland em `hypr/`).
- **Objetivo:** deixar o Arch/Hyprland amigável como um sistema operacional: bonito, leve, sem bloat, seguro e privado, com identidade própria. A assinatura é a moldura "líquida" de onde saem barras e painéis.
- **Guias:** o guia de design é `DESIGN.md`, nesta pasta. As regras completas para agentes estão em `~/.cache/quickshell-mine/parity/RULES.md`.

## Mapa do código

Cada pasta é um módulo QML: quem usa um tipo de outra pasta importa `qs.<pasta>` (ex.: `import qs.config`, `import qs.desktop.widgets`); tipos da mesma pasta dispensam import. Arquivos lidos pelo caminho (scripts, assets, `settings.json`) usam `Quickshell.shellPath("scripts/x.py")`; URLs de shader e fonte usam `Qt.resolvedUrl("../shaders/x.frag.qsb")`, relativo à pasta do arquivo.

| Pasta | O que tem |
|---|---|
| `shell.qml` | raiz: cria janelas, painéis e os alvos de IPC de diagnóstico |
| `config/` | configurações (`Settings`), tema e cores, visuais salvos, animações (`Motion`), formas, sincronia com o Hyprland (`HyprConf`, `HyprSync`), glifos (`Ico`) |
| `services/` | estado do sistema sem interface: áudio, bateria, brilho, rede, mídia, energia, apps, captura, clima, IA... |
| `ui/` | componentes reutilizáveis: `Ui*`, vidro (`Frost`, `GlassRim`), imagens, `OptionsForm`, seletores de cor/forma/tamanho |
| `frame/` | a moldura líquida (`FrameSdf`, `Geometry`) e as telas extras (`ScreenChrome`) |
| `bar/` | barras, módulos da barra e o cartão que abre deles (`BarPopup`) |
| `home/`, `left/` | painel Home (central de controle) e painel esquerdo (IA e tradutor) |
| `panels/` | launcher, notificações, OSD, overview, Alt+Tab, menu de energia, tela de bloqueio, polkit, teclado virtual, overlay de jogo, apps |
| `tools/` | seletor de arquivos e imagens, editor de foto, seleção de área, gravação, tradutor da tela |
| `desktop/`, `desktop/widgets/` | camada da área de trabalho e os widgets (`Dw*`, `Calm*`) |
| `wallpaper/` | wallpaper, transições, seletor, Wallhaven, colagem, paleta |
| `settings/`, `settings/pages/` | janela de configurações, linhas e controles `Set*`, e as páginas `Page*` |
| `terminal/` | terminal embutido e prompt/fetch do fish |
| `apps/files/` | o Arquivos, app separado (`qs -p apps/files/shell.qml`) |

## Regras do usuário (não negociáveis)

- **Idioma:** responda e escreva textos visíveis em português do Brasil. Comentários de código ficam em português sem acentos, com a mesma densidade do código ao redor.
- **Sem sudo pelo agente:** quando precisar, mostre o comando para o usuário rodar no terminal dele.
- **Backup do que está fora do shell:** antes de mexer em arquivos fora de `~/.config/quickshell/mine`, como `~/.config/hypr/*`, faça backup (`.bak-AAAAMMDD`) e avise o usuário. Cópias de QML do próprio shell vão para `~/.local/state/quickshell-mine/backups`, nunca para dentro de `mine/` (viram módulos e sujam as buscas).
- **Nunca simule teclado ou mouse** (wtype, ydotool): já digitou no chat do usuário uma vez. Para testar teclas, peça ao usuário.
- **Reinicie o shell só assim:** `hyprctl dispatch 'hl.dsp.exec_cmd("mine-shell restart")'`, espere cerca de 13 s e leia o log:
  `L=$(ls -t /run/user/1000/quickshell/by-id/*/log.qslog | head -1); qs log $L | grep -iE "error|warn"`.
  "Failed to load configuration" significa o desktop inteiro fora do ar (e a segunda tela preta): corrija na hora.
- **Teste completo antes de commitar:** `~/.config/quickshell/mine/scripts/smoke.sh` precisa imprimir "tudo certo".
- **Wallpaper:** não troque o do usuário. Para testar transições, use `qs -c mine ipc call panels set wallpaper '"<caminho>"'` e volte ao original (anote qual era antes). O usuário pode estar trocando ao mesmo tempo.
- **Desempenho medido:** CPU por thread em `/proc/<pid>/task/*/stat`; quadros com `qs -c mine ipc call diag bench 2500`, a ação e depois `diag report`. Nada pode ficar animando ou repintando parado.
- **Desempenho por padrão** (aprendido no commit `64ea01e`; detalhes em [DESEMPENHO.md](DESEMPENHO.md)). Vale para todo painel, lista ou shader novo:
  - **trabalho pesado espera o gesto assentar:** a cada passo, atualize só o índice e a miniatura; decodifique a imagem grande depois que o foco parar, e cancele ao fechar;
  - **visual derivado da posição real:** escala, opacidade e destaque vêm da posição do item, sem um Behavior próprio para cada um;
  - **shader só onde pode haver pixel:** use malha e vertex shader para pular áreas que ficam sempre vazias; numa transição, só a borda da mistura lê as duas imagens;
  - **nada escondido trabalha:** modos inativos não carregam imagens, e as animações de cor só rodam com o item visível (`enabled: targetProperty.object?.visible ?? false`);
  - **cache de trabalho repetido:** use como chave caminho, inode, tamanho, mtime e parâmetros, e grave de forma atômica;
  - **antes de aceitar:** compare pixels em progressos intermediários e repita o A/B com as mesmas entradas. Nas sondas, chame a função QML, nunca tecla simulada.
- **Transições de wallpaper com shader:**
  - em p=0, o resultado é exatamente o wallpaper antigo; em p=1, exatamente o novo. A imagem nova pode ainda estar carregando com o efeito já na tela, e qualquer coisa desenhada em p=0 aparece parada (foi o círculo parado no centro);
  - o movimento segue um sentido só: girar e desgirar, ou pular de tamanho em degraus, parece bruto;
  - nada de `smoothstep` com bordas invertidas (é indefinido no GLSL);
  - confira com `scripts/shader-bench/bench.sh <saída> shaders/<nome>.frag`, que gera a folha de contato e a conferência das pontas.
- **Preferências salvas que não se mudam sem pedir:**
  - o launcher flutuante usa a animação do Hyprland;
  - o menu de energia é a grade de blocos com avatar;
  - o seletor de wallpaper surge de baixo com uma lista navegável (o visual pode mudar);
  - a interface é espaçosa (use rolagem em vez de encolher).
- **Animação de painel sem tremor:** o painel tem que se mover como uma peça só, suave do começo ao fim. Antes de dar uma animação por pronta, confira:
  - **uma fonte de movimento por vez:** molas que passam do ponto não podem se somar (painel + vidro elástico + cards);
  - **velocidades estáveis:** meça em janelas de 12 ms ou mais e suavize. Os quadros chegam irregulares, e a medida crua pula;
  - **mesmo instante:** o vidro e o conteúdo ficam em janelas diferentes, então os dois têm que vir do mesmo estado;
  - **nada começa no quadro que redimensiona ou cria a janela:** use o "portão" (BarState.*Gate);
  - **registre os valores quadro a quadro** (console.log com Date.now()) e procure saltos.

  O usuário considera esse tremor muito feio. Checklist completo em `RULES.md`, "Animação de painel".
- **Pesquisa antes de decidir:** compare 2 a 4 referências abertas reconhecidas antes de decidir o design: caelestia-dots/shell, end4 (cópia local em `~/.cache/quickshell-mine/parity/end4`), DankMaterialShell, Noctalia, Apple HIG e skills de design.

## Espelho e commits

- **Comparar o shell em uso com o espelho:**
  ```
  cd ~/.config/quickshell/mine; find . \( -name '*.qml' -o -name '*.js' -o -name '*.frag' -o -name '*.vert' \) -print | while read -r f; do cmp -s "$f" ~/dev/claude-workspace/my-hyprland-config/quickshell/mine/"$f" || echo "DIFF $f"; done
  ```
  O `tar` abaixo não apaga no espelho o que foi movido ou removido: confira `git status` e remova lá o que sumiu daqui.
- **Sincronizar do shell em uso para o espelho:**
  ```
  cd ~/.config/quickshell; tar --exclude='settings*.json' --exclude='*.bak*' --exclude='*.v[0-9]' --exclude='launcher.qml' -cf - mine | (cd ~/dev/claude-workspace/my-hyprland-config/quickshell && tar -xf -)
  ```
- **Commit:** `git -c user.name=neverevis -c user.email=milan.b.dev@gmail.com commit`, com mensagem em português.
- **Push só quando o usuário disser "sobe".**
- **Atalhos:** se mudar `~/.config/hypr/quickshell.lua`, copie para `hypr/quickshell.lua` no espelho e rode `python3 scripts/gen-keys-doc.py`, que atualiza `docs/ATALHOS.md` e a tabela do README.
