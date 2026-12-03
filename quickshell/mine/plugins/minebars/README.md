# minebars

Barra das **janelas tradicionais** do shell mine: só os botões (minimizar, maximizar, fechar), sem título. É um plugin do
Hyprland em C++, carregado pelo shell (`load.sh`) quando o modo "Janelas tradicionais" está ligado.

## Origem e licença

Derivado do [hyprbars](https://github.com/hyprwm/hyprland-plugins/tree/main/hyprbars), do repositório hyprland-plugins
(Vaxry / Hypr Development), no commit `2e03a09` (16/11/2026), o último que compila no Hyprland 0.57.2. Licença BSD 3-Clause:
o texto original está em [LICENSE](LICENSE) e vale para este código.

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
