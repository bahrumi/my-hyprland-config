# minebars

Barra das **janelas tradicionais** do shell mine: só os botões (minimizar, maximizar, fechar), sem título. É um plugin do
Hyprland em C++, carregado pelo shell (`load.sh`) quando o modo "Janelas tradicionais" está ligado.

## Origem e licença

Derivado do [hyprbars](https://github.com/hyprwm/hyprland-plugins/tree/main/hyprbars), do repositório hyprland-plugins
(Vaxry / Hypr Development), no commit `2e03a09` (16/11/2026), o último que compila no Hyprland 0.57.2. Licença BSD 3-Clause:
o texto original está em [LICENSE](LICENSE) e vale para este código.

O vidro líquido (`glass.cpp`, `glass.hpp`, `glassCore.hpp`, `glassLayer.cpp`, `glassShaders.hpp`) é portado do [hyprglass](https://github.com/hyprnux/hyprglass)
(hyprnux), no commit `5671438` (v1.2.0, a versão fixada para o Hyprland 0.57.2), também BSD 3-Clause,
Copyright (c) 2025, Jeremy Trufier. O aviso de copyright, as condições e a isenção de garantia do hyprglass estão no
cabeçalho de cada um desses arquivos e valem para eles.

O que mudou em relação ao hyprbars:

- Nome do plugin, das opções (`plugin:minebars:*`), das funções Lua (`hl.plugin.minebars.*`) e das regras (`minebars:no_bar`),
  para poder conviver com o hyprbars instalado.
- **Redimensionar pela barra:** o Hyprland mede a faixa de redimensionar a partir do conteúdo da janela, sem a barra; o
  hyprbars só cobria a faixa acima dela. Aqui também as laterais na altura da barra e os 4 px de cima dela redimensionam, cada
  um pela borda certa (`resizeEdge`, passada como `forcedEdge` ao `beginDragTarget`), com o cursor de redimensionar ao passar.

- **Vidro durante a gelatina:** com a janela deformada, o Hyprland a desenha num quadro à parte, transladado; ali o recorte
  e a máscara da barra (coordenadas da tela) não valem e o desfoque do `renderRect` sai fora do lugar. A barra desenha o
  desfoque ao vivo da cópia limpa do fundo (`blurMainFramebuffer`, com as outras janelas) como textura, que respeita a
  translação, cortado no formato dela pela área de desenho; sem a cópia, o desfoque pronto do wallpaper.

## Barras próprias dos aplicativos

Janelas que desenham os próprios botões ficam sem a Minebar (`detect_csd`, padrão ligado): o plugin lê o pedido do app ao compositor no xdg-decoration ou, sem ele, no protocolo de decoração do KDE (`csd.cpp`). Pedir "client side" ou não conhecer nenhum dos dois (GTK4/libadwaita) conta como desenhar os próprios. O Hyprland responde "server side" a todo pedido (as funções de resposta dele são constantes e saem embutidas no código), e os apps que obedecem a resposta, como o Zed, ficavam sem os próprios botões e sem a Minebar. Por isso o plugin responde de novo a quem pediu "client side", ao abrir a janela (`Csd::honor`, com o configure da superfície em seguida): o app decide, e quem pediu "server side" recebe a Minebar. Nos apps X11 (XWayland), vale a dica `_MOTIF_WM_HINTS` sem decorações, lida direto do servidor X ao criar a barra (janelas sem moldura, como a do jogo embutido no editor do Godot, e apps Electron sem moldura). A lista abaixo fica para os raros que não avisam nada.

Em **Configurações → Janelas → Tradicional → Barra de botões**, o campo **Usar a barra do aplicativo** recebe classes do Hyprland separadas por vírgula. Cada classe é comparada por inteiro. O padrão inclui `Chatgpt` (Codex), `com.anthropic.Claude` e `org.gnome.FileRoller`. Uma janela modal ou vinculada à janela de origem conserva a Minebar. Apagar uma classe devolve a barra ao aplicativo. Para consultar as classes abertas, use `hyprctl clients`.

Em aplicativos com opção de moldura do sistema, como o Brave, ative essa opção dentro do aplicativo e deixe a classe fora da lista. A aplicação continua gerenciando as abas. O shell guarda os pedidos nativos de minimizar no workspace especial `min`, que a dock já sabe restaurar. O botão da Minebar, o duplo clique, o atalho de maximizar e os cabeçalhos dos aplicativos usam a área útil do monitor. Cada janela continua flutuante e guarda seu próprio retângulo. Duas janelas maximizadas podem ficar sobrepostas, e restaurar uma delas devolve seu tamanho e posição. Para isso o plugin bloqueia o maximizar do próprio Hyprland nas janelas, devolvendo só o bloqueio que ele mesmo pôs.

Com o modo ligado, o shell troca `org.gnome.desktop.wm.preferences button-layout` para mostrar minimizar, maximizar e fechar nos cabeçalhos dos aplicativos GTK e Electron, na ordem do lado da Minebar. O valor anterior fica em `~/.local/state/quickshell-mine/button-layout.antes` e volta quando o modo é desligado. Alguns aplicativos só leem a mudança ao reabrir.

A regra interna `minebars:no_bar = "main"` atende às janelas principais da lista. Regras explícitas existentes com valor booleano continuam valendo. [Decoração no Wayland](https://github.com/wayland-mirror/wayland-protocols/blob/main/unstable/xdg-decoration/xdg-decoration-unstable-v1.xml)

## Compilar

`load.sh` compila contra os cabeçalhos que o pacote `hyprland` instala em `/usr/include/hyprland` (precisa de `make`, `g++` e
`pkg-config`), sem rede e sem `hyprpm`. O `.so` fica em `~/.local/share/quickshell-mine/minebars/minebars-<ABI>-<código>.so` e só é
refeito quando o Hyprland ou o código do plugin muda. Se uma versão nova do Hyprland mudar a API interna, a compilação falha (o log fica em
`build.log`, na mesma pasta) e o modo segue sem os botões até o código ser ajustado.

## Fechamento

O Hyprland anima o fechamento com uma foto da janela que tem só o conteúdo, sem o fundo desfocado. A decoração `MineLook` (`lookDeco.cpp`) guarda a cada quadro o visual final da janela na tela e, só na foto do fechamento (marcada pelo evento `window.close`, que chega antes dela), desenha essa cópia por cima. A janela some como estava, com o desfoque.

## Lâmpada mágica

Com `genie = true`, minimizar (o botão chama `hl.plugin.minebars.minimize()`, e o pedido do próprio aplicativo vai pelo mesmo caminho) escorre a janela em funil até o ícone dela na dock e só então a manda para `special:min`. Sair do `special:min` faz o caminho de volta. O efeito é um transformador de janela (`genie.cpp`, mesmo modelo da gelatina: o quadro da janela desenhado por uma malha). Enquanto a janela está minimizada, o transformador fica parado no ícone, e a volta sai dali. A dock informa onde cada ícone está com `hl.plugin.minebars.genie_targets(instância, { ["0x…"] = { x, y, size }, default = { x, y, size } })`, em coordenadas globais lógicas. Sem ícone, vale o centro da dock da mesma tela; sem dock, a borda de baixo da tela. A duração é `genie_duration` (ms, 520).

A chave de compilação inclui a ABI das bibliotecas do compositor. Se uma atualização alterou a versão menor durante a sessão, o carregador usa os cabeçalhos correspondentes do cache do pacman na pasta temporária. Uma compilação sem esses cabeçalhos mantém a Minebar em uso.

## Vidro líquido

Com `glass_enabled = true` (padrão `false`), o compositor desenha um vidro atrás de cada janela translúcida, passando por baixo
da Minebar: o caminho de janela do hyprglass com o visual do preset "pomme" fixo, com o desfoque e o contorno mais suaves
(desfoque 2.0 em 3 iterações, o padrão do hyprglass: o 1.0 do pomme deixava legível o texto de trás; refração 2.0 ao longo das bordas, sem aberração cromática, Fresnel 0.05, especular 0.4, bisel 0.18 de 2,5 px com
a luz a 315° e 80% da cor de trás, borda de 2,4% do menor lado, sombra interna de 6%). `glass_theme` escolhe o tom: `"dark"` (padrão: brilho 1.1, contraste 0.9, tinta
`#1a1a1a` a 29%) ou `"light"` (brilho 0.8, tinta branca a 42%). As duas chaves valem ao vivo (`hyprctl eval`).

```lua
hl.config({ plugin = { minebars = { glass_enabled = true, glass_theme = "dark" } } })
```

- Ficam sem vidro: janelas com a tag `mine_noglass`, tela cheia e janelas que se declaram opacas (como no hyprglass). Na
  lâmpada mágica (minimizar e voltar) o vidro vai dentro do quadro que o transformador deforma, com o fundo guardado no começo
  da animação (ali não há fundo para amostrar); sem fundo guardado, a janela anima sem vidro. No fechamento, o vidro entra na
  foto que o Hyprland tira da janela ainda mapeada (`makeSnapshotFB`) e anima, do mesmo jeito: com o fundo guardado. Na
  gelatina o vidro fica no retângulo da janela.
- Janelas com vidro ganham `no_blur` (o desfoque do Hyprland esconderia o vidro) e o devolvem quando o vidro sai (chave,
  tag, tela cheia, recarregar a config ou descarregar o plugin). A barra também deixa de desfocar por cima do vidro.
- O vidro segue o arredondamento da janela (`rounding`, `rounding_power`) e o esmaecer de abrir, fechar e trocar de workspace.
- Cache por janela: o fundo amostrado e desfocado é reaproveitado até algo atrás mudar. Mudam a amostra: o commit de uma
  superfície que fica abaixo da janela e encosta na folga de 60 px (até 30 vezes por segundo; camadas `top`/`overlay` e
  janelas desenhadas por cima não contam), janelas que andam, abrem, fecham ou trocam de ordem (uma impressão da ordem de
  desenho a cada quadro), troca de workspace e mudanças de monitor. O conteúdo da própria janela não reamostra.

### Camadas do shell

`glass_layers` (texto, padrão vazio) lista os namespaces das camadas layer-shell que ganham o vidro, separados por vírgula, e
só vale com `glass_enabled`. O caminho de camadas do hyprglass: um gancho em `IHyprRenderer::renderLayer` desvia o desenho da
camada para um buffer do tamanho do monitor; depois o vidro é composto com ela por cima, num passe só.

```lua
hl.config({ plugin = { minebars = { glass_enabled = true, glass_layers = "mine-frame,mine-bar,mine-popup" } } })
```

- O vidro só fica onde a camada desenha: o alfa dela é a máscara, a partir da regra `ignore_alpha` da camada (o shell já a
  mantém logo abaixo da opacidade do preenchimento, então sombras fracas ficam de fora; sem a regra, 0,25).
- A borda, o bisel e o brilho seguem a forma desenhada, não o retângulo da camada (o modo contorno do hyprglass): um campo de
  distância é construído na GPU a partir do desenho da camada, a uma fração do tamanho dela, e só é refeito quando o desenho
  muda (no máximo 30 vezes por segundo).
- O desfoque do Hyprland sai das camadas com vidro (a regra `blur` fica desligada enquanto o vidro estiver nelas) e volta ao
  desligar, tirar o nome da lista, recarregar a config ou descarregar o plugin.
- A regra `xray` da camada vale para o vidro: ele mostra só o fundo sem janelas (wallpaper e camadas `background`/`bottom`), de
  uma foto do quadro tirada antes das janelas e atualizada só no dano de cada quadro. Assim a moldura de tela cheia não
  reamostra quando uma janela muda; só quando o fundo muda.
- Sem `xray`, a camada reamostra (até 30 vezes por segundo) quando algo abaixo dela encosta na folga de 60 px: janelas,
  camadas de nível menor e camadas do mesmo nível desenhadas antes no último quadro.
- Os popups das camadas (xdg-popup) ficam sem vidro.

