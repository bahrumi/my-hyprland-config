# Como investigar desempenho no shell mine

## Comece pelo gesto que engasga

Descreva a ação em termos que outra pessoa possa repetir. Registre versão, monitores, taxa de atualização, modo do seletor, estado da prévia e imagens usadas. Abrir um painel após reiniciar, reabrir com miniaturas em memória e segurar uma seta são testes diferentes. Aos 60 Hz destes monitores, cada quadro tem cerca de 16,7 ms.

Meça o shell ativo antes de editar. Use `qs -c mine ipc call diag bench 2500`, execute uma ação e depois consulte `qs -c mine ipc call diag report`. Anote duração, p95, pior quadro e quantidade acima de 20 ms. O p95 é o tempo dentro do qual terminaram 95% dos quadros. Para um engasgo isolado, o pior quadro continua importante. O diagnóstico mede o relógio de animação do Qt. Para investigar o que chegou à tela, considere também os intervalos de `frameSwapped` da janela envolvida ou uma gravação do compositor. O relógio da moldura pode ficar parado enquanto o wallpaper anima em outra janela.

## Siga o trabalho iniciado por uma ação

Parta do manipulador de entrada e siga o que muda até a tela. Neste seletor, uma seta altera o índice, o índice altera `Wallpaper.pickerFocus` e o foco alimentava `Wallpaper.preload`. Cada janela de wallpaper observava esse valor e preparava uma textura do tamanho do monitor. Bastou contar mudanças de pré-carga durante a mesma sequência para encontrar trabalho desproporcional ao gesto. Essa contagem mede pedidos. O cache do Qt pode atender parte deles.

Formule uma hipótese que tenha unidade. Exemplos desta rodada são pedidos de imagem por passo, quadros acima de 20 ms por abertura e milissegundos por desenho da moldura. Leia o uso de CPU por thread em `/proc/<pid>/task/*/stat`. Na NVIDIA, acompanhe a frequência junto da utilização. CPU total do processo pode passar de 100% quando há várias threads. Uma porcentagem de GPU sozinha não identifica o gargalo.

## Escolha a menor mudança que elimina o custo

- **Navegação.** Mantenha o índice e a miniatura em dia a cada passo. Em `Wallpaper.qml`, a imagem grande espera 180 ms pelo foco estável. O temporizador independente de 380 ms controla a prévia opcional. A mesma escolha já em memória pode continuar preparada. Fechar o seletor cancela a prévia. Use este padrão quando o usuário pode passar por muitos itens antes de escolher um.
- **Animação.** Em `WallpaperPicker.qml`, escala, opacidade e destaque acompanham a posição real do cartão no caminho. O passo repetido acompanha o intervalo observado da entrada, entre 16 e 70 ms. O movimento continua interrompível. O carrossel pode guardar até oito vizinhos adicionais. Limite o cache pelo número de elementos úteis e confira o custo de memória antes de aumentá-lo.
- **Shader.** Em `FrameSdf.qml` e `shaders/frame.vert`, quatro faixas delimitam a região que pode conter moldura. As caixas dos painéis, a deformação e a margem do halo participam do cálculo. Se as margens se cruzarem, o desenho volta a cobrir toda a área. Em `circlepit.frag`, só a borda de mistura precisa ler as duas imagens. Compare pixels em progressos intermediários, cantos e casos de sobreposição antes de aceitar uma redução do custo.
- **Trabalho escondido.** Em `WallpaperWindow.qml`, o modo normal dispensa o carregamento das imagens do mosaico e da imagem centralizada. Os controles só animam a cor quando visíveis. A atribuição da paleta descarta resultados pendentes que perderam a validade. Para remover código morto, confirme os usos e também os caminhos alternativos, como vídeos, grade, seletores remotos e opções salvas.
- **Trabalho repetido.** Em `scripts/desk_place.py`, a amostra de luminância fica em um cache de até 64 arquivos. A chave considera caminho, identidade e tamanho do arquivo, data de alteração e resolução da amostra. A gravação é atômica. Widgets com posição livre dispensam o cálculo das bordas. Verifique a saída antiga e a nova com os mesmos dados antes de comparar os tempos.

