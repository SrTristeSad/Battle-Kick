# Battle Kick

Futebol arcade 3D com combate e poderes sobrenaturais, para PC e Android, em Godot.

## Teste alfa

Versão em preparação: **0.1.1-alpha.1**. Os pacotes para teste são gerados em [Actions](https://github.com/SrTristeSad/Battle-Kick/actions). Use o artefato Windows final (após validação nativa) ou o APK Android ARM64, não os candidatos intermediários. Consulte [roteiro de teste e relato de erros](docs/ALPHA_TEST.md).

## Validação local

Se o GitHub Actions estiver indisponível, execute `tools/windows/Validar-projeto.bat` com Python 3 e o Godot fixado no CI. Consulte [diagnóstico e validação local](docs/CI_VALIDATION.md) para indicar o executável, preservar logs e interpretar os resultados.

## Base técnica

[OpenPitchbox](https://github.com/iampopovich/OpenPitchbox), revisão `321499c305c443343083160751bdabf070f03b72`, código MIT. Personagens, animações e demais recursos mantêm suas licenças originais. A importação integral foi concluída. Veja [UPSTREAM.md](UPSTREAM.md) e [LICENSE](LICENSE) para créditos e licenças.

## Primeira etapa

1. Importação da base e preservação de créditos e recursos: concluída.
2. Validação automatizada da base: configurada; consulte Actions para o resultado.
3. Integrar combate, resistência, atordoamento e poderes com recarga.
4. Testar IA, controles PC/Android e equilíbrio de jogo.

Combate, energia e três poderes iniciais estão implementados, com testes automatizados.

## Treino

O menu Treino oferece prática guiada com sete exercícios (movimento, passe, passe alto, chute, finta, defesa e poder) ou treino livre. O guiado usa os comandos reais de cada dispositivo e não altera os custos dos poderes. Veja [treino guiado](docs/GUIDED_PRACTICE.md).

## Modos selecionáveis

- **Fut Fight:** quadra esportiva com traves, redes, rebotes e goleiros (6 contra 6).
- **Gozinho:** futebol de rua sem goleiros (3 contra 3). Um gol é marcado por duas sandálias e o outro por duas pedras; os lados são sorteados. A diferença é visual e não altera as regras. Asfalto e terra são variações de cenário e atrito, independentes dos marcadores.

No futebol de rua, a bola fora retorna à equipe adversária após uma reposição rápida. Campo de 28 × 10 m delimitado pela largura da rua, com gol de 1,5 m e altura virtual de 0,8 m. Os poderes são moderados apenas no modo de rua: força +35% por 3 s, velocidade +25% por 2 s e chute flamejante de 25 m/s. Não há redes nem paredes invisíveis. Os dois modos mantêm combate e poderes. A configuração antiga de campo de pedras é migrada para o mesmo modo de rua.

## Carros no futebol de rua

Durante partidas de rua, carros passam periodicamente. A pausa só inicia durante posse estável, não durante um chute ou gol. O cronômetro, bola, jogadores, resistência, recargas e placar ficam congelados; o deslocamento para dar passagem é visual. Depois da passagem, a partida retoma exatamente do estado anterior. Intervalos iniciais de 28 a 48 segundos de jogo, com interrupção de 8,25 segundos. Quadra esportiva e treino não recebem carros. Valores provisórios.

## Bairro e veículos

Os modelos CC0 de Quaternius (Ultimate Textured Building Pack e Toon Shooter Game Kit) e Kenney (Car Kit 3.1) substituem as fachadas e carros provisórios no futebol de rua. Consulte `assets/neighborhood/LICENSES.md` e `manifest.json` para procedência e hashes. Casas e comércios variam em ambos os lados; as construções mais próximas são ocultadas nas câmeras baixas/laterais para preservar a visão do jogo. Os carros estacionados ficam além dos gols. O sedã em movimento usa rodas separadas com rotação visual. Não foram alteradas as dimensões, a lógica dos gols ou os poderes.

## Identidade dos jogadores de rua

Os três poderes têm detalhes de roupa próprios (força: dourado, velocidade: ciano, chute flamejante: laranja), com cores predominantes do time preservadas. O material usa a geometria e as animações originais para variar as camisetas, tênis, meias e munhequeiras. Os detalhes acendem durante a ativação e voltam ao normal no replay ou na passagem dos carros. A interface distingue energia, duração ativa e recarga. A quadra mantém seus uniformes esportivos. O modo de rua cria somente os modelos dos atletas ativos, preservando os índices do elenco para a simulação.

## Efeitos dos poderes

Os poderes ativos são representados por indicadores compactos dourados (força), rastros ciano atrás dos atletas em movimento (velocidade) e uma concentração laranja antes do chute flamejante. A bola em chamas recebe um rastro de até oito segmentos reutilizáveis que acompanham a trajetória real. Não há luzes dinâmicas extras. A versão de rua usa indicadores menores e mantém as regras de potência existentes. Efeitos são limpos nas pausas, trânsito, reposições e replays; a identidade do chute é vinculada ao toque específico para não transferir fogo a outro chute.

## Reações de combate

Golpes não bloqueados causam uma reação curta de 0,20 s (0,28 s com superforça) em jogadores correndo ou preparando um chute. Durante a reação não é possível executar ações, e existe uma proteção de 0,38 s para impedir atordoamentos contínuos. A defesa frontal reduz dano e impede a reação, exceto se a resistência acabar e o atleta cair. Um chute preparado ou carregado pode ser interrompido; a bola permanece com o atleta enquanto ele estiver de pé, e o custo da habilidade já ativada não é devolvido. A IA que pressiona o portador da bola direciona o golpe para ele. Valores iniciais de equilíbrio, sujeitos a teste de jogo.

## Reposições do golzinho

A bola saiu pela lateral: reposição com os pés para o outro time, próxima ao local de saída. Pela linha de fundo: saída de bola do time defensor se o atacante tocou por último; escanteio se o defensor tocou por último. Não há goleiros nem cobranças com as mãos. A bola fica parada durante a pausa de 0,85 s e os adversários são afastados pelo menos 2 m. O cobrador permanece dentro da rua. No treino individual a posse sempre retorna ao jogador. São convenções provisórias do jogo, não regras oficiais universais de futebol de rua. A quadra esportiva mantém seus rebotes e reposições anteriores.

## Controle de bola no 3×3

O modo de rua alterna o toque entre os pés durante a corrida, aproxima a bola ao reduzir a velocidade e permite proteger a posse segurando o comando de defesa existente. O atleta mantém a bola do lado oposto ao adversário mais próximo, respeitando as bordas da rua. A chance de desarme automático diminui quando o corpo está entre o adversário e a bola; a proteção não é imunidade e não impede carrinhos ou golpes válidos. Passes rasteiros mais curtos e suaves priorizam companheiros disponíveis. A IA evita chutes de ângulos apertados e reduz lançamentos sob pressão. Os parâmetros são iniciais para teste, sem alterar os poderes, a quadra esportiva ou os controles.

## Triângulos e cobertura no golzinho

A cada 0,24 s (ou imediatamente após mudança do portador/recebedor ou dos jogadores disponíveis), a IA combina dois pontos de apoio: uma opção à frente e uma opção de segurança atrás. Avalia corredores livres, distância dos adversários, espaço entre companheiros e continuidade da movimentação. Os jogadores humanos não são deslocados pela IA. Quando a equipe perde a posse, um atleta pressiona, outro protege o caminho para o gol e o terceiro procura bloquear um passe perigoso; não há goleiro fixo. Atletas caídos ou atordoados não recebem atribuições de pressão e cobertura. A quadra de seis jogadores mantém a tática anterior. Parâmetros iniciais sujeitos a testes de partida.

## Radar do golzinho

O radar 2D acompanha as posições reais da bola e dos atletas ativos, sem exibir os pontos-alvo internos da IA. Círculos e losangos diferenciam as equipes mesmo quando as cores dos uniformes são semelhantes; um contorno branco identifica atletas controlados. Jogadores indisponíveis aparecem escurecidos. Os gols de sandálias e pedras são marcados nas extremidades. O radar é atualizado a 20 Hz, não usa uma segunda câmera 3D e fica oculto em pausas, replays e durante o trânsito. No celular, fica no centro inferior, separado dos botões de ação. A quadra normal não recebe esse radar nesta etapa.

## Teste e exportação para Windows

O renderizador padrão do PC agora é Compatibilidade (OpenGL), com janela inicial de 1024 × 576 e resolução lógica de 1280 × 720. O renderizador móvel permanece como antes. Quem desejar experimentar Vulkan pode executar o editor com `--rendering-method forward_plus`. A validação de exportação baixa os templates oficiais da mesma versão do Godot, confere seu SHA-512, gera os executáveis Windows e Linux e testa o menu, a abertura de uma partida de rua e uma partida de quadra no executável Linux exportado com renderização OpenGL. O artefato Windows é disponibilizado no GitHub Actions após essas verificações; não exige instalar o Godot. Teste de Windows nativo e desempenho em GPU real ainda são necessários. Para exportar localmente instale os templates correspondentes à versão 4.7.2 e crie a pasta `build/windows` antes de exportar.

## Reformulação visual dos dois modos — etapa 22

O menu principal apresenta Fut Fight (quadra 6×6) em primeiro lugar e Gozinho (rua 3×3) em segundo. As quatro câmeras foram recriadas em projeção ortográfica, ajustando a área visível à proporção da janela. A câmera tática padrão mostra a rua inteira; na quadra, enquadra a bola, jogadores próximos, jogador controlado e o gol quando a ação se aproxima. A passagem de carros amplia a área visível. O cenário próximo à câmera é ocultado para não bloquear a partida. Os atletas recebem anéis de equipe no chão e o controlado um anel branco adicional. A bola tem localizador no solo e escala visual 18% maior, sem alterar o raio físico. Os gols improvisados têm marcas mais claras, e a quadra recebe pintura de maior contraste. Radar em ambos os modos. A configuração de câmera é independente para cada modalidade. Esta é a primeira fase da reformulação, com os modelos e regras anteriores preservados. O teste de inicialização do executável passa pelo novo menu e verifica os elementos da apresentação.

## Menu compacto

Fut Fight e Gozinho aparecem nesta ordem, sem descrições ou subtítulos. A coluna do menu e da configuração da partida se adapta à largura disponível, com botões maiores, margens de área segura no celular, grupos de botões responsivos e navegação por mouse, teclado, controle e toque. A validação do executável inclui abertura e retorno das duas modalidades em proporções 16:9, 20:9 e 4:3. O teste de proporção no desktop não substitui a validação em um aparelho Android real. Os créditos continuam nos arquivos de licença distribuídos com o jogo.

## HUD e comandos de toque

O placar e o cartão do jogador ficam nos cantos, com energia e resistência juntas. O radar fica na área inferior central; avisos de carro têm faixa compacta e contador visual. Dicas longas foram removidas. Os controles de toque respeitam os recortes do aparelho e são redimensionados para a área útil, com detecção pelo botão mais próximo. Pausa, replay, fim da partida e trânsito ocultam o controle e liberam comandos retidos. Os comandos do teclado e as regras dos dois modos não mudaram. A confirmação em aparelho Android real continua pendente.

## Português brasileiro

Menus, controles, partida, carreira, editor de equipe, atributos, opções, mensagens e estatísticas em português brasileiro. Nomes de clubes e jogadores, marcas e identificadores de dados permanecem intactos. Textos de temporadas anteriores em inglês são convertidos na apresentação, sem reescrever os arquivos de carreira.

## Identidade visual dos cenários

Fut Fight recebe piso esportivo azul, áreas de goleiro em tom escuro, contorno dourado, linhas que seguem as curvas da quadra e passarela lateral. A mureta frontal foi reduzida visualmente a 20 cm, sem alterar as colisões de rebote simuladas. Gozinho preserva as ruas de asfalto e terra, os modelos de bairro existentes, os gols de sandálias e pedras e a interrupção dos carros. Calçadas recebem material de pavimento, detalhes baixos de drenagem e sinalização fora da área jogável. Iluminação mais neutra. Nenhuma regra física, tamanho de gol ou dimensão de campo mudou. A direção de cores é provisória até avaliação visual pelo jogador.

## Leitura das jogadas

O indicador dourado destaca o destinatário do passe rasteiro usando a mesma seleção e direção de entrada que a ação real. Após um passe direcionado, um anel ciano acompanha o receptor durante a preparação e o trajeto, desaparecendo após interrupção, toque de outro jogador, chegada ou expiração. Um pequeno contorno de tela ajuda a localizar a bola quando ela fica pequena pelo zoom, e uma seta indica a direção se sair da área segura. O indicador de passe pode ser desativado em Opções. Nenhum auxílio altera a precisão, física, IA ou resultado dos passes. Os indicadores ficam ocultos nas pausas, reprises, interrupções e partidas sem jogador humano.

## Resposta aos comandos e troca de jogador

Na modalidade em equipe, o controle acompanha o receptor de um passe direcionado assim que a bola sai do pé do passador. A troca manual permite sair de um jogador derrubado e seleciona atletas livres que estejam de pé; não toma o controle de outro participante nem seleciona goleiros. O modo individual mantém seu jogador. A troca automática defensiva respeita um intervalo curto após a troca manual e mantém o receptor durante o passe. Toques rápidos são registrados mesmo entre quadros. Pausa, reprise e trânsito limpam ações pendentes e exigem a liberação dos botões antes de nova ação, evitando chutes involuntários. Os intervalos de troca são provisórios (0,45 s após troca manual/passe, 0,30 s após posse, 0,90 s na defesa). Não alteramos velocidade, potência, física da bola ou atributos dos jogadores.

## Alfa Android (ARM64)

O Android passa a usar Compatibilidade (OpenGL ES 3), assim como o PC, evitando a exigência de Vulkan. O perfil automático de celular continua reduzindo efeitos e sombras. A exportação usa Godot 4.7.2, Java 17, SDK 35 e Build-Tools 35.0.1, conforme a [documentação de exportação do Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html). Em GitHub Actions, o fluxo `Build Android alpha` gera o APK de depuração ARM64, verifica sua assinatura e conteúdo, e disponibiliza o artefato `BattleKick-Android-arm64`. A chave de teste fica em cache separado, sem chave de publicação no repositório; se o cache for perdido, uma nova assinatura poderá exigir reinstalação (com risco de perder os dados locais). O APK é apenas para testes, não é um AAB assinado para Google Play. O fluxo Windows/Linux também verifica comandos sintéticos de toque nos dois modos, no perfil gráfico baixo e proporção de tela ampla. Isso não equivale a testar o APK em um aparelho Android. As regras das partidas foram preservadas.

## Pausa e retorno da partida

O jogo pausa quando perde o foco ou vai para segundo plano, inclusive durante uma reprise. O retorno exige Continuar, Esc ou Voltar; não reinicia automaticamente. O botão físico Voltar do Android despacha a navegação uma única vez, sem deixar uma ação artificial pressionada. No celular, há botão de pular reprise e pausa durante a passagem de carros. A tela de resultados possui estatísticas roláveis e botão Continuar fixo, com área segura; Gozinho não exibe defesas de goleiro. A conclusão da partida é emitida apenas uma vez e cliques repetidos não iniciam carregamentos simultâneos. Os testes de toque no executável incluem perda de foco simulada, pausa congelando os ticks, reprise e uma lista longa de gols. Não há retomada após encerramento do processo nem salvamento de partidas em andamento. Teste físico em Android continua pendente.

## Câmera lateral arcade — referência PSP

A visão principal de Fut Fight e Gozinho foi reconstruída em perspectiva, com inclinação lateral de 35 graus, lente vertical de 44 graus e enquadramento local. A referência de estilo é a câmera lateral de FIFA Street 2 no PSP; nenhuma arte ou código do jogo original foi copiada. A câmera lateral próxima usa 29 graus, a diagonal mantém a orientação horizontal e a vista de campo inteiro permanece ortográfica. O enquadramento inclui bola, atletas controlados, jogadores próximos e a trave quando a ação chega ao gol; segue levemente a velocidade da bola, mantendo a orientação fixa e suavizando o zoom. Uma visão ampla continua disponível e é usada durante a passagem de carros. Os ângulos e distâncias são parâmetros provisórios, sujeitos a avaliação visual. As dimensões dos campos, número de jogadores, regras e poderes não mudaram. Os testes matemáticos agora verificam o frustum de perspectiva, e o teste de executável verifica projeção real dos pontos e todas as quatro câmeras.

## Controle arcade e finta direcional

Finta original inspirada na ideia de dribles direcionais e corrida do futebol arcade, sem código, assets ou marcas de FIFA Street. Shift (teclado 1), Num 8 (teclado 2), LB (controle) e FINTA (toque) acionam uma mudança rápida de direção/arrancada de 0,25 s, com custo 9 de resistência e recarga de 0,85 s. Gozinho usa multiplicador 1,20, Fut Fight 1,35. Não há teleporte, invulnerabilidade ou ganho de energia por repetir fintas. Os golpes e carrinhos continuam podendo interromper a ação. Espaço continua chute; E passe, X passe alto, V voleio, Q troca; teclas antigas J/L/I/K também funcionam. LB passa a ser finta e RB mantém a troca. Os valores são provisórios. A revisão de desempenho evita repetir atribuições de material em todos os jogadores, consulta a área segura uma vez por atualização de barras e desabilita amostragem de normal/roughness e ruído fino do tecido no perfil baixo. O uniforme ganha acabamento procedural original. Ainda não foi feita substituição integral do personagem ou do motor de futebol. As travadas reais precisam de medição no dispositivo.

## Rua de mão dupla

Gozinho passa de 28 × 8 m para 28 × 10 m de área jogável, sem acostamento, estacionamento ou faixa reservada ao futebol. Toda a largura entre as guias é utilizada pela pelada. As calçadas são estritamente pedonais, com 2,16 m; durante a interrupção os atletas saem da via. Os carros circulam em duas metades da pista, a 2,5 m do eixo central. Há interrupções com um carro ou dois carros em sentidos opostos, com chance provisória de 45% para dois. A partida e a posse ficam congeladas até os veículos passarem. Mantidos 3×3, sem goleiros, com gol de sandálias de um lado e pedras do outro. Sem mudança nas dimensões da quadra ou dos gols. A largura de 10 m e frequência de tráfego são parâmetros provisórios.

## Revisão visual — roupas, bola e ambiente

Reformulação exclusivamente visual. As malhas dos personagens Quaternius CC0 agora têm variantes de roupa com volume suave de tecido na camiseta, bermuda e calçado, preservando a topologia, pesos, esqueleto e animações. O shader adiciona gola, painéis, punhos, meias, cadarços e pequenas insígnias originais; as cores do clube, tipo de goleiro e detalhes de poder são mantidos. Cada variante de malha é compartilhada em cache, sem novos corpos ou peças rígidas por jogador. A bola agora é uma malha original arredondada de 32 painéis (12 pentágonos e 20 hexágonos), com costuras e paletas diferentes por modo; um único material e uma malha compartilhada. A esfera física, a escala visual, o fogo e a sombra continuam iguais. Fut Fight recebe um mural SVG original, piso azul-petróleo com marcações douradas e fachadas urbanas mais variadas. Gozinho recebe asfalto menos ruidoso e céu com gradiente suave. A iluminação preserva os perfis de desempenho e não introduz novas luzes. Nenhuma alteração em controles, câmera, física, combate, regras, dimensões ou IA. A identidade visual foi escolhida como proposta editável; falta inspeção de render e teste real no aparelho. O modelo base rigado continua sendo o existente.

## Controles físicos e móveis

Controles reconhecidos pelo mapeamento padrão do Godot (USB/Bluetooth) funcionam no Windows e Android: analógico esquerdo ou direcional, A passe, B/RT chute, X voleio, Y passe alto, LB finta, RB troca, R3 golpe, LT defesa, L3 poder, Start pausa e Back câmera. A navegação dos menus recebe A/B, direcional e analógico. Zona morta radial ajustável nas opções (10–35%, padrão 20%). A seleção de dispositivos é atualizada durante a configuração da partida. Em partida com um jogador humano, Pause e use Controle para alternar entre os dispositivos disponíveis, inclusive teclado, toque e joystick. Ao desconectar um dispositivo, o jogo pausa e procura uma alternativa não ocupada; caso não exista, aguarda reconexão. Nenhum controlador adicional assume um atleta de outro participante. O toque tem direcional flutuante, fixo ou inclinação, botões completos e tamanhos ajustáveis. O controle remoto Wi-Fi transmite os dez comandos com máscara de 16 bits, aceita pacotes antigos de seis botões e solta ações após perda de pacotes. Não altera regras ou simulação. Compatibilidade física depende do mapeamento do sistema e não foi testada com hardware real. Corrigidos também a tipagem de teste da arte e o colormap original CC0 do Kenney Car Kit ausente.

## Personalização de joystick e controle móvel

Em Opções > Testar e configurar joystick, é possível observar os comandos ativos, movimento do analógico após a zona morta e remapear os oito botões físicos principais. Pressionar um botão já atribuído troca as duas funções, evitando ações sem comando. As alterações são salvas e validadas; layout padrão pode ser restaurado. Start pausa, Back muda câmera, RT chuta e LT defende independentemente da personalização. A mesma configuração funciona em PC e Android com controles reconhecidos pelo sistema/Godot. O modo de teste não dispara menus quando são pressionados botões do joystick. Os testes de exportação exercitam cada ação simultaneamente com o direcional virtual e o direcional fixo. O controle físico conectado, compatibilidade de modelos genéricos e Bluetooth em aparelho real ainda precisam de teste; a configuração não instala drivers. Não foram alterados regras, arte ou atributos.

## Vibração dos controles físicos

Fut Fight e Gozinho usam feedback de dois motores do Godot 4.7 em controles compatíveis. Passes, chutes, fintas, golpes acertados, bloqueios, derrubadas, desarmes, defesas, poderes e gols têm pulsos diferentes. Gols sofridos têm retorno discreto. Cada evento é encaminhado ao controle do atleta ou time certo, inclusive quando ocorre troca de jogador durante o passe. Em Opções > Testar e configurar joystick, ajuste Desativada/Leve/Normal/Forte (0/35/65/100%, padrão 65%) e use Testar vibração. Pulsos duram até 0,5 segundo e são encerrados em pausa, reprise, trânsito, desconexão, troca de dispositivo, perda de foco e fim de partida. O efeito depende de suporte reportado pelo sistema, driver e joystick USB/Bluetooth no Windows ou Android; sem garantia de vibração em todo hardware ou gatilhos adaptativos. Intensidades provisórias. Sem alterações na simulação ou nos botões já configuráveis.
