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
