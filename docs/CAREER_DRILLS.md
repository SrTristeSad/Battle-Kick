# Desafios jogáveis de carreira

Treinamento mantém a opção de evolução direta da etapa 77 e oferece desafios opcionais de 90 segundos no Fut Fight, sem combate, contra o próximo adversário. São partidas isoladas com cópias dos elencos, não partidas oficiais. Gols, notas e calendário da carreira não são alterados. O exercício precisa ser concluído até o fim da partida; abandono ou falha não gasta sessão. Sucesso usa a mesma sessão de treino e concede o mesmo +1, sem bônus acumulativo.

Objetivos iniciais: dois chutes no alvo, quatro passes certos, dois desarmes, doze metros de movimento sob comando, ou uma defesa do goleiro acompanhada de participação humana. Para atletas de linha, o controle começa no atleta selecionado e permanece nele em cada saída de bola; ações de outros atletas não contam. Para goleiros, o treino é coletivo, pois o goleiro continua sob IA; o usuário controla atletas de linha. Não há controle manual de goleiro nesta etapa.

Os exercícios usam as regras e física já existentes. As metas e duração ainda requerem testes jogáveis de equilíbrio e acessibilidade.

## Etapa 79 — goleiro manual

Nos desafios de carreira, o controle permanece no atleta escolhido, incluindo o goleiro. O goleiro pode mover-se dentro da área, mergulhar com direção lateral + comando CHUTE, e distribuir a bola retida com PASSE ou ALTO (CHUTE também lança). A reposição automática após o tempo normal de retenção evita travar o exercício. O mergulho usa a recuperação, alcance e física de defesa existentes; não garante sucesso. A defesa válida é um evento de defesa de chute adversário do goleiro controlado, não uma coleta de bola ou ação da IA. Os desafios do goleiro de passe e movimento também usam o próprio goleiro. O desafio de defesa começa com a posse adversária. O modo normal continua com goleiros controlados pela IA. Os exercícios ainda não têm lançador de chutes dedicado e precisam de teste visual e de dificuldade.


## Etapa 80 — série de cinco chutes

O exercício de defesa agora tem cinco tentativas preparadas, com variação de origem, direção, altura e velocidade. O nível segue a dificuldade existente da carreira: iniciante exige 2 defesas, normal e difícil 3, especialista 4. A dificuldade também afeta os ângulos e velocidades. Cada chute passa pela animação de preparação, liberação e física reais. Gol, poste/parede, ou fim do tempo da tentativa sem defesa resolvem a tentativa como falha. O goleiro é reposicionado entre tentativas e os demais atletas ficam fora da trajetória. A sequência termina após cinco resoluções, com resumo e recompensa de uma sessão apenas quando atingida a meta. Nenhuma alteração nas partidas regulares. Os valores e enquadramento ainda precisam de teste humano.


## Etapa 81 — câmera e resposta dos comandos

A série de goleiro inicia com uma câmera elevada atrás da meta. O botão de câmera alterna localmente com a visão anterior sem modificar preferências globais. A câmera dedicada não sofre tremor. A interface apresenta contagem regressiva, liberação real do chute, estado do goleiro e resultado de cada tentativa. Falhas de lançamento são resolvidas após o tick.

O comando de mergulho aceita uma janela de 140 ms para combinar botão e direção lateral, inclusive no fim da recuperação. O comando é consumido uma vez, expira e é descartado na pausa ou reposicionamento. Alcance, tempo de mergulho e física não foram ampliados. Testes de enquadramento e simulação completa em quatro dificuldades foram adicionados; aparência e sensação dos controles ainda requerem teste visual.


## Etapa 82 — precisão de finalização

Cinco tentativas estacionárias de 8, 10, 12, 14 e 16 metros, com posições variadas e faixas verticais na baliza. A faixa amarela indica o alvo e o ponto azul indica a direção horizontal de mira. O direcional lateral ajusta a mira e um movimento longitudinal a centraliza; o comando CHUTE mantém o carregamento e a liberação existentes. Não há goleiro disputando esse exercício específico: ele mede a colocação do chute, não a superação de uma defesa. A física, dispersão e atributos do atleta permanecem ativos. Só um gol confirmado dentro da faixa conta como acerto; um gol fora dela, um rebote, ou uma tentativa expirada não contam. O relatório apresenta os resultados e o erro lateral médio dos gols confirmados. A dificuldade define a largura e a meta (2, 2, 3, 3 acertos). Cada sucesso consome uma sessão existente. O enquadramento temporário não modifica as preferências gerais. Os valores são iniciais e precisam de teste visual e jogável.


