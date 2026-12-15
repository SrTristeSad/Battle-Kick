# Diagnóstico de desempenho — Battle Kick

Em **Opções > Diagnóstico de desempenho**, ative **Registrar desempenho** antes de iniciar uma partida. Jogue normalmente, encerre a partida e volte às opções. O resumo mostra FPS médio, tempo de carregamento e pico de memória estática reportada pelo motor, quando disponível. **Copiar relatório de desempenho** copia o histórico JSON (quando o sistema oferece área de transferência). O arquivo local é `user://battle_kick_performance.json`. A opção começa desativada, não envia dados pela rede e conserva apenas os últimos 12 registros. Nenhum diagnóstico é produzido no renderizador headless.

## Métricas

- Carregamento: tempo desde a solicitação da partida até os primeiros três quadros apresentados.
- FPS médio: quadros contados divididos pelo tempo real de jogo ativo; pausas, trânsito, replays, apresentações e intervalos entre sessões de jogo são excluídos.
- Pior intervalo entre quadros e número de intervalos de pelo menos 50 ms.
- Uma amostra por segundo ativo dos monitores de processamento, física, draw calls, primitivas e nós, com média e pico amostrado.
- Memória estática do motor e memória de vídeo reportada, em MiB. Valores não disponibilizados pelo motor/renderizador são nulos; não são RAM total do processo nem VRAM total do dispositivo.
- Pontos de comparação antes de carregar, nos primeiros quadros e após a limpeza do histórico/áudio no fim da partida (a cena ainda não foi destruída).

Os relatórios registram plataforma, renderizador, versão, modo, superfície, perfil gráfico e limite de FPS. Partidas abandonadas são identificadas. A coleta agrega contadores em memória e grava uma vez por partida; não armazena dados por quadro.

## Roteiro de comparação

No mesmo dispositivo, use o mesmo perfil de gráficos, limite de FPS e duração. Faça uma partida de aquecimento, depois três partidas de Fut Fight e três de Gozinho. Compare FPS, travamentos, tempo de carga e memória **antes da carga** em partidas consecutivas. Repita no perfil baixo e alto. Compare apenas sessões de configuração equivalente; uma tendência de memória crescente merece investigação, mas não prova vazamento. Não trate o pico amostrado como máximo absoluto.

Os testes automatizados cobrem contadores e limites, não medem FPS de um dispositivo real. A validação visual e a coleta em Windows/Android ainda são necessárias.

## Testes prolongados da simulação

O fluxo de validação executa doze partidas de 120 segundos de jogo ativo: Fut Fight, Gozinho no asfalto e Gozinho na terra. Cada campo possui quatro cenários: CPU contra CPU, um controle contra a IA, dois controles na mesma equipe com combate e dois controles adversários sem combate. As seis sementes originais foram preservadas; a matriz ampliada abrange os quatro níveis de dificuldade. Os cenários sem combate ativam as regras normais de faltas quando aplicáveis; são configurações de teste do motor, não uma nova opção do menu. O controle usa InputFrame e as ações normais, sem atalhos de posse ou teletransporte.

Para executar localmente: `godot --headless --script res://tools/run_match_soak.gd -- user://battle_kick_soak.json 120`. No GitHub, o artefato match-stability-report contém JSON e log, inclusive em caso de falha, quando produzidos.

Falhas rígidas incluem valores não finitos, proprietário inválido da bola, saída grosseira do campo, recursos de combate inválidos, atribuição de controle inconsistente, placar divergente, relógio invertido, trânsito que modifica a simulação congelada e partida que não termina. Ausência de chutes/trânsito, amostras de borda, bola parada e IA com velocidade mas pouco deslocamento são alertas investigativos, não prova automática de bug. O relatório contém semente, configuração, tick, contadores e até 16 eventos recentes. Teste headless não comprova desempenho gráfico ou estabilidade de um dispositivo físico.

## Correções preventivas de estabilidade

A separação física volta a limitar os atletas após o contato também na quadra, incluindo os cantos arredondados. Nas reposições, o cobrador já controlado mantém seu dono; um atleta sem controle pode ser atribuído a um controle da equipe sem duplicação. O verificador de simulação também detecta vínculos duplicados e órfãos entre controles e atletas. Essas correções foram identificadas na revisão do código, com casos de regressão específicos; não são resultados atribuídos ao relatório prolongado ainda não concluído.

