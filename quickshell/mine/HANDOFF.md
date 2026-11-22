# Caderno de passagem entre agentes

Leia o "Estado atual" e as últimas entradas do registro antes de começar. Ao terminar, escreva uma entrada no topo do registro (modelo no fim do arquivo). O protocolo completo está em `AGENTS.md`.

## Estado atual (2026-11-23)

### Moldura
- **Desenho:** é feita na GPU com SDF: `FrameSdf.qml` e `shaders/frame.frag`. A tela menos o buraco é unida às barras, painéis e avisos por uma mistura cúbica suave (curvatura contínua). O desenho antigo em Shape ainda existe como reserva (`Settings.frameSdf`, ou mais de 8 blocos).
- **Vidro:** um fio de luz só nas bordas viradas para cima (`up^3`). O controle é `Settings.glassRim` (55), e a cor vem de `Theme.rimLight` (branco tingido pela cor de destaque).
- **Elástico:** o bloco se alonga com a velocidade só enquanto cresce. Quando a mola volta abaixo de 1, o vidro alarga ("gelatina"), sem nunca ficar menor que o conteúdo. O controle é `Settings.frameElastic` (60, de 0 a 200). A ponta publica `BarState.panelTip` (px), e o conteúdo do Início, do painel esquerdo e do seletor de wallpaper acompanha essa ponta.
- **Desfoque:** o limite de alfa da moldura acompanha a opacidade do vidro (`HyprSync.frameIgnore` = opacidade − 0,06). Com 0,49 aparecia um fio claro pontilhado na borda.

### Janelas flutuantes
- `GlassRim.qml` e `shaders/rim.frag` estão nas configurações (só no modo camada), no launcher solto, nos popups, nos blocos do menu de energia e nos avisos soltos.

### Janelas do Hyprland
- Cantos de 13 px circulares. Com `rounding_power` maior que 2 ficava serrilhado.
- Sombra preta translúcida.
- Borda ativa com a cor do tema a 55%; borda inativa a 15%.
- O canto interno da moldura é de 24 px. Os cantos são concêntricos: 24 − 11 de espaço = 13.

### Visual geral
- **Tom em vez de linha:** `Theme.fill` e `Theme.fillHi` (cor do texto a 7% e 12%) para os controles. A borda fica só para foco, destaque, erro e o que flutua.
- **Fonte:** Adwaita Sans, com espaçamento entre letras pelo tamanho, calculado em `UiText` no `onFontChanged`.

### Animações
- **Painéis:** Início, painel esquerdo, notificações e seletor de wallpaper usam a "Mola"; fecham com a "Mola firme".
- **Abas:** o Início, o painel esquerdo e a barra lateral das configurações têm um destaque único que desliza e estica (as duas pontas em tempos diferentes). O ícone acende conforme a pílula o cobre.
- **Seletor de wallpaper:** os cards sobem 34 px, ultrapassam o ponto ~18% em 600 ms, com 40 ms por vizinho (no máximo 160 ms). O atraso é guardado na abertura.

### Troca de tema e transições
- **Paleta:** troca de uma vez depois da transição. Em passos, cada passo custava ~35 ms. A moldura desliza até a cor nova na GPU, em 450 ms.
- **Transição de wallpaper:** a próxima imagem provável já fica na GPU (desenhada num pixel), e há 2 quadros de aquecimento. As transições de círculo (circle, circlepit, circleselect) usam uma curva que sai já em movimento.

### Configurações
- O excesso foi para expansores "Avançado", e ~150 textos foram reescritos.
- O lugar das pílulas de seção fica reservado desde a entrada da página (`SetPage.hasNav` começa ligado).
- Os limites de barras e moldura foram apertados, e a opacidade do vidro vai de 50 a 100%.

### Alternador de janelas
- Alt+Tab visual em `Switcher.qml`.
- Atalhos em `~/.config/hypr/quickshell.lua`: `switch_next`, `switch_prev` e `switch_go` (soltar Alt). Em `quickshell-keys.lua` eles substituem o Alt+Tab antigo.
- O usuário ainda não confirmou que funciona com teclas reais.

### Desempenho medido
- Parado, o shell gasta ~4% de CPU. Com música, ~20%: é o visualizador da barra nas duas telas, com o cava a 30 qps.
- Memória: ~1,07 GB.
- Início, painel esquerdo e seletor de wallpaper encolhem para 1x1 quando fechados, 1,5 s depois. O menu de energia fica sempre criado.

## Próximos passos (combinados ou propostos)