## Repita a medição e registre o que ficou aberto

Mantenha iguais a entrada, a duração, a ordem das imagens e o número de repetições. Para testar as setas, nesta rodada uma sonda temporária chamou `list.step(d, true)` 70 vezes, a 35 passos/s, metade em cada sentido. Isso exercitou o mesmo caminho do carrossel sem enviar teclas para o desktop. A sonda foi retirada da versão final. Se o usuário trocar o próprio wallpaper no meio do ensaio, preserve a escolha mais recente. Teste também prévia, cancelamento, grade e monitores. Compile os QML com as ferramentas do Qt **6**, recompile os shaders e rode `scripts/smoke.sh` antes de registrar o código.

### Evidência de 22/11/2026

Base `944faa0`. Implementação `64ea01e`. RTX 4060 Ti, dois monitores 1920 × 1080 a 60 Hz, carrossel de cinco cartões, prévia desligada, transição `circlepit`. Quatro rodadas por versão. A navegação durou 2,55 s por medição, a abertura 1,1 s e a aplicação 2,2 s. O par do ensaio inicial foi `wallhaven-qrp87d.jpg` e `wallhaven-3qg659.jpg`. A comparação inicial antecede a última limpeza dos controles e o cache de luminância. A retomada verificou a versão final separadamente.

| Medida | Antes | Depois |
| --- | --- | --- |
| Abertura, p95 de cada rodada (ms) | 47 / 35 / 37 / 36 | 17 / 17 / 17 / 17 |
| Navegação, quadros acima de 20 ms | 55 / 65 / 62 / 50 | 0 / 0 / 0 / 0 |
| Navegação, pedidos de pré-carga na sequência de ida e volta | 70 por rodada | 0 por rodada |
| Navegação, CPU mediana do shell | 118,9% | 8,1% |
| Aplicação do wallpaper, p95 (ms) | 17 nas quatro rodadas | 17 nas quatro rodadas |
| Aplicação, pior quadro de cada rodada (ms) | 25 / 23 / 26 / 28 | 41 / 36 / 31 / 35 |

O pior quadro da aplicação aumentou neste ensaio. Investigue-o separadamente do ganho no carrossel. Na retomada, com o wallpaper então escolhido pelo usuário, a navegação teve máximo de 17 ms nas duas rodadas. Na aplicação os máximos foram 43 e 29 ms. O usuário testou o desktop e avaliou o desempenho como excelente.

Em ensaio isolado na RTX, o tempo mediano de GPU por desenho da moldura a 1080p caiu de 0,0394 para 0,0194 ms em 20 lotes. Nas capturas de comparação, a transição circular produziu os mesmos pixels em seis progressos. A moldura apresentou pequenas diferenças na suavização de bordas em até 13 pixels por imagem de 384 × 239. A análise de widgets deu a mesma saída nos 12 casos comparados. A mediana para analisar novamente uma imagem caiu de 306,5 para 44,5 ms, contando a inicialização do Python.

