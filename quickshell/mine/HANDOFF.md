# Caderno de passagem entre agentes

Leia o "Estado atual" e as últimas entradas do registro antes de começar. Ao terminar, escreva uma entrada no topo do registro (modelo no fim do arquivo). O protocolo completo está em `AGENTS.md`.

## Estado atual (2026-11-30)

O código está organizado em pastas (módulos `qs.*`); o mapa fica em `AGENTS.md`. Nenhum QML fica solto na raiz além de `shell.qml`.

O Arquivos aplica a barra própria a cada nova janela e posiciona os controles no canto configurado. Propriedades usa a decoração do sistema e as abas Geral e Permissões. Geral mostra o aplicativo padrão e o controle de execução. O duplo clique segue a associação do sistema e inicia programas Linux diretamente quando o tipo não tem um aplicativo padrão.

O modo de janelas tradicionais continua ativo. O Brave usa a Minebar e o Codex, o Claude Desktop e o Compactador usam os cabeçalhos próprios nas janelas principais. A lista fica em Janelas → Tradicional. A barra Minebar agora repinta os ícones ao entrar ou sair do grupo de botões. A troca de paleta é compartilhada entre as barras da mesma passada de desenho. O carregador mantém a versão funcional enquanto prepara a próxima. O ensaio desta rodada e as pendências estão no registro.

O seletor mantém a foto visível enquanto carrega a miniatura do mesmo wallpaper. O alternador de janelas permite que os aplicativos também recebam a soltura do Alt esquerdo. Falta confirmar o gesto dentro do Genshin Impact.

A rodada de desempenho de 27/11 está aplicada ao shell ativo. Arquivos compartilha a leitura de permissões por pasta entre janelas, a grade reutiliza a geometria durante o arrasto e o dock resolve cada classe uma vez. No Arquivos, as propriedades abrem em janela própria e Exibir → Inspetor acompanha a seleção. Os ensaios e as passagens estão no registro. As seções de design a seguir descrevem o trabalho das rodadas anteriores.

### Moldura
- **Desenho:** é feita na GPU com SDF: `FrameSdf.qml` e `shaders/frame.frag`. A tela menos o buraco é unida às barras, painéis e avisos por uma mistura cúbica suave (curvatura contínua). O desenho antigo em Shape ainda existe como reserva (`Settings.frameSdf`, ou mais de 8 blocos).
- **Vidro:** um fio de ~1 px colado na beirada, na cor de destaque clara (`Theme.rimLight`, L 0,84). A luz vem de cima e um pouco da esquerda (expoente 1,6), com um reflexo mais forte num trecho da tela. A difusão é curta, por dentro, e por fora há só um halo de ~20 px aditivo. O controle é `Settings.glassRim`.
- **Elástico:** o bloco se alonga com a velocidade (medida em janelas de 12 ms ou mais, com EMA) só enquanto cresce, com gelatina lateral de 0,8. Na tela principal integra no `FrameClock`. O controle é `Settings.frameElastic`. A ponta publica `BarState.panelTip`.
- **Painéis dentro da moldura (`FrameHost`):** Início, painel esquerdo, seletor e avisos vivem dentro da janela `mine-frame`, como no Caelestia. Vidro e conteúdo saem no mesmo quadro (antes, um quadro fora de compasso). Cada painel informa `focusMode` e `inputRegion`. O launcher acoplado ainda tem janela própria (pendente).
- **Arredondamento:** um controle só, `Settings.roundness` (%), escala todos os cantos e curvas a partir da base. A janela do Hyprland fica concêntrica (`HyprConf.windowRound`). `roundCustom` mostra os controles por canto.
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
- **Relógio de quadro:** `FrameClock` bate no `afterAnimating` da moldura, no compasso da tela. Com várias janelas, o Qt anima por um timer que escorrega (ver `LEARNINGS.md`). O progresso dos painéis (`BarState.*Prog`) é um `Glide` nesse relógio (curva do Motion, com a cauda exata da mola).
- **Painéis:** Início, painel esquerdo, notificações e seletor de wallpaper usam a "Mola"; fecham com a "Mola firme".
- **Abas:** o Início, o painel esquerdo e a barra lateral das configurações têm um destaque único que desliza e estica (as duas pontas em tempos diferentes). O ícone acende conforme a pílula o cobre.
- **Seletor de wallpaper:** a entrada dos cards deriva do progresso do painel (escalonada do centro para fora, sem mola própria).

### Troca de tema e transições
- **Paleta:** troca de uma vez depois da transição (em passos, cada passo custava ~35 ms), mas por baixo de uma fusão na GPU: `ThemeFade.run` faz cada janela registrada (`FadeLayer { target: janela.contentItem }`: moldura principal, barras, desktop, configurações) congelar a foto do que mostra, aplica as cores e funde a foto nas novas em 420 ms (`shaders/themefade.frag`, mistura pré-multiplicada). Só fotografa com a moldura parada (`ThemeFade.still`: nenhum `Glide` de painel andando e o vidro elástico quieto; espera até 2,5 s) e corta a fusão se algo começar a se mexer, senão o seletor encolhendo virava um esmaecer. Parado, nada fica ativo. A moldura ainda desliza a cor do vidro sozinha (450 ms). Fica de fora: a borda das janelas do Hyprland (HyprSync aplica 250 ms depois e o Hyprland anima). Sonda: `qs -c mine ipc call diag fadetest` (troca primária ↔ terciária; de novo desfaz).
- **Transição de wallpaper:** a próxima imagem provável já fica na GPU (desenhada num pixel), e há 2 quadros de aquecimento. As transições de círculo (circle, circlepit, circleselect) usam uma curva que sai já em movimento.

### Widgets do desktop
- Grade fixa (~128 px, vão de 16, margem de 24), sem sobreposição e com fantasma no arrasto. Uma composição por widget; fundo e cor só globais. Regras em `DESIGN.md` §4 e `LEARNINGS.md` ("Widgets do desktop").

### Configurações
- O excesso foi para expansores "Avançado", e ~150 textos foram reescritos.
- Animações: o editor de curvas fica atrás de "Abrir editor". A barra de rolagem tem trilho com folga nas pontas.
- O lugar das pílulas de seção fica reservado desde a entrada da página (`SetPage.hasNav` começa ligado).
- Os limites de barras e moldura foram apertados, e a opacidade do vidro vai de 50 a 100%.

### Alternador de janelas
- Alt+Tab visual em `Switcher.qml`.
- Atalhos em `~/.config/hypr/quickshell.lua`: `switch_next`, `switch_prev` e `switch_go` (soltar Alt). Em `quickshell-keys.lua` eles substituem o Alt+Tab antigo.
- A sessão confirmou os atalhos registrados. Falta validar com as teclas físicas, inclusive o Alt esquerdo dentro do Genshin.

### Arquivos (gerenciador de arquivos próprio)
- **Onde:** `apps/files/`, processo próprio (`qs -p apps/files/shell.qml`, `//@ pragma AppId mine-files`). Abra com `apps/files/arquivos [pasta|arquivo]` ou pelo `mine-files.desktop` (instalado em `~/.local/share/applications`). Com o app aberto, `arquivos` só pede uma janela nova pelo IPC; o processo sai quando a última janela fecha.
- **Tema:** o app não instancia o `Settings` do shell (seria um segundo escritor do `settings.json`). Lê `~/.cache/quickshell-mine/theme-now.json`, que o `AppThemes.appTheme` grava (Timer de 400 ms, espera `Wallpaper.busy`). Sem o arquivo, usa as cores padrão e o vidro/destaque do `settings.json`.
- **Material:** vidro só na moldura (lateral + barra, `Theme.frameA` = opacidade do vidro do shell); conteúdo a 94% (`Theme.contentA`), recortado por um retângulo de borda larga com buraco, para o vidro não somar por baixo do conteúdo. Menus e diálogos internos são sólidos: o desfoque do Hyprland não pega camadas da própria janela.
- **Ajudante:** `apps/files/helper.py` (Python + Gio, protocolo de linhas JSON no topo). Nada usa `rm`: substituir manda o antigo para a lixeira; pasta movida entre discos = cópia + origem na lixeira; apagar de vez só em `trash:///`. Exceção: o pedaço incompleto de uma cópia cancelada (criado pela própria cópia).
- **Testes sem input simulado:** IPC `filesdev` (sel, menu, preview, paste, answer…); `MINE_FILES_TAG=x` marca o título e `MINE_FILES_BOOKMARKS` troca o arquivo de favoritos. O `smoke.sh` tem uma seção do Arquivos.
- **Ícones (2ª rodada):** formas próprias (pasta de duas camadas, folha com dobra) geradas em SVG com as cores do tema em `Art.qml` (data: URL, trocam sozinhas com o tema) + emblema: glifo da linguagem (Nerd Font já instalada; `FONTES.md`) ou da pasta especial. Abaixo de 28 px, arquivo vira só o glifo (Zed). Cor de pasta: `metadata::mine-color` do gio (nome semântico harmonizado com o destaque, ou `h:<matiz>`).
- **Estilos:** `Settings.filesIconStyle` (layers | flat | line | system), exportado como `iconStyle`; desenho em `apps/files/shapes.js`. A escolha fica em Configurações › Tema e cores › Ícones (a página Aplicativos só aponta para lá).
- **Troca de tema:** `Theme.swap` passa pelo `apps/files/ThemeFade.qml` + `FadeLayer.qml` (cópias das do shell) e funde as cores e as pastas na GPU. O shader compilado tem cópia em `apps/files/shaders/`: o Quickshell não lê arquivo fora da pasta do app (`qs-blackhole`).
- **Ícone desenhado nítido:** o Qt ignora o `sourceSize` de SVG em `data:` URL e rasteriza no tamanho do próprio SVG (sem `width`/`height`, o viewBox de 48), ampliando depois. Por isso `shapes.js` recebe `px` e põe `width`/`height` no `<svg>` (`FileIcon.px` = tamanho × devicePixelRatio). Além disso, posições em pixel inteiro: `pixelAligned` na grade e na lista, x/y arredondados na célula, na prévia, nas propriedades e nos diálogos (que também param em escala 1 exata). `smooth: false` foi tentado e serrilhava.
- **Ícone da dock:** `AppThemes.filesIcon` grava `~/.cache/quickshell-mine/icons/mine-files-<md5>.svg` e põe a url em `Icons.overrides` (quem chama `Icons.path()` num binding refaz quando o tema troca); a cópia `~/.local/share/icons/hicolor/scalable/apps/mine-files.svg` serve aos outros programas (`Icon=mine-files`).
- **Testes:** a instância de teste roda como `qs -p shell.qml` (caminho relativo) e as sondas vão por `qs ipc --pid`; nunca mire pela classe `mine-files` nem por `qs -p <caminho completo>`: o usuário pode ter o Arquivos aberto. `MINE_FILES_THEME=<json>` troca o tema só da instância de teste.

### Desempenho medido
- Seletor e shaders medidos novamente em 22/11. Consulte os resultados do commit `64ea01e` e o [método de otimização](DESEMPENHO.md).
- Parado, o shell gasta ~4% de CPU. O visualizador fica só na tela principal, na GPU, e pula quadros iguais.
- Memória: ~830 MB (EGL só da NVIDIA; 17 janelas). Cada janela custa ~12 MB.

## Próximos passos (combinados ou propostos)

- [ ] **Plano "Lucid + Liquid Glass" (06/12, o usuário liberou mudanças radicais; uma etapa por vez, agente único por etapa):**
  1. **Vidro do compositor no minebars** (feito, desligado por padrão): `glass.cpp/.hpp` + `glassShaders.hpp`, porte do caminho de janela do hyprglass (BSD-3, aviso mantido) com o pomme fixo; `plugin:minebars:glass_enabled` (padrão false) e `glass_theme` (dark/light), tag `mine_noglass`, sem vidro em tela cheia/janelas opacas/lâmpada mágica; `no_blur` entra e sai com o vidro; cache do fundo por janela (zero reamostras parado, ~1 ms GPU por mudança do fundo, ~0,3 ms por janela). Testado num Hyprland aninhado e carregado no real em 06/12. Pendente: interruptor nas Configurações (etapa 2), cor da barra mais clara com o vidro, vidro durante a lâmpada mágica. O hyprglass foi descarregado (o hyprpm dele descarregava o minebars).
  2. **Material do shell** (feito em 06/12): `Settings.material` (solid/glass/liquid, vazio = deduzido de `glass`), `setMaterial`, `toggleGlass` (o botão Vidro volta ao último material com vidro); Liquid Glass liga `glass_enabled`/`glass_theme` ao vivo (reapplyLive, timer) e carrega o minebars também fora do modo tradicional (barras desligadas); barra da Minebar com alfa 0x2e no liquid; Arquivos lê `material` e tem os três materiais (Frost desenha o LiquidGlass com `Theme.liquid`; folha sob a barra, borda de rolagem num Loader, lateral flutuante, conteúdo sólido); blur do vidro do compositor no padrão do hyprglass (2.0 × 3 passes: o do pomme deixava texto de trás legível); escolha de três cartões no topo de Tema > Transparência. Antes: escolha "Sólido / Glassmorphism / Liquid Glass" nas Configurações; Liquid Glass liga o vidro do compositor nas janelas e o `LiquidGlass.qml` (pomme portado) nos controles; o Arquivos ganha a opção de verdade e a cópia `apps/files-liquid` some.
  2b. **Vidro do compositor nas barras e na moldura** (pedido do usuário em 06/12, depois da correção da lâmpada mágica): portar o caminho de camadas do hyprglass (`GlassLayerSurface`: hook de `renderLayer`, redirecionar a superfície para um quadro temporário e usar o alfa dela como máscara; modo `contour` para a borda seguir cada forma) para o minebars, ligado só no Liquid Glass e só nas camadas do shell (`mine-frame`, barras e painéis), com o FrameSdf desenhando a forma; testar no Hyprland aninhado.
  3. **Configurações no modelo do Lucid** (3a, 3b e 3c feitas em 07/12): páginas em grupos num modelo único, trilho lateral com busca e títulos de grupo, cabeçalho que encolhe, voltar/avançar, páginas montadas com cartão + linha e controles próprios, prévias reais; revisar os bugs de cada página no caminho.
  4. **Movimento e minimalismo:** tokens do M3 Expressive (espacial só em transformação, efeitos 150–300 ms, entrar 320/sair 190, escala global), camada de estado comum (hover/press), tipografia por papéis; aplicar em painéis, popups e listas.
  Aprendizados e números em `LEARNINGS.md` (seções de 06/12).

- [ ] **Ideias do LunariaOS (o usuário escolhe):** chips de categoria no launcher; pílula com ícone e nome do app embaixo das janelas no Overview; cartão de mídia tingido pela capa na ilha; hora por extenso como estilo da tela de bloqueio; uma curva de saída única no sistema (`cubic-bezier(0.22, 1, 0.36, 1)`).
- [ ] **Leitura por pasta:** quebrar `Settings.qml`/`SettingsWindow.qml` e as linhas longas das páginas, procurando bugs e repetição (custo alto de uso: combinar com o usuário).

- [ ] **Widgets:** o usuário testa com o mouse o arrasto com fantasma, soltar sobre outro widget e o arrasto em grupo. Avaliar se os outros widgets (usuário, tarefas, notas, timer, texto, imagem) também ficam com uma composição só, e se os layouts prontos antigos devem ser refeitos para a grade.

- [ ] **Arquivos — o usuário testa com mouse e teclado:** arrastar para outro app e soltar de fora, retângulo de seleção, Shift/Ctrl, setas, digitar para saltar, F2, Del, Ctrl+Z, espaço. Montar/ejetar um pendrive de verdade.
- [ ] **Arquivos como padrão de pastas:** o usuário decide. Comando: `xdg-mime default mine-files.desktop inode/directory` (hoje é `kitty-open.desktop`). Super+E abre o Thunar (`fileExplorer` em `~/.config/hypr/variables.lua`): trocar só se ele pedir (backup antes).
- [ ] **Arquivos — abas:** o usuário vê a faixa e testa com mouse (clique do meio, arrastar para a aba, Ctrl+Tab).
- [ ] **Arquivos — depois:** pasta que abre sozinha ao segurar um arraste (700 ms), senha para volume criptografado (hoje manda para o Thunar), "excluir de vez" onde não há lixeira (hoje só avisa). Thunar fica de reserva para smb/sftp, MTP e renomear em lote.

- [ ] **Boas-vindas:** uma tela no primeiro uso (DankMaterialShell e Noctalia têm).
- [ ] **Combinações que quebram:** testar as de barras e moldura (por exemplo barra solta + sem fundo + dividida em abas) e travar as quebradas.
- [ ] **Alt+Tab e Genshin:** conferir a troca de janela e a liberação do cursor ao segurar Alt esquerdo dentro do jogo.
- [ ] **Elástico:** o usuário compara com o Caelestia. Ajustar se ainda não estiver bom.
- [ ] **Launcher acoplado para dentro da moldura:** o modo solto precisa continuar como janela própria, por causa da animação do Hyprland, que é preferência do usuário.
- [ ] **Barras para dentro da moldura?** Elas também ficam um quadro fora de compasso quando empurradas por um painel. Mas na moldura (tela cheia), o relógio e o visualizador forçariam redesenhar a tela inteira e o desfoque. Medir antes.
- [ ] **Outras animações no FrameClock:** pílula das abas, OSD, Alt+Tab. Ainda usam NumberAnimation (timer do Qt).
- [ ] **Juntar as janelas pequenas** (volume, popup, Alt+Tab; ~12 MB cada) e decidir sobre um plugin C++. O usuário liberou programas C++ fora do Quickshell, como parte do pacote.
- [ ] **Transição de wallpaper:** localizar o pico isolado na aplicação da imagem. Comparar o momento da leitura, apresentação do último quadro, atualização da paleta e exportação do tema.