- [ ] **Arredondamento:** trocar os vários controles de raio soltos por um único "Arredondamento", que gera a escala de cantos (ideia do `radiusStrength` do DankMaterialShell).
- [ ] **Boas-vindas:** uma tela no primeiro uso (DankMaterialShell e Noctalia têm).
- [ ] **Combinações que quebram:** testar as de barras e moldura (por exemplo barra solta + sem fundo + dividida em abas) e travar as quebradas.
- [ ] **Alt+Tab:** o usuário precisa testar com teclas reais.
- [ ] **Elástico:** o usuário compara com o Caelestia. Ajustar se ainda não estiver bom.
- [ ] **Memória (proposto, aguarda o usuário):** são 20 janelas, cada uma com contexto GL próprio no NVIDIA, e há Mesa/LLVM carregado (~100 MB) sem uso aparente. Medições em `LEARNINGS.md`, "Para onde vai a memória". A reescrita em C++ foi avaliada e descartada: o JS do QML ocupa só ~20 MB.

## Problemas conhecidos

- **Primeira abertura:** a primeira vez que se abre o seletor de wallpaper depois de reiniciar trava ~110 ms, porque as miniaturas ainda não estão carregadas. O Codex tirou o carregamento antecipado de todas as miniaturas.
- **Troca de cores:** a troca única ainda custa um quadro de ~40 ms no fim da transição de wallpaper.
- **Avisos no log:** os "qt.svg Duplicate unique style id", "Cannot create children for a parent that is in a different thread" e "Requested image from unknown handle" são antigos e conhecidos.

---

## Registro (mais recente primeiro)

### 2026-11-23, Claude Code (Opus) — commits 444491f … 2ab28f2
- **Seletor de wallpaper:** testei e commitei a reescrita que o Codex deixou sem commit (máscara única, legenda fora do card, botões com dica). Voltei com a entrada em cascata, agora suave e depois visível: 34 px, ~18% de ultrapassagem. A curva do painel passou de "Expressiva rápida" (67% de ultrapassagem, brusca) para "Mola".
- **Transição em círculo:** a curva que sai já em movimento passou a valer também para circlepit e circleselect. O efeito do usuário é o circlepit, e a correção anterior só pegava o "circle".
- **Linhas nas laterais do Início:** a luz do vidro ficou só nas bordas viradas para cima. A luz inclinada para a esquerda deixava um fio claro nas laterais. Uma faixa mais larga que parecia defeito era o próprio wallpaper (conferido com o painel fechado).
- **Gelatina:** quando a mola volta abaixo de 1, o vidro alarga em vez de não fazer nada. A resposta dos painéis passou de 1,4e-5 para 2,2e-5.
- **Pesquisa:** estudei DankMaterialShell e Noctalia (anotado em `LEARNINGS.md`). O Noctalia hoje é C++, não Quickshell.
- **Alt+Tab:** novo alternador visual (`Switcher.qml`). Ele guarda a própria ordem de uso, porque o `focusHistoryID` do Hyprland chega atrasado. Um toque rápido troca sem mostrar o painel. Atalhos em `~/.config/hypr` (backups `.bak-20261123`). A documentação foi gerada de novo, e o gerador agora preserva a linha do Super+Return.
- **Problema:** a lista de janelas não pode depender do `lastIpcObject`, que só se enche depois de uma releitura assíncrona. Use `t.workspace` e `t.title`.

### 2026-11-23, Codex — commit a0f0d69 (+ reescrita do seletor sem commit)
- **Moldura:** deixou de montar o contorno SVG a cada quadro quando a GPU já desenha, e a mola para de pedir quadros quando assenta. O cálculo de geometria caiu de 152 para 80 µs (192 comparações de geometria passaram).
- **Prévia de wallpaper:** corrigiu a prévia que ficava na tela ao fechar o seletor rápido (testado com 10, 160 e 450 ms, nos dois monitores).
- **Diagnóstico das animações do seletor:** encontrou duas animações se somando (curva do painel que passa do ponto + cards com mola de 64 px em 700 ms). Começou a reescrever o seletor e parou no meio, ao fim do limite de uso. O Claude completou.

### 2026-11-22, Claude Code (Opus) — commits 6d6d5fa … 650ec8d
- Moldura líquida em SDF, vidro, elástico, Adwaita Sans, "tom em vez de linha", janelas concêntricas, barra lateral líquida, troca de tema de uma vez, limites de barras e moldura e a reorganização das configurações (feita por um subagente).
- Detalhes, medições e armadilhas estão em `LEARNINGS.md` ("Armadilhas do vidro", "Transições e troca de tema").

---

### Modelo de entrada
```
### AAAA-MM-DD, <agente> — commit(s) <hash>
- O que mudou: …
- Decisões (por quê / referência): …
- Problemas encontrados (resolvidos ou não): …
- Ficou pela metade / próximo passo planejado: …
```
