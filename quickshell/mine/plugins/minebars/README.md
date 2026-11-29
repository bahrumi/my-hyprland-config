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

Em **Configurações → Janelas → Tradicional → Barra de botões**, o campo **Usar a barra do aplicativo** recebe classes do Hyprland separadas por vírgula. Cada classe é comparada por inteiro. O padrão inclui `Chatgpt` (Codex), `com.anthropic.Claude` e `org.gnome.FileRoller`. Uma janela modal ou vinculada à janela de origem conserva a Minebar. Apagar uma classe devolve a barra ao aplicativo. Para consultar as classes abertas, use `hyprctl clients`.

Em aplicativos com opção de moldura do sistema, como o Brave, ative essa opção dentro do aplicativo e deixe a classe fora da lista. A aplicação continua gerenciando as abas. O shell guarda os pedidos nativos de minimizar no workspace especial `min`, que a dock já sabe restaurar.

A regra interna `minebars:no_bar = "main"` atende às janelas principais da lista. Regras explícitas existentes com valor booleano continuam valendo. [Decoração no Wayland](https://github.com/wayland-mirror/wayland-protocols/blob/main/unstable/xdg-decoration/xdg-decoration-unstable-v1.xml)

## Compilar

`load.sh` compila contra os cabeçalhos que o pacote `hyprland` instala em `/usr/include/hyprland` (precisa de `make`, `g++` e
`pkg-config`), sem rede e sem `hyprpm`. O `.so` fica em `~/.local/share/quickshell-mine/minebars/minebars-<commit>-<código>.so` e só é
refeito quando o Hyprland ou o código do plugin muda. Se uma versão nova do Hyprland mudar a API interna, a compilação falha (o log fica em
`build.log`, na mesma pasta) e o modo segue sem os botões até o código ser ajustado.