## Problemas conhecidos

- **Abertura a frio:** o pico histórico de ~110 ms foi medido antes do cache de miniaturas. A medição recente esperou a inicialização do shell. Uma primeira abertura imediata após o login, com cache vazio, ainda precisa de medição própria.
- **Troca de cores:** a troca única ainda custa um quadro de ~40 ms no fim da transição de wallpaper.
- **Avisos no log:** os "qt.svg Duplicate unique style id", "Cannot create children for a parent that is in a different thread" e "Requested image from unknown handle" são antigos e conhecidos.

---

## Registro (mais recente primeiro)

### 2026-12-08, Claude — linha quadrada no canto do vidro, lente comum em QML, painel de edição dos widgets

- **Linha quadrada no canto (Arquivos e qualquer janela sem barra do plugin):** a borda do Hyprland (1 px) também reserva espaço e o plugin a contava como barra nos quatro lados; o limite da "zona da barra" com o corpo (que refrata mais, `bodyBoost`) virava uma moldura reta a ~5 px da borda. `barExtents()` (sem a borda) decide se há barra (`wanted`) e `barSides()` dá a zona da barra só nos lados com barra de verdade, medida da beirada do vidro (com a borda); a caixa do vidro (`glassBox`, `damageEntire`, `onCommit`) continua com o espaço reservado inteiro — sem a borda ela parava 1 px antes e o fundo cru aparecia numa fresta (o usuário viu o vidro "mais distante das bordas"). Conferido por captura: canto do Arquivos uniforme e terminal com barra sem fresta. A/B por captura de uma janela de teste: some com Distorção 0, não muda com Reflexo 0; depois da correção, canto uniforme. Testadas e descartadas: direção da refração pela normal do bisel (vinco na diagonal) e `edgeDir` com expoente 3 (sem efeito).
- **Liquid Glass em QML num lugar só:** `ui/LiquidLens.qml` + `shaders/liquidlens.frag` (era `deskliquid`), com os controles do Material e a luz da paleta embutidos; os cartões da área de trabalho e o painel de edição usam só ele. O vidro do compositor (janelas, barras, moldura, painéis, lâmpada mágica) já era um código só no plugin. O Arquivos fica com a cópia dele (`apps/files/shaders/liquid.frag`): `qs -p` não lê fora da pasta do app.
- **Painel de edição do widget:** lado oposto pela posição salva do widget (`fx`), não pela busca do cartão na tela (às vezes falhava e o painel abria por cima); no Liquid Glass o fundo é a `LiquidLens` (tinta 0,72), sem a borda de 1 px.
- Conferido: smoke ok; edição aberta e fechada por IPC sem erro no log. O painel não foi visto na tela.

### 2026-12-08, Claude — apps em segundo plano com a bandeja do sistema

- O grupo de apps em segundo plano do `WorkspacesModule` junta, sem configurar app por app, os itens da bandeja (`SystemTray.items`, menos passivos e `Settings.trayHidden`) e os workspaces especiais com janela. O mesmo app nos dois aparece uma vez (casamento: id do item sem `_status_icon_N`, ex. `discord_status_icon_1` → `discord`, contra a classe da janela): clique abre o workspace especial; senão `activate()`. Clique direito = menu do app (BarPopup "traymenu"), meio = `secondaryActivate`, roda = `scroll`.
- Ícone: primeiro o de bandeja do tema (`<app>-tray`, `-indicator`, `-panel`, `-tray-symbolic`; o Papirus tem `discord-tray`), maior (0,8) por causa da margem dos ícones de painel; senão o que o app manda. Em silhueta na cor da barra (opção `trayMono`, padrão ligada).
- Por que o Claude "sumia": o app de desktop fica na bandeja ao fechar a janela (item `Claude_status_icon_1`), e a barra do usuário não tem o módulo de bandeja; agora ele aparece no grupo.
- Conferido: smoke ok; Discord (ícone do tema), Claude e rede vistos na barra em pé.

### 2026-12-08, Claude — medição de fluidez dos painéis, ícones que faltavam, coluna dos workspaces

- **Fluidez (pedido do usuário: o vidro está com baixo fps?):** compositor a 60 fps cravados nos três painéis, quadro inteiro ≤ 13 ms com `glFinish` (vidro incluído). Por quadro do Hyprland, a moldura entrega quadro novo em 40/41 (Início), 37/37 (seletor), 38/38 (lateral): a subida é 60 fps na tela. O `diag bench` do Qt marca ~30 fps no Início porque o relógio de animação segue outra janela quase vazia (QSG_RENDER_TIMING: uma janela a ~35 ms, render 0 ms) — não é o que aparece. Duas hipóteses testadas e descartadas (camada no conteúdo durante a animação; `Behavior on fprog` desligado no modo preso), mudanças desfeitas. Sobra a refração da borda escorregando sobre o fundo parado; pendente o teste do usuário com Distorção 0.
- **Medição no plugin (fica):** `plugin:minebars:glass_debug = 1` ao vivo anota por quadro em `~/.local/state/quickshell-mine/glass-frames.log`: monitor, intervalo, quadro inteiro, até a GPU acabar (com `glFinish`) e quantos quadros novos a camada `mine-frame` mandou. Desligado não custa nada.
- **Ícones que não existiam:** `web_asset` (Janelas tradicionais), `minimize` (Lâmpada mágica), `arrow_expand` (widget de imagem) entraram no `Ico` como `appWindow` (F0614), `minimize` (F05B0), `arrow_expand` (F0616).
- **Workspaces:** coluna/linha centralizada (`horizontalItemAlignment`/`verticalItemAlignment`): o ícone do app em segundo plano, mais largo que as bolinhas, deixava tudo torto; ícone em 0,86/0,6 do tamanho.

### 2026-12-08, Claude — apps em segundo plano, dock com arrastar e segurar, navegadores maiores, Arquivos

- **Atenção:** o shell em uso tem `settings.watchFiles: false`: editar QML não recarrega nada; só o reinício (e o Arquivos só reabrindo o processo).
- **Workspaces:** a pílula com o nome do workspace especial (cortada pela faixa da barra em pé e às vezes presa: o `lastIpcObject` do monitor não atualiza sozinho) virou **apps em segundo plano**: um ícone por workspace especial com janela (menos `special:min`), do tamanho de um workspace; clique = `hl.dsp.workspace.toggle_special`; o aberto marcado; dica com o nome. O aberto vem do evento `activespecial` (`Hyprland.onRawEvent`). Opção `bgApps` (padrão ligada).
- **Dock:** `DropArea` em cada app aberto: segurar um arquivo arrastado 650 ms traz o app para a frente (`raise`: volta do special:min, foco, por cima); soltar na dock não faz nada.
- **Navegadores:** na regra de abertura das janelas tradicionais, navegadores (lista `mineBrowsers` no `HyprConf.floatLua`) abrem com 82 % × 86 %, centralizados; as janelas pequenas deles (< 45 %) ficam como vieram.
- **Widgets Liquid Glass:** a lente lê o wallpaper nítido (`frostSharp` = `fsrc`) com desfoque leve de 9 pontos no shader (força = Desfoque × 1,6 texels): no fosco máximo a refração sumia.
- **Arquivos:** faixa da lixeira com `z: 2` (a lista, que no Liquid Glass começa no alto, roubava o clique do "Esvaziar"/"Restaurar"); barra de rolagem sempre à vista quando há mais do que cabe (apagada parada, acende ao rolar, engrossa no hover, começa abaixo da barra); área de arquivos mais densa (`liquidA` 0,78/0,82) e faixa de rolagem quase opaca.
- **Listra do seletor (aberto):** registro temporário no plugin mostrou o campo do contorno refeito a cada envio da moldura (75/75), então não é ele. Suspeita: a própria refração da borda (100 px) escorregando enquanto o painel sobe. Pedido ao usuário: testar com Distorção 0.
- Conferido: smoke ok depois do reinício; ícone do Discord na barra em pé visto inteiro.

### 2026-12-08, Claude — vidro de janela opaca só na faixa, botões do Arquivos, paleta "auto", atualizações num lugar

- **Janela opaca com barra (pedido do usuário: verificar gasto):** a amostra cobria a janela inteira (cópia + desfoque + o Hyprland redesenhando todo o fundo dela no live blur) e qualquer mudança atrás do corpo pedia amostra nova. Agora `CMineGlass::sampleBox` = faixa da barra + alcance da refração (`stripReach`, `refractionStrength*50+4` px); o `boundingBox`/`needsLiveBlur` usam essa caixa; o `onCommit` só marca a janela opaca pela faixa; `mapToBox` converte o mapa para o UV da caixa inteira a cada quadro; `renderFrozen` com amostra só da faixa recorta nela (`m_sampleStrip`). Conferido: faixa da barra do Brave idêntica pixel a pixel antes/depois.
- **Arquivos:** botões da janela no canto (x 0 / largura, y 0), como nos apps com a Minebar, e `z: 10` — a folha, que no Liquid Glass vai até o alto, estava por cima deles e roubava os cliques. O processo do usuário precisa reabrir (sem `watchFiles` fora do modo dev).
- **Paleta "auto" (decisão delegada pelo usuário):** neutral só com colorfulness < 20 (era 40; o wallpaper vermelho media 38 e saía cinza); cache `-v4`. Agora o destaque é #a6cbe6.
- **Atualizações num lugar só (decisão delegada):** ações em Energia; Aplicativos mantém o estado e "Ver atualizações"; Conta virou link para Energia › Atualizações.
- **Aberto:** a listra no vidro do seletor subindo continua; o campo do contorno em rajada não resolveu. Falta ver a subida acontecendo (o Brave cobria a tela).

### 2026-12-07, Claude — widgets da área de trabalho com Liquid Glass

- No Liquid Glass os cartões de estilo fosco usam `shaders/deskliquid.frag` (wallpaper desfocado da região do cartão, refração da borda do pomme na escala do cartão — `refrFor`: Distorção × 100 px × min(lado/400, 1) —, tinta do cartão e linha de luz na `Theme.glassLight` com a força de "Reflexo na borda" × 2); o `GlassRim` sai nesse caso (não dobra o contorno). Feito em QML de propósito: atrás dos widgets só há o wallpaper, e a camada do compositor (`mine-desktop` em glass_layers) poria vidro dentro das letras do relógio e da data, além do custo do campo de contorno em tela cheia.
- A tinta do fosco também passou a usar `Theme.glow` (luz da paleta) em vez do branco.
- Conferido: smoke ok, sem erro no log. Não visto na tela (Brave cobria os widgets): o usuário confere.

### 2026-12-07, Claude — etapa 3c (bugs das Configurações)

- Checagens por script (todas limpas): chaves `Settings.x` das páginas existem; nada grava em readonly/função; ids de página usados existem; `def` dos sliders batem com os padrões; pares lido/gravado iguais; membros de singletons existem. Agente abriu as 33+ páginas por IPC sem erro novo no log.
- Corrigido: PageDisplay "Aplicar posição" lia `page.sel.name` sem monitor selecionado (TypeError) → `enabled: !!page.sel`; PageBars tinha dois "Esperar antes de mostrar" (barra e ilha) → os da barra viraram "... a barra"; PageTerminal "Transparência" com `Math.min(80, …)` no `def`/`value` (fundo base abaixo de 20 % saía do intervalo).
- Falso alarme meu: `settingsReveal` é lido pela `SettingsWindow` (`takeReveal`), e o padrão do Terminal era expressão.
- Aberto: "Verificar atualizações" em 3 lugares (Conta, Energia, Aplicativos), todos chamam `SystemGuard.checkUpdates`; sugestão: deixar em Energia e só status + link nas outras (decisão do usuário).

### 2026-12-07, Claude — Arquivos: janela toda de vidro, hover e borda de rolagem

- **Escolha do usuário:** "Janela toda de vidro" (entre isso, invertido e lateral flutuante). No Liquid Glass a área dos arquivos tem o tom do vidro mais denso (`liquidA` 0,6 escuro / 0,66 claro) e a lateral o mais leve (0,22/0,18); saiu a folha separada com sombra (Frost só fora do Liquid); a folha vai de ponta a ponta e a barra flutua por cima.
- Faixa de abas só com 2+ abas (em todos os materiais); sem ela, os botões da janela (`WinButtons`) descem para a linha da barra, que deixa o lugar deles (`bar.wbRoom`); arrastar a janela pela linha da barra (dragBar) e pelo vazio do caminho (`PathBar.moveWindow`; clique sem arrastar continua editando).
- Hover: a dica some ao clicar (`IconBtn` onPressed) — era ela que cobria o atalho no menu; botões da barra com 6 px entre si e 12 px da borda.
- Borda de rolagem: saiu o desfoque com máscara (cortava seco e manchava os ícones); fica o esmaecimento no tom do vidro da área (`paper` = winTop com `liquidA + 0,3`). As lentes da barra ficam sem fonte de desfoque (só clareiam).
- Conferido: smoke (inclui o log do Arquivos) ok. Não visto na tela: o usuário confere.

### 2026-12-07, Claude — Arquivos mais limpo e vidro na paleta