Os relatórios de esquema 2 incluem contadores separados por controle, equipe e ticks com ou sem atleta atribuído. Ações de combate são enviadas também nos cenários sem combate para verificar que não geram poderes, golpes, fintas especiais ou estatísticas de combate. O total previsto é de 24 minutos de jogo ativo; interrupções e comemorações acrescentam ticks. Controles automatizados exercitam InputFrame e não substituem testes físicos de joystick, toque, teclado ou Wi-Fi.

## Diagnóstico comparativo de equilíbrio em Gozinho

A matriz original de 12 partidas continua intacta. Um segundo comando (`godot --headless --script res://tools/run_match_soak.gd -- res://match-balance.json 60 balance`) executa oito partidas de 60 segundos, quatro pares no asfalto e terra: dificuldade igual normal/normal e contraste fácil/profissional. Cada par inverte os elencos, as dificuldades correspondentes e os tempos/lateralidade do controle automatizado, preservando a semente. O resultado não é uma prova de simetria perfeita: lado inicial, ordem de integração e eventos aleatórios podem divergir. O relatório esquema 3 registra gols por lado e por identidade de elenco, margem máxima, ticks de posse humana/IA e bola solta (contados na entrada do tick de jogo, incluindo eventuais ticks de transição), além de amostras de posse adversária a até 8 m do gol, corredor central livre e ausência de atleta em posição defensiva. Essas métricas são diagnósticas, não falhas automáticas por placar ou estimativas de desempenho visual. Os controles são roteiros, não jogadores humanos; resultados não justificam compensação dinâmica do placar. A CI arquiva os dois relatórios.

## Efeitos especiais da etapa 69

O mesmo MultiMesh de impactos recebe partículas de poeira e faíscas, sem novos emissores permanentes ou luzes. Permanecem os limites de 48 partículas/6 anéis/1 luz no perfil completo, 20 partículas/3 anéis/0 luz no reduzido e zero partículas/anéis/luzes no mínimo. Eventos fracos não substituem impactos importantes no pool. A câmera usa um deslocamento lateral temporário de até 0,085 m e recalcula o enquadramento de segurança sem gravar esse ajuste no zoom normal. Campo inteiro, efeitos mínimos e opção de tremor desativada suprimem o deslocamento. A antecipação utiliza uma projeção curta de até 0,65 s e apenas um ponto de interesse adicional para chutes liberados verificados; nenhuma simulação extra da bola é criada. Não há medição de ganho ou perda de FPS nesta etapa.

## Arquivo limitado de melhores momentos (etapa 73)

Até seis listas de 216 snapshots existentes (referências a arrays imutáveis), sem duplicar o motor de replay ou a simulação. Cada snapshot atual de 12 atletas tem 178 floats, de modo que os dados retidos têm ordem de grandeza de 0,9 MB no limite, sem incluir contêineres e alocador. A captura só consulta o anel quando há evento elegível e prioridade disponível; nenhum arquivo de vídeo ou memória persistente. Resultados exportam apenas metadados pequenos. O arquivo é liberado com os demais recursos ao sair. Não há medição de memória real ou FPS nesta etapa.


## Etapa 108 — otimização visual do Gozinho

Retirados os espectadores genéricos da rua e a atualização de seu shader de animação; público do Fut Fight preservado. O chão de asfalto/terra passa a usar duas pequenas texturas de detalhe de 128×128 reutilizadas entre partidas, com mipmaps e uma amostra de pintura de gol, no lugar do ruído procedural por fragmento. Casas e objetos importados do bairro não participam do passe de sombras; a distância de sombra direcional da rua baixa de 80 para 36 m. Os atletas de rua usam o shader compacto existente, sem amostragem de mapas normal/roughness e com contraste e brilho de pele atenuados. A atualização de idle quieto pode ser agrupada, mas corrida, fintas, chute, estados de contato, rig, roupas e atributos continuam. O cenário ampliado acrescenta 32 casas distantes em seis MultiMeshes de geometria simples, mais um grupo de vias; os modelos próximos são reaproveitados. A quantidade de draw groups do fundo é fixa, sem um nó, luz ou colisor individual por nova casa. Essas são reduções estruturais de trabalho, não números medidos de FPS. É necessário repetir o diagnóstico em partida Windows/Android, incluindo trânsito, para verificar ganho efetivo.