## Etapa 83 — distribuição em movimento

A série de passes usa cinco tentativas com distâncias longitudinais de 5, 7, 9, 11 e 13 metros, alternando lados. O atleta controlado permanece na marca; dois companheiros se deslocam em trajetórias previsíveis, um marcado em amarelo como destinatário e o outro como alternativa. O marcador azul indica a seleção feita pelo direcional. PASSE e ALTO usam a física normal; o goleiro inicia com a bola nas mãos. A partir de Normal, um adversário cruza a linha de passe, com maior velocidade nos níveis superiores. A recepção precisa ser confirmada pelo contador de passes completos e posse do destinatário correto; um desvio, outro destinatário, interceptação ou expiração não contam. Metas: 2, 3, 3 e 4 acertos. A câmera temporária enquadra os participantes e não modifica as preferências. A recompensa continua sendo uma sessão de carreira e +1 atributo. As trajetórias e metas são parâmetros iniciais, ainda sujeitos a validação jogável.


## Etapa 84 — marcação, desarme e interceptação

A série de defesa apresenta três ataques em condução e dois passes entre adversários, em cinco tentativas de até oito segundos. O jogador mantém o controle do atleta escolhido, utilizando deslocamento, desarme em pé por aproximação e carrinho com CHUTE. Os adversários seguem movimentos programados e utilizam atributos, colisões, condução e passes originais. A dificuldade aumenta a velocidade de condução, a variação lateral e antecipa o passe. Um desarme limpo que retire a bola do adversário conta em qualquer tentativa; interceptação exige recepção com posse após a liberação do passe, sem desvio ou novo contato. Faltas, fugas e expiração são falhas. O atleta é restaurado entre tentativas após expulsão, sem efeitos no calendário ou disciplina oficiais. Metas: 2, 3, 3 e 4 acertos. A câmera enquadra os participantes, o marcador laranja destaca a ameaça e o relatório separa desarmes, interceptações, faltas e fugas. Os parâmetros e a apresentação ainda precisam de testes jogáveis.


## Etapa 85 — circuito de velocidade e agilidade

O treino de velocidade substitui a meta de distância livre por cinco pontos de passagem em ordem. Atletas de linha conduzem a bola em zigue-zague; goleiros percorrem um circuito menor dentro da área sem bola. O deslocamento usa velocidade, aceleração, mudanças de direção e controle de bola existentes. A interface indica o próximo ponto em amarelo, pontos futuros em azul, pontos concluídos em verde e cones em laranja. Os cones são marcadores sem colisão física: tocar cada cone pela primeira vez acrescenta 1,5 s ao tempo, sem derrubar o atleta. A dificuldade reduz o tempo e o raio dos pontos. Limites de linha: 18/15/13/11 s; goleiro: 14/12/10/9 s. Os cinco pontos devem ser visitados em ordem dentro do tempo total com penalidades; perder a posse encerra o percurso de linha. O exercício não modifica resultados oficiais e usa a mesma sessão de treinamento. Os limites e apresentação ainda exigem teste humano.


## Etapa 86 — auditoria de recompensas e recordes pessoais

Cada lançamento de desafio recebe um identificador transitório associado à partida seguinte, ao atleta, à especialização e à dificuldade. O primeiro retorno consome o identificador, inclusive em abandono ou resultado inválido. O relatório completo é conferido por um validador comum que recalcula acertos, metas, penalidades e aprovação; a carreira não aceita os relatórios antigos de contadores livres. A prática não altera calendário, RNG da carreira nem atributos por si só.

A opção de evolução direta permanece. Uma sessão continua sendo adquirida a cada três jogos avaliados e concede +1 até 20. Desafios podem ser praticados sem créditos ou com atributo máximo, antes de uma partida disponível; nesses casos o resultado é registrado, mas nenhum crédito é consumido e nenhum ponto é concedido. Uma aprovação com crédito disponível e atributo não maximizado continua usando uma sessão. Falhas completas registram tentativas, sem recompensa; abandonos não entram nos recordes.

O histórico por atleta armazena, por especialização e dificuldade, tentativas, aprovações, evoluções, melhor resultado, temporada do recorde e, no circuito, melhor tempo com penalidades. Os circuitos de goleiro e linha não são misturados. Dados acumulados sobrevivem à mudança de temporada e saves antigos sem registros seguem válidos. O total de evoluções por desafios não pode exceder as sessões de treino consumidas. A auditoria automatizada verifica relatórios de todas as especializações e dificuldades, reenvio de resultados, treino gratuito e persistência. A curva de evolução e as metas existentes permanecem inalteradas até haver dados de partidas jogadas por pessoas.