Fontes do método e exemplos no projeto. [Desempenho no Qt Quick](https://doc.qt.io/qt-6/qtquick-performance.html) · [Custos de renderizar um item em textura](https://doc.qt.io/qt-6/qml-qtquick-shadereffectsource.html) · [Caderno de passagem](HANDOFF.md)

### Evidência de 24/11/2026 (engasgo ao trocar o wallpaper pelo seletor)

Gesto: seletor aberto por 2 s, escolher (o seletor fecha junto), transição `circlepit` de 900 ms, alternando `wallhaven-3qg659.jpg` (5399 × 3037) e `wallhaven-k81776.jpg`. O relógio do `diag bench` não basta aqui: uma sonda temporária gravou `frameSwapped` de cada janela (wallpaper nos dois monitores, moldura, barras, desktop), um timer de 4 ms na thread principal e marcas de evento (imagem pronta, paleta, análise dos widgets, gravação das configurações). Por thread, `/proc/<pid>/task/*/stat` a cada 5 ms. Na GPU, `nvidia-smi --query-gpu=pstate,clocks.mem,utilization.gpu -lms 20`.

- No começo da troca a GPU está em P5 (memória a 810 MHz) e chega a 66% de uso; sobe para P0 uns 400–500 ms depois. Daí vêm perdas espalhadas de 1 quadro nos primeiros 400 ms.
- O engasgo visível era outro: a thread principal parava ~50 ms entre o 5º e o 7º quadro da animação, em cerca de metade das trocas, com todas as janelas juntas. Descartados um a um: desfoque do Hyprland (desligado na hora, igual), troca de P-state (não coincide), coletor de JS (`gc()` antes, igual), imagem do menu de energia, launcher acoplado. Sumia com o fundo fosco dos widgets parado: ele seguia o `transProg` e redesenhava a camada do desktop a cada quadro. Agora o fosco fica no wallpaper velho durante a transição e se funde no novo em 450 ms depois (`DeskView.qml`). 10 trocas: travas de 30–52 ms em 5 → 1.
- As duas imagens da transição com shader eram desenhadas também por baixo do shader, que cobre a tela: `hideSource` durante a troca (`WallpaperWindow.qml`) tira duas passadas de tela cheia por quadro em cada monitor.

### Arquivos, widgets e dock em 27/11/2026

Base local `fc42a17`, Qt 6.12.0. No Arquivos, reproduza com uma pasta temporária com 2.500 arquivos vazios de `item-0000.txt` a `item-2499.txt` e mais `teste % # ç.txt`. Abra uma instância separada, com HOME temporário, usando `MINE_FILES_OPEN` e `qs -p apps/files/shell.qml`. Espere `filesdev state` informar 2.501 itens. Para isolar o custo de QML, chame a operação oito vezes dentro da mesma chamada de IPC. Descarte o lote de aquecimento e tome a mediana de sete lotes. O ensaio usou Qt offscreen com renderização por software. Os tempos medem a thread da interface.

| Operação | Antes | Depois |
| --- | ---: | ---: |
| Reconciliar seleção vazia depois de mudar a contagem | 7,125 ms | abaixo de 0,125 ms |
| Selecionar o arquivo com espaços e acento | 6,250 ms | 0,125 ms |
| Selecionar 64 caminhos em ordem de exibição | 8,125 ms | 5,000 ms |
| Calcular 240 encaixes na grade com 18 widgets | 90,971 ms | 16,948 ms |

- **Arquivos.** Com seleção vazia e sem criação pendente, a mudança de contagem já pode terminar. Para um caminho, procure a URL no modelo e converta o índice para a vista ordenada e filtrada. No Qt instalado, a consulta por URL também encontrou um homônimo de outra pasta. Confira o caminho completo na linha encontrada antes de usar o índice. Para um lote, percorra os caminhos visíveis uma vez e leia os metadados completos apenas nas correspondências. Na amostra de 64, o item de índice `39 × i` entrou para cada `i` de 0 a 63. Confira nomes, ordem, item filtrado, busca recursiva, criação pendente e descarte da seleção após remoção. A resolução de `Date.now()` foi de 1 ms por lote. [FolderListModel](https://doc.qt.io/qt-6/qml-qt-labs-folderlistmodel-folderlistmodel.html) · [SortFilterProxyModel](https://doc.qt.io/qt-6/qml-qtqml-models-sortfilterproxymodel.html)
- **Widgets.** Reutilize a geometria de ocupação enquanto área, dimensões, opções e posições dos widgets forem as mesmas. Em cada destino candidato, compare a distância antes de testar a colisão. Preserve a ordem de desempate. O ensaio chamou as funções das duas revisões no motor QML, com estado controlado, área de 1920 × 1040 e até dois IDs excluídos por movimento. Foram sete lotes cronometrados após o aquecimento. Os 1.200 destinos coincidiram, incluindo área menor com posição automática, grade cheia, grade vazia e restauração do layout.
- **Dock.** Conte quantas vezes uma reconstrução consulta a classe de uma janela. Com 96 janelas de 14 classes, as consultas passaram de 96 para 14. A comparação dos grupos incluiu classes diferentes que apontam para o mesmo aplicativo, fixados duplicados, aplicativos sem janelas e a opção de esconder os abertos. A tabela mede cálculos de encaixe e seleção. O ensaio do dock conta operações.

Na sessão Wayland ativa, o diagnóstico de quadros acompanhou a abertura e o fechamento do seletor integrado em janelas de 1,6 s. Com o seletor confirmado aberto aos 780 ms, o p95 foi 17 ms nas três amostras válidas antes e nas quatro depois. Um ciclo posterior teve um intervalo de 25 ms. Uma tentativa anterior em que o seletor já havia fechado ficou fora da comparação. O wallpaper permaneceu o mesmo. A medição cobre o ciclo do painel, sem medir a troca efetiva da imagem nem o tempo de GPU.

Sondas, amostras por lote e instruções de repetição estão no caderno local `~/.cache/quickshell-mine/parity/ensaios/2026-11-27/`. Ao estudar uma nova revisão, registre também os casos de equivalência que falharam durante o desenvolvimento. Aqui, o caso dos homônimos impediu uma regressão de seleção. O registro de pedidos do ajudante confirmou que limpar o campo com uma busca agendada antes enviava uma busca vazia. Na versão corrigida, o mesmo gesto terminou sem disparar a busca.

### Metadados de executáveis em várias janelas

Em `644b7fb`, o índice passou a existir enquanto houver uma vista aberta naquela pasta. A primeira vista observa as mudanças do modelo. Quando ela fecha, uma das restantes assume. O último fechamento cancela a consulta e libera o índice. Alterar permissões pela janela de propriedades força a atualização do índice compartilhado.

No ensaio com os diretórios A e B, cada um tinha um arquivo chamado `programa`. Em A ele começava com `#!`, em B era um binário de teste. Abrir três janelas na sequência A, B, A disparava seis pedidos `execs` ao ajudante e o tipo de B sumia. A nova versão fez dois pedidos, um por pasta, e manteve os três rótulos corretos. O ensaio passou também para mudança de permissão, criação, renomeação com a mesma contagem de arquivos e transferência da observação ao fechar a primeira janela. Os registros contam varreduras de diretório pedidas ao ajudante.

O teste final de seleção e busca foi repetido com ambas as mudanças instaladas. As medianas foram abaixo de 0,125 ms para seleção vazia, 0,125 ms para um item e 5,250 ms para 64. Na sessão real, `scripts/smoke.sh --no-restart` terminou com “tudo certo” em 30 s. No conjunto ativo, 265 QML compilaram para bytecode, 24 arquivos Python passaram pela análise de sintaxe e o leitor do Qt abriu os 27 pacotes de shader.

### Janelas tradicionais e dock em 29/11/2026

Base `fdf4b46`, incluindo as mudanças do Claude que estavam em uso. Hyprland 0.57.2, minebars ativo, botões à esquerda no estilo macOS com cores do tema. O problema medido ocorre ao percorrer os botões e durante a troca de paleta. A dock também repetia a busca do mesmo aplicativo e a compilação de filtros.

| Medida e entrada da sonda | Antes | Depois |
| --- | ---: | ---: |
| Pedidos de repintura ao entrar nos botões, mover 2.000 vezes entre dois deles e sair | 4.000 | 2 |
| Pedidos de repintura na transição de 420 ms com 8 barras e 28 amostras | 1.736 | 224 |
| Rasterizações de glifos nos primeiros 60 desenhos com ícones ocultos | 3 | 0 |
| Consultas de aplicativo na dock com 96 janelas e terminal fixado | 26 | 14 |
| Tentativas de compilar regex para a mesma configuração de filtros nessa amostra | 167 | 2 |
| Compilações ao iniciar o mesmo código nas localidades pt_BR.UTF-8 e C | 2 | 1 |

O hover representa o conjunto de botões, pois os três ícones acendem juntos. Use a mesma geometria usada para clicar, compare o estado uma vez por movimento e repinte na entrada e na saída. Na mudança de paleta, a primeira barra desenhada na passada de cada monitor atualiza as cores comuns. Testes compararam as áreas clicáveis à esquerda e à direita, a posição dos ícones em 1× e 1,5× e a curva das cores a cada amostra. A textura de texto só existe ao precisar do glifo e passa a acompanhar a cor, a escala e a fonte. O teste detectou que a versão anterior podia reutilizar a cor antiga após uma mudança de primeiro plano.

O filtro da dock é preparado quando a configuração muda. A chave de agrupamento de cada classe usa uma única consulta ao catálogo. Compare a lista completa de grupos com as mesmas entradas para conferir o terminal genérico, aplicativos sem entrada de desktop, fixados duplicados e as opções de ocultação.

Na inicialização, a ordem dos arquivos entregues ao hash dependia da localidade. O binário preparado no terminal e o recompilado pela sessão eram idênticos. A lista agora tem ordem fixa. A biblioteca atual segue carregada durante a compilação e fica disponível para retorno se a nova falhar. A sonda cobre cache, falha, recuperação e chamadas simultâneas.

Cada pedido de repintura contabilizado acima é uma chamada ao compositor. O compositor pode agrupar várias chamadas. A sonda mede esse trabalho e a equivalência do resultado, sem estimar FPS ou uso total da GPU. Roteiro, código e amostras estão em `~/.cache/quickshell-mine/parity/ensaios/2026-11-29/`. [Passada de renderização do Hyprland nesta revisão](https://github.com/hyprwm/Hyprland/blob/11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947/src/render/Renderer.cpp)

### Medição geral em 29/11/2026

Shell parado: 0,7 % de CPU em 20 s; filhos só o `dbus-monitor` e o `cava` (o mini visualizador da barra, 2,5 % com áudio tocando, dorme no silêncio). Memória: RSS ~770 MB, dos quais ~270 MB são do driver NVIDIA e das bibliotecas dele; anônima ~390 MB, estável: abrir e fechar launcher, Início, visão geral, configurações, seletor de wallpaper e painel de jogo somou 9 MB. Só 6 `Image` sem `sourceSize`, todas com motivo (capturas em tamanho real, ruído). Timers que sempre repetem: 30 s a 1 h.

Quadros por gesto (`diag bench` + `diag report`, abrir e fechar pelo IPC): launcher, Início, visão geral e seletor no p95 de 17 ms; **configurações 112–126 ms ao abrir, toda vez**, mesmo na página mais leve (o `LazyLoader` criava a janela flutuante e o corpo a cada abertura); a página Tema e cores somava ~110 ms; painel de jogo 57 ms (mesmo padrão, pouco usado, ficou). Mudança: a janela flutuante fica viva escondida depois da primeira abertura (~15 MB), a página descarrega ao fechar e é criada assíncrona (`Loader.asynchronous`, a entrada anima no `onLoaded`; o "ir até o cartão" espera `Loader.Ready`), o `SysInfo` do cabeçalho só com a janela aberta. Depois: Visão geral 17–60 ms, Atalhos 71 ms, Tema e cores 46–52 ms, Animações 31 ms (o resto é mostrar a janela de novo e um pedaço da criação da página); escondida, 0,0 % de CPU.