- **Arquivos (agente, apps/files):** uma barra só, sem pílulas: [lateral] [voltar] [avançar] [caminho em texto com chevrons] … [busca que abre no lugar] [um botão de modo com menu] [menu]; o terminal foi para o menu (F4 continua). Faixa de abas só com 2+ abas (com uma, só a faixa baixa dos botões da janela). Lateral de ponta a ponta com os cantos da própria janela (saiu o cartão afastado com raio 20 do Liquid Glass). `IconBtn` com fundo no pressionado. Arquivos: `FilesWindow.qml`, `PathBar.qml`, `IconBtn.qml`; backup em `backups/files-clean/`. Não visto na tela (o usuário confere). Pendente apontado pelo agente: a folha de conteúdo usa `frostR - 2`, não concêntrico.
- **Vidro na paleta:** plugin com `glass_tint` e `glass_rim_color` ("rrggbbaa", vazio = o tom fixo/branco), ao vivo, só redesenho. `HyprConf.glassLua` manda a tinta (fundo do tema puxado 16 % para a principal, alfa 0,34 escuro / 0,42 claro) e a borda (principal clareada). No QML, `Theme.glassLight` (o branco do vidro puxado para o destaque) nas pílulas/cápsulas foscas e `Theme.glassTone` em `gl`/`glc` (6 % do destaque + a luz leitosa). Paleta neutra continua neutra.
- **Por que o usuário via cinza:** `themeVariant` "auto" escolhe `neutral` quando a colorfulness do wallpaper < 40 (material.py); o wallpaper atual cai aí e a paleta inteira sai cinza (destaque #c1c7ce). Decisão dele se quer outro limite ou outra variante.

### 2026-12-07, Claude — listra no vidro do seletor subindo

- **Causa:** o campo do contorno do vidro das camadas (`CField`, glassLayer.cpp) reconstruía no máximo a cada 33 ms. Com a moldura mudando de forma todo quadro, a faixa que acabava de crescer ficava "fora" do contorno velho e saía com a refração inteira da borda: uma listra (com o vermelho do wallpaper) andando aos trancos.
- **Correção:** rajadas curtas reconstroem todo quadro (`LIVE_BURST` 1,2 s; a rajada termina após `BURST_GAP` 250 ms sem mudanças). O que muda sem parar volta aos 33 ms depois disso.
- Conferido: compilou, carregou. Smoke: a 1ª rodada acusou CAIU no Arquivos "menu (fechar)" (o IPC do app não respondeu em 0,4 s), a 2ª passou inteira; fique de olho se repetir. A captura da subida pegou uma janela do usuário atrás do painel e foi apagada sem análise: o usuário confere.

### 2026-12-07, Claude — Início e seletor de wallpaper sem elástico

- Pedido do usuário: animações do seletor e do Início (Super) simples como a do launcher, sem elástico, sem mudar escala, só movimento.
- Preferência do usuário (com o pedido dele): `animCfg.use.home` e `use.picker` = a curva do launcher ("Seletor wallpaper", 0.40/0.00/0.20/1.00, 550 ms, sem passar do ponto); saíram `out.home` e `out.picker` (Mola firme), então fechar usa a mesma curva. O alvo "home" também move o painel lateral, a visão geral e a prateleira. Backup do settings.json em `~/.local/state/quickshell-mine/backups/settings.json.bak-20261207-anim`.
- Código: sem escala nos cartões do seletor (o destaque do centro e o hover ficam na opacidade) e no Início flutuante (só desliza).

### 2026-12-07, Claude — etapa 3b e vidro na lâmpada mágica

- **3b (Configurações):** a `SettingsWindow` desenha o título da página numa barra fixa que encolhe com a rolagem (26 → 18 px, barra de 56 px, tudo de `pageFlick.contentY`); as pílulas "Nesta página" grudam sob ela; rolar até uma seção compensa a barra. Kit: tokens novos no `SetK` (`iconSize`, `bar`, `fSub`, `fBar`, `hoverA`, `pressA`, `dividerA`; raios do tema), um só estilo de divisória, menos contornos, nada encolheu. Cada página termina num `SetSection "Avançado"` com um `SetExpander "Mais ajustes"` e um `SetGroup` (novo, com `lazy` como o do expander) por origem. `PageBars.tabFor()` leva a busca à aba certa. Corrigido depois do agente: `lazy` dentro de `SetGroup` derrubava o shell (o `SetGroup` ganhou o `lazy`), e saiu o `onSettingsSubChanged` que sobrava da 3a.
- **Lâmpada mágica com vidro de verdade:** o transformador do genie desenha o vidro na própria malha (`Glass::meshGlass` → `CMineGlass::renderMesh`, programa `MINE_MESH` com vértice próprio), lendo o fundo do `mainFB` a cada quadro: o wallpaper fica parado e só a forma do vidro anda. Antes a amostra congelada ia dentro do quadro da janela (o fundo viajava junto) e, ao restaurar, sem amostra guardada, não havia vidro. Uniformes do vidro num `glassUniforms` comum.
- Pedidos do usuário na fila: widgets da área de trabalho seguindo o Liquid Glass; depois, uma revisão para deixar as interfaces mais limpas (menos efeito acumulado).

### 2026-12-07, Claude — vidro some da barra de janelas opacas (Brave)

- **Causa:** `Glass::wanted` recusava janelas opacas (`presentation().opaque()`), e a janela só vira opaca com alfa 1, depois do esmaecer de abertura: a barra começava com vidro e trocava para o desfoque.
- **Correção:** janela opaca com barra (decoração reservando espaço) continua com vidro, recortado à faixa da barra (`barStrip` + `clip` no `applyGlass`); sem barra, segue sem vidro. Se o dano não toca a faixa, nada é desenhado.
- Conferido: compilou e carregou, smoke ok. A captura da janela de teste não deu (abriu atrás de uma maximizada); o usuário confere no Brave.

### 2026-12-07, Claude — etapa 3a: Configurações em páginas pequenas

- 6 grupos e 36 páginas, uma por assunto (Início; Aparência: Tema, Material, Formas, Fontes/ícones/cursor, Wallpaper, Animações, Visuais salvos; Shell: Barras, Moldura, Painel Início, Launcher, Notificações, Visão geral e cantos, Painel lateral, Área de trabalho, Bloqueio; Janelas: Janelas, Janelas tradicionais, Atalhos; Sistema: Som, Rede, Bluetooth, Monitores, Mouse e teclado, Energia, Data/hora/idioma, Aplicativos, Terminal, Ferramentas; Sobre: Conta e Sobre). Só mudaram de lugar: chaves e lógica iguais.
- Novas: PageMaterial, PageShapes, PageFonts, PageFrame, PageOverview, PageLeft, PageLock, PageClassic, PageBluetooth. Removidas: PagePanels, PagePanelsMore. `settingsSub` saiu do Settings.
- Ids antigos valem pelo `aliases` do SettingsWindow (look→theme, blur→material, hypr→win, panels→home, more→overview, system→input, session→power, wallpaper→wall, about/profile→account); `compParts`/`animTargets` apontam para as páginas novas; busca indexa uma fonte por página.
- Fora do plano: "Sombra dos widgets" foi para Área de trabalho; seções-ponte (Monitor/Atalhos em Janelas, Cursor em Mouse e teclado, Luz noturna antiga em Monitores) saíram; a página `home` aparece como "Painel Início".
- Conferido: smoke com as 36 páginas, ids antigos por IPC, busca, telas de Material/Janelas tradicionais/Bloqueio/Monitores/Visão geral. Backup em `~/.local/state/quickshell-mine/backups/settings3a/`.
- Próximo: 3b (cabeçalho que encolhe, cartões mais limpos, um "Avançado" por página), depois 3c (bugs por página).

### 2026-12-07, Claude — o shell caiu sozinho às 08:54

- **O que se sabe:** o usuário mexia nos controles novos do Liquid Glass (ficaram janelas 260 %, reflexo 0 %) e o shell sumiu; ele reiniciou o PC às 08:55. O journal só tem `error in client communication (pid 19366)` do Hyprland às 08:54:04 (o Hyprland desconecta um cliente que erra o protocolo ou para de ler o socket); outras duas às 08:45 e 08:46 com pids desconhecidos. Sem coredump e sem relatório em `~/.cache/quickshell/crashes`. O log do qs se perdeu: o `mine-shell` sobrescrevia o `shell.log` a cada início e o do qs fica em `/run` (some no reinício).
- **Reprodução:** 35 mudanças rápidas por IPC em `liquidWindowDistort` e `liquidBlur`: o shell continuou de pé. Não reproduziu.
- **Suspeito principal:** o Quickshell 0.3.2-1 do extra foi compilado com o Qt 6.12.0 e o sistema está no 6.12.1 desde 30/11; o próprio qs avisa que isso deve causar travamentos. O Arch ainda não publicou a recompilação.
- **Mudança:** `~/.local/bin/mine-shell` (backup `.bak-20261207`, espelho `bin/mine-shell`) guarda o log da execução anterior em `~/.local/state/quickshell-mine/shell.log.1`. Na próxima queda, ler esse arquivo.
- **Quickshell recompilado (09:09):** o usuário compilou o 0.3.2-1 do PKGBUILD oficial com o Qt 6.12.1 (`~/dev/quickshell-pkg`). O git.outfoxxed.me dava erro 500, então a fonte foi trocada para o espelho `github.com/quickshell-mirror/quickshell` no commit da tag v0.3.2 (`4f508be`). O aviso do Qt sumiu do log e o smoke passou. Veio junto o `quickshell-debug` (205 MB de símbolos, úteis num backtrace). Quando o Arch publicar um pkgrel novo, o `pacman -Syu` substitui o local.

### 2026-12-07, Claude — vidro do compositor: linha preta, mais distorção, desfoque leve

- **Linha preta na borda das camadas (barra esquerda):** a refração do pomme puxa a amostra até 100 px para dentro (`refractionStrength × 50`); na barra da esquerda isso caía fora da tela, onde a amostra é limpa para preto (`clamped` em `sampleBackground`). Agora o mapa da amostra guarda a área com pixels (`validMin/validMax`) e o shader do vidro e o do desfoque prendem a leitura nela (uniform `validUV`). Medido por captura da região da barra: a linha de ~27 de brilho sumiu.
- **Distorção maior atrás das janelas (pedido do usuário):** só no corpo da janela a refração ficou 1,6× mais forte e a borda que refrata 2,2× mais larga (`BODY_REFRACTION_BOOST`, `BODY_BEZEL_BOOST`). A faixa da barra de título (o que a decoração reserva, uniform `barInsetPx`) e as camadas ficam com o pomme; a transição tem 8 px abaixo da barra. A iluminação (fresnel, brilho, sombra) continua com a borda original: só a lente mudou.
- **Desfoque:** o usuário testou sem desfoque (só distorção, amostra em resolução cheia) e pediu um desfoque leve. Ficou `BLUR_STRENGTH 1.0` × 3 passadas em meia resolução (≈ metade do sigma do 2.0 anterior).
- **Parâmetros ao vivo (pedido do usuário):** desfoque, refração, reforço nas janelas e linha clara viraram chaves do minebars (`glass_blur` 1.0, `glass_refraction` 2.0, `glass_window_boost` 1.6, `glass_rim` 0.18; padrões = o que o usuário aprovou). O plugin lê na hora e, quando mudam, pede amostra nova a todas as janelas (`bumpAll` + `refresh`) e camadas (`GlassLayer::invalidate`). Faixas presas no plugin: desfoque 0–2 (acima, o raio passa das 8 amostras do shader e aparecem linhas; 0 = sem passadas e amostra em resolução cheia), refração 0–4, janelas 1–3 (a largura da lente acompanha: `2v − 1`), linha 0–1.
- **Configurações:** em Tema e cores › Transparência, com Liquid Glass, quatro controles (`Settings.liquidBlur`, `liquidDistort`, `liquidWindowDistort`, `liquidRim`, em %), salvos também nos Visuais. `HyprConf.glassLua` manda as chaves; o `glassSig` do HyprSync aplica ao vivo. Testado por IPC: desfoque 0 muda o vidro na hora e voltar a 100 % devolve a imagem idêntica (diferença 0).

### 2026-12-03, Claude — limpeza por etapas depois da auditoria

- **Auditoria:** 6 agentes (Sonnet) leram o shell inteiro por pastas e listaram ~200 itens (bugs, opções sem efeito, design, código morto). Implementação dividida por dono de pasta.
- **Incidente:** os 6 implementando ao mesmo tempo bateram no limite de uso no meio; depois do reboot do usuário o shell não carregava (`DwParts.Badge` sem `shape/fg/padding` ainda usados por CalmWeather/DwTimer; `Keys.onHomePressed/onEndPressed` não existem; `withAuto` tirado do CardStylePicker). Corrigido; cópia do estado pela metade em `~/.local/state/quickshell-mine/backups/parcial-20261203/arvore-parcial.tar`. **Regra nova do usuário: um agente por etapa.**
- **Etapa 1 (config/services/frame/left), commitada:** IA sem mensagens "note" no histórico e sem baixar imagens do Markdown; rolagem da IA não puxa para baixo; página do painel esquerdo descarrega fechada; cantos ativos disparam uma vez por visita, rastreiam tela cheia com "Desativar em tela cheia" e criam as zonas de baixo com a roda; `Timers.forget(wid)` e limpeza de órfãos; tradutor com `--`; clima por HTTPS (ipwho.is); antiFlash no `ruleSig`; aviso de download sem contar o curl do shell; modo jogo sobrevive a reinício/recarga; `lightMode` só com tema; OLED só no escuro; `cardHi` visível no claro; `DateTime.time` respeita `secs` falso; OpenAI local sem chave; atualizar pelo terminal escolhido; removidos homeCols, wpDuration, wpEasing, HyprConf.groups, Brightness.use/release. O HyprConf também leva o maximizar pelo plugin (trabalho do Codex de 30/11).
- **Etapa 2 (bar/panels), commitada:** cartões e dicas das barras na tela certa (telas extras); avisos com "Mostrar notificações" desligado expiram sem som; chips da barra só aceitam o botão que usam; ilha vertical em coluna e relógio 12/24 h; teclado na tela fixado reabre no boot; volume da barra respeita o teto (com a guarda); visão geral no monitor principal; textos fixados escondidos no modo seguro; overlay de jogo só carrega o que está à vista; cava só com o módulo visível; dock com ampliação centrada; cores fixas trocadas por tema (bateria, medidores, claro sobre escuro na tela de bloqueio/energia/visão geral); launcher sem a barra de destaque e com "Favoritar" no clique direito. Novos: `ui/LockBackdrop.qml` (fundo comum de bloqueio e energia), `services/Kbd.qml` (layout do teclado), `services/Privacy.qml` (fluxos de microfone/tela). Chave `visAllScreens` removida.
- **Etapa 3 (settings + páginas A–L), commitada:** "Restaurar tudo" dos atalhos não trava mais a página; clicar no estilo de barra já marcado não apaga os ajustes; janela de configurações não nasce visível; opacidades das barras alcançam 4 %; opacidade dos cartões só no fosco (35–100); avisos de que os ajustes de esconder valem para todas as barras; "Esconder" do launcher avisa quando não acha; massa da mola em valor real; sem `force_no_accel` e sem "Janela de configurações" na interface (chaves ficam); opções da bandeja/CPU/memória/volume na página Barras; cores mostradas = cores desenhadas; contornos/traços legíveis no claro; `SetTip` (dicas nos botões só de ícone); textos ≥ 11 px; miniatura do estilo de cartão com o wallpaper real.
- **Etapa 4 (páginas N–W + miclevel.py), commitada:** arredondamento do Hyprland só com "Ajustar cada canto"; confirmação de energia com padrão 3; cores do esquema com restaurar; medidor do microfone sem `pw-cat` órfão (filho do python, PDEATHSIG) e com aviso quando falta; opções de notificação só no estilo que as usa; tamanho dos workspaces da visão geral com máximo real; luz noturna desabilitada sem hyprsunset e horário validado; aviso de custo do "Escurecer clarões"; saem da interface o "Avançado" da moldura, os 5 cintilos e 3 fontes de um widget só (chaves ficam); seção "Formas e superfícies"; teclas fixas nos textos trocadas por link para Atalhos; "Traduzir para" grava trTarget; bateria crítica não passa da baixa; modo claro/OLED desabilitados quando não valem.
- **Usuário religou `mine:float_all` em 03/12** (borda neutra conferida).
- **Etapa 5 (home/ui/terminal/tools), commitada:** abas do Início descarregam fechadas (Bluetooth, Wi-Fi, letras paravam de rodar); listas de Wi-Fi/Bluetooth estáveis (ScriptModel); texto branco só sobre imagem; roda nos sliders do Início só com Ctrl; tradutor da tela cancela ao fechar e avisa erro; URLs `file://` codificadas; confirmações ao esquecer rede/dispositivo; estados completos nos controles base (hover, pressionado, foco, desabilitado); raios e tintas de seleção unificados; `ui/IconBadge.qml`; OptionsForm aceita `emptyText`; dicas da barra na tela certa (TipHover passa a tela); terminal padrão só grava xdg-terminals.list quando escolhido.
- **Arquivos: maximizar/restaurar** — o estado `maximized` do Qt fica trocado (janela nova nasce "maximizada" para ele) e o pedido de restaurar ia para uma janela normal; com a barra própria o botão chama `hl.plugin.minebars.maximize()` (janela em foco), como a Minebar. Testado com 2 janelas por sonda.
- **Animações (pedido do usuário):** curvas embutidas "Expressiva" (0.38, 1.21, 0.22, 1; 500 ms, a do Caelestia) e "Expressiva rápida" (voltou; o morph das formas a citava). No settings.json do usuário: abrir Início e seletor = Expressiva, fechar continua Mola firme, `frameElastic` 0 (era o que esticava o painel). Backup: settings.json.bak-20261203-anim. Se o usuário não gostar: opção sem elástico (ex.: "Desacelera"/"Padrão M3").
- **Etapa 6 (desktop/widgets/wallpaper), commitada:** alça da Imagem não encolhe no clique; DwWorld libera o clima; preset vazio renomeado "Vazio"; Rede não fica vermelha; timers de widgets apagados esquecidos (observador em DeskState → Timers.forget); wallpaper por monitor; modos centralizado/mosaico sem vídeo e transição escondidos; setSize sem sobrepor; Esc fecha o menu do desktop; notas sem perder as últimas teclas; drop de arquivos com %, # e ?; seletor volta a "local"; paleta tenta de novo após falha isolada; próximo/aleatório na pasta configurada (`Wallpaper.baseFiles`); opções sem efeito tiradas dos widgets (colorTrio, look do texto, tiles e details do clima, hideDone, "Automático" da frase) preservando valores salvos; `DwParts.Badge` e o `comp` enxutos (innerRole/innerAlpha/innerRadius/badgeShape/accentRole/scrim removidos com todos os usos); rowRole/rowFill/rowInk e greet no dwparts.js.
- **Limpeza completa.** Não verificado por mim (sem mouse): hover/press dos controles novos, arrastar widgets, drop na prateleira, Alt-clique etc. Próximas etapas, uma por vez: retomar cada agente, reiniciar, smoke, commit.

### 2026-11-30, Claude — código em pastas, código morto, borda roxa no foco e pesquisa do LunariaOS

- **Pastas:** os 233 QML soltos na raiz viraram módulos `qs.*` (mapa em `AGENTS.md`, "Mapa do código"). Feito por script (`reorg.py` no rascunho da sessão): move, acrescenta `import qs.<pasta>` só onde o arquivo usa tipos de outra pasta, troca `Qt.resolvedUrl("scripts/x").toString().replace("file://", "")` por `Quickshell.shellPath("scripts/x")` e reescreve os `Qt.resolvedUrl`/`import "x.js"` relativos à pasta nova. `dwparts.js` foi para `desktop/widgets/`, `oskLayouts.js` para `panels/`. Conferido antes de aplicar: todo tipo instanciado existe no Qt/Quickshell ou num módulo importado, e os 65 caminhos relativos existem. Reinício limpo e smoke.
- **Código morto removido:** `ArcRing.qml` + `shaders/arc.*`; `Settings.animCurve/setAnim/addDock`, `Theme.roleList`, `ThemeColors.wallColor`, `Looks.setGroups`, `DeskState.removePreset`, `DeskWidgets.handFonts`, `LeftAi.focusInput`, `IslandModule.pillH`, `Notifications` `swipe`, `NightLight.tempText`, `Collage.useCurrentAsBase` (nenhuma referência em QML, JS, scripts, configs do Hyprland nem shaders). Funções de IPC e propriedades que são uniforms de shader ficam, mesmo parecendo sem uso.
- **Duplicatas:** `appLabel/appIcon/volIcon` (Home e página Som) viraram `services/Audio.qml`; `devIcon` (HomeBt e página Rede) virou `Ico.device()`.
- **Borda roxa no foco (bug):** o plugin minebars chama `HyprlandAPI::reloadConfig()` ao carregar, sem o evento `configreloaded`. O `barsT` reaplicava só os botões; borda e sombra ao vivo voltavam às da config (`variables.lua`, primary a e6 = roxo). Agora `barsT` chama `reapplyLive()` (bordas, sombra e botões). Conferido após o reinício: `1affffff`.
- **LunariaOS:** não tem código público (distro Debian prevista para 2027; o site diz que as prévias são simuladas). Estudado o design pelos vídeos e pelo CSS do site; ideias no `LEARNINGS.md` e em "Próximos passos".
- **Ficou para depois:** quebrar os arquivos maiores (`config/Settings.qml` ~1.200 linhas, `settings/SettingsWindow.qml` ~940) e as 907 linhas com mais de 200 caracteres (75 em `PageBars`). Exige ler arquivo por arquivo; o usuário decide se faz.

### 2026-11-29, Claude — prévia das janelas do dock refeita

- O que o usuário viu como "bugado": a captura do Brave minimizado chega com `hasContent` mas transparente, e o cartão translúcido mostrava a janela de trás (o Claude) como se fosse a prévia; a do WhatsApp (917×1014) ficava esticada numa faixa no quadro fixo de 220×140. Não era a lâmpada (as capturas de janela são `standalone`, que ela já ignora). O cursor na foto era a mão normal.
- `BarPopup.qml` winsC: moldura de vidro 240×150 (fundo e borda acendem na cor de destaque ao passar o mouse), a captura em `ClippingRectangle` (raio 8) na proporção da janela (`constraintSize`), com fundo sólido nas visíveis (terminal translúcido) e o ícone do app por baixo nas minimizadas ou sem imagem; minimizada: uma captura só (`live: false`) e o selo "Minimizada"; X sobre a captura só ao passar o mouse; ícone e título embaixo. Clique traz a janela como o dock (da special:min volta ao workspace atual, foca, põe na frente) pelo endereço `"0x" + address` (o `lastIpcObject.address` às vezes vinha vazio). Sonda `diag winpop <classe>` / `diag winpop fechar`.
- Visto por grim: Brave (uma minimizada sem imagem com o ícone, outra com captura) e um terminal de teste ao vivo. Sem mouse: hover e clique.

### 2026-11-29, Claude — ícones da Minebar iguais aos do Arquivos e medição geral de desempenho

- **Ícones:** o Codex (sem créditos) deixou pela metade os traços vetoriais da Minebar no mesmo desenho do `WinButtons.qml` (`windowGlyph.hpp`, textura cairo em cache por tamanho, `buttonBoxAt`). Terminado e compilado; acrescentado o véu do botão sob o mouse como no Arquivos (preto 0,08 na barra clara, branco 0,12 na escura, pela luminância da cor da barra), com o índice do botão (`m_iHoverButton`) acompanhado a cada movimento em todos os estilos.
- **Desempenho:** ver "Medição geral em 29/11/2026" no DESEMPENHO.md. Configurações: janela flutuante reaproveitada (escondida), página assíncrona e descarregada ao fechar, `SysInfo` só aberta; busca e rolagem zeradas ao reabrir. Medido depois do reinício (mesma sonda, abrir e fechar): Visão geral 112–121 → 17–60 ms, Atalhos 105 → 71 ms, Tema e cores 110–121 → 46–52 ms, Animações 112 → 31 ms; o que sobra é o quadro de mostrar a janela de novo e um pedaço da criação da página. Escondida: 0,0 % de CPU, filhos só dbus-monitor e cava; a busca com "ir até o cartão" funciona. Memória logo após reinício + smoke ~930 MB RSS (o processo antigo também marcou 902 MB e desceu a 771 MB com o tempo). **Falta:** conferir com o mouse os ícones e o véu da Minebar.

### 2026-11-29, Claude — vidro cinza no modo claro (pré-multiplicação dupla no shader)

- O Qt entrega as cores do ShaderEffect já pré-multiplicadas e `shaders/pane.frag` (shell e cópia do Arquivos) multiplicava de novo: o branco a 55% virava cinza a 55%. Conta e medição batem: pílula (189,165,189) sobre fundo (246,200,247); branco 0,55 duas vezes dá (188,167,188). No claro era um véu cinza em pílulas, seções, cartões e na borda de luz; no escuro mal aparecia.
- Shader sem a segunda multiplicação (o literal do brilho virou `vec4(0.6)`, já pré-multiplicado), `.qsb` recompilados (`qsb --glsl "100 es,120,150" --hlsl 50 --msl 12`). Para o escuro não mudar (foi ajustado com o defeito), `Frost.dk()` entrega no escuro a cor escurecida do mesmo jeito (só os pontos de brilho mudam um pouco). Backup dos shaders antigos no scratchpad da sessão.
- Medido numa janela de teste do Arquivos no claro: aba ativa (233,220,250) e grupo (226,218,240) sobre fundo (195,183,212), mais claros que o fundo como deveriam. O shell (UiSeg, UiField, SetSection, HomeCard, Launcher, HomeTile) só muda no reinício.

### 2026-11-29, Codex — Propriedades e aplicativo padrão · `4469f1e`

A identidade do arquivo ocupa o cabeçalho. Geral mantém abertura, permissão de execução, dados e prévia na mesma superfície. Permissões reúne a matriz por dono, grupo e outros. O seletor compartilhado com Abrir com consulta o catálogo apenas enquanto aberto e distingue abrir uma vez de definir o padrão para o tipo MIME. O ajudante confirma o tipo antes da gravação e propaga o resultado às janelas. O duplo clique de um binário segue o aplicativo associado quando existe. [GIO](https://docs.gtk.org/gio/method.AppInfo.set_as_default_for_type.html)

Ensaios com dois editores e arquivos em um HOME temporário cobriram busca, cancelar, gravação sem abrir, abertura do segundo arquivo, escolha avulsa, Sempre usar, chmod, pasta, seleção múltipla e janela mínima. O teste nativo confirmou a abertura com +x e o aviso sem +x. A prévia de texto tinha um ciclo de dimensionamento durante a revisão. A altura agora deriva do texto com largura independente. Renderizações em claro, escuro e uma instância Wayland. Smoke final em 31 s. Sondas e imagens em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/arquivos-aplicativos/`.

### 2026-11-29, Codex — executar o Godot pelo Arquivos · `05643c0`

O Godot em Downloads já tinha modo 0755. O Arquivos mandava programas para `gio open`, e a sessão não tinha associação para `application/x-executable`. A ativação compartilhada por duplo clique, Enter e Abrir agora consulta o ajudante. Ele verifica o tipo e o cabeçalho ELF, inicia o programa com sua pasta como diretório de trabalho e comunica falhas à janela. Documentos e scripts seguem a associação do desktop. O botão de permissão passou para baixo do nome e do tipo em Propriedades e no Inspetor. A grade detalhada continua disponível.

A sonda offscreen reproduziu o encaminhamento anterior e testou a permissão 0644 → 0755 → 0644 pelo botão do diálogo, a execução com nome contendo espaços, cerquilha e parênteses, o diretório de trabalho e o encaminhamento de texto e script com +x. O botão de 34 px passou de y=630 para y=61 na área de 476 px, e coube também na área mínima de 136 px. A sonda aciona o sinal QML que recebe o duplo clique. O Godot real respondeu `4.7.2.stable.official.ed1daf0bf` a `--version` em um contêiner isolado. A interface gráfica do editor fica para confirmação no uso. O smoke completo com `--no-restart` passou em 31 s. A única janela do Arquivos foi reaberta pelo lançador com autorização e a seleção em Downloads foi confirmada pelo IPC. Ensaio para repetir em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/arquivos-executaveis/ensaio.py`.

### 2026-11-29, Codex — captura da duplicação pelo lançador após a atualização

A captura do usuário ainda mostrava duas fileiras. A consulta à sessão encontrou duas janelas da mesma instância do Arquivos, com prioridades de decoração 10 e 10005. O processo iniciou às 20h09min37s, e a instalação dos QML ocorreu às 20h10min08s (ctime, pois a cópia preservava o mtime). O lançador encaminhava a abertura por IPC à instância anterior. A observação automática dos QML do Arquivos é habilitada apenas em desenvolvimento.

Depois da saída dessa instância, duas aberturas consecutivas com `~/.local/bin/arquivos <pasta-temporária>` juntaram-se à nova instância. As três janelas ficaram com prioridade 10. As duas novas responderam com barra própria e flag sem moldura ativas, e cada recorte do canto mostrou somente três botões em uma fileira. A sonda fechou apenas as duas janelas que abriu. Nenhuma nova alteração no comportamento. Código da correção em `24e680a`. Para repetir, copie `launcher_test.py` para uma pasta temporária. Script, saídas e recortes ficam em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/arquivos-cantos/lancador/`.


### 2026-11-29, Codex — cantos e barra dupla do Arquivos · `24e680a`

- Reproduzido abrindo a segunda e a terceira janelas pelo IPC que o lançador usa. A preferência pela barra própria já era verdadeira, mas o delegate nem sempre tinha uma janela Qt associada no `Component.onCompleted`. Agora cada `FilesWindow` acompanha a associação de `contentItem.Window.window` e as mudanças de tema. As três janelas trocaram de decoração nos dois sentidos durante o teste. Propriedades conservou a moldura do compositor.
- Os três botões ocupam células clicáveis até o canto externo. O recuo do disco vale nos dois eixos e acompanha a altura e o estilo escolhidos. No macOS de 32 px, os recuos lateral e superior passaram de 16/18,5 px à direita ou 18/18,5 px à esquerda para 9,5/9,5 px em ambos os lados. As abas reservam somente o espaço que o grupo ocupa na faixa.
- O traço de minimizar, os cantos de maximizar e o X são vetoriais e têm o mesmo centro dos discos, independentemente das métricas da fonte. Na renderização OpenGL a 1×, o desvio medido caiu de até 0,90 px para menos de 0,01 px em cada eixo. No ensaio fora da tela, com escalas de 1× a 2×, ficou até 0,03 px.
- Testados dez abas em 48 combinações de estilo, lado, altura e lateral, além de minimizar, restaurar, maximizar, voltar a flutuar, abrir Propriedades e fechar só a segunda janela. O teste integrado passou em 31 s. O hover foi exercitado pelo estado visual e as ações pelos sinais dos controles. O clique físico e o arrasto ficaram fora do ensaio. Estudos e scripts em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/arquivos-cantos/`. [Janela do Qt Quick](https://doc.qt.io/qt-6/qml-qtquick-window.html)

### 2026-11-29, Claude — modo claro, sombra do foco, espaço do terminal e barra própria do Arquivos

- **Modo claro:** o vidro branco virava um cinza rosado sujo (amostras do usuário: (223,203,198), (193,173,168)): o desfoque escurecido e achatado (brightness 0.97, contrast 0.85, pensados para o escuro) passava pelo branco. `HyprSync.blurTable` soma no claro +0.12 de brilho, +0.08 de contraste e +0.15 de vibrância aos valores do usuário (os salvos não mudam). Minebar clara `rgba(f6f7f9b3)` (era 66: mais transparente que as janelas, parecia outro material). Vidro do Arquivos no claro 0.72/0.80 (era 0.56/0.66). Aplicado ao vivo (hyprctl eval) durante a chamada; o resto entra no reinício.
- **Sombra do foco** (modo tradicional, sem sombra personalizada): escuro 40/1a (era 59/1f), claro 2e/14.
- **Terminal:** duas linhas vazias acima do primeiro prompt, além da margem de 19 px: o `add_newline` do starship (põe antes de todo prompt) e o fastfetch sem módulos (só imprimia uma linha). Agora `add_newline = false` e, com "gap", o fish imprime a linha depois de cada comando (`fish_postexec`, menos clear/reset); boas-vindas vazia quando nada está ligado; sem a quebra no topo (com imagem fica) e uma no fim.
- **Arquivos com barra própria:** com a Minebar valendo (`float_all` e `bars_detect`, exportados em `theme-now.json` → `bars`), a janela fica sem moldura (`FramelessWindowHint`: o Qt deixa de pedir decoração e o plugin não põe a barra) e a faixa das abas sobe para o topo e faz o papel da barra: vazio arrasta (`startSystemMove` depois de 4 px), clique duplo maximiza, `WinButtons.qml` copia os estilos da Minebar (vidro, tema, macOS clássico/tema/sem cor, só ícones; lado; só ao passar o mouse; cinza sem foco). À esquerda com a lateral, os botões ficam no topo dela (Finder). Minimizar/maximizar pelos pedidos xdg do app (`minimized`/`maximized`), que o plugin trata como a Minebar. Testado numa janela de teste (tema com `bars`): sem Minebar, maximizar prende e solta, minimizar vai ao special:min. Sem mouse: arrastar e clique duplo. Sondas `filesdev winmin/winmax/frame`.

### 2026-11-29, Claude — atalhos dos aplicativos (portal GlobalShortcuts)

- O Discord (e o Claude) registram atalhos globais pelo portal; no Hyprland o app só dá o nome (`hyprctl globalshortcuts`) e a tecla precisa vir da configuração, com o despachante `global`. Sem isso o Discord avisa "Sua área de trabalho ainda não permitiu este atalho" e não há onde escolher a tecla.
- Configurações → Atalhos de teclado → **Atalhos dos aplicativos**: lista os registrados agora e os já escolhidos (app fechado aparece com aviso), grava pelo mesmo gravador (submap `mine-rec`) teclas, botões extras do mouse (`mouse:275`… = Mouse 4…, pelo `Qt.ExtraButtonN`, numa MouseArea sobre a janela inteira só com os extras) e teclas sem nome (`code:N`, o `nativeScanCode`). Conflitos: com atalho do shell dá para substituir (desliga o do shell); com atalho do usuário ou de outro app, não. Lixeira tira a tecla.
- Dados: `global = { ["app:nome"] = "combo" }` no quickshell-keys.lua (keys.py lê/grava, nomes filtrados); `hypr/quickshell.lua` faz `hl.bind(combo, hl.dsp.global(nome), { description = "[mine-app] nome" })` (testado ao vivo com F12 e mouse:276; backup do instalado em `~/.config/hypr/quickshell.lua.antes-apps`). `mine_install.py` agora guarda o bloco `global` e acha o `override` com qualquer recuo (o editor grava com 4 espaços e o instalador só achava com 2: perdia as trocas ao reinstalar).
- Testado: keys.py ida e volta com luac, instalador ida e volta, Lua do bind, qmlformat nas páginas. **Não** visto na tela: o shell não foi reiniciado (chamada). Falta reiniciar e o usuário gravar o botão lateral para o mutar do Discord.

### 2026-11-29, Claude — bloco escuro no canto de janela semitransparente na gelatina

- No ramo TRANSFORMED (gelatina, movimento, foto do fechamento) os quadradinhos do raio sob as pontas da barra recebiam a cor da barra inteiros, inclusive dentro do arco do canto, por baixo do conteúdo (no desenho normal a máscara tira a cor dali). O Arquivos, semitransparente, mostrava um bloco escuro de ~11 px na emenda. Agora o desfoque é desenhado de novo nos quadradinhos, no formato do conteúdo (caixa da janela com 1 px para dentro e o mesmo raio, como a máscara do desenho normal), e apaga a cor por baixo dele. Sem desfoque, a cor fica só na barra.
- Primeira versão usava a caixa 1 px para dentro e o raio menor (copiados da máscara do desenho normal): sobrava um arco fino escuro na emenda durante o movimento (foto do usuário). Agora o redesenho tem a caixa e o raio exatos do conteúdo (`rounding * scale`). Parado, os dois cantos já saíam limpos (grim de uma janela de teste).
- Carregado (smoke "tudo certo"). Falta o usuário arrastar o Arquivos e conferir as duas pontas.

### 2026-11-29, Claude — o app escolhe a moldura (Zed sem botões e sem barra)

- Causa: o Zed pede "client side" no xdg-decoration, o Hyprland responde sempre "server side" (log: "Ignoring and sending MODE_SERVER_SIDE"; `xdgModeOnRequestCSD` devolve a constante 2 e foi embutida, gancho não pega) e o Zed obedece: some com os botões. A Minebar lia só o pedido e se escondia. Discord e Chromium desenham os deles mesmo com a resposta "server side".
- `Csd::honor` (csd.cpp, chamado no `updateRules` com a barra e a detecção ligadas): a quem pediu "client side" e recebeu "server side", manda "client side" e um configure da superfície. Sem trocar o tratador do Hyprland: um lambda do plugin dentro do recurso viraria código descarregado no `PLUGIN_EXIT`. Pedido trocado depois de aberta a janela só é revisto quando as regras se refazem.
- Carregado (smoke "tudo certo"). Falta ver o Zed reaberto (deve vir com os botões dele) e conferir se a lista feita à mão `mine:bars_app_headers` (Codex, Claude, Compactador, do Codex antes da detecção) ainda precisa de algum: o usuário prefere o automático à lista.

### 2026-11-29, Claude — abas no Arquivos

- Uma vista só por janela (`Browser`); cada aba guarda pasta, histórico (voltar/avançar), busca (texto e subpastas), seleção e rolagem em `FilesWindow.tabs`. A da vez fica desatualizada na lista: o estado dela é o da janela (`snap()` ao sair). Voltar a uma aba chama `Browser.restoreState`, que aplica seleção e rolagem quando a pasta termina de carregar. Leve: um único FolderListModel e um único observador de pasta, qualquer que seja o número de abas.
- A faixa fica sempre à vista (pedido do usuário; com uma aba só, sem o X e o clique do meio não fecha), entre a barra de ferramentas e a lista (rola de lado se não couber; largura 110–240 por aba). Ctrl+T (aba nova na mesma pasta), Ctrl+W (fecha a aba; a última fecha a janela), Ctrl+Shift+T (reabre, até 10), Ctrl+Tab/Ctrl+PgDown e Ctrl+Shift+Tab/Ctrl+PgUp. Clique do meio: numa pasta (vista e lateral) abre em aba de fundo, na fila depois da atual (como o Firefox); num arquivo abre; na aba, fecha. Menus: "Abrir em nova aba" (itens e lateral), "Nova aba" e "Reabrir aba fechada" no ⋮.
- Soltar arquivos numa aba move (arraste de dentro, `Browser.dragItem`) ou copia (de outro app) para a pasta dela; segurar o arraste 600 ms em cima abre a aba.
- Testado pela sonda `filesdev` (`tab`, `tabgo`, `tabclose`, `tabreopen`, `tabcycle`, `scroll`, `tabs`) fora da tela: seleção e rolagem voltam (900 px), histórico por aba, busca por aba, fechar a ativa vai para a da direita, reabrir volta no lugar, a última fecha a janela. Faixa vista na tela (grim da janela de teste, 4 abas): ativa em pílula com o X, as outras apagadas, "+" no fim. Sem mouse. `grabToImage` do contentItem não devolveu foto nem fora da tela nem no Wayland: use o grim pela posição da janela.
- Atenção nos testes: `setsid` aqui às vezes cria outro processo (o `$!` não é o pid do qs). Rodar `qs -p shell.qml … &` sem setsid.

### 2026-11-29, Claude — X11 sem moldura (jogo do Godot) sem a Minebar

- Janela embutida (X11 transitória e sem moldura, `Csd::embeddedParent`): sem borda, sombra, animação de abrir e gelatina (regras com PRIORITY_LAYOUT, desfeitas no destrutor); o clique na faixa de redimensionar dela é cancelado e o cursor fica na seta, só quando o `windowAt` do Hyprland pegaria ela ali (menu por cima passa). O pai que carrega uma filha embutida também fica sem gelatina no arrasto (a filha é movida pelo app, com atraso). Não visto com o jogo rodando.
- Godot com o painel Jogo flutuante: o painel (janela do editor, "Godot_Editor", com decoração) e o jogo (processo próprio, `_MOTIF_WM_HINTS` 0x2/0/0 = sem decoração, tipo UTILITY, WM_TRANSIENT_FOR o painel) que o Godot põe sobre a área do painel. A Minebar no jogo sobrava. `csd.cpp` agora lê `_MOTIF_WM_HINTS` pelo `getConnection()` do XWM (privado, pelo truque de acesso; cabeçalhos do xcb antes dele): flag 2 com decorações 0, ou override-redirect = sem barra. Só no `updateRules` (ida e volta ao servidor X); o `draw()` confere a cada quadro só o Wayland (`Csd::cheap`). Sonda usada: xcb_query_tree (mães = raiz, nada reparentado). Sem ver o play com o mouse.

### 2026-11-29, Claude — foco sem contorno colorido no modo tradicional

- Modo tradicional: borda neutra igual em todas as janelas (`HyprSync.borderLua`, branco 10% no escuro, preto 12% no claro), sombra mais forte na janela com foco (35% contra 12%, só sem sombra personalizada) e botões da Minebar em cinza nas janelas sem foco (`inactive_button_color`, não no estilo "só ícones"). Fora do modo, as cores do tema voltam; desligando o modo com o tema de bordas desligado, recarrega e voltam as da config. `borderLive` substitui `themeActive` no envio ao vivo e no `lastTheme`.
- Aplicado ao vivo (hyprctl eval) durante uma chamada; o shell não foi reiniciado. Até reiniciar, uma troca de paleta reaplica as bordas do tema pelo código antigo.

### 2026-11-29, Claude — foco pelo clique e cursor na barra

- Modo tradicional com foco pelo clique (`input:follow_mouse = 2` no floatLua, só se o usuário não escolheu outro em Mouse). Rótulos da opção corrigidos ("Só o clique" era o 3, em que o clique não muda o foco).
- Cursor na Minebar: redimensionar na beirada e nos cantos, mão aberta no corpo (arrastar move), mão fechada no arrasto, mão de clique nos botões (`buttonUnder`). `ownCursor`/`releaseCursor` usam a trava `g_pInputManager->m_cursorImageOverridden` (só com setCursorFromName o Hyprland voltava para a seta); só a barra dona devolve, e o PLUGIN_EXIT solta a trava. Sem teste com o mouse.
- Dock: a janela minimizada continuava "ativa" (o foco não sai com o workspace vazio) e o segundo clique minimizava de novo; agora quem está no special:min não conta.

### 2026-11-29, Claude — sem barra dupla nos apps que desenham os próprios botões

- Discord (Electron no Wayland) mostrava a Minebar e os botões dele. `plugins/minebars/csd.*`: `Csd::drawsOwn(janela)` lê o pedido do app ao compositor no xdg-decoration (1 = o app desenha, 2 = o compositor, 0 = tanto faz) ou, sem ele, no protocolo do KDE (GTK3); sem nenhum dos dois (GTK4/libadwaita), desenha o próprio. X11 fica de fora (a dica _MOTIF_WM_HINTS não chega aos plugins): a lista "Usar a barra do aplicativo" continua para eles. Os quatro dados são privados: truque de acesso num arquivo só, com a biblioteca padrão incluída antes.
- A barra esconde quando o app desenha (`m_bCsd` em `updateRules`); o `draw()` confere a cada quadro e, se mudar (o Brave ao ligar a barra do sistema), refaz as regras no laço de eventos (`doLater`), fora do desenho. Opção `detect_csd` no plugin e `mine:bars_detect` em Janelas → Tradicional (padrão ligado; o interruptor aparece no próximo início do shell, que não foi reiniciado por causa de uma chamada).
- Ensaio: zenity (GTK4) ficou sem a Minebar, kitty com ela. O Discord não foi visto (workspace especial escondido, em chamada).

### 2026-11-29, Claude — dock: reorganizar, clicar para minimizar e cursor parado

- Reorganizar arrastando não funcionava: no Qt 6 o `activeTranslation` do DragHandler zera quando o arrasto termina, antes do `onActiveChanged`, que lia 0 e movia "0 casas". O deslocamento fica guardado durante o arrasto (`dh.along/away`), `dragIdx`/`dropIdx` no módulo, e os outros fixados abrem espaço animado (`shift`) onde o ícone vai cair. Arrastar para longe da dock continua desafixando. Sem teste com o mouse (só o usuário).
- Clicar no ícone de um app cuja janela está com o foco minimiza (com a lâmpada mágica se o plugin está carregado; senão vai direto para o special:min). O próximo clique traz de volta.
- `cursor:no_warps` nas opções do Hyprland (Sistema: "Cursor fica onde está ao focar janelas") e ligado para o usuário a pedido: focar pela dock não leva mais o mouse até a janela.

### 2026-11-29, Claude — boot com o desfoque padrão e sem o modo tradicional

- Depois de reiniciar o PC, o granulado da moldura ficou forte (ruído 0,076 no Hyprland, contra 0,030 do usuário) e o modo de janelas tradicionais sumiu. O settings.json estava certo. Causa: o Settings lê o arquivo de forma assíncrona e o HyprSync começava antes, gravando o quickshell-blur.lua com os padrões (ruído 76, sem `mine:float_all`) e devolvendo o layout de botões do GTK. A regravação certa veio depois, mas o Hyprland já tinha recarregado (o plugin também força um recarregamento) e não recarregou de novo. Antes isso se corrigia sozinho porque o arquivo era regravado a cada troca de paleta; com a gravação só quando muda (`lastContent`), nada corrigia.
- `Settings.loaded` (onLoaded/onLoadFailed) e o HyprSync só começa (`start()`) com ele. Conferência do início (`checkT`, 4 s depois, esperando o wallpaper e o plugin): lê `decoration:blur:noise` e, se não bater com `Settings.blurNoise`, avisa no log e faz `hyprctl reload` uma vez. Ensaio: valor errado forçado durante o início, corrigido pela conferência (aviso no log).
- Configurações (em janela) e Aplicativos tinham dois fechar com o modo tradicional: o X próprio e o da barra do sistema. `HyprSync.sysBars` (plugin carregado e modo ligado) esconde o X próprio; sem a barra do sistema ele volta.
- Ordem no hyprland.lua: hyprland-gui.lua (HyprMod: ruído 0,076, 4 passes, raio 3) vem antes do `pcall(require, "quickshell-blur")`; sem o arquivo do shell valem os do HyprMod.

### 2026-11-29, Claude — instalador com o desktop atual

- `settings.default.json` (o que o install.sh instala numa máquina nova ou com --reset) agora é o desktop em uso: `scripts/gen-defaults.py` (na raiz do repositório) gera a partir do settings.json e copia o wallpaper para `quickshell/wallpapers/`. Repositório público: ficam de fora a chave do Wallhaven, o histórico do launcher, os visuais salvos, notas, prateleira, foto do banner, monitores, pastas, autostart e, do hyprCfg, teclado, mouse, cursor e VRR; qualquer valor com a pasta pessoal sai com aviso. 305 de 329 chaves.
- install.sh: copia os wallpapers do repositório para a pasta de wallpapers (sem sobrescrever), aponta `wallpaper` para o dele e tira da dock os fixados sem .desktop na máquina (terminal e Arquivos ficam). Testado com uma pasta pessoal falsa.
- Para atualizar o padrão depois: `python3 scripts/gen-defaults.py` e conferir o diff.

### 2026-11-29, Claude — janela minimizada sumindo da dock e lâmpada mágica refinada

- Bug: abrir um app e minimizar às vezes tirava a janela da dock (fixados sem o pontinho; os outros sumiam), sem caminho de volta. A dock só listava janelas com `lastIpcObject.class`, que o Quickshell só preenche relendo a lista; a releitura do foco chega antes de a janela nova existir para ele, e a do `Settings.qml` só roda com os cantos automáticos. `diag wins()` (novo) mostrou a janela nova com `cls=undefined` e `app=minebars-sonda`. Agora a dock usa `clsOf` (classe do Hyprland ou o appId do Wayland) e `addrOf` ("0x" + `address` do objeto), e o HyprSync relê a lista 60 ms depois de `openwindow` e `movewindowv2`. Ensaio: aberta e minimizada, a janela aparece na dock com o pontinho.
- Lâmpada mágica: testada uma versão a partir do KWin, do Compiz e da extensão Compiz-alike Magic Lamp do GNOME (pescoço em S fixo no espaço, atraso cúbico do KWin, 28% de formação, 64 linhas, sem esmaecer, 400 ms). O usuário preferiu a anterior, que voltou (funil que se forma com o tempo, atraso por linha, 48 linhas, esmaecer no fim, 520 ms). Não refazer sem pedir.
- Visuais com as janelas: grupo novo "Janelas (barra de botões, gelatina e lâmpada mágica)" no `Looks.qml`, chave `hyprWin`. As opções do Hyprland ficam todas em `Settings.hyprCfg`; o grupo guarda só as dos grupos windows, shadow, wobble e bars do HyprConf mais `mine:float_all` (28 hoje), com null para "padrão", e ao aplicar mexe só nelas. `has()` substitui o `Settings[slot(k)] !== undefined` em salvar e aplicar. Visuais antigos não têm a chave e não mexem nas janelas; para incluir, salvar de novo. Sonda: `qs -c mine ipc call diag looks`.
- Incidente: um ensaio chamou `hl.plugin.minebars.minimize()` sem endereço e minimizou a janela do Codex do usuário (o terminal de teste abriu sem foco). Restaurada na hora. Nos ensaios, sempre passar `'address:0x…'`.

### 2026-11-29, Claude — revisão das barras dos aplicativos e faixa escura ao abrir

- Conferido o `589cd54`: regra literal sem erro de configuração, plugin ativo igual ao código, Claude sem a Minebar e diálogos mantêm a barra.
- Faltava: os cabeçalhos dos apps só mostravam fechar (`button-layout` era `appmenu:close`). O HyprSync agora põe `appmenu:minimize,maximize,close` (ou `close,minimize,maximize:appmenu` com a barra à esquerda) enquanto o modo tradicional está ligado. O valor de antes fica em `~/.local/state/quickshell-mine/button-layout.antes` e volta ao desligar.
- O maximizar pedido pelo app ia para o maximizar do Hyprland (sem respeitar a moldura). Agora o minebars bloqueia o maximizar nativo por janela (`fullscreenPolicy().setRequestSuppression`) e trata o `stateRequest` como o botão: ensaio GTK3 em Wayland foi de 500×300 flutuante para 1840×1014 lado a lado e voltou no segundo pedido.
- Faixa escura sob a barra ao abrir e fechar janelas (terminal, Arquivos): o `renderRect` com desfoque usa máscara própria (apaga a nossa) e pinta a cor sem ela, então a sobra de 3× o raio ficava sob a janela e aparecia enquanto ela esmaece. O desfoque agora sai antes, só na barra e nas junções, e a cor depois com a nossa máscara. A foto que o Hyprland anima ao fechar (RPT_EXPORT) não tem stencil: vai pelo ramo de recorte por região. Medido por perfil de brilho em quadros do grim: o degrau de ~38 px sumiu ao abrir e ao fechar; em repouso a barra ficou idêntica (diferença máxima de 1 nível).
- Janela sem desfoque ao fechar: a foto que o Hyprland anima ao fechar tem só o conteúdo, sem o fundo desfocado; o que está atrás aparecia nítido através da janela, e a barra ficava escura (a captura do fundo nessa foto é a própria foto, vazia: brilho 21 contra 31 em repouso). Vale para qualquer janela. Nova decoração `CMineLook` (`plugins/minebars/lookDeco.*`, camada OVER, sem espaço): a cada quadro da tela, com a janela inteira e parada, copia por `glBlitFramebuffer` o retângulo final da janela (fundo desfocado, conteúdo e barra) para um buffer do tamanho dela. O evento `window.close` chega antes da foto e marca a janela; só essa foto desenha a cópia por cima (as prévias da dock e o quadro da gelatina não usam). Ensaio com um terminal cheio de texto atrás: o texto continua escondido nos primeiros quadros do fechamento, e a imagem sai na orientação certa. Cuidado: o `CFramebufferBindingGuard` não acompanha `glBindFramebuffer` direto; as ligações voltam à mão (com o guard, o resto do quadro ia para a cópia e os botões sumiam da tela).
- Ao abrir, o desfoque da barra entra com a transparência da janela (blurA = a), igual ao desfoque da própria janela. Mantido.
- O Claude Desktop já mostra minimizar, maximizar e fechar com o novo `button-layout`, sem reabrir.
- Lâmpada mágica (genie) ao minimizar, ligável em Janelas → Tradicional (`mine:genie`, padrão ligado; vai para o plugin como `genie`). `plugins/minebars/genie.*`: transformador de janela com malha de funil (10 × 48), no modelo do `CWobbleTransformer` do 0.57.2 (quadro de trabalho, limpa, `renderTextureMesh`). O botão de minimizar chama `hl.plugin.minebars.minimize()`; o pedido do app também. No fim, `special:min`, com o transformador parado no ícone; sair do `special:min` (evento `window.moveToWorkspace`) anima a volta. A dock (`TaskbarModule.sendGenie`) manda o centro de cada ícone por endereço, meio segundo depois de abrir, fechar ou mover janelas, só quando muda; `HyprSync.barsGen` faz reenviar quando o plugin recarrega. A caixa que o transformador recebe já inclui a barra e a sombra (437,132 1093×785 para a janela 458,185 1051×711). O transformador sai da lista só pelo dele (`#define private public` na `TransformerList.hpp`, incluída por último), porque `removeInactive` levaria o da gelatina. Ensaio por quadros: vai até o ícone na dock da esquerda e volta dele.
- Pendente: o smoke e o commit; o usuário testar o botão e a dock com o mouse.

### 2026-11-29, Codex — uma barra de controles por janela · `589cd54`

- Brave usa a moldura do sistema no perfil Default desta máquina. A única chave alterada foi `browser.custom_chrome_frame`, com backup privado ao lado de Preferences. O espelho guarda somente código e documentação. O Brave instalado solicitou modo 1 com o valor antigo e modo 2 com o novo, em perfis de teste independentes.
- Configurações → Janelas → Tradicional → Barra de botões permite indicar classes literais. O padrão cobre as janelas principais do Codex, do Claude Desktop e do Compactador de arquivos. A classe desconhecida recebe a Minebar. A regra `main` preserva modais e janelas vinculadas e acompanha mudanças de parentesco. As regras booleanas continuam disponíveis.
- Minimizar pelo aplicativo envia a janela que fez o pedido para `special:min`. Testados Qt em Wayland e XIconifyWindow em XWayland, com restauração pelo endereço usado pela dock. Testados também duas janelas da mesma classe, uma classe com os pontos trocados por letras e um ZIP no Compactador instalado. Teste integrado passou em 31 s, com configuração do Hyprland sem erros.
- Ao testar outros aplicativos, prefira a opção de barra do sistema quando existir. Para cabeçalho integrado, confirme os controles da janela principal e abra um diálogo antes de adicionar sua classe. O campo identifica aplicativos por classe. Uma janela independente com a mesma classe recebe a mesma regra. O Qt da máquina não emitiu o pedido de desvincular no ensaio inicial. A sonda Wayland confirmou a transição ao enviar o pedido e o quadro correspondentes.
- Os ensaios e as saídas estão em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/barras-apps/`. Sem teste de clique físico ou de abas individuais dos aplicativos. Referências e procedimento no caderno de aprendizados.

### 2026-11-29, Codex — desempenho das janelas tradicionais e da dock · `295dc74` e `608c73e`

- `fdf4b46` guarda em separado o estado do Claude que já estava no shell ativo. Inclui o vidro durante a deformação, a gelatina restrita ao arrasto, os estilos dos botões e o terminal genérico fixado. O teste integrado dessa base passou em 30 s.
- Havia um único indicador de hover, mas ele era atualizado dentro do laço de cada botão. Mover o ponteiro no interior do mesmo botão marcava e desmarcava a barra repetidamente. Agora o estado representa o grupo visível e usa a mesma geometria do clique. No teste de 2.001 movimentos, os pedidos de repintura caíram de 4.000 para 2. O código deixa de preparar ícones ocultos. Os visíveis recebem nova textura quando a cor do glifo, a fonte ou a escala mudam.
- Cada barra também recalculava a paleta e pedia um novo quadro para todas as demais. A primeira barra em cada passada do monitor agora atualiza o conjunto. O teste com oito barras, durante 420 ms, passou de 1.736 para 224 pedidos. As cores conferiram em todos os 28 instantes. Geometria de clique e posição dos ícones conferiram para os dois lados da barra.
- Na dock, o filtro fica preparado enquanto sua configuração for a mesma. O agrupamento do terminal reutiliza a consulta de classe. Com 96 janelas, as consultas caíram de 26 para 14 e as tentativas de compilar expressões regulares de 167 para 2. Mesmos grupos, ordem e janelas nas quatro combinações de opções.
- O terminal e a sessão gráfica compilavam o mesmo código sob nomes diferentes por causa da ordenação dos arquivos em C e pt_BR.UTF-8. A comparação byte a byte confirmou bibliotecas iguais. A chave independente da localidade passou em duas inicializações com uma compilação. A barra anterior continua disponível durante o build e pode ser restaurada em caso de rejeição da nova. O ensaio também cobriu dois pedidos concorrentes.
- No Hyprland ativo, uma janela temporária abriu flutuante, recebeu a decoração, foi para `special:min` e voltou ao workspace inicial nas duas versões. Configuração sem erros, minebars novo confirmado por caminho e por conteúdo. Os três QML compilaram e o smoke final passou em 31 s. Duas amostras de 1,6 s da moldura tiveram 96 intervalos cada e máximo de 17 ms. Ainda falta validar o gesto físico de arrastar e redimensionar com mouse e caneta. O wallpaper lido no fim era diferente do inicial. As sondas não aplicam wallpaper e a seleção encontrada ao final foi preservada.
- Para repetir a comparação use as sondas em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/`. Guardar o caminho de volta antes de trocar código nativo. A cópia do código e da biblioteca anterior está em `~/.config/quickshell/mine/backups/20261129-minebars/`. [Método e medidas](DESEMPENHO.md)

### 2026-11-28, Codex — miniaturas do seletor e Alt esquerdo · `0faf235` e `8f7c256`

- Quando o cache ficava pronto, o carrossel e a grade ocultavam a imagem já visível enquanto o Qt carregava a nova URL. Ambos usam agora a textura retida pelo Qt enquanto o caminho identifica o mesmo wallpaper. Uma identidade diferente ou erro volta ao estado vazio. Os demais usos de RoundImage só retêm a textura quando recebem uma identidade. [Qt Quick Image](https://doc.qt.io/qt-6/qml-qtquick-image.html#retainWhileLoading-prop)
- A sonda atrasou a miniatura em 250 ms e amostrou os pixels renderizados em Wayland. Cada modo passou de 14 amostras vazias em 22 para zero. A troca para outro wallpaper e a leitura com erro também passaram. Seis consultas idênticas ao FolderListModel deixaram de publicar 12 mudanças redundantes. Ordenação manual, renomeação, inclusão e remoção continuaram atualizando a lista.
- O atalho global do alternador consumia a soltura do Alt esquerdo mesmo estando fechado. Somente as duas variantes de soltar Alt receberam `non_consuming`. A sessão recarregou sem erros e `hyprctl -j binds` confirmou as duas variantes e os atalhos Alt+Tab em ambos os sentidos. Backup em `~/.config/hypr/quickshell.lua.bak-20261128-alt`. O Genshin estava fechado. A confirmação de que segurar e soltar Alt libera e recolhe o cursor durante o jogo depende de um teste com a tecla física.
- Os quatro QML compilaram. O smoke do shell ativo terminou com “tudo certo” em 32 s. O caminho do wallpaper conferiu antes e depois. Os dois avisos observados no log de inicialização mencionam BlueZ e a observação do arquivo de cores do Qt. As sondas e o roteiro estão em `~/.cache/quickshell-mine/parity/ensaios/2026-11-28/`.

### 2026-11-27, Codex — janela de propriedades e inspetor opcional do Arquivos · `6ef151f`

- O menu de contexto e Alt+Enter abrem uma janela flutuante não modal com os caminhos escolhidos no momento da abertura. Funciona para arquivos, várias seleções, a pasta atual e itens da lixeira. Exibir → Inspetor ativa o acompanhamento da seleção só naquela janela. A antiga opção global podia ter sido ligada por uma simples consulta, então as novas janelas começam com o inspetor fechado.
- O rodapé usa o modelo já carregado. Mostra a quantidade e o tamanho conhecido para arquivos, inclusive zero bytes. Para pastas ou seleção mista mostra a contagem. Tanto a janela de propriedades quanto o inspetor usam o mesmo componente. Fechar um deles cancela as leituras pendentes. Alterações de permissão atualizam as vistas do mesmo caminho.
- Na revisão do menu, corrigidos Renomear, que ainda chamava uma função removida, e o acesso às últimas ações em janelas pequenas. Uma seleção explícita também passa a ter prioridade sobre o destaque automático que estava agendado ao voltar da subpasta.
- Testes com arquivos temporários e lixeira privada. Em 640 × 420, a rolagem revelou Propriedades no fim do menu. No Hyprland, o diálogo abriu flutuante em 410 × 580. Verificados seleção independente, mudança de pasta, permissões no arquivo original, fechamento da janela de origem e isolamento entre duas janelas. O atalho foi exercitado pelo sinal do Shortcut. O ensaio de seleção simples contou zero consultas adicionais de metadados. Fontes do fluxo e da implementação. [Propriedades no GNOME](https://help.gnome.org/gnome-help/nautilus-file-properties-basic.html) · [Janelas do Qt Quick](https://doc.qt.io/qt-6/qml-qtquick-window.html)

- O teste integrado do shell terminou com “tudo certo”. Para repetir a sonda desta rodada, rode `arquivos-propriedades.py offscreen` ou `wayland` com Python em um diretório temporário. O arquivo está em `~/.cache/quickshell-mine/parity/ensaios/2026-11-27/`.


### 2026-11-27, Codex — seleção de arquivos, encaixe de widgets e dock · `95a7c71` e `644b7fb`

- **Arquivos.** Eliminada a varredura quando muda a contagem com a seleção vazia. A seleção de um caminho usa o índice do modelo e confirma o caminho completo, inclusive quando há um homônimo em outra pasta. No lote de 64 caminhos, os metadados completos só são lidos para os presentes. Limpar a pesquisa com uma busca pendente deixou de disparar uma busca recursiva vazia.
- **Múltiplas janelas.** Corrigido o sumiço do tipo de executável ao abrir outra pasta. Três janelas em duas pastas faziam seis varreduras e agora fazem duas. Testados dois arquivos homônimos, mudança de permissão, renomeação sem mudança da contagem, liberação e transferência da observação entre janelas. A seleção de 64 itens foi repetida na versão final em 5,25 ms.
- **Desktop e dock.** A grade reutiliza os retângulos ocupados entre movimentos e descarta candidatos mais distantes antes do teste de colisão. Os 1.200 destinos conferiram. O dock agrupa por ID e resolve cada classe uma vez por reconstrução. Removidos dois bindings de wallpaper que ficaram sem leitores após a mudança do fundo fosco.
- **Medições.** Pasta com 2.501 arquivos, seleção de um item em 6,25 → 0,125 ms e de 64 itens em 8,125 → 5 ms. Grade com 18 widgets, 240 destinos em 90,97 → 16,95 ms. O p95 de abrir e fechar o seletor ficou em 17 ms antes e depois. O teste completo da sessão passou em 30 s, incluindo Arquivos, e os 265 QML compilaram.
- **Próximo agente.** Registre operação, entradas, revisão, mediana e limites de cada estudo assim que o validar. O comparativo desta rodada cobre trabalho de QML. Uma troca real de wallpaper e o tempo de GPU exigem medição própria. O estudo anterior de 24/11 continua no guia. [Método, casos de regressão e amostras](DESEMPENHO.md)


### 2026-11-23, Claude Code (Opus) — fusão de tema espera a moldura parar; causa real dos ícones borrados
- **Bug do usuário:** ao trocar de wallpaper, o seletor encolhendo virava um esmaecer no meio. A foto congelava o painel em movimento. Agora `ThemeFade` adia enquanto houver `Glide` de painel ou o vidro elástico andando (`frameMoving`, ligado ao `frameSdf.moving` no shell.qml) e corta a fusão (`finish`) se algo começar a se mexer. Testado com o seletor: troca com o seletor parado funde normal, fechar o seletor no meio da fusão corta na hora e ele encolhe limpo. Wallpaper do usuário devolvido (57o9j5).
- **Ícones:** o `smooth: false` do commit anterior serrilhava (o usuário viu). A causa do borrado era outra: `data:` URL de SVG ignora o `sourceSize` (teste isolado: a 96 e 128 px a borda era a de um desenho de 48 ampliado). `shapes.js` ganhou `px` (width/height no SVG); `FileIcon`, `Art` e as miniaturas de Tema e cores passam o tamanho. Medido: borda com um só pixel de antialias a 64 e 128 px.
- **Cuidado:** num replace em Python, `"", px` dentro de string com aspas duplas virou `, , px` e derrubou o shell por ~30 s (shapes.js é importado pelo AppThemes). Validar JS com `node -e "new Function(...)"` antes de reiniciar.

### 2026-11-23, Claude Code (Opus) — troca de tema sem tranco, ícones nítidos, aparência em Tema e cores
- **Fusão de tema (shell e Arquivos):** `ThemeFade.qml` (coordenador) + `FadeLayer.qml` (por janela) + `shaders/themefade.frag`. Sequência: liga `layer.enabled` no `contentItem` com um efeito que guarda um `ShaderEffectSource` congelado (`live: false`, `scheduleUpdate` → `scheduledUpdateCompleted`); com todas as fotos prontas (ou 250 ms), aplica as cores; espera 2 quadros de CADA janela (a moldura demora mais no quadro pesado) e só então anima `k` 0 → 1 em todas juntas. Guarda: a camada nunca fica presa na foto (1,5 s). A primeira paleta ao abrir o shell entra direto. `ThemeColors.m` agora troca junto com `t` (antes trocava antes da transição).
- **Medido:** captura no começo idêntica à anterior (progresso 0 em todos os pixels), fusão uniforme (todos os pixels no mesmo progresso), fim idêntico ao estado novo. Pior quadro durante a fusão 28 ms (a troca seca dava 48–53 ms); parado continua 17 ms.
- **Armadilhas:** `grabToImage` no `contentItem` de janela do Quickshell falha ("item has no QML engine": nasce no C++). Arquivo fora da pasta do `qs -p` vira `qs-blackhole`.
- **Ícones borrados:** `FileIcon` com `smooth: false` e `Cell` com x inteiro; ícones da dock com `mipmap: true` (a 3x reduzidos sem mipmap serrilhavam).
- **Configurações:** cursor, ícones dos aplicativos, fontes do sistema (com os downloads) e o estilo dos ícones do Arquivos saíram de Mouse e teclado/Aplicativos para Tema e cores (seções "Fontes do sistema", "Cursor", "Ícones"). As páginas antigas têm um atalho para lá.
- **Atenção:** a prévia `apps/files-frost` (outra sessão) é cópia anterior do Arquivos: se virar o estilo oficial, levar `Theme.swap`, `ThemeFade.qml`, `FadeLayer.qml` e `shaders/themefade.frag.qsb` junto.

### 2026-11-23, Claude Code (Opus) — Arquivos: estilos de ícone e ícone da dock, commit `4a658f6`
- **O que mudou:** quatro estilos para os ícones de pasta e arquivo do app, escolhidos em Configurações > Aplicativos > Arquivos (cartões com prévia) ou no menu ⋮ do app (pede ao shell por `panels set filesIconStyle`). Camadas (o redesenho do `7ca2e1e`), Plano (duas cores chapadas), Contorno (traço na cor da pasta) e Do sistema (tema de ícones instalado; cores de pasta viram as pastas coloridas do Papirus). O desenho mora num lugar só, `apps/files/shapes.js`, importado pelo app, pela dock (`AppThemes.filesIcon`) e pela página.
- **Erro corrigido:** a dock mostrava um espaço vazio no lugar do Arquivos e o log dizia "file:///" (`TaskbarModule.qml[174]`) a cada reinício. Num handler do `Process`, `out` resolvia para o id `out` (FileView do kitty) e a url virava `file://FileView_QMLTYPE…`. Regra em `RULES.md`.
- **Conferido:** `smoke.sh` tudo certo; ícone nas duas docks; seção nova na página; os 4 estilos em tema escuro e claro, grade (64 px) e lista compacta (18 px), com prints em `side-session-notes/.../arquivos-capturas/12…15`.

### 2026-11-23, Claude Code (Opus) — pasta redesenhada (estilo "Camadas") e ícone do app

- **Pedido do usuário:** "melhora o design desse atual".
- **Desenho novo, num lugar só:** `Art.folderSvg(cor)` desenha a pasta do app e das cores de pasta. O `AppThemes.filesIcon` repete o mesmo SVG para a dock.
  - a camada de trás usa o mesmo matiz, só mais escura; antes era misturada com o fundo e ficava marrom e apagada;
  - uma folha de papel aparece entre as camadas;
  - a frente faz uma sombra leve sobre o papel e tem um fio de luz na borda de cima;
  - a frente desceu 1 px;
  - o ícone do app perdeu o "puxador", que fazia a pasta parecer uma gaveta.
- **Correção anterior:** `mix(f, "#ffffff")` dava NaN e o topo saía preto. Já está no `550f365`.
- **Verificação:** renderizei o ícone da dock (128, 48, 32 e 18 px) em fundo claro e escuro com `rsvg-convert`.
- **Para a sessão do Arquivos:** os estilos extras pedidos (Plano, Contorno, Do sistema) estão na fila de mensagens dela. O "Camadas" é este desenho.

### 2026-11-23, Claude Code (Opus) — Arquivos: ícones, cor de pasta, terminal, prévia, modos, commit `550f365`
- **O que mudou:** os quatro pedidos do usuário mais o ícone da dock (ver "Estado atual > Arquivos"). Terminal padrão do shell (`Terminal.term`, exportado no `theme-now.json`) aberto na pasta por `execDetached({command, workingDirectory})`: barra, menus, F4 e Ctrl+Alt+T. Prévia com realce de sintaxe feito no ajudante (sem pygments; cores de editor harmonizadas com o tema). Lista compacta (28 px). Modo e ordem lembrados por pasta (`Prefs.folders`, até 400; pasta nova usa a última escolha).
- **Decisões:** glifos de marca da Nerd Font local em vez do Simple Icons (pediria download; registrado em `FONTES.md` como alternativa). Cores de pasta harmonizadas com o destaque (Blend.harmonize: até 15°) e com saturação/claridade do tema, para combinar e mudar junto. O destaque do Material escuro é pastel: o realce de código usa saturação própria (0,62) para não sair quase branco.
- **Erros meus corrigidos:** o título mostrava "[null]" sem `MINE_FILES_TAG`; meu script de teste moveu por alguns segundos a janela do Arquivos do usuário (mirava pela classe) e algumas sondas foram para a instância dele; o `smoke.sh` antigo fechava "a instância" pelo caminho (fecharia a dele). Tudo passou a ir pelo pid. A lista não era recortada (última linha sob a barra de status).
- **Pendente:** o ícone novo da dock só aparece no próximo reinício do shell (o arquivo gerado no reinício das 09:10 saiu com o topo preto; a sessão MyShell corrigiu a mistura com branco às 09:12). A instância do Arquivos que o usuário abriu às 09:04 fechou às 09:10:18, junto do reinício feito pelo `smoke.sh`; o log não mostra erro e, nos meus testes, o reinício não fecha o app (o `qs -c mine kill` só lista o shell). Vale observar.

### 2026-11-23, Claude Code (Opus) — visuais salvos guardam quase toda a aparência

- **Pedido do usuário:** o visual deve "salvar meio que tudo".
- **Levantamento:** das 322 opções públicas do `Settings`, 213 ficavam de fora. A maioria é comportamento (IA, energia, atalhos, launcher), mas parte era aparência.
- **Entraram nos grupos:**
  - **Widgets:** desfoque e sombras dos cartões.
  - **Wallpaper:** modo (preencher/centralizado/mosaico) com forma, tamanho e giro do centralizado, mosaico inteiro, escurecimento, desfoque e paralaxe por workspace.
  - **Cores:** se GTK, Qt, kitty e Brave seguem o tema.
  - **Painéis:** banner, colunas e estilo dos botões do Início, e grade ou carrossel do seletor.
  - **Perfil** (antes "Foto de perfil"): descrição do cabeçalho.
  - **Terminal (grupo novo):** `termLook` (com a foto), `termPrompt` e `termFetch`.
  - **Hyprland (desfoque e sombras):** sombras das janelas.
  - **Fontes e cursor:** tema e tamanho do cursor.
- **Visuais de antes de 23/11:** ao atualizar, ganham Perfil e Terminal.
- **Teste:** salvar, aplicar e remover um visual temporário (138 chaves), sem erros. O `.face.prev` foi restaurado depois.

### 2026-11-23, Claude Code (Opus) — barra solta sem faixa e estilos da barra mais claros

- **Faixa sob a barra solta:** ainda aparecia com a barra "Solta" e o contorno desligado. Agora o `holds` do `Geometry.qml` também ignora barras soltas (`detOf`). O fundo da barra solta é medido a partir de `Math.max(base, edge)`: com `inset = -2`, ele descia 11 px e o conteúdo, que o `BarWindow` mede a partir de `edge`, ficava fora do centro (o usuário viu). A barra continua a `edge + gap` da borda.
- **Estilos da barra (`PageBars.qml`):**
  - ficaram três: "Presa na moldura", "Flutuante" e "Pílulas". Reta e Painel eram quase iguais a outros, e "Cores do tema" virou a opção "Pílulas na cor de destaque";
  - a escolha mostra o estilo atual (lido da barra) e a descrição dele;
  - o "Flutuante" não liga mais o contorno fino;
  - saiu o interruptor duplicado "Solta da moldura".
- **Verificação:** só a rolagem ficou sem conferir, porque não dá para rolar a página sem simular mouse. O log está limpo e o `smoke.sh` passou.

### 2026-11-23, Claude Code (Opus) — app Arquivos, commit `901ee87`
- **O que mudou:** gerenciador de arquivos próprio em `apps/files/` (processo separado), exportador de tema em `AppThemes.qml`, `scripts/thumbs.py` generalizado (`make`/`video`/`pdf`; a CLI do seletor ficou byte a byte igual), seção nova no `smoke.sh`, dock padrão com `mine-files` no lugar de `thunar`. No `settings.json` do usuário, `mine-files` entrou na dock depois do Brave (backup `settings.json.bak-20261123`). Novo arquivo fora do shell: `~/.local/share/applications/mine-files.desktop`.
- **Decisões:**
  - material híbrido combinado com o usuário (Apple HIG Materials: "não use Liquid Glass na camada de conteúdo"; Mica do Windows para janela de uso longo);
  - FolderListModel + SortFilterProxyModel (Qt 6.12): ordem natural, pastas primeiro, filtro que pega pastas, sem recriar modelo por tecla (o Noctalia v4 recria);
  - um MouseArea por cima da vista (delegates sem MouseArea), seleção num mapa por caminho, retângulo por linha/coluna (DMS);
  - miniaturas pedidas 150 ms depois de parar de rolar, só dos visíveis (DMS e `DESEMPENHO.md`), cache em `~/.cache/quickshell-mine/thumbs/files` com chave caminho+inode+tamanho+mtime;
  - progresso num botão que só aparece depois de 500 ms (Dolphin); aviso com "Desfazer" que substitui o anterior e concluídos somem em 3 s (Nautilus); conflito Pular/Manter os dois/Substituir + "fazer o mesmo nos próximos".
  - Pesquisa completa em `LEARNINGS.md` ("Gerenciador de arquivos: referências").
- **Medido:** abre em ~350–390 ms; janela nova com o app aberto ~90 ms; 0 de CPU parado (app e ajudante); app ~180 MB PSS, ajudante ~50 MB. `smoke.sh`: tudo certo.
- **Problemas encontrados:** `gio copy` não copia pasta e sobrescreve sem perguntar; `/tmp` não tem lixeira (o app avisa e não substitui); `Process.write()` antes do `onStarted` se perde; `font.pixelSize` fracionado e propriedade `right` derrubam a carga; delegate com propriedade de mesmo nome do id de fora dá laço. Tudo em `RULES.md`.
- **Não testado por mim (precisa de mouse/teclado reais):** arrastar e soltar, retângulo, teclas, montar/ejetar de verdade. Na segunda tela (DP-1) a barra do shell cobre o rodapé de uma janela lado a lado (a janela vai até a borda): parece faltar a reserva de espaço lá; não mexi.

### 2026-11-23, Claude Code (Opus) — sem contorno, nada acende faixa na borda

- **Sintoma (relatado pelo usuário, com print):** com a barra "Sem fundo" (pílulas) e o contorno desligado, a faixa de 9 px (`edge`) aparecia no lado da barra. Ao abrir o seletor, o launcher ou o Início acoplados num lado sem barra, uma faixa fina acendia no lado inteiro.
- **Correção em `Geometry.qml`:** sem contorno, só barra com fundo segura a faixa da moldura (`holds`/`framed`). Barra sem fundo e painéis (`picker`, notificações, OSD) saem colados na borda da tela (`inset = -2`).
- **Espaço reservado:** a zona reservada desse lado vira só a da própria barra (`zmax`). Antes, abrir um painel num lado vazio reservava 9 px e empurrava as janelas.
- **Verificação:** prints da borda de baixo (pílulas sem faixa) e do seletor à esquerda, abrindo e aberto.

### 2026-11-23, Claude Code (Opus) — foto de perfil nos visuais salvos

- **Novo grupo "Foto de perfil" (`profileFace`), marcado por padrão:**
  - **Salvar:** copia o `~/.face` para `~/.local/share/quickshell-mine/looks/faces/<data>.jpg`. A extensão faz a foto ir junto no .zip.
  - **Aplicar:** troca a foto como o `set_face.py` faz. O `~/.face.prev` recebe a anterior e o `~/.face.orig` nunca é sobrescrito. A foto anterior também vai para `faces/undo.jpg`, de onde o desfazer a restaura.
  - **Remover um visual:** apaga a cópia da foto se nenhum outro visual a usa.
  - **Atualizar um visual de antes de 23/11:** quem tinha o grupo "Tela de bloqueio" ganha o grupo da foto.
- **Fundo da tela de bloqueio:** já estava no grupo "Tela de bloqueio" (`lockWallpaper`). Só não era aplicado por causa do erro do raio somente leitura, corrigido em `5a14bdb`.
- **Teste:** salvar, aplicar e remover um visual temporário. O `~/.face` ficou idêntico e não houve erros. O `.face.prev` do usuário foi restaurado do backup depois.

### 2026-11-23, Claude Code (Opus) — widgets do desktop, grade nova, corte de opções e bugs das configurações

- **Grade dos widgets:**
  - células de ~128 px com vão de 16 e margem de 24 (`DeskState.gridIn`/`placeIn`/`snapIn`/`freeNear`);
  - a célula estica para a grade encher a área livre, com margem igual nas bordas (13×7 em 1920×1080);
  - nunca sobrepõe: ao soltar, redimensionar, duplicar ou adicionar, o widget vai para a célula livre mais perto;
  - no arrasto, o widget segue o mouse e um fantasma mostra o destino, com as células apagadas ao fundo;
  - setas andam uma célula (Shift = 3);
  - `desk_place.py` (calma/movimentada) escolhe só células da grade.
- **Visual:**
  - raio de 22 e padding de 14;
  - selo em forma (cookie) virou só o ícone em todos;
  - o sistema em blocos usa `cells`: cada bloco é uma face fosca alinhada à grade, com ícone, nome, número e uma barra de uso, numa cor só;
  - a Folha do calendário perdeu a faixa cheia;
  - o play da mídia é um círculo;
  - o clima 2×2 mostra os detalhes só a partir de 3×2.
- **Corte aprovado** (lista em `side-session-notes/.../cortes-propostos.md`):
  - fundo e cor por widget, e "Minha cor";
  - a seção Composição (9 opções);
  - as 4 opções de grade;
  - as fontes do relógio;
  - as composições alternativas. Fica uma por widget: relógio end4, calendário Folha (1×1) e Serena (maiores), sistema em Blocos, e as outras na Serena;
  - fundo global só Fosco ou Sem fundo; cor global só Tema, Neutra ou Automática;
  - a migração é `Settings.migrate` com schema 3 (`cleanWidgets`/`cleanDesk`), que também roda ao aplicar visuais salvos antigos (`Looks.applyData`);
  - `DeskState.opt` ignora chaves cortadas;
  - código apagado: composições end4/hero do clima; pílula, mês em caixa, data ao lado e clássico do calendário; todas as da mídia menos a Serena; anéis, barras e gráfico do sistema; `CalmSystem.qml`.
- **Exemplo:**
  - novo layout pronto "Limpo" (bloco 3×3 no canto e relógio no meio), aplicado no desktop do usuário;
  - o layout anterior (3 widgets) está em `side-session-notes/local_a7233953-.../layout-widgets-antes.json`;
  - durante a sessão, a mídia e o calendário foram removidos do layout fora do meu código.
- **Configurações:**
  - dica dos ícones do Terminal: uma só, desenhada no topo da barra (antes ficava embaixo da fileira seguinte), com 350 ms de atraso;
  - editor de foto do terminal: modal na janela inteira, cartão opaco, quadro de recorte montado só com a imagem pronta (antes nascia fora do palco), terços e ícones de girar distintos;
  - barra de rolagem: trilho fixo (64 px do topo, 20 px do fim), pegador arrastável, clique no trilho e mais grosso sob o mouse;
  - Animações: Velocidade, Troca de workspace e Onde cada animação é usada; o editor e a biblioteca ficam atrás de "Abrir editor" (nada salvo foi apagado);
  - abas vazias do inspetor somem.
- **Problema:** `property real top` derrubou a configuração por ~15 s (FINAL no Item). Corrigido; regra em `RULES.md`.
- **Falta testar com mouse real:** arrastar com o fantasma, soltar em cima de outro widget, o arrasto em grupo e a dica do Terminal ao passar o mouse.

### 2026-11-23, Claude Code (Opus) — visuais salvos aplicavam só metade

- **Sintoma (relatado pelo usuário):** aplicar um visual não restaurava o contorno da moldura nem a posição do Início, do seletor e do launcher.
- **Causa:** regressão do "Arredondamento" único (`eebe174`). `Settings.cornerRadius` e os outros raios viraram somente leitura, e `Looks.applyData` gravava neles. O `TypeError` interrompia a aplicação logo depois de `edge`, então tudo o que vinha depois ficava de fora.
- **Correção em `Looks.qml`:**
  - os raios são lidos e gravados em `<raio>Raw`, e cada gravação passa por `put()` com try/catch;
  - os visuais passam a guardar `roundness`, `roundCustom`, `glassRim`, `frameRole`, `frameElastic` e `leftDocked`;
  - visuais antigos sem `roundCustom` só ligam os cantos próprios se os raios fogem do padrão;
  - o `LookPreview` calcula o raio pela porcentagem.
- **Teste:** salvei o estado atual como visual temporário, apliquei sem erros no log e removi.
- **Para a sessão dos widgets:** o `Looks.qml` do espelho não tem o seu `cleanDesk`. Ele continua só no arquivo em uso, e você o leva quando fizer o commit.

### 2026-11-22 (noite 5), Claude Code (Opus) — extração da paleta

- **Gargalo:** `scripts/material.py` passava o wallpaper inteiro ao quantizador nativo (`ImageQuantizeCelebi(path, 1, 128)` analisa todos os pixels). Levava de 0,3 a 3 s por wallpaper novo nos 4K.
- **Correção:** o quantizador agora recebe uma cópia de 256 px de largura, decodificada já reduzida com `draft`. Custa ~0,1 s. A cor-fonte fica no mesmo matiz; houve uma comparação em 7 wallpapers.
- **Cache:** as sementes já guardadas (`*.seed`) continuam valendo, então os temas atuais não mudam. A conferência do cache foi movida para antes da análise de colorido do modo "auto".
- **O que sobra:** ~0,2 s por chamada, entre o início do Python e o esquema dinâmico em Python puro. Roda em outro processo durante a transição, então não trava a interface. O único tranco do tema continua sendo a aplicação das cores no QML (~27 ms de JS e um quadro de ~50 ms).

### 2026-11-22 (noite 4), Claude Code (Opus) — seletor ao segurar a seta e rework das transições

- **Carrossel do seletor:**
  - o PathView não anima mais nada sozinho (`NoHighlightRange`, `highlightMoveDuration: 0`);
  - `pos` segue o alvo numa mola crítica no FrameClock. Segurando a seta, rola a velocidade constante, de 9 a 16 cartões/s, e freia sem passar do cartão seguinte;
  - antes, cada repetição (35/s) virava um trecho próprio fora do compasso de 60 Hz;
  - pegadinha: com duração, o PathView anima o offset mesmo em `NoHighlightRange` e briga com a mola. A cada troca de índice, `place()` devolve a posição;
  - na gravação, segurar ficou liso (até 68 px/quadro constante). Restam quedas isoladas quando a NVIDIA troca de modo de energia (P5↔P3).
- **Pico ao aplicar o wallpaper:** é a troca de paleta depois da transição. `ThemeColors.t = t` custa 26–29 ms de JS e o quadro seguinte 48–53 ms. Nesse instante nada mais se move na tela, e as transições gravadas na tela não perdem quadros. Para baixar esse custo, seria preciso que os painéis escondidos não recalculassem as cores na hora.
- **Transições:**
  - todas agora são exatas em p=0 e p=1;
  - a borda do circlepit com raio zero desenhava um ponto parado no centro enquanto a imagem nova carregava (100–230 ms);
  - ripple e CRT davam tranco no início e no fim;
  - reescritas: espiral (uma volta inteira no mesmo sentido), pixelizar (blocos contínuos a partir do centro, média de 4 pontos e virada em onda), listras (borda suave, a imagem nova entra deslizando), peel (estava quebrado e virou um rolo), bolhas (onda do centro) e mágica (grãos redondos com estrela);
  - banco de teste em `scripts/shader-bench/`.
- **O usuário ainda precisa avaliar ao vivo:** dissolver, ondulação, persianas, doom, transição, CRT, glitch e estilhaços só receberam correções de ponta.

### 2026-11-22 (noite 3), Claude Code (Opus) — só notas

- Revisei o commit `64ea01e` e o DESEMPENHO.md. Os diffs batem com o relato. O log do shell em uso tem apenas avisos de `textinput`.
- Os padrões viraram regra em AGENTS.md, no item "Desempenho por padrão".
- Hipótese para o pico ao aplicar (31–43 ms, contra 25–28 antes): com a pré-carga esperando 180 ms, um Enter logo depois de navegar chega antes da imagem grande estar decodificada. Para testar, compare o pico aplicando logo após o passo e após 1 s parado.

### 2026-11-22, Codex — desempenho do shell, commit `64ea01e`

- O seletor mantém as miniaturas durante a navegação e prepara o wallpaper grande após o foco estabilizar. O destaque acompanha a posição do cartão. A moldura evita desenhar o centro vazio, e a análise de luminância dos widgets reutiliza o recorte já calculado.
- Nos quatro ensaios de navegação, os quadros acima de 20 ms passaram de 232 no total para zero. O usuário testou o resultado no desktop e avaliou o desempenho como excelente.
- A prévia e seu cancelamento passaram no carrossel e na grade em dois monitores. Os 232 QML e os 21 shaders compilaram, e o teste completo do shell terminou com “tudo certo”. As sondas temporárias foram retiradas.
- A aplicação do wallpaper ainda apresentou um pico de 43 ms na retomada. O p95 foi de 17 ms. O guia reúne os tempos por rodada, os limites do ensaio e o caminho de investigação para o próximo agente. [Como investigar desempenho](DESEMPENHO.md)

### 2026-11-22 (noite 2), Claude Code (Opus) — commit 471a7e9
- **Queixa do usuário:** o shell parecia mais lento, com os cards do seletor aparecendo atrasados.
- **Medido (nvidia-smi a 50 ms; A/B com gravação da versão anterior):**
  - a GPU parada ficava em 315 MHz com 78% de uso, por causa do desfoque do Hyprland atrás da moldura em tela cheia;
  - ao abrir um painel, ela levava 250 ms para subir de clock;
  - os cards decodificavam o original 4K.
- **Correções:**
  - `xray` na `mine-frame` (`Settings.frameXray`, opção em Janelas › Desfoque): a GPU parada caiu para 5–8%;
  - miniaturas em cache (`scripts/thumbs.py`, `Wallpaper.thumbUrl`);
  - portão de 1 quadro nos painéis;
  - cauda da mola até 0,08%.
- **Ainda:** de 1 a 3 quadros perdidos na abertura enquanto a GPU sobe de clock (o ramp do NVIDIA). Com a GPU acordada, nenhum.

### 2026-11-22 (noite), Claude Code (Opus) — commit "Painéis dentro da moldura, relógio de quadro…"
- **Causa real do tremor, medida com wf-recorder a 60 qps e `scripts/anim-track.py`:**
  - vidro e conteúdo em janelas diferentes ficavam um quadro fora de compasso;
  - com mais de uma janela, o Qt anima por um timer, não pelo vsync;
  - a mola cortava com 0,2% faltando e dava um encaixe de ~2 px no fim.
- **Correções:**
  - `FrameHost`: os painéis acoplados vivem dentro da `mine-frame` (4 janelas a menos);
  - `FrameClock` + `Glide`: o progresso dos painéis segue o compasso da tela, e a mola corre a cauda exata;
  - os cards do seletor derivam do progresso.
- **Arredondamento único** (`Settings.roundness`, controle em Aparência). Os controles por canto ficam atrás de "Ajustar cada canto".
- **Medições:**
  - cada janela custa ~12 MB (5 janelas a mais = +62 MB);
  - a desaceleração do Início passou de trancos (−9, −5, −11, −6) para liso (−7,3, −8,1, −7,9, −8,7).
- **Atenção:**
  - painéis na camada Top (a moldura) ficam escondidos atrás de janelas em tela cheia. Antes ficavam na Overlay, mas sem o vidro;
  - o `HyprSync` agora usa `HyprConf.applied` (o arredondamento entra lá).

### 2026-11-22 (tarde), Claude Code (Opus) — commit "Vidro com luz direcional, painéis sem tremor…"
- **Memória:** o `mine-shell` força o EGL só da NVIDIA (`__EGL_VENDOR_LIBRARY_FILENAMES`). Sem isso, o Mesa e o LLVM eram carregados à toa: ~118 MB a menos de bibliotecas, e as duas telas desenham normal. O loop "basic" do Qt foi testado e descartado: economiza ~170 MB e ~3,5% de CPU parado, mas a transição de wallpaper passa a ter quadros de 70 ms.
- **Vidro:**
  - O fio de luz agora tem a cor de destaque, clara (L 0,84) e saturada (antes era branco tingido, que lia cinza).
  - O fio tem ~1 px e fica colado na beirada.
  - A luz vem de cima e um pouco da esquerda (expoente 1,6, contorna as curvas), com um reflexo mais forte num trecho da tela.
  - A difusão fica dentro do vidro e é curta. Por fora, só um halo de ~20 px quase todo aditivo.
  - Recomendado e aplicado: opacidade 72, vibrancy 45, contraste 85.
- **Risco a ~10 px dos painéis** (a causa real dos "fios ao lado do Início"): o corte por AABB fazia a derivada explodir. Agora |grad d| fica entre 0,5 e 2.
- **Tremor do Início e do seletor:**
  - A velocidade do vidro passou a ser medida em janelas de 12 ms ou mais, com EMA.
  - O painel só anima depois do primeiro quadro com a janela já grande: `BarState.*Gate`.
  - Gelatina lateral 0,8.
  - Os cards do seletor perderam o pulo com mola: agora só esmaecem com uma subida de 10 px em cascata de 25 ms.
  - Regra nova em `AGENTS.md` e `RULES.md`.
- **Visualizador:** `SpectrumBars` na GPU, alturas em passos de 1 px (quadro igual é pulado), só na tela principal (`Settings.visAllScreens`). Com dados simulados: shell 17,5% → 11,6%, Hyprland 27% → 21%.
- **Troca de tema:** a atribuição da paleta custa só 6–7 ms. O `HyprSync` agora manda ao Hyprland só o que mudou (antes reaplicava blur, animações, ajustes e monitores). Os medidores do `DwSystem` saíram do Canvas e foram para a GPU (`ArcRing` + `arc.frag`).
- **Pendente:** juntar janelas (20 contextos GL), controle único de arredondamento, plugin C++ (o usuário autorizou programas C++ fora do Quickshell, como parte do pacote), seguir no design e conferir de novo as travadas da transição de wallpaper.

### 2026-11-23, Claude Code (Opus) — Super+E no Arquivos e instalador completo
- **Super+E:** a tabela `keys` de `hypr/quickshell.lua` ganhou `files` → `$HOME/.local/bin/arquivos` (grupo Aplicativos). Nesta máquina, `quickshell-keys.lua` tem `files = "replace"`, que tira o thunar do `variables.lua`. Backups `.bak-20261123-HHMM`.
- **Instalador:**
  - liga `~/.local/bin/arquivos` ao `apps/files/arquivos`;
  - gera `~/.local/share/applications/mine-files.desktop` com o Exec absoluto (o modelo no repositório usa `Exec=arquivos %U`);
  - pergunta se o Arquivos vira o padrão de `inode/directory` e guarda o anterior em `~/.local/share/quickshell-mine/filemanager-before`; o `--uninstall` devolve;
  - roda `xdg-user-dirs-update` (num Arch zerado não existe nem Documentos nem Imagens);
  - dependências novas: `xdg-user-dirs` e `python-gobject` (o `helper.py` do Arquivos usa `gi`) e `poppler` (prévia de PDF, opcional).
- **Vidro fosco (aprovado pelo usuário, virou o estilo do vidro):**
  - **O que é:** superfícies um pouco leitosas (`Theme.wash` em `gl`/`glc` e `frostK` na moldura), fio de luz de 1 px em volta toda (forte no alto à esquerda, 0,40 → 0,09) e um reflexo alongado no ponto da borda virado para a luz. A luz fica acima da janela, a 38% da largura; cada vidro calcula a posição dela com `aim()`.
  - **Onde:** cartões dentro de painéis usam `Frost.qml` + `shaders/pane.frag` (`HomeCard`, caixas do `SetSection`); superfícies flutuantes usam `GlassRim` + `rim.frag` (reescrito); a moldura usa `frame.frag` (fio na borda toda, sombra da beirada de 0,22 para 0,08). Com o vidro desligado nada disso aparece.
  - **Arquivos:** a mesma coisa, com cópia própria do `Frost.qml` e do shader, porque roda em outro processo. O componente se chama `Frost` porque `Pane` colide com o do QtQuick.Controls.
  - **Barras e moldura (pedido do usuário):** o fio contínuo nas bordas viradas para cima saiu. No lugar dele há cintilos pequenos e sutis espalhados pela borda (`glints()` em `frame.frag`). Na moldura eles ficam a cada 220 px (32–66 px de comprimento, fio fino) em pontos sem padrão (hash), com ~metade dos trechos vazios, e aparecem na moldura inteira (a luz só reforça um pouco). Nas janelas e cartões: a cada 120 px, 13–27 px. Sobra um fio bem fraco na borda toda. Antes disso houve um reflexo por bloco (commit aabc7b2), que o usuário trocou por estes. Os mesmos cintilos (`glints()`) estão em `rim.frag` (janelas flutuantes) e `pane.frag` (cartões e Arquivos), com semente pelo tamanho do vidro para o desenho não pular quando ele só muda de lugar.
  - **Controles no vidro:** linha escolhida do launcher e pílula dos segmentos viraram pílula fosca (a seleção da lateral das configurações continua na tinta do destaque, a pedido; a divisória da lateral virou um fio de luz com cintilos longos, `shaders/line.frag`) (texto ativo no destaque); campos e segmentos viraram cápsula fosca; os ajustes rápidos do Início viraram vidro no tom deles.
  - **Ajustes dos cintilos** (Tema e cores › Transparência): largura, frequência, intensidade e posição (`Settings.glintLen/glintFreq/glintPower/glintShift`, `Theme.glint` vira o uniforme `glint` em frame/rim/pane/line.frag). Os visuais salvos guardam os quatro.
  - **Widgets da área de trabalho:** cartões foscos ganharam o `GlassRim` no lugar da borda uniforme, com tinta um pouco leitosa; o sistema em blocos ganhou selos de vidro nos ícones.
  - **Prévia sem commit:** `apps/files/shaders/pane.frag` está com o brilho no jeito da Apple (curvas dos cantos, sem cintilos). O usuário ainda não decidiu; a versão com cintilos está no git.
  - **GPU no sysinfo:** o driver novo manda a temperatura com casas decimais ("44.99"); o `int()` direto descartava a linha e a GPU aparecia "—". Agora usa `int(float())`.
  - **Halo por fora:** só onde o item tem margem (`shadow` maior que 6). Sem ela, o quadrado do item cortava o halo nos cantos.
  - **Lição:** um `diff` contra uma cópia antiga, aplicado com `patch`, desfez commits de outra sessão. Use `git merge-file` com a base do commit de onde a cópia saiu.
- **GPU AMD:** `scripts/sysinfo.py` lê uso, VRAM e temperatura do sysfs do `amdgpu` quando não há `nvidia-smi`. Testado com um sysfs falso; sem placa AMD aqui. A Intel continua sem leitura.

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

## 2026-11-24 (Claude) — a5c1b62
- **Menu de energia:** fundo igual ao do bloqueio (wallpaper desfocado com `Settings.lockBlur`/`lockDim`, vinheta, entra focando para desfocado com recuo 1,06 → 1). O desfoque do Hyprland em `mine-power` saiu; a regra voltou a `no_anim`. A imagem usa o tamanho da tela (a janela muda de 1x1 para tela cheia a cada abertura e não pode recarregar).
- **Fusão de tema x visuais:** `ThemeFade.settle()` (chamado em `Looks.applyData`/`undo`) segura a foto por 900 ms/velocidade, para a fusão não congelar barras e widgets se rearranjando.
- **Arquivos:** vidro mais escuro no modo escuro (`winTop`/`winBot` com menos `wash` e mais alfa; painéis internos mais fracos).
- **Engasgo na troca de wallpaper (50e266f):** o fosco dos widgets seguia a transição quadro a quadro e travava a thread principal ~50 ms no começo, em metade das trocas. Agora ele espera a transição acabar e se funde em 450 ms. Transição com shader: as imagens ficam só nas texturas (`hideSource`). Método e números em `DESEMPENHO.md` (24/11). Sobra: perdas de 1 quadro nos primeiros ~400 ms, enquanto a NVIDIA sai de P5 (driver, sem root não dá para fixar o clock).
- **Espessura dos cintilos (sem commit até rodar o smoke):** `Settings.glintThick` → `Theme.glintT` → uniform `glintT` em frame/rim/pane/line.frag. Moldura: fio próprio do cintilo (`gs`); bordas: o fio engrossa para dentro no cintilo; divisória: item com `ceil(glintT)` px. 1 = igual ao de antes.
- **Arquivos — executáveis e permissões (sem commit):** o ajudante (`execs`) diz por pasta quais arquivos têm +x e se começam com `#!` (script) ou não (binário). `Mime.execs` (caminho → "exec"/"script") entra em `Mime.kind(name, path)`: binário ganha o chip (U+F035B), script sem extensão o ícone do .sh. Propriedades: grade dono/grupo/outros × ler/escrever/executar e "Permitir executar como programa" (`chmod`; só o dono). Contorno do item atual só depois de usar o teclado (`Browser.kbd`). Sonda: `filesdev perms <bits>`. Testado numa cópia do app em pasta de teste.
- **Janelas tradicionais (sem commit, falta o smoke):** `mine:float_all` (página Janelas → Layout) virou o modo completo: regra de flutuar + encaixe (`general.snap`) + barra do plugin hyprbars só com botões (sem título; fechar, maximizar, minimizar → `special:min`), cores neutras claro/escuro. Bloco do plugin protegido por `if hl.plugin and hl.plugin.hyprbars` (desligado: `enabled = false`). `HyprSync.applyFloat`: ao ligar solta as abertas (guarda as que já eram soltas em `before`), ao desligar devolve ao lado a lado e traz as minimizadas. `hyprpm reload -n` + `hyprctl reload` quando o plugin aparece. Dock: clicar numa minimizada traz para o workspace atual. Sintaxe Lua validada com `hyprctl eval` (que acusa erro de sintaxe e chave desconhecida); o modo ligado ainda não foi testado com janelas reais (não liguei para não mexer nas janelas do usuário).
- **minebars (plugin próprio dos botões):** `plugins/minebars/`, derivado do hyprbars `2e03a09` (BSD-3, `LICENSE` junto; mudanças no `README.md`). Nome próprio em tudo (`plugin:minebars:*`, `hl.plugin.minebars.*`, decoração "Minebar", passada `CMineBarPassElement`): o `onNewWindow` pulava janelas que já tinham uma decoração "Hyprbar" (a do hyprbars do hyprpm). Redimensionar pela barra: `resizeEdge` cobre acima da barra, as laterais na altura dela e os 4 px de cima, e força a borda no `beginDragTarget` (lateral só largura); cursor de redimensionar no `onMouseMove` (`cursorOwner` global para uma barra não apagar o cursor da outra). `load.sh` compila contra `/usr/include/hyprland` (sem rede/hyprpm) para `~/.local/share/quickshell-mine/minebars/minebars-<commit>-<sha do código>.so` e carrega com `hyprctl plugin load`; o `PLUGIN_INIT` recarrega a config sozinho. Maximizar = `hl.dsp.window.float({ action = "toggle" })` (prende no lugar respeitando moldura e barras; de novo solta no tamanho de antes). `install.sh`: `make gcc pkgconf` nos opcionais.
- **Gelatina e vidro da barra:** `decoration:wobble:*` (nativo do 0.57) na página Janelas → Comportamento → Foco e arrasto. Com a janela deformada (`effects().hasActiveTransformers()`: gelatina, animação de tamanho), o Hyprland desenha janela e decorações num passe redirecionado (Renderer.cpp, `TRANSFORMEDWINDOW`) e o planejador de fundo (`planBackdropScopes`) só olha o passe principal: o desfoque ao vivo da barra saía vazio. `xray` não serve (o passe deformado desenha num quadro do tamanho da janela, transladado, e o `renderRect` com xray zera o `renderModif`: o retângulo cai fora do quadro) e o Hyprland desliga todo desfoque dentro do passe (`renderingTransformedSource`). O minebars agora põe o vidro por um transformador próprio (`CBarGlassTransformer`, prioridade 5 < gelatina 10): desenha o desfoque pronto (`getBlurTexture(ctx)`, UV de `resolveBlurUV`) recortado na barra, arredondado e descendo o raio por baixo do conteúdo, e a janela por cima; ativo só com gelatina/motion blur ativos, recolocado no `updateWindow` (o Hyprland apaga inativos), removido no `PLUGIN_EXIT` (`unloading` + `removeInactive`). Pedir desfoque ao vivo dentro do passe deformado causava o retângulo no terminal transparente. O retângulo no fundo do terminal transparente durante a gelatina é do próprio Hyprland 0.57 (desfoque por máscara da janela deformada); sem correção upstream até 25/11.
- **Barra: estilos e aba própria (28–29/11):** página Janelas ganhou a aba "Tradicional" (modo, barra de botões, gelatina). Opções `mine:bars_style` (vidro, cores do tema, macOS, só ícones), `mine:bars_side`, `mine:bars_hover`, `mine:bars_height`, com padrões em `HyprConf.mineDefaults`. "Cores do tema" vai ao vivo: `HyprConf.barsLive()` → `hl.plugin.minebars.restyle({bg_color, fg_color})` (Lua nova do plugin) + `bar_color`, reenviado pelo `HyprSync.barsT` depois de recarregar a config ou o plugin (sem recarregar a cada troca de wallpaper). O vidro durante a deformação usa `m_lastBarPx` (a caixa do último desenho), não a conta pela caixa da janela. `load.sh` guarda em `loaded` qual compilação está carregada e troca quando o código muda.
- **Vidro da barra deformada (versão final, 29/11):** o `CBarGlassTransformer` saiu. Causa do retângulo escuro: a sombra da janela é desenhada por baixo dela inteira; no desenho normal o desfoque opaco da barra cobre a sombra, e o vidro do transformador ficava atrás dela. Agora, deformada, a própria barra (ramo `TRANSFORMED` do `renderPass`) desenha `blurMainFramebuffer` (usa a cópia limpa do fundo, `ctx.m_backdropCaptures`, com as outras janelas; `renderModif` zerado só na chamada) como textura com UV de tela, e a cor, os dois com `damage` = caixa exata da barra (cantos de cima arredondados, base reta, sem sobra). Sem cópia: `getBlurTexture` (wallpaper). Scissor/stencil não valem no quadro transladado. O retângulo do terminal de antes era o desfoque ao vivo desenhado fora do lugar pelo `renderRect`.
- **Junção barra/conteúdo e cores macOS:** deformada, a área de desenho da barra inclui dois quadrados do tamanho do raio abaixo das pontas (preenchem os cantos arredondados de cima do conteúdo, como a sobra faz no desenho normal). `restyle` aceita `index` (1 = primeiro botão adicionado). `mine:bars_mac_colors`: clássicas (arquivo), do tema (ao vivo por botão: fechar = error, maximizar = primary, minimizar = tertiary, na ordem de adição), sem cor (círculo neutro no arquivo).
- **Cores do tema suaves:** `restyle` aceita `duration` (ms): cada botão guarda de/para e `tickStyle()` (no `renderPass`) interpola com seno, pedindo quadro novo a todas as barras até acabar (os círculos são `renderRect` por quadro; o ícone só é refeito se a cor dele muda). O `HyprSync` manda na hora da troca de paleta com `ThemeFade.duration`; depois de recarregar a config/plugin, sem duração.
- **Recarregamento por troca de paleta (corrigido):** o Hyprland recarrega a config sozinho quando um arquivo dela muda (`misc:disable_autoreload` falso), e o `quickshell-blur.lua` trazia as bordas do tema: cada troca de wallpaper fazia um `reload()` inteiro (pesado; zerava as cores dos botões da barra). Agora bordas e sombra (`themeLua`/`shadowLua` do HyprSync) só vão ao vivo; `writeFile()` só grava se o texto muda; `onRawEvent("configreloaded")` → `reapplyLive()` (bordas, sombra, botões) depois de qualquer recarregamento. Medido: 0 recarregamentos em 2 trocas de paleta (antes, 1 por troca). Sonda `diag bars` mostra o Lua das cores da barra.
- **Gelatina só no arrasto:** a gelatina do Hyprland balança a cada mudança de posição (abrir, centralizar, layout). O minebars liga `no_wobble` em `PRIORITY_LAYOUT` (a mais baixa: regra do usuário vence) desde a criação da barra e solta só quando a janela é o alvo do `dragController()` (mover/redimensionar; checado no início do arrasto pela barra/borda, a cada movimento do mouse e a cada quadro); prende de novo quando ela assenta (`hasActiveTransformers()` falso). Só vale com o plugin carregado (janelas tradicionais ligadas).
- **Terminal genérico na dock:** id fixado `terminal` (o `kitty` do `dockPinned` do usuário foi trocado, a pedido) → `termEntry` (nome "Terminal", ícone `utilities-terminal`, abre `AppCmds.run("terminal")`) e agrupa as janelas cujo id/classe bate com o terminal padrão (`Terminal.cur.dsk`, `Terminal.term`, `Terminal.id`).
